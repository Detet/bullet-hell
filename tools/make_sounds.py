"""Generate all sounds and music into assets/sfx and assets/music.

Run:  python tools/make_sounds.py   (needs numpy)
Everything is synthesized, so tweak notes/lengths here and re-run.
Aim: soft, warm, calm - nothing harsh or clicky.
"""
import os
import wave

import numpy as np

SR = 32000
ROOT = os.path.join(os.path.dirname(__file__), "..", "assets")
SFX = os.path.join(ROOT, "sfx")
MUSIC = os.path.join(ROOT, "music")
os.makedirs(SFX, exist_ok=True)
os.makedirs(MUSIC, exist_ok=True)
rng = np.random.default_rng(3)


def write(path, x, peak=0.8):
    x = np.asarray(x, dtype=np.float64)
    m = np.max(np.abs(x)) or 1.0
    x = x / m * peak
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def t_(dur):
    return np.arange(int(SR * dur)) / SR


def env(n, a=0.005, r=None, curve=4.0):
    """Attack then exponential-ish decay over n samples."""
    t = np.arange(n) / SR
    dur = n / SR
    att = np.clip(t / max(a, 1e-4), 0, 1)
    rel = np.exp(-curve * t / (r or dur))
    out = att * rel
    fade = min(n, int(SR * 0.01))
    out[-fade:] *= np.linspace(1, 0, fade)   # never end on a click
    return out


def lowpass(x, cutoff):
    """One-pole low-pass. cutoff can be a number or an array (sweeps)."""
    c = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1 - np.exp(-2 * np.pi * c / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def sine(f, dur, phase=0.0):
    f = np.broadcast_to(np.asarray(f, dtype=float), (int(SR * dur),))
    return np.sin(2 * np.pi * np.cumsum(f) / SR + phase)


def noise(dur):
    return rng.uniform(-1, 1, int(SR * dur))


def pluck(f, dur, bright=0.5):
    """Karplus-Strong plucked string - warm and soft."""
    n = int(SR * dur)
    period = max(2, int(SR / f))
    buf = lowpass(rng.uniform(-1, 1, period), 2000 + bright * 6000)
    out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % period]
        buf[i % period] = 0.5 * (buf[i % period] + buf[(i + 1) % period]) * 0.996
    return out * env(n, 0.002, dur, 3)


def bell(f, dur, amt=1.0):
    t = t_(dur)
    x = sine(f, dur) + 0.4 * sine(f * 2.01, dur) * np.exp(-t * 6) + 0.2 * sine(f * 3.98, dur) * np.exp(-t * 10)
    return x * env(len(t), 0.003, dur, 5) * amt


def reverb(x, length=1.6, mix=0.3):
    """Cheap convolution reverb with a decaying noise tail."""
    n = int(SR * length)
    ir = rng.normal(0, 1, n) * np.exp(-np.arange(n) / SR * 4.0)
    ir = lowpass(lowpass(ir, 2200), 2200)
    ir[0] = 0
    wet = np.convolve(x, ir)[: len(x) + n] if len(x) < SR * 4 else fft_convolve(x, ir)
    wet /= (np.max(np.abs(wet)) or 1)
    dry = np.concatenate([x / (np.max(np.abs(x)) or 1), np.zeros(len(wet) - len(x))])
    return dry * (1 - mix) + wet * mix


def fft_convolve(a, b):
    n = len(a) + len(b) - 1
    size = 1 << (n - 1).bit_length()
    return np.fft.irfft(np.fft.rfft(a, size) * np.fft.rfft(b, size), size)[:n]


def note(semi, base=220.0):
    return base * 2 ** (semi / 12)


# ---------------------------------------------------------------- sfx

