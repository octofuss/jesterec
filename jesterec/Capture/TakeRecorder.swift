import Foundation

/// Collects audio for one take. The raw audio is streamed to a temp file every ~0.5 s,
/// so if jesterec or the Mac crashes mid-take, the audio is recovered on next launch.
final class TakeRecorder {
    struct Meta: Codable {
        var id: UUID
        var sampleRate: Double
        var created: Date
        var mode: Mode
        var sourceLabel: String
    }

    let meta: Meta
    private var left = [Float]()
    private var right = [Float]()
    private let lock = NSLock()
    private var pending = [Float]()          // interleaved, not yet on disk
    private var handle: FileHandle?
    private var liveOut = [Float]()          // min/max pairs for the live waveform
    private var bMin: Float = 0, bMax: Float = 0, bN = 0
    private(set) var writeError: String?

    static let liveBucket = 512

    static var dir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("jesterec/Takes", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    var rawURL: URL { Self.dir.appendingPathComponent("\(meta.id.uuidString).f32") }
    var metaURL: URL { Self.dir.appendingPathComponent("\(meta.id.uuidString).json") }

    init(sampleRate: Double, mode: Mode, sourceLabel: String) throws {
        meta = Meta(id: UUID(), sampleRate: sampleRate, created: Date(), mode: mode, sourceLabel: sourceLabel)
        try JSONEncoder().encode(meta).write(to: metaURL)
        FileManager.default.createFile(atPath: rawURL.path, contents: nil)
        handle = try FileHandle(forWritingTo: rawURL)
        left.reserveCapacity(Int(sampleRate) * 60)
        right.reserveCapacity(Int(sampleRate) * 60)
    }

    var frames: Int { lock.lock(); defer { lock.unlock() }; return left.count }
    var seconds: Double { Double(frames) / meta.sampleRate }

    /// Called on the capture queue.
    func append(_ l: [Float], _ r: [Float]) {
        let n = min(l.count, r.count)
        guard n > 0 else { return }
        lock.lock()
        left.append(contentsOf: l.prefix(n))
        right.append(contentsOf: r.prefix(n))
        pending.reserveCapacity(pending.count + n * 2)
        for i in 0..<n {
            pending.append(l[i]); pending.append(r[i])
            let lo = min(l[i], r[i]), hi = max(l[i], r[i])
            if lo < bMin { bMin = lo }
            if hi > bMax { bMax = hi }
            bN += 1
            if bN == Self.liveBucket { liveOut.append(bMin); liveOut.append(bMax); bMin = 0; bMax = 0; bN = 0 }
        }
        let flushNow = pending.count >= Int(meta.sampleRate)  // ~0.5 s of stereo
        let chunk = flushNow ? pending : []
        if flushNow { pending.removeAll(keepingCapacity: true) }
        lock.unlock()
        if flushNow { writeRaw(chunk) }
    }

    private func writeRaw(_ chunk: [Float]) {
        guard let h = handle, !chunk.isEmpty else { return }
        let data = chunk.withUnsafeBufferPointer { Data(buffer: $0) }
        do { try h.write(contentsOf: data) } catch {
            writeError = "Your disk is nearly full, so the backup copy of this take stopped. The take itself is still being recorded."
        }
    }

    /// New live-waveform columns since the last call (main thread).
    func drainLive() -> [Float] {
        lock.lock(); defer { lock.unlock() }
        let out = liveOut
        liveOut.removeAll(keepingCapacity: true)
        return out
    }

    /// Stops writing and returns the full take.
    func finish() -> [[Float]] {
        lock.lock()
        let chunk = pending
        pending.removeAll()
        let out = [left, right]
        lock.unlock()
        writeRaw(chunk)
        try? handle?.close()
        handle = nil
        return out
    }

    /// Removes the crash-safety copy once the take is safely saved or discarded.
    func discardBackup() {
        try? FileManager.default.removeItem(at: rawURL)
        try? FileManager.default.removeItem(at: metaURL)
    }

    // MARK: recovery

    struct Recovered {
        let meta: Meta
        let channels: [[Float]]
        let rawURL: URL
        let metaURL: URL
    }

    /// Takes left behind by a crash or force-quit, newest first.
    static func recoverAll() -> [Recovered] {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        var out = [Recovered]()
        for m in files where m.pathExtension == "json" {
            let raw = m.deletingPathExtension().appendingPathExtension("f32")
            guard let md = try? Data(contentsOf: m), let meta = try? JSONDecoder().decode(Meta.self, from: md),
                  let data = try? Data(contentsOf: raw), data.count >= 8 else {
                try? fm.removeItem(at: m); try? fm.removeItem(at: raw); continue
            }
            let count = data.count / MemoryLayout<Float>.size / 2
            var l = [Float](repeating: 0, count: count), r = l
            data.withUnsafeBytes { buf in
                let p = buf.bindMemory(to: Float.self)
                for i in 0..<count { l[i] = p[i * 2]; r[i] = p[i * 2 + 1] }
            }
            out.append(Recovered(meta: meta, channels: [l, r], rawURL: raw, metaURL: m))
        }
        return out.sorted { $0.meta.created > $1.meta.created }
    }
}
