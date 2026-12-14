import Foundation
import ScreenCaptureKit
@preconcurrency import AVFoundation
import CoreMedia

/// A source of stereo Float32 audio. Buffers arrive on a background queue.
protocol AudioCapture: AnyObject {
    var onBuffer: ((_ left: [Float], _ right: [Float]) -> Void)? { get set }
    /// Called if the source stops by itself (app quit, device unplugged, permission revoked).
    var onEnded: ((_ reason: String) -> Void)? { get set }
    var sampleRate: Double { get }
    func start() async throws
    func stop() async
}

/// Pulls left/right Float32 samples out of a Core Media audio buffer (any of the usual layouts).
enum SampleBufferAudio {
    static func extract(_ sb: CMSampleBuffer) -> ([Float], [Float])? {
        guard sb.isValid, let asbd = sb.formatDescription?.audioStreamBasicDescription else { return nil }
        let frames = sb.numSamples
        guard frames > 0 else { return nil }
        let isFloat = asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let nonInterleaved = asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        let chans = Int(asbd.mChannelsPerFrame)
        var result: ([Float], [Float])?
        try? sb.withAudioBufferList { abl, _ in
            guard abl.count > 0 else { return }
            func floats(_ buf: AudioBuffer, count: Int) -> [Float] {
                guard let d = buf.mData else { return [Float](repeating: 0, count: count) }
                if isFloat { return Array(UnsafeBufferPointer(start: d.assumingMemoryBound(to: Float.self), count: count)) }
                let p = d.assumingMemoryBound(to: Int16.self)
                return (0..<count).map { Float(p[$0]) / 32768 }
            }
            if nonInterleaved || chans == 1 {
                let l = floats(abl[0], count: frames)
                let r = abl.count > 1 ? floats(abl[1], count: frames) : l
                result = (l, r)
            } else {
                let all = floats(abl[0], count: frames * chans)
                var l = [Float](repeating: 0, count: frames), r = l
                for i in 0..<frames { l[i] = all[i * chans]; r[i] = all[i * chans + min(1, chans - 1)] }
                result = (l, r)
            }
        }
        return result
    }
}

/// System audio (everything except jesterec) or a single app's audio, through ScreenCaptureKit.
// Capture classes hand data between their own queues and guard shared state themselves.
final class SystemAudioCapture: NSObject, AudioCapture, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    enum Target { case everything, app(SCRunningApplication) }

    var onBuffer: (([Float], [Float]) -> Void)?
    var onEnded: ((String) -> Void)?
    let sampleRate: Double = 48000

    private let target: Target
    private let display: SCDisplay
    private let ownApp: SCRunningApplication?
    private var stream: SCStream?
    private let audioQueue = DispatchQueue(label: "jesterec.audio")
    private let videoQueue = DispatchQueue(label: "jesterec.video-discard")

    init(target: Target, display: SCDisplay, ownApp: SCRunningApplication?) {
        self.target = target
        self.display = display
        self.ownApp = ownApp
    }

    func start() async throws {
        let filter: SCContentFilter
        switch target {
        case .everything:
            filter = SCContentFilter(display: display, excludingApplications: ownApp.map { [$0] } ?? [], exceptingWindows: [])
        case .app(let app):
            filter = SCContentFilter(display: display, including: [app], exceptingWindows: [])
        }
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = Int(sampleRate)
        config.channelCount = 2
        // ScreenCaptureKit always captures some video; keep it tiny and slow.
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        config.showsCursor = false
        config.queueDepth = 3

        let s = SCStream(filter: filter, configuration: config, delegate: self)
        try s.addStreamOutput(self, type: .audio, sampleHandlerQueue: audioQueue)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: videoQueue)
        do {
            try await s.startCapture()
        } catch {
            throw Permissions.screenError(error)
        }
        stream = s
    }

    func stop() async {
        guard let s = stream else { return }
        stream = nil
        try? await s.stopCapture()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, let pair = SampleBufferAudio.extract(sampleBuffer) else { return }
        onBuffer?(pair.0, pair.1)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        self.stream = nil
        onEnded?("Recording stopped because macOS ended the capture (\(error.localizedDescription)). Everything up to that point was kept.")
    }
}

