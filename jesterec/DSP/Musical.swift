import Foundation

/// Tempo and key detection for sample names (e.g. Sample_014_92bpm_Am.wav).
/// A line-for-line port of the Python prototype that passed tests on drum loops from 85 to 174 BPM
/// (including four-on-the-floor and a 3.5 s loop), major and minor keys, and a drums + chords + noise mix.
/// Pure loops, no FFT library: tempo from an onset envelope's autocorrelation,
/// key from a Goertzel chromagram matched against Krumhansl–Kessler profiles.
enum Musical {
    struct Result {
        var bpm: Double?
        var key: String?
        /// "92bpm_Am", "92bpm", "Am" or "" — ready to append to a file name
        var nameSuffix: String {
            var parts: [String] = []
            if let bpm { parts.append("\(Int(bpm.rounded()))bpm") }
            if let key { parts.append(key) }
            return parts.joined(separator: "_")
        }
        /// "92 BPM · A minor"
        var display: String? {
            var parts: [String] = []
            if let bpm { parts.append("\(Int(bpm.rounded())) BPM") }
            if let key { parts.append(Musical.longName(key)) }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
    }

    static let notes = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    static let major: [Double] = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
    static let minor: [Double] = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]

    static func longName(_ k: String) -> String {
        k.hasSuffix("m") ? "\(k.dropLast()) minor" : "\(k) major"
    }

    static func analyze(_ channels: [[Float]], sampleRate: Double) -> Result {
        let (x, sr) = downmix(channels, sampleRate: sampleRate)
        var r = Result()
        if Double(x.count) / sr >= 3, let b = bpm(x, sr: sr), b.confidence > 0.1 { r.bpm = b.bpm }
        if let k = key(x, sr: sr), k.confidence >= 0.6 { r.key = k.name }
        return r
    }

    /// Mono, ~12 kHz.
    static func downmix(_ channels: [[Float]], sampleRate: Double) -> ([Double], Double) {
        guard let l = channels.first else { return ([], sampleRate) }
        let r = channels.count > 1 ? channels[1] : l
        let k = max(1, Int((sampleRate / 12000).rounded()))
        let n = l.count / k
        var out = [Double](repeating: 0, count: n)
        for i in 0..<n {
            var s = 0.0
            for j in 0..<k { s += Double(l[i * k + j]) + Double(r[i * k + j]) }
            out[i] = s / Double(2 * k)
        }
        return (out, sampleRate / Double(k))
    }

    // MARK: tempo

    static func bpm(_ x: [Double], sr: Double) -> (bpm: Double, confidence: Double)? {
        let hop = 256, win = 512
        let frames = (x.count - win) / hop
        guard frames >= 64 else { return nil }
        let fps = sr / Double(hop)

        // onset strength: rises in loudness (RMS), so strong beats outweigh quiet hats
        var env = [Double](repeating: 0, count: frames)
        var prev = 0.0
        for f in 0..<frames {
            var e = 0.0
            let s = f * hop
            for i in s..<(s + win) { e += x[i] * x[i] }
            let cur = (e / Double(win)).squareRoot()
            env[f] = f > 0 ? max(0, cur - prev) : 0
            prev = cur
        }
        // remove the slowly varying part so only onsets remain
        let w = Int(fps * 0.5)
        var od = [Double](repeating: 0, count: frames)
        for f in 0..<frames {
            let a = max(0, f - w), b = min(frames, f + w + 1)
            var m = 0.0
            for i in a..<b { m += env[i] }
            m /= Double(b - a)
            od[f] = max(0, env[f] - m)
        }
        var r0 = 0.0
        for v in od { r0 += v * v }
        guard r0 > 0 else { return nil }

        let hi = Int(fps * 60 / 60) + 1
        let maxLag = min(frames - 1, hi * 4 + 2)
        guard maxLag > 4 else { return nil }
        var ac = [Double](repeating: 0, count: maxLag + 2)
        for lag in 1...maxLag {
            var s = 0.0
            for f in 0..<(frames - lag) { s += od[f] * od[f + lag] }
            ac[lag] = s / r0
        }
        func at(_ l: Double) -> Double {
            let i = Int(l)
            let fr = l - Double(i)
            if i + 1 > maxLag || i < 0 { return 0 }
            return ac[i] * (1 - fr) + ac[i + 1] * fr
        }
        func prior(_ t: Double) -> Double { exp(-0.5 * pow(log2(t / 120) / 0.9, 2)) } // gentle preference for 80–160
        func comb(_ t: Double) -> Double {   // a real beat repeats at 1x, 2x, 3x and 4x its period
            let l = 60 * fps / t
            var s = 0.0
            for k in 1...4 where l * Double(k) <= Double(maxLag) { s += at(l * Double(k)) }
            return s / 4
        }

        var bestT: Double?
        var bestScore = -1.0
        var t = 60.0
        while t <= 190 {
            let lag = 60 * fps / t
            if lag * 4 <= Double(maxLag) {
                let score = comb(t) * prior(t)
                if score > bestScore { bestScore = score; bestT = t }
            }
            t += 0.5
        }
        guard var best = bestT else { return nil }
        // refine in 0.05 BPM steps
        let t0 = best
        t = t0 - 0.5
        while t <= t0 + 0.5 {
            let score = comb(t) * prior(t)
            if score > bestScore { bestScore = score; best = t }
            t += 0.05
        }
        // half-time check: if double the tempo has nearly as strong a beat, that's the real pulse
        if best * 2 <= 180 && comb(best * 2) >= 0.62 * comb(best) { best *= 2 }
        var out = best
        while out < 70 { out *= 2 }
        while out > 180 { out /= 2 }
        return (out, at(60 * fps / best))
    }

