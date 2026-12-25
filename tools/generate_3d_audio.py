#!/usr/bin/env python3
"""14 efek suara horor, disintesis penuh (tanpa sampel berhak cipta)."""
import wave
from pathlib import Path
import numpy as np

SR = 22050
OUT = Path(__file__).resolve().parent.parent / "assets/audio"
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(77)
T = lambda s: np.arange(int(SR * s)) / SR
sin = lambda f, t: np.sin(2 * np.pi * f * t)
sweep = lambda f: np.sin(2 * np.pi * np.cumsum(f) / SR)
env = lambda t, a, d: np.minimum(t / a, 1) * np.exp(-t / d)


def band(n, lo, hi):
    """Noise pita; periodik sehingga aman untuk loop."""
    s = np.fft.rfft(rng.normal(size=n))
    f = np.fft.rfftfreq(n, 1 / SR)
    s[(f < lo) | (f > hi)] = 0
    x = np.fft.irfft(s, n)
    return x / np.abs(x).max()


def save(name, x, peak=0.85, fade=True):
    x = x / np.abs(x).max() * peak
    if fade:
        k = min(300, len(x) // 4)
        x[-k:] *= np.linspace(1, 0, k)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def laugh(base, n, gap, wob, dist):
    out = np.zeros(int(SR * (n * gap + 0.4)))
    for i in range(n):
        t = T(gap * 0.8)
        f = base * (1.25 - 0.5 * i / n) * (1 + wob * np.sin(2 * np.pi * 9 * t)) * (1.15 - 0.6 * t / t[-1])
        ph = 2 * np.pi * np.cumsum(f) / SR
        v = sum(np.sin(ph * k) * a for k, a in ((1, 1), (2, .7), (3, .55), (4, .25), (6, .2)))
        v = (v + 0.5 * band(len(t), 800, 4000)) * env(t, 0.015, gap * 0.3)
        a = int(i * gap * SR)
        out[a:a + len(t)] += np.tanh(v * dist)
    d = int(0.09 * SR)
    out[d:] += 0.35 * out[:-d]
    return out


t = T(0.32); save("langkah_basah", band(len(t), 60, 420) * env(t, .004, .05) + .6 * band(len(t), 900, 5000) * env(np.maximum(t - .05, 0), .02, .06), .7)
t = T(6.0); save("dengung_pabrik", sin(50, t) + .6 * sin(100, t) + .3 * sin(150.5, t) * (1 + .5 * sin(.5, t)) + .5 * band(len(t), 30, 260) + .12 * band(len(t), 900, 1400) * (1 + sin(1, t)), .55, False)
t = T(0.09); save("klik_senter", band(len(t), 1500, 9000) * env(t, .001, .008) + .5 * sin(2300, t) * env(np.maximum(t - .035, 0), .001, .007), .7)
t = T(0.45); save("tembak_kabel", sweep(1400 * np.exp(-t * 6) + 180) * env(t, .003, .1) + .7 * band(len(t), 500, 7000) * env(t, .003, .07) + .3 * sin(3100, t) * env(np.maximum(t - .25, 0), .002, .04))
t = T(0.9); save("sengatan", np.tanh(4 * sin(100, t) * band(len(t), 800, 9000)) * env(t, .002, .28) * (rng.random(len(t) // 400 + 1).repeat(400)[:len(t)] > .3) + .3 * np.sign(sin(100, t)) * env(t, .002, .2))
t = T(3.2); save("lift_tua", .8 * band(len(t), 40, 200) + .5 * sweep(70 + 14 * np.sin(2 * np.pi * .7 * t)) + .25 * sweep(640 + 90 * np.sin(2 * np.pi * 1.3 * t)) * np.clip(sin(.6, t), 0, 1) + 1.2 * sin(880, t) * env(np.maximum(t - 2.4, 0), .003, .25) * (t > 2.4))
save("tawa_lucu", laugh(430, 7, .15, .06, 1.2), .7)
save("tawa_seram", laugh(105, 6, .33, .22, 4.0), .85)
t = T(0.95); save("detak_jantung", sweep(70 * np.exp(-t * 4) + 38) * env(t, .008, .08) + .75 * sweep(60 * np.exp(-np.maximum(t - .28, 0) * 4) + 38) * env(np.maximum(t - .28, 0), .008, .1), .9)
t = T(1.4); f = 520 + 900 * np.exp(-t * 3); save("jumpscare", np.tanh(3 * (sweep(f) + sweep(f * 1.06) + sweep(f * 1.41) + .8 * band(len(t), 300, 8000))) * env(t, .004, .5) + sweep(90 * np.exp(-t * 2) + 30) * env(t, .004, .5), .98)
t = T(2.0); save("alarm", np.tanh(2.5 * sweep(np.where(t % 1 < .5, 610, 455))) * .8 + .1 * band(len(t), 500, 3000), .5, False)
t = T(0.7); save("tuas", band(len(t), 200, 2500) * env(t, .003, .04) + .5 * sweep(260 + 500 * t) * env(t, .1, .2) + sin(170, t) * env(np.maximum(t - .4, 0), .002, .06) * (t > .4))
t = T(1.3); save("geram", np.tanh(3 * sweep(58 + 10 * sin(6, t)) * (1 + .7 * sin(23, t))) * env(t, .12, .5) + .3 * band(len(t), 100, 900) * env(t, .1, .4))
t = T(0.5); save("pindai", sin(990, t) * env(t, .004, .08) + sin(1485, t) * env(np.maximum(t - .12, 0), .004, .12) * (t > .12), .5)
print("audio:", len(list(OUT.glob("*.wav"))))