def sfx():
    d = 0.09  # hit: soft thump + tiny tick
    t = t_(d)
    x = sine(180 * np.exp(-t * 25) + 70, d) * env(len(t), 0.001, d, 6) + lowpass(noise(d), 3000) * env(len(t), 0.001, 0.02, 8) * 0.3
    write(os.path.join(SFX, "hit.wav"), x, 0.6)

    d = 0.22  # splat: wet blob pop (pitch drop + bubbly noise)
    t = t_(d)
    x = sine(420 * np.exp(-t * 18) + 90, d) * env(len(t), 0.002, d, 5)
    x += lowpass(noise(d), 1200 * np.exp(-t * 8) + 200) * env(len(t), 0.002, d, 6) * 0.6
    write(os.path.join(SFX, "splat.wav"), reverb(x, 0.4, 0.15), 0.7)

    write(os.path.join(SFX, "coin.wav"), np.concatenate([bell(1318, 0.06, 0.6), bell(1760, 0.25)]), 0.45)
    for i, semi in enumerate([0, 3, 5, 7, 10]):  # shard pickup: soft pentatonic blips
        write(os.path.join(SFX, "shard%d.wav" % i), reverb(bell(note(semi, 880), 0.12) * 0.7, 0.3, 0.2), 0.35)

    d = 0.28  # dash: airy whoosh
    t = t_(d)
    sweep = 300 + 1700 * np.sin(np.pi * t / d)
    write(os.path.join(SFX, "dash.wav"), lowpass(noise(d), sweep) * np.sin(np.pi * t / d) ** 2, 0.5)

    parts = [bell(note(s, 523.25), 0.5) for s in (0, 4, 7, 12)]  # level up: rising arpeggio
    lvl = np.zeros(int(SR * 1.2))
    for i, p in enumerate(parts):
        o = int(i * 0.09 * SR)
        lvl[o:o + len(p)] += p
    write(os.path.join(SFX, "levelup.wav"), reverb(lvl, 1.2, 0.35), 0.6)

    d = 0.9  # explosion: deep, round boom (no harsh highs)
    t = t_(d)
    x = lowpass(noise(d), 900 * np.exp(-t * 4) + 80) * env(len(t), 0.003, d, 4)
    x += sine(90 * np.exp(-t * 3) + 30, d) * env(len(t), 0.002, d, 5) * 0.8
    write(os.path.join(SFX, "explode.wav"), reverb(x, 0.8, 0.2), 0.75)

    chord = np.zeros(int(SR * 2.0))  # zone captured: warm major chord swell
    for s in (0, 4, 7, 11, 14):
        f = note(s, 261.63)
        tt = t_(2.0)
        chord += (sine(f, 2.0) + 0.3 * sine(f * 2, 2.0)) * np.sin(np.pi * np.clip(tt / 2.0, 0, 1)) ** 1.5
    write(os.path.join(SFX, "capture.wav"), reverb(chord, 1.5, 0.4), 0.6)

    d = 0.6  # shockwave: low whump + air
    t = t_(d)
    x = sine(120 * np.exp(-t * 6) + 40, d) * env(len(t), 0.005, d, 4) + lowpass(noise(d), 1500 * np.exp(-t * 5) + 100) * env(len(t), 0.01, d, 4) * 0.5
    write(os.path.join(SFX, "shockwave.wav"), reverb(x, 0.6, 0.2), 0.6)

    d = 0.9  # frost nova: shimmering glassy chime
    x = sum(bell(note(s, 1046.5), d) * (0.6 ** i) for i, s in enumerate([0, 7, 12, 19]))
    x += lowpass(noise(d), 6000) * env(int(SR * d), 0.05, d, 6) * 0.15
    write(os.path.join(SFX, "frost.wav"), reverb(x, 1.0, 0.4), 0.5)

    d = 0.35  # volley: quick bow twangs
    x = np.zeros(int(SR * d))
    for i in range(3):
        p = pluck(note(-5 + i * 2, 220), 0.25, 0.2)
        o = int(i * 0.04 * SR)
        x[o:o + len(p)] += p[: len(x) - o]
    write(os.path.join(SFX, "volley.wav"), x, 0.5)

    write(os.path.join(SFX, "shoot.wav"), lowpass(noise(0.05), 1500) * env(int(SR * 0.05), 0.001, 0.05, 8) + sine(700, 0.05) * env(int(SR * 0.05), 0.001, 0.05, 10) * 0.4, 0.3)
    write(os.path.join(SFX, "swing.wav"), lowpass(noise(0.16), 300 + 1500 * np.sin(np.pi * t_(0.16) / 0.16)) * np.sin(np.pi * t_(0.16) / 0.16), 0.35)
    write(os.path.join(SFX, "spit.wav"), sine(600 * np.exp(-t_(0.12) * 10) + 200, 0.12) * env(int(SR * 0.12), 0.002, 0.12, 5), 0.35)
    write(os.path.join(SFX, "leap.wav"), sine(200 + 500 * t_(0.25) / 0.25, 0.25) * env(int(SR * 0.25), 0.01, 0.25, 3), 0.3)
    d = 0.3  # hurt: soft low "oof" tone, not a buzz
    write(os.path.join(SFX, "hurt.wav"), lowpass(sine(220 * np.exp(-t_(d) * 3), d) + 0.5 * sine(110, d), 1200) * env(int(SR * d), 0.003, d, 5), 0.6)
    write(os.path.join(SFX, "block.wav"), bell(660, 0.15) * 0.5 + lowpass(noise(0.15), 4000) * env(int(SR * 0.15), 0.001, 0.03, 8) * 0.3, 0.4)
    write(os.path.join(SFX, "click.wav"), bell(1200, 0.06), 0.35)
    write(os.path.join(SFX, "buy.wav"), np.concatenate([bell(988, 0.07), bell(1318, 0.3)]), 0.5)
    write(os.path.join(SFX, "fuse.wav"), lowpass(noise(0.5), 2500) * (0.5 + 0.5 * np.sin(2 * np.pi * 18 * t_(0.5))) * env(int(SR * 0.5), 0.05, 0.5, 1), 0.25)
    d = 0.5  # heartbeat: two soft low thumps
    hb = np.zeros(int(SR * d))
    for o, a in ((0.0, 1.0), (0.18, 0.7)):
        tt = t_(0.16)
        th = sine(70 * np.exp(-tt * 6) + 40, 0.16) * env(len(tt), 0.004, 0.16, 6) * a
        i = int(o * SR)
        hb[i:i + len(th)] += th
    write(os.path.join(SFX, "heartbeat.wav"), lowpass(hb, 400), 0.7)

    d = 1.6  # wave start: soft horn-like swell
    tt = t_(d)
    x = sum(lowpass(np.sign(sine(note(s, 196), d)) * 0.3, 900) for s in (0, 7))
    write(os.path.join(SFX, "wave.wav"), reverb(x * np.sin(np.pi * tt / d) ** 2, 1.2, 0.35), 0.45)


