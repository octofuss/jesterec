import Foundation

/// Edge-silence detection for musical samples (port of the tested Chrome-extension algorithm).
///
/// Priorities: never cut real musical content (quiet intros, decays, reverb tails),
/// remove silence/room noise only at the very start and end, never touch the middle.
///
/// - 10 ms RMS windows (5 ms hop), max across channels, in dBFS.
/// - Noise floor estimated from the first/last 300 ms only.
/// - If the edges aren't ≥15 dB quieter than the content, nothing is trimmed.
/// - Start: "open" threshold held for 15 ms (a lone click doesn't count).
/// - End: lower "close" threshold (hysteresis) so tails are kept. Then pre/post-roll.
struct TrimOptions: Equatable {
    var marginDb: Double = 12
    var preRollMs: Double = 30
    var postRollMs: Double = 250
}

struct TrimResult: Equatable {
    var start: Int
    var end: Int
    var trimmed: Bool
    var silent: Bool
    var noiseDb: Double
    var peakDb: Double
}

enum Silence {
    static let minDb = -120.0
    static let minContrastDb = 15.0
    static let maxOpenBelowPeakDb = 12.0
    static let holdWindows = 3

    static func windowDb(_ channels: [[Float]], sampleRate: Double) -> (db: [Double], hop: Int, win: Int) {
        let len = channels.first?.count ?? 0
        let win = max(16, Int((0.01 * sampleRate).rounded()))
        let hop = max(8, win >> 1)
        let count = len <= win ? (len > 0 ? 1 : 0) : (len - win) / hop + 1
        var db = [Double](repeating: minDb, count: count)
        for w in 0..<count {
            let s = w * hop
            let e = min(len, s + win)
            var best = 0.0
            for ch in channels {
                var sum = 0.0
                ch.withUnsafeBufferPointer { p in
                    var i = s
                    while i < e { let x = Double(p[i]); sum += x * x; i += 1 }
                }
                let ms = sum / Double(max(1, e - s))
                if ms > best { best = ms }
            }
            db[w] = best > 0 ? max(minDb, 10 * log10(best)) : minDb
        }
        return (db, hop, win)
    }

    private static func median(_ v: ArraySlice<Double>) -> Double {
        if v.isEmpty { return minDb }
        let s = v.sorted()
        return s[(s.count - 1) / 2]
    }

    static func detect(_ channels: [[Float]], sampleRate: Double, options: TrimOptions) -> TrimResult {
        let len = channels.first?.count ?? 0
        func untouched(silent: Bool = false, noise: Double = minDb, peak: Double = minDb) -> TrimResult {
            TrimResult(start: 0, end: len, trimmed: false, silent: silent, noiseDb: noise, peakDb: peak)
        }
        guard len > 0 else { return untouched(silent: true) }

        let (db, hop, win) = windowDb(channels, sampleRate: sampleRate)
        let peakDb = db.max() ?? minDb
        if peakDb <= -90 { return untouched(silent: true, peak: peakDb) }

        let edge = max(1, Int((0.3 * sampleRate / Double(hop)).rounded()))
        let head = db[0..<min(db.count, edge)]
        let tail = db[max(0, db.count - edge)..<db.count]
        let noiseDb = min(median(head), median(tail))
        if peakDb - noiseDb < minContrastDb { return untouched(noise: noiseDb, peak: peakDb) }

        let openDb = min(max(noiseDb + options.marginDb, -80), peakDb - maxOpenBelowPeakDb)
        let closeDb = min(max(noiseDb + options.marginDb / 2, -86), openDb)

        var startW = -1
        for w in 0..<db.count where db[w] > openDb {
            var held = true
            var k = 1
            while k < holdWindows && w + k < db.count {
                if db[w + k] <= openDb - 6 { held = false; break }
                k += 1
            }
            if held { startW = w; break }
        }
        if startW < 0 { return untouched(noise: noiseDb, peak: peakDb) }

        var endW = startW
        var w = db.count - 1
        while w >= startW {
            if db[w] > closeDb { endW = w; break }
            w -= 1
        }

        let pre = Int((options.preRollMs / 1000 * sampleRate).rounded())
        let post = Int((options.postRollMs / 1000 * sampleRate).rounded())
        let start = max(0, startW * hop - pre)
        let end = min(len, endW * hop + win + post)
        return TrimResult(start: start, end: end, trimmed: start > 0 || end < len, silent: false, noiseDb: noiseDb, peakDb: peakDb)
    }

    /// sensitivity 0…100 → 24…6 dB above the noise floor
    static func margin(fromSensitivity s: Double) -> Double { 24 - (max(0, min(100, s)) / 100) * 18 }
}
