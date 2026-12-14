import Foundation
import ScreenCaptureKit
@preconcurrency import AVFoundation
import CoreMedia

/// What the screen recording shows.
enum ScreenTarget {
    case display(SCDisplay)
    case window(SCWindow)
    /// a rectangle in the display's own coordinates (points, origin top-left)
    case area(SCDisplay, CGRect)
}

struct ScreenOptions {
    var systemAudio: Bool
    var microphone: Bool
    var micDeviceID: String?
    var fps: Int
    var codec: VideoCodecChoice
    var container: ContainerChoice
    var resolution: ResolutionChoice
    var showCursor: Bool
    var showClicks: Bool
}

/// Records screen + system audio + microphone straight to a movie file with ScreenCaptureKit's
/// built-in recorder (SCRecordingOutput, macOS 15+). Audio levels are tapped for the meters.
final class ScreenRecorder: NSObject, SCStreamDelegate, SCStreamOutput, SCRecordingOutputDelegate, @unchecked Sendable {
    var onEnded: ((String?) -> Void)?

    private var stream: SCStream?
    private var recording: SCRecordingOutput?
    private let audioQueue = DispatchQueue(label: "jesterec.screen-audio")
    private var finished: CheckedContinuation<Void, Never>?
    private var didFinish = false
    private var failure: Error?
    private let lock = NSLock()
    private var systemPeak: Float = 0
    private var micPeak: Float = 0
    private(set) var url: URL?

    func start(target: ScreenTarget, options: ScreenOptions, ownApp: SCRunningApplication?, ownWindows: [SCWindow], to url: URL) async throws {
        self.url = url
        let filter: SCContentFilter
        let config = SCStreamConfiguration()
        let exclude = ownApp.map { [$0] } ?? []

        switch target {
        case .display(let d):
            filter = SCContentFilter(display: d, excludingApplications: exclude, exceptingWindows: [])
        case .window(let w):
            filter = SCContentFilter(desktopIndependentWindow: w)
        case .area(let d, let rect):
            filter = SCContentFilter(display: d, excludingApplications: exclude, exceptingWindows: [])
            config.sourceRect = rect
        }

        // size: the captured area in pixels, optionally halved; even numbers for the encoder
        let scale = CGFloat(filter.pointPixelScale)
        var size = filter.contentRect.size
        if case .area(_, let rect) = target { size = rect.size }
        let factor: CGFloat = options.resolution == .half ? 0.5 : 1
        config.width = max(2, Int((size.width * scale * factor / 2).rounded()) * 2)
        config.height = max(2, Int((size.height * scale * factor / 2).rounded()) * 2)
        config.scalesToFit = true
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(1, options.fps)))
        config.queueDepth = 6
        config.showsCursor = options.showCursor
        config.showMouseClicks = options.showClicks
        config.capturesAudio = options.systemAudio
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48000
        config.channelCount = 2
        if options.microphone {
            guard await Permissions.requestMicrophone() else { throw JError(Permissions.micMessage) }
            config.captureMicrophone = true
            config.microphoneCaptureDeviceID = options.micDeviceID
        }

        let rc = SCRecordingOutputConfiguration()
        rc.outputURL = url
        rc.outputFileType = options.container == .mp4 ? .mp4 : .mov
        rc.videoCodecType = options.codec == .hevc ? .hevc : .h264
        let rec = SCRecordingOutput(configuration: rc, delegate: self)

        let s = SCStream(filter: filter, configuration: config, delegate: self)
        if options.systemAudio { try s.addStreamOutput(self, type: .audio, sampleHandlerQueue: audioQueue) }
        if options.microphone { try s.addStreamOutput(self, type: .microphone, sampleHandlerQueue: audioQueue) }
        try s.addRecordingOutput(rec)
        do {
            try await s.startCapture()
        } catch {
            throw Permissions.screenError(error)
        }
        stream = s
        recording = rec
    }

    /// Stops and waits until the movie file is completely written.
    func stop() async throws -> URL? {
        guard let s = stream else { return url }
        stream = nil
        try? await s.stopCapture()
        if !didFinish {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                lock.lock()
                if didFinish { lock.unlock(); c.resume(); return }
                finished = c
                lock.unlock()
                // safety net: never hang if macOS doesn't report back
                DispatchQueue.global().asyncAfter(deadline: .now() + 8) { [weak self] in self?.complete() }
            }
        }
        if let failure { throw JError("The recording couldn’t be finished: \(failure.localizedDescription)") }
        return url
    }

    /// Peak levels since the last call (0…1), for the meters.
    func drainLevels() -> (system: Float, mic: Float) {
        lock.lock(); defer { lock.unlock() }
        let out = (systemPeak, micPeak)
        systemPeak = 0; micPeak = 0
        return out
    }

    private func complete() {
        lock.lock()
        didFinish = true
        let c = finished
        finished = nil
        lock.unlock()
        c?.resume()
    }

    // MARK: SCStreamOutput (meters only; the file is written by SCRecordingOutput)
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio || type == .microphone, let pair = SampleBufferAudio.extract(sampleBuffer) else { return }
        var p: Float = 0
        for x in pair.0 { p = max(p, abs(x)) }
        for x in pair.1 { p = max(p, abs(x)) }
        lock.lock()
        if type == .audio { systemPeak = max(systemPeak, p) } else { micPeak = max(micPeak, p) }
        lock.unlock()
    }

    // MARK: SCStreamDelegate
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        self.stream = nil
        onEnded?("Recording stopped because macOS ended the capture (\(error.localizedDescription)).")
    }

    // MARK: SCRecordingOutputDelegate
    func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {}

    func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        failure = error
        complete()
    }

    func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        complete()
    }
}
