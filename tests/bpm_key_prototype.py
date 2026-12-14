"""Prototype of jesterec's BPM + key detection. Written loop-by-loop so it ports 1:1 to Swift (no FFT library)."""
import math
import numpy as np

NOTES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']
# Krumhansl–Kessler key profiles
MAJOR = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
MINOR = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]

def downmix(left, right, sr):
    k = max(1, int(round(sr / 12000)))
    n = len(left) // k
    out = [0.0] * n
    for i in range(n):
        s = 0.0
        for j in range(k):
            s += left[i * k + j] + right[i * k + j]
        out[i] = s / (2 * k)
    return out, sr / k

def bpm(x, sr):
    """Tempo from the autocorrelation of an onset-strength envelope. Returns (bpm, confidence)."""
    hop, win = 256, 512
    frames = (len(x) - win) // hop
    if frames < 64: return None, 0
    fps = sr / hop
    env = [0.0] * frames
    prev = 0.0
    for f in range(frames):
        e = 0.0
        s = f * hop
        for i in range(s, s + win): e += x[i] * x[i]
        cur = math.sqrt(e / win)   # loudness (RMS), so strong beats outweigh quiet hats
        env[f] = max(0.0, cur - prev) if f > 0 else 0.0
        prev = cur
    # remove the slowly varying part, so only onsets remain
    w = int(fps * 0.5)
    od = [0.0] * frames
    for f in range(frames):
        a, b = max(0, f - w), min(frames, f + w + 1)
        m = sum(env[a:b]) / (b - a)
        od[f] = max(0.0, env[f] - m)
    r0 = sum(v * v for v in od)
    if r0 <= 0: return None, 0
    hi = int(fps * 60 / 60) + 1
    maxlag = min(frames - 1, hi * 4 + 2)
    ac = [0.0] * (maxlag + 2)
    for lag in range(1, maxlag + 1):
        s = 0.0
        for f in range(frames - lag): s += od[f] * od[f + lag]
        ac[lag] = s / r0
    def at(l):  # linear interpolation
        i = int(l); fr = l - i
        if i + 1 > maxlag: return 0.0
        return ac[i] * (1 - fr) + ac[i + 1] * fr
    best_t, best_score = None, -1.0
    t = 60.0
    while t <= 190.0:
        lag = 60 * fps / t
        if lag * 4 <= maxlag:
            prior = math.exp(-0.5 * (math.log2(t / 120) / 0.9) ** 2)   # gentle preference for 80–160
            comb = (at(lag) + at(2 * lag) + at(3 * lag) + at(4 * lag)) / 4   # a real beat repeats
            score = comb * prior
            if score > best_score: best_score, best_t = score, t
        t += 0.5
    if best_t is None: return None, 0
    # refine in 0.05 BPM steps around the winner
    t0 = best_t; t = t0 - 0.5
    while t <= t0 + 0.5:
        lag = 60 * fps / t
        comb = (at(lag) + at(2 * lag) + at(3 * lag) + at(4 * lag)) / 4
        if comb * math.exp(-0.5 * (math.log2(t / 120) / 0.9) ** 2) > best_score:
            best_score, best_t = comb * math.exp(-0.5 * (math.log2(t / 120) / 0.9) ** 2), t
        t += 0.05
    # half-time check: if double the tempo has nearly as strong a beat, it's the real pulse
    def comb_at(tt):
        l = 60 * fps / tt
        return sum(at(l * k) for k in (1, 2, 3, 4) if l * k <= maxlag) / 4
    if best_t * 2 <= 180 and comb_at(best_t * 2) >= 0.62 * comb_at(best_t):
        best_t *= 2
    t = best_t
    while t < 70: t *= 2
    while t > 180: t /= 2
    return t, at(60 * fps / best_t)

def goertzel_power(x, start, n, freq, sr):
    w = 2 * math.pi * freq / sr
    coeff = 2 * math.cos(w)
    s1 = s2 = 0.0
    for i in range(n):
        # Hann window keeps neighbouring notes apart
        h = 0.5 - 0.5 * math.cos(2 * math.pi * i / (n - 1))
        s0 = x[start + i] * h + coeff * s1 - s2
        s2, s1 = s1, s0
    return s1 * s1 + s2 * s2 - coeff * s1 * s2

def key(x, sr):
    """Key from a chromagram (Goertzel per note, C2–B6) matched to Krumhansl profiles. Returns (name, confidence)."""
    n, hop = 4096, 4096
    frames = (len(x) - n) // hop + 1
    if frames < 2: return None, 0
    frames = min(frames, 60)   # ~20 s is plenty
    step = max(1, ((len(x) - n) // hop + 1) // frames)
    chroma = [0.0] * 12
    for k in range(frames):
        start = k * step * hop
        if start + n > len(x): break
        frame_c = [0.0] * 12
        for m in range(36, 96):
            f = 440 * 2 ** ((m - 69) / 12)
            p = goertzel_power(x, start, n, f, sr)
            # bass notes (C2–B3) say most about the home key
            frame_c[m % 12] += math.sqrt(max(0.0, p)) * (1.6 if m < 60 else 1.0)
        tot = sum(frame_c)
        # loops usually start on their home chord: the first quarter counts double
        w = 2.0 if k < max(1, frames // 4) else 1.0
        if tot > 0:
            for i in range(12): chroma[i] += w * frame_c[i] / tot
    if sum(chroma) <= 0: return None, 0
    def corr(a, b):
        ma, mb = sum(a) / 12, sum(b) / 12
        num = sum((a[i] - ma) * (b[i] - mb) for i in range(12))
        da = math.sqrt(sum((v - ma) ** 2 for v in a)); db = math.sqrt(sum((v - mb) ** 2 for v in b))
        return num / (da * db) if da > 0 and db > 0 else 0
    results = []
    for tonic in range(12):
        for prof, minor in ((MAJOR, False), (MINOR, True)):
            rot = [prof[(i - tonic) % 12] for i in range(12)]
            results.append((corr(chroma, rot), tonic, minor))
    results.sort(reverse=True)
    c, tonic, minor = results[0]
    return NOTES[tonic] + ('m' if minor else ''), c