    // MARK: key

    private static func goertzelPower(_ x: [Double], start: Int, n: Int, freq: Double, sr: Double, window: [Double]) -> Double {
        let w = 2 * Double.pi * freq / sr
        let coeff = 2 * cos(w)
        var s1 = 0.0, s2 = 0.0
        for i in 0..<n {
            let s0 = x[start + i] * window[i] + coeff * s1 - s2
            s2 = s1
            s1 = s0
        }
        return s1 * s1 + s2 * s2 - coeff * s1 * s2
    }

    static func key(_ x: [Double], sr: Double) -> (name: String, confidence: Double)? {
        let n = 4096, hop = 4096
        let available = (x.count - n) / hop + 1
        guard available >= 2 else { return nil }
        let frames = min(available, 60)       // ~20 s is plenty
        let step = max(1, available / frames)
        var window = [Double](repeating: 0, count: n)
        for i in 0..<n { window[i] = 0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(n - 1)) }
        let freqs = (36..<96).map { 440 * pow(2, Double($0 - 69) / 12) }

        var chroma = [Double](repeating: 0, count: 12)
        for k in 0..<frames {
            let start = k * step * hop
            if start + n > x.count { break }
            var frame = [Double](repeating: 0, count: 12)
            for (idx, m) in (36..<96).enumerated() {
                let p = goertzelPower(x, start: start, n: n, freq: freqs[idx], sr: sr, window: window)
                // bass notes (C2–B3) say most about the home key
                frame[m % 12] += max(0, p).squareRoot() * (m < 60 ? 1.6 : 1.0)
            }
            let tot = frame.reduce(0, +)
            // loops usually start on their home chord: the first quarter counts double
            let weight = k < max(1, frames / 4) ? 2.0 : 1.0
            if tot > 0 { for i in 0..<12 { chroma[i] += weight * frame[i] / tot } }
        }
        guard chroma.reduce(0, +) > 0 else { return nil }

        func corr(_ a: [Double], _ b: [Double]) -> Double {
            let ma = a.reduce(0, +) / 12, mb = b.reduce(0, +) / 12
            var num = 0.0, da = 0.0, db = 0.0
            for i in 0..<12 { num += (a[i] - ma) * (b[i] - mb); da += (a[i] - ma) * (a[i] - ma); db += (b[i] - mb) * (b[i] - mb) }
            return da > 0 && db > 0 ? num / (da.squareRoot() * db.squareRoot()) : 0
        }
        var best = (score: -2.0, tonic: 0, isMinor: false)
        for tonic in 0..<12 {
            for (profile, isMinor) in [(major, false), (minor, true)] {
                let rotated = (0..<12).map { profile[($0 - tonic + 12) % 12] }
                let c = corr(chroma, rotated)
                if c > best.score { best = (c, tonic, isMinor) }
            }
        }
        return (notes[best.tonic] + (best.isMinor ? "m" : ""), best.score)
    }
}