/// An audio interface, microphone or loopback driver (BlackHole etc.).
final class DeviceAudioCapture: NSObject, AudioCapture, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    var onBuffer: (([Float], [Float]) -> Void)?
    var onEnded: ((String) -> Void)?
    let sampleRate: Double

    private let deviceID: String
    private let session = AVCaptureSession()
    private let output = AVCaptureAudioDataOutput()
    private let queue = DispatchQueue(label: "jesterec.device-audio")
    private var observers: [NSObjectProtocol] = []

    init(deviceID: String, sampleRate: Double) {
        self.deviceID = deviceID
        self.sampleRate = sampleRate
    }

    func start() async throws {
        guard await Permissions.requestMicrophone() else { throw JError(Permissions.micMessage) }
        guard let device = AVCaptureDevice(uniqueID: deviceID) else { throw JError("That input device isn’t connected any more. Pick another source.") }
        let input = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        guard session.canAddInput(input) else { session.commitConfiguration(); throw JError("macOS wouldn’t open that input device.") }
        session.addInput(input)
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsNonInterleaved: true,
            AVLinearPCMIsBigEndianKey: false,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 2
        ]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { session.commitConfiguration(); throw JError("macOS wouldn’t record from that device.") }
        session.addOutput(output)
        session.commitConfiguration()

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: device, queue: nil) { [weak self] _ in
            self?.onEnded?("The input device was disconnected. Everything up to that point was kept.")
        })
        observers.append(nc.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil) { [weak self] _ in
            self?.onEnded?("The input device stopped unexpectedly. Everything up to that point was kept.")
        })
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            queue.async { [self] in self.session.startRunning(); cont.resume() }
        }
    }

    func stop() async {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            queue.async { [self] in self.session.stopRunning(); cont.resume() }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pair = SampleBufferAudio.extract(sampleBuffer) else { return }
        onBuffer?(pair.0, pair.1)
    }
}

/// Records two sources at once (what the Mac plays + a microphone) and mixes them into one stereo take.
/// Both run at the same sample rate. Each side has its own queue of samples; whatever both sides have
/// is summed and passed on. If one side goes quiet for a moment (ScreenCaptureKit can pause when nothing
/// is playing), the other isn't held back: after a short wait the missing side counts as silence.
final class MixedAudioCapture: AudioCapture, @unchecked Sendable {
    var onBuffer: (([Float], [Float]) -> Void)?
    var onEnded: ((String) -> Void)?
    let sampleRate: Double

    private let a: AudioCapture
    private let b: AudioCapture
    private let lock = NSLock()
    private var aL = [Float](), aR = [Float]()
    private var bL = [Float](), bR = [Float]()
    private let maxLag: Int

    init(_ a: AudioCapture, _ b: AudioCapture) {
        self.a = a
        self.b = b
        sampleRate = a.sampleRate
        maxLag = Int(a.sampleRate * 0.12)   // 120 ms
    }

    func start() async throws {
        a.onBuffer = { [weak self] l, r in self?.push(first: true, l, r) }
        b.onBuffer = { [weak self] l, r in self?.push(first: false, l, r) }
        a.onEnded = { [weak self] reason in self?.onEnded?(reason) }
        b.onEnded = { [weak self] reason in self?.onEnded?(reason) }
        try await a.start()
        do { try await b.start() } catch { await a.stop(); throw error }
    }

    func stop() async {
        await a.stop()
        await b.stop()
        flushRemaining()
    }

    /// Hands over whatever is still waiting on either side. (Plain function: locks can't be taken inside async code.)
    private func flushRemaining() {
        lock.lock()
        defer { lock.unlock() }
        if let out = drain(all: true) { onBuffer?(out.0, out.1) }
    }

    private func push(first: Bool, _ l: [Float], _ r: [Float]) {
        lock.lock()
        if first { aL += l; aR += r } else { bL += l; bR += r }
        // passed on while still locked, so chunks can never arrive out of order
        if let out = drain(all: false) { onBuffer?(out.0, out.1) }
        lock.unlock()
    }

    /// Call with the lock held.
    private func drain(all: Bool) -> ([Float], [Float])? {
        var n = min(aL.count, bL.count)
        let longest = max(aL.count, bL.count)
        if all { n = longest }
        else if longest - n > maxLag { n = longest - maxLag / 2 }   // the other side stalled: treat as silence
        guard n > 0 else { return nil }
        var l = [Float](repeating: 0, count: n), r = l
        for i in 0..<n {
            let a0 = i < aL.count ? aL[i] : 0, a1 = i < aR.count ? aR[i] : 0
            let b0 = i < bL.count ? bL[i] : 0, b1 = i < bR.count ? bR[i] : 0
            l[i] = a0 + b0
            r[i] = a1 + b1
        }
        aL.removeFirst(min(n, aL.count)); aR.removeFirst(min(n, aR.count))
        bL.removeFirst(min(n, bL.count)); bR.removeFirst(min(n, bR.count))
        return (l, r)
    }
}
