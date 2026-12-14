import Foundation
import AVFoundation

/// Uncompressed PCM WAV (RIFF/WAVE, format 1), 16- or 24-bit, interleaved little-endian.
/// Samples are clamped, never normalised: no gain changes.
enum WAV {
    static func encode(_ channels: [[Float]], sampleRate: Int, bitDepth: Int) throws -> Data {
        guard let first = channels.first, !first.isEmpty else { throw JError("Nothing to save: the selection is empty.") }
        let numCh = channels.count
        let frames = first.count
        let bps = bitDepth / 8
        let blockAlign = numCh * bps
        let dataSize = frames * blockAlign
        guard 44 + dataSize < Int(UInt32.max) else { throw JError("Recording too long for a WAV file.") }

        var d = Data(capacity: 44 + dataSize)
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        d.append(contentsOf: Array("RIFF".utf8)); u32(UInt32(36 + dataSize))
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(UInt16(numCh))
        u32(UInt32(sampleRate)); u32(UInt32(sampleRate * blockAlign)); u16(UInt16(blockAlign)); u16(UInt16(bitDepth))
        d.append(contentsOf: Array("data".utf8)); u32(UInt32(dataSize))

        var body = [UInt8](repeating: 0, count: dataSize)
        var o = 0
        for i in 0..<frames {
            for c in 0..<numCh {
                var x = channels[c][i]
                if x.isNaN { x = 0 }
                x = max(-1, min(1, x))
                if bitDepth == 16 {
                    let s = Int16(x < 0 ? (Double(x) * 32768).rounded() : (Double(x) * 32767).rounded())
                    let u = UInt16(bitPattern: s)
                    body[o] = UInt8(u & 0xFF); body[o + 1] = UInt8(u >> 8)
                    o += 2
                } else {
                    var s = Int32(x < 0 ? (Double(x) * 8_388_608).rounded() : (Double(x) * 8_388_607).rounded())
                    if s < 0 { s += 0x1000000 }
                    body[o] = UInt8(s & 0xFF); body[o + 1] = UInt8((s >> 8) & 0xFF); body[o + 2] = UInt8((s >> 16) & 0xFF)
                    o += 3
                }
            }
        }
        d.append(contentsOf: body)
        return d
    }
}

enum AudioMath {
    /// Copies a region; 1.5 ms fade-in / 4 ms fade-out only where a cut was made (stops clicks).
    static func slice(_ channels: [[Float]], start: Int, end: Int, sampleRate: Double) -> [[Float]] {
        let len = channels.first?.count ?? 0
        let s = max(0, min(len, start)), e = max(s, min(len, end))
        let fadeIn = s > 0 ? Int(0.0015 * sampleRate) : 0
        let fadeOut = e < len ? Int(0.004 * sampleRate) : 0
        return channels.map { ch in
            var out = Array(ch[s..<e])
            let n = out.count
            if fadeIn > 0 { for i in 0..<min(fadeIn, n) { out[i] *= Float(i) / Float(fadeIn) } }
            if fadeOut > 0 { for i in 0..<min(fadeOut, n) { out[n - 1 - i] *= Float(i) / Float(fadeOut) } }
            return out
        }
    }

    /// Plain average, so the fold-down can never clip.
    static func mono(_ channels: [[Float]]) -> [[Float]] {
        guard channels.count > 1, let n = channels.first?.count else { return channels }
        var out = [Float](repeating: 0, count: n)
        let k = 1 / Float(channels.count)
        for ch in channels { for i in 0..<n { out[i] += ch[i] * k } }
        return [out]
    }

    /// Min/max overview with `buckets` columns: [min0, max0, min1, max1, …]
    static func overview(_ channels: [[Float]], buckets: Int) -> [Float] {
        guard let len = channels.first?.count, len > 0 else { return [] }
        var out = [Float]()
        out.reserveCapacity(buckets * 2)
        let size = Double(len) / Double(buckets)
        for b in 0..<buckets {
            let s = Int(Double(b) * size)
            let e = max(s + 1, min(len, Int(Double(b + 1) * size)))
            var mn: Float = 0, mx: Float = 0
            for ch in channels {
                var i = s
                while i < e { let x = ch[i]; if x < mn { mn = x }; if x > mx { mx = x }; i += 1 }
            }
            out.append(mn); out.append(mx)
        }
        return out
    }

    static func isDualMono(_ channels: [[Float]]) -> Bool {
        guard channels.count >= 2 else { return true }
        let l = channels[0], r = channels[1]
        var i = 0
        while i < l.count { if abs(l[i] - r[i]) > 1e-6 { return false }; i += 7 }
        return true
    }

    /// High-quality sample-rate conversion (e.g. 48 kHz capture → 44.1 kHz file) with AVAudioConverter.
    static func resample(_ channels: [[Float]], from src: Double, to dst: Double) throws -> [[Float]] {
        if abs(src - dst) < 0.5 { return channels }
        let n = channels.count
        guard let inFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: src, channels: AVAudioChannelCount(n), interleaved: false),
              let outFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: dst, channels: AVAudioChannelCount(n), interleaved: false),
              let converter = AVAudioConverter(from: inFmt, to: outFmt) else { throw JError("Couldn’t set up sample-rate conversion.") }
        converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        let frames = channels[0].count
        guard let input = AVAudioPCMBuffer(pcmFormat: inFmt, frameCapacity: AVAudioFrameCount(frames)) else { throw JError("Out of memory.") }
        input.frameLength = AVAudioFrameCount(frames)
        for c in 0..<n {
            channels[c].withUnsafeBufferPointer { p in input.floatChannelData![c].update(from: p.baseAddress!, count: frames) }
        }
        let outCap = AVAudioFrameCount(Double(frames) * dst / src + 4096)
        guard let output = AVAudioPCMBuffer(pcmFormat: outFmt, frameCapacity: outCap) else { throw JError("Out of memory.") }
        var fed = false
        var err: NSError?
        let status = converter.convert(to: output, error: &err) { _, outStatus in
            if fed { outStatus.pointee = .endOfStream; return nil }
            fed = true
            outStatus.pointee = .haveData
            return input
        }
        if status == .error { throw err ?? JError("Sample-rate conversion failed.") }
        let outFrames = Int(output.frameLength)
        return (0..<n).map { c in Array(UnsafeBufferPointer(start: output.floatChannelData![c], count: outFrames)) }
    }
}

/// A simple error with a human sentence.
struct JError: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}