# ---------------------------------------------------------------- music

def music():
    """~64 s loop: slow pads in D major pentatonic + sparse plucked melody."""
    bpm = 72
    beat = 60 / bpm
    bars = 16
    dur = bars * 4 * beat
    n = int(SR * dur)
    out = np.zeros(n + SR * 3)
    # chord roots (semitones from D3) and pentatonic melody pool
    prog = [0, -3, -7, -5]  # D  B  G  A  (I vi IV V)
    base = 146.83
    for bar in range(bars):
        root = prog[bar % 4]
        start = int(bar * 4 * beat * SR)
        length = int(4 * beat * SR * 1.25)  # overlap for smooth crossfades
        tt = np.arange(length) / SR
        pad = np.zeros(length)
        for s, amp in ((0, 1), (7, 0.7), (12, 0.6), (16 if root in (0, -7) else 15, 0.4)):
            f = note(root + s, base)
            for det in (-0.12, 0.12):  # detuned pair = soft chorus
                pad += amp * np.sin(2 * np.pi * f * (1 + det / 100) * tt)
        shape = np.sin(np.pi * np.clip(tt / (length / SR), 0, 1)) ** 1.2
        pad = lowpass(pad * shape, 900)
        out[start:start + length] += pad * 0.16
        # bass
        bl = int(4 * beat * SR)
        bt = np.arange(bl) / SR
        out[start:start + bl] += np.sin(2 * np.pi * note(root - 12, base) * bt) * np.exp(-bt * 0.6) * 0.18
    # melody: gentle, mostly stepwise, with rests
    scale = [0, 2, 4, 7, 9, 12, 14, 16, 19]
    idx = 4
    melody_rng = np.random.default_rng(11)
    for step in range(bars * 8):
        if melody_rng.random() < 0.45:
            continue
        idx = int(np.clip(idx + melody_rng.choice([-2, -1, -1, 0, 1, 1, 2]), 0, len(scale) - 1))
        f = note(scale[idx] + 12, base)
        p = pluck(f, 1.6, 0.3) * (0.22 if step % 2 == 0 else 0.15)
        o = int(step * beat / 2 * SR)
        out[o:o + len(p)] += p
    # gentle sparkle bells every 2 bars
    for bar in range(0, bars, 2):
        b = bell(note(scale[melody_rng.integers(3, 9)] + 24, base), 2.0) * 0.06
        o = int((bar * 4 + 3) * beat * SR)
        out[o:o + len(b)] += b
    # wrap the tail into the start so it loops seamlessly
    tail = out[n:]
    out = out[:n]
    out[: len(tail)] += tail
    wet = fft_convolve(out, rng.normal(0, 1, SR * 3) * np.exp(-np.arange(SR * 3) / SR * 1.8))
    loop = out + 0.25 * wet[:n] / np.max(np.abs(wet)) * np.max(np.abs(out))
    rest = wet[n:]
    loop[: len(rest)] += 0.25 * rest / np.max(np.abs(wet)) * np.max(np.abs(out))
    write(os.path.join(MUSIC, "forest_loop.wav"), loop, 0.55)


def ambience():
    """40 s wind + leaves + occasional birds, loops seamlessly."""
    dur = 40.0
    n = int(SR * dur)
    t = np.arange(n) / SR
    gust = 0.55 + 0.45 * np.sin(2 * np.pi * t / dur * 3) * np.sin(2 * np.pi * t / dur * 5 + 1)
    wind = lowpass(rng.normal(0, 1, n), 300 + 500 * gust) * gust
    leaves = lowpass(lowpass(rng.normal(0, 1, n) * (rng.random(n) < 0.02), 2500), 2500) * 0.15 * gust
    x = wind + leaves
    for _ in range(9):  # bird chirps: short frequency sweeps
        start = rng.uniform(1, dur - 2)
        f0 = rng.uniform(2500, 4200)
        for k in range(rng.integers(2, 5)):
            cd = rng.uniform(0.06, 0.12)
            ct = t_(cd)
            f = f0 * (1 + 0.25 * np.sin(np.pi * ct / cd)) * rng.uniform(0.95, 1.05)
            c = sine(f, cd) * np.sin(np.pi * ct / cd) ** 2 * 0.12
            o = int((start + k * 0.15) * SR)
            x[o:o + len(c)] += c[: n - o]
    fade = SR * 2  # crossfade ends for a seamless loop
    x[:fade] = x[:fade] * np.linspace(0, 1, fade) + x[-fade:] * np.linspace(1, 0, fade)
    x = x[: n - fade]
    write(os.path.join(MUSIC, "ambience.wav"), x, 0.4)


sfx()
music()
ambience()
print("sounds written")
