import math, random, time, sys
sys.path.insert(0, __import__('os').path.dirname(__file__))
from bpm_key_prototype import downmix, bpm, key
SR = 48000
random.seed(3)

def drums(tempo, seconds, swing=0.0):
    n = int(SR * seconds); x = [0.0] * n
    beat = 60 / tempo
    t = 0.0; k = 0
    while t < seconds:
        i = int(t * SR)
        if k % 2 == 0:   # kick on beats 1 and 3
            for j in range(min(6000, n - i)): x[i + j] += 0.9 * math.sin(2 * math.pi * (55 + 90 * math.exp(-j / 400)) * j / SR) * math.exp(-j / 2500)
        else:            # snare on 2 and 4
            for j in range(min(4000, n - i)): x[i + j] += 0.5 * (random.random() * 2 - 1) * math.exp(-j / 900)
        h = int((t + beat / 2 + swing * beat / 6) * SR)   # hats on the offbeats
        for j in range(min(800, max(0, n - h))): x[h + j] += 0.15 * (random.random() * 2 - 1) * math.exp(-j / 150)
        t += beat; k += 1
    return x

def tone(notes, seconds, amp=0.12):
    n = int(SR * seconds)
    out = [0.0] * n
    for m in notes:
        f = 440 * 2 ** ((m - 69) / 12)
        for i in range(n):
            ph = (f * i / SR) % 1.0
            out[i] += amp * (math.sin(2 * math.pi * f * i / SR) + 0.4 * math.sin(4 * math.pi * f * i / SR) + 0.2 * math.sin(6 * math.pi * f * i / SR))
    return out

def progression(chords, each):
    x = []
    for c in chords: x += tone(c, each)
    return x

fails = 0
def check(name, ok, detail):
    global fails
    print(('PASS' if ok else 'FAIL'), name, detail); fails += 0 if ok else 1

for t in (85, 92, 120, 140, 174):
    x = drums(t, 8)
    d, sr = downmix(x, x, SR)
    t0 = time.time(); b, c = bpm(d, sr); dt = time.time() - t0
    check(f'tempo {t}', b is not None and abs(b - t) <= 1.5, f'got {b:.1f} (conf {c:.2f}) in {dt*1000:.0f} ms python')

# A minor: Am – F – C – G (voicings around octave 3–4)
am = progression([[57, 60, 64, 45], [53, 57, 60, 41], [48, 52, 55, 60], [55, 59, 62, 43]] * 2, 1.0)
d, sr = downmix(am, am, SR); k, c = key(d, sr); check('key A minor', k == 'Am', f'got {k} ({c:.2f})')
# C major: C – G – Am – F with C emphasis
cm = progression([[48, 52, 55, 60], [55, 59, 62, 43], [57, 60, 64], [53, 57, 60, 41], [48, 52, 55, 60]] * 2, 0.8)
d, sr = downmix(cm, cm, SR); k, c = key(d, sr); check('key C major', k == 'C', f'got {k} ({c:.2f})')
# F# minor: F#m – D – A – E
fs = progression([[54, 57, 61, 42], [50, 54, 57, 38], [57, 61, 64, 45], [52, 56, 59, 40]] * 2, 1.0)
d, sr = downmix(fs, fs, SR); k, c = key(d, sr); check('key F# minor', k == 'F#m', f'got {k} ({c:.2f})')
# E-flat major: Eb – Ab – Bb – Eb
eb = progression([[51, 55, 58, 63], [56, 60, 63, 44], [58, 62, 65, 46], [51, 55, 58, 39]] * 2, 1.0)
d, sr = downmix(eb, eb, SR); k, c = key(d, sr); check('key Eb major (D#)', k == 'D#', f'got {k} ({c:.2f})')
# drums only: key should be low confidence
x = drums(100, 6); d, sr = downmix(x, x, SR); k, c = key(d, sr); check('drums: key has low confidence', c < 0.6, f'got {k} ({c:.2f})')
print('\n' + ('all passed' if not fails else f'{fails} failed'))
# extra robustness: different patterns and lengths
def four_floor(tempo, seconds):
    n = int(SR*seconds); x=[0.0]*n; beat=60/tempo; t=0.0
    while t < seconds:
        i=int(t*SR)
        for j in range(min(5000,n-i)): x[i+j]+=0.9*math.sin(2*math.pi*(50+80*math.exp(-j/300))*j/SR)*math.exp(-j/2000)
        h=int((t+beat/2)*SR)
        for j in range(min(1500,max(0,n-h))): x[h+j]+=0.25*(random.random()*2-1)*math.exp(-j/400)
        t+=beat
    return x
for t in (100, 124, 128, 150):
    x = four_floor(t, 6); d, sr = downmix(x, x, SR); b, c = bpm(d, sr)
    check(f'four-on-the-floor {t}', b is not None and abs(b - t) <= 1.5, f'got {b:.1f}')
x = drums(96, 3.5); d, sr = downmix(x, x, SR); b, c = bpm(d, sr)
check('short loop (3.5 s) at 96', b is not None and abs(b - 96) <= 2, f'got {b if b is None else round(b,1)}')
print('\n' + ('ALL passed' if not fails else f'{fails} failed in total'))
