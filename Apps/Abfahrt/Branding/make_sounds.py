"""Erzeugt die Abfahrt-Klaenge (numpy, lokal). Aufruf: python make_sounds.py
44,1 kHz, 16 Bit, mono, Peak ca. -2 dBFS, Tiefpass 5 kHz, weiche Huellkurven."""
import os, wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Resources", "Sounds")
rng = np.random.default_rng(7)
hz = lambda m: 440.0 * 2 ** ((m - 69) / 12)

def voice(f, dur, partials, decay, attack=0.008):
    """Summe gedaempfter Sinus-Partiale. partials: [(Verhaeltnis, Amplitude, Zerfallsfaktor)]"""
    t = np.arange(int(dur * SR)) / SR
    y = np.zeros_like(t)
    for r, a, k in partials:
        if f * r < 5000:
            y += a * np.sin(2 * np.pi * f * r * t) * np.exp(-t * decay * k)
    return y * np.minimum(1, t / attack) ** 2

def place(notes, total):
    buf = np.zeros(int(total * SR))
    for start, sig, g in notes:
        i = int(start * SR); n = min(len(sig), len(buf) - i)
        buf[i:i + n] += g * sig[:n]
    return buf

def reverb(x, tail=0.9, mix=0.18):
    n = int(tail * SR)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / SR * 6.0)
    ir[0] = 0
    m = len(x) + n; L = 1 << (m - 1).bit_length(); wet = np.fft.irfft(np.fft.rfft(x, L) * np.fft.rfft(ir, L), L)[:len(x)]
    wet *= np.max(np.abs(x)) / (np.max(np.abs(wet)) + 1e-9)
    return x + mix * wet

def finish(x, length, peak_db=-2.0):
    x = x[:int(length * SR)]
    # Tiefpass 5 kHz (FFT, weiche Flanke)
    X = np.fft.rfft(x); fr = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 / (1 + (fr / 5000) ** 4)
    x = np.fft.irfft(X, len(x))
    x -= x.mean()
    n = len(x)
    x[:int(0.01 * SR)] *= np.linspace(0, 1, int(0.01 * SR)) ** 2
    nf = int(0.35 * SR)
    x[-nf:] *= np.cos(np.linspace(0, np.pi / 2, nf)) ** 2
    x *= 10 ** (peak_db / 20) / np.max(np.abs(x))
    return x

def write(name, x):
    p = os.path.join(OUT, name)
    with wave.open(p, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    return x

EP = [(1, 1.0, 1.0), (2, 0.25, 1.8), (3, 0.08, 2.5)]                 # weiches E-Piano
BELL = [(1, 1.0, 1.0), (2.76, 0.45, 1.6), (5.4, 0.18, 2.4), (8.93, 0.06, 3.5)]  # Glocke, unharmonisch
WOOD = [(1, 1.0, 1.0), (3.9, 0.35, 3.5), (9.2, 0.08, 6.0)]            # Marimba/Holz

def seq(midis, step, partials, decay, dur, gain_last=1.0, total=2.6):
    notes = []
    for i, m in enumerate(midis):
        notes.append((i * step, voice(hz(m), dur, partials, decay), gain_last if i == len(midis) - 1 else 0.8))
    return place(notes, total)

sets = {
    "classic": (EP, 3.2, [62, 66, 69, 74], [74, 69, 62]),
    "winter":  (BELL, 2.6, [76, 79, 83, 88], [88, 83, 76]),
    "autumn":  (WOOD, 5.0, [55, 59, 62, 67], [67, 62, 55]),
}
report = []
for k, (par, dec, up, down) in sets.items():
    g = seq(up, 0.20, par, dec, 2.2, 1.0, 2.6)
    write(f"greet_{k}.wav", finish(reverb(g), 2.4))
    a = seq(down, 0.34, par, dec * 0.8, 2.4, 1.0, 2.9)
    write(f"arrive_{k}.wav", finish(reverb(a, 1.1, 0.22), 2.8))
c = place([(0, voice(hz(79), 2.0, BELL, 2.2), 1.0), (0.18, voice(hz(86), 1.8, BELL, 3.0), 0.35)], 2.2)
write("chime_soft.wav", finish(reverb(c, 0.8, 0.15), 2.0))

# Weitere Sets NACH chime_soft: der Zufallsstrom von reverb() bleibt so fuer die alten Dateien gleich (byte-identisch).
PLUCK = [(1, 1.0, 1.0), (2, 0.5, 1.6), (3, 0.22, 2.4), (4, 0.10, 3.2)]   # gezupft, hell
PAD = [(1, 1.0, 1.0), (1.5, 0.10, 1.2), (2, 0.20, 1.4)]                   # warm, langsam, tief
more = {
    # Name: Partiale, Zerfall, Tonfolge Start, Tonfolge Ende, Schritt Start, Schritt Ende, Hall, Peak
    "spring": (PLUCK, 4.2, [69, 71, 73, 76, 81], [81, 76, 73, 69], 0.13, 0.24, 0.14, -2.0),
    "night":  (PAD, 1.5, [53, 60, 64, 69], [69, 64, 57], 0.30, 0.42, 0.26, -4.0),
}
for k, (par, dec, up, down, s_up, s_down, mix, pk) in more.items():
    g = seq(up, s_up, par, dec, 2.2, 1.0, 2.8)
    write(f"greet_{k}.wav", finish(reverb(g, 1.0, mix), 2.6, pk))
    a = seq(down, s_down, par, dec * 0.8, 2.4, 1.0, 3.1)
    write(f"arrive_{k}.wav", finish(reverb(a, 1.1, mix), 3.0, pk))

for f in sorted(os.listdir(OUT)):
    if f.endswith(".wav"):
        with wave.open(os.path.join(OUT, f)) as w:
            d = np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768.0
            print(f"{f}: {len(d)/SR:.2f}s peak {20*np.log10(abs(d).max()):.2f}dBFS "
                  f"rms {20*np.log10(np.sqrt((d**2).mean())):.1f}dBFS dc {d.mean():+.5f} "
                  f"first {abs(d[0]):.5f} last {abs(d[-1]):.5f} {w.getframerate()}Hz {w.getsampwidth()*8}bit ch{w.getnchannels()}")
