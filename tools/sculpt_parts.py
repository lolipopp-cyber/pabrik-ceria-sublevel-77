#!/usr/bin/env python3
"""Memahat bagian tubuh maskot (kepala, badan, tangan, kaki, mata, aksesori) dengan SDF.
Keluaran: data/parts.bin + data/parts.json, dibaca MascotFactory.gd.
Model dibuat menghadap +Z lalu diputar ke -Z saat ditulis. Butuh numpy, scikit-image, fast-simplification."""
import json
import sys
from pathlib import Path
import numpy as np
from skimage.measure import marching_cubes
import fast_simplification

ROOT = Path(__file__).resolve().parent.parent
V = lambda *a: np.array(a, float)
# slot warna
C1, C2, C1D, CREAM, BLACK, MOUTH, GLOW, TEETH, ACC, METAL, WHITE, BLUSH = range(12)
# jenis bahan
KAIN, VINIL, LOGAM, NYALA = range(4)


# ---------------- SDF ----------------
class F:
    def __init__(s, f, lo, hi):
        s.f, s.lo, s.hi = f, np.array(lo, float), np.array(hi, float)

    def __call__(s, p):
        return s.f(p)

    def grow(s, d):
        return F(lambda p: s.f(p) - d, s.lo - max(d, 0), s.hi + max(d, 0))

    def rot(s, ax, deg, c=(0, 0, 0)):
        a, c = np.radians(deg), np.array(c, float)
        k = "xyz".index(ax)
        i, j = [(1, 2), (2, 0), (0, 1)][k]
        M = np.eye(3)
        M[i, i] = M[j, j] = np.cos(a)
        M[i, j], M[j, i] = -np.sin(a), np.sin(a)
        q = np.array([[x, y, z] for x in (s.lo[0], s.hi[0]) for y in (s.lo[1], s.hi[1]) for z in (s.lo[2], s.hi[2])])
        q = (q - c) @ M.T + c
        return F(lambda p: s.f((p - c) @ M + c), q.min(0), q.max(0))

    def warp(s, amp, fr, ph=0.0):  # ketidakrataan buatan tangan
        return F(lambda p: s.f(p) + amp * np.sin(p[:, 0] * fr + ph) * np.sin(p[:, 1] * fr * 1.13 + 1.7 * ph + 1) * np.sin(p[:, 2] * fr * 0.91 + 2), s.lo - amp, s.hi + amp)


def ell(c, r):
    c, r = np.array(c, float), np.array(r if np.ndim(r) else (r,) * 3, float)

    def f(p):
        q = p - c
        k0 = np.linalg.norm(q / r, axis=1)
        k1 = np.maximum(np.linalg.norm(q / (r * r), axis=1), 1e-9)
        return np.where(k0 < 1e-6, -r.min(), k0 * (k0 - 1) / k1)
    return F(f, c - r, c + r)


def cap(a, b, r1, r2=None):
    a, b, r2 = np.array(a, float), np.array(b, float), r1 if r2 is None else r2

    def f(p):
        d = b - a
        t = np.clip((p - a) @ d / (d @ d + 1e-12), 0, 1)
        return np.linalg.norm(p - a - t[:, None] * d, axis=1) - (r1 + (r2 - r1) * t)
    m = max(r1, r2)
    return F(f, np.minimum(a, b) - m, np.maximum(a, b) + m)


def box(c, h, r=0.05):
    c, h = np.array(c, float), np.array(h, float)

    def f(p):
        q = np.abs(p - c) - (h - r)
        return np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(1), 0) - r
    return F(f, c - h, c + h)


def cyl(c, r, h, ax="y", rd=0.04, r2=None):
    c, k = np.array(c, float), "xyz".index(ax)
    r2 = r if r2 is None else r2
    m = max(r, r2)

    def f(p):
        q = p - c
        y = q[:, k]
        rr = r + (r2 - r) * np.clip((y + h) / (2 * h), 0, 1)
        d = np.stack([np.linalg.norm(np.delete(q, k, 1), axis=1) - rr + rd, np.abs(y) - h + rd], 1)
        return np.linalg.norm(np.maximum(d, 0), axis=1) + np.minimum(d.max(1), 0) - rd
    e = np.full(3, m)
    e[k] = h
    return F(f, c - e, c + e)


def tor(c, R, r, ax="y", sq=1.0):
    c, k = np.array(c, float), "xyz".index(ax)

    def f(p):
        q = p - c
        w = np.delete(q, k, 1).copy()
        w[:, 1] /= sq
        return np.hypot(np.linalg.norm(w, axis=1) - R, q[:, k]) - r
    e = np.full(3, (R + r) * max(1, sq))
    e[k] = r
    return F(f, c - e, c + e)


def U(k, *fs):
    fs = [x for x in fs if x is not None]

    def f(p):
        d = fs[0](p)
        for g in fs[1:]:
            e = g(p)
            if k <= 0:
                d = np.minimum(d, e)
            else:
                h = np.maximum(k - np.abs(d - e), 0) / k
                d = np.minimum(d, e) - h * h * k / 4
        return d
    return F(f, np.min([x.lo for x in fs], 0) - k / 4, np.max([x.hi for x in fs], 0) + k / 4)


def S(a, b, k=0.03):
    def f(p):
        d, e = a(p), -b(p)
        h = np.maximum(k - np.abs(d - e), 0) / k
        return np.maximum(d, e) + h * h * k / 4
    return F(f, a.lo, a.hi)


def I(a, b, k=0.02):
    def f(p):
        d, e = a(p), b(p)
        h = np.maximum(k - np.abs(d - e), 0) / k
        return np.maximum(d, e) + h * h * k / 4
    return F(f, np.maximum(a.lo, b.lo), np.minimum(a.hi, b.hi))


INF = 50
half = lambda g: F(g, V(-INF, -INF, -INF), V(INF, INF, INF))


def tube(pts, r, n=14):
    """Tabung halus mengikuti spline Catmull-Rom; r = angka atau daftar."""
    P = np.array(pts, float)
    r = np.interp(np.linspace(0, 1, n + 1), np.linspace(0, 1, len(r)), r) if np.ndim(r) else np.full(n + 1, r)
    Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for t in np.linspace(0, len(P) - 1, n + 1):
        i = min(int(t), len(P) - 2)
        u, (a, b, c, d) = t - i, Q[i:i + 4]
        out.append(0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u ** 3))
    return U(0, *[cap(out[i], out[i + 1], r[i], r[i + 1]) for i in range(n)])


# ---------------- bangun mesh ----------------
class Part:
    """Kumpulan potongan; tiap potongan satu slot warna dan bahan, bertepi tegas."""

    def __init__(s, scale):
        s.p, s.scale = [], scale

    def add(s, slot, kind, sdf, res=34, keep=0.35):
        s.p.append((slot, kind, sdf, res, keep))
        return sdf

    def build(s, others=()):
        allf = [q[2] for q in s.p] + list(others)
        vs, ns, cs, idx, o = [], [], [], [], 0
        for slot, kind, f, res, keep in s.p:
            lo, hi = f.lo - 0.03, f.hi + 0.03
            h = max((hi - lo).max() / res, 0.012)
            n = np.maximum(np.ceil((hi - lo) / h).astype(int) + 3, 5)
            ax = [lo[k] - h + np.arange(n[k]) * h for k in range(3)]
            g = np.stack(np.meshgrid(*ax, indexing="ij"), -1).reshape(-1, 3)
            d = f(g).reshape(n)
            if d.min() >= 0 or d.max() <= 0:
                raise ValueError(f"potongan kosong slot={slot} lo={f.lo} hi={f.hi}")
            v, t, _, _ = marching_cubes(d, 0.0, spacing=(h,) * 3)
            v += np.array([a[0] for a in ax])
            if len(t) > 400:
                v, t = fast_simplification.simplify(v.astype(np.float32), t.astype(np.int32), 1 - keep * 0.42)
            v = v.astype(float)
            e = 0.012
            nr = np.stack([f(v + e * np.eye(3)[k]) - f(v - e * np.eye(3)[k]) for k in range(3)], 1)
            nr /= np.maximum(np.linalg.norm(nr, axis=1, keepdims=True), 1e-9)
            fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
            if (fn * nr[t[:, 0]]).sum() > 0:  # Godot: sisi depan searah jarum jam
                t = t[:, ::-1]
            ao = np.zeros(len(v))
            for dist, w in ((0.05, 0.3), (0.14, 0.35), (0.32, 0.35)):
                q = v + nr * dist
                near = np.min([np.maximum(g2(q), -dist) for g2 in allf], axis=0)
                ao += w * np.clip(near / dist, 0, 1)
            # titik yang terkubur di potongan lain tidak boleh menggelapkan segitiga yang terlihat
            lain = [g2(v) for g2 in allf if g2 is not f]
            if lain:
                ao = np.where(np.min(lain, axis=0) < -0.03, np.maximum(ao, 0.75), ao)
            vs.append(v); ns.append(nr); idx.append(t + o); o += len(v)
            cs.append(np.column_stack([np.full(len(v), slot / 15), ao, np.full(len(v), kind / 7), np.ones(len(v))]))
        v, n = np.vstack(vs) * s.scale, np.vstack(ns)
        v[:, [0, 2]] *= -1
        n[:, [0, 2]] *= -1
        return v, n, np.vstack(cs), np.vstack(idx)


def mirror(m):
    v, n, c, t = (x.copy() for x in m)
    v[:, 0] *= -1
    n[:, 0] *= -1
    return v, n, c, t[:, ::-1]


def snap(f, p, it=6):
    """Tempelkan titik ke permukaan f."""
    p = np.atleast_2d(np.array(p, float))
    for _ in range(it):
        e = 0.01
        g = np.stack([f(p + e * np.eye(3)[k]) - f(p - e * np.eye(3)[k]) for k in range(3)], 1)
        g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        p = p - g * f(p)[:, None]
    return p, g


def stitches(part, f, pts, n, size=0.06, slot=BLACK):
    """Jahitan silang di sepanjang garis pada permukaan f."""
    P = np.array(pts, float)
    t = np.linspace(0, len(P) - 1, n)
    q = np.stack([np.interp(t, range(len(P)), P[:, k]) for k in range(3)], 1)
    q, g = snap(f, q)
    d = np.gradient(q, axis=0)
    s = np.cross(d, g)
    s /= np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-9)
    d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
    j = np.sin(np.arange(n) * 2.3)[:, None] * 0.35
    a, b = q + (s + d * j) * size + g * 0.004, q - (s + d * j) * size + g * 0.004
    part.add(slot, KAIN, U(0, *[cap(a[i], b[i], size * 0.24) for i in range(n)]), 60, 0.5)


# ---------------- mulut terbelah ala boneka tangan ----------------
def split(hd, jw, skin, y0, bend, slot, kind, z0=-0.1, teeth="rata", n=8, tsize=0.12, arc=58, res=44, lipslot=None):
    """Belah skin pada permukaan y = y0 + bend*x^2 di depan z0. Rahang masuk ke jw."""
    cut = lambda p: p[:, 1] - (y0 + bend * p[:, 0] ** 2)
    low = I(half(cut), half(lambda p: z0 - p[:, 2]), 0.02)          # wilayah rahang
    up = S(skin, low.grow(0.012), 0.05)
    dn = I(skin, low, 0.05)
    hd.add(slot, kind, up, res)
    jw.add(slot if lipslot is None else lipslot, kind, dn, 32)
    inner = skin.grow(-0.05)
    hd.add(MOUTH, VINIL, I(inner, I(half(lambda p: np.abs(cut(p) - 0.0) - 0.03), half(lambda p: z0 - 0.02 - p[:, 2]))), 40)
    jw.add(MOUTH, VINIL, I(inner, I(half(lambda p: np.abs(cut(p) + 0.03) - 0.045), half(lambda p: z0 + 0.03 - p[:, 2]))), 36)
    if teeth is None:
        return
    rng = np.random.default_rng(n * 7 + int(tsize * 1000))
    U1, L1 = [], []
    for i in range(n):
        a = np.radians(-arc + 2 * arc * (i + 0.5) / n)
        dirv = V(np.sin(a), 0, np.cos(a))
        rr = np.linspace(0.05, 2.2, 160)
        q = V(0, 0, max(z0, 0) * 0.5) + rr[:, None] * dirv
        q[:, 1] = y0 + bend * q[:, 0] ** 2
        ins = np.nonzero(skin(q) < -0.09)[0]
        if len(ins) == 0:
            continue
        c = q[ins[-1]]
        w = tsize * rng.uniform(0.8, 1.2)
        hgt = tsize * rng.uniform(0.75, 1.35)
        deg = np.degrees(a)
        if teeth == "taring":
            U1.append(cap(c + V(0, 0.03, 0), c + V(rng.uniform(-.03, .03), -hgt * 1.7, 0.02), w * 0.5, 0.012))
            if i % 2:
                L1.append(cap(c - V(0, 0.05, 0), c + V(0, hgt * 1.0, 0), w * 0.42, 0.012))
        elif teeth == "kelinci":
            if i in (n // 2 - 1, n // 2):
                U1.append(box(c + V(0, -0.16, 0.02), (w * 0.62, 0.2, 0.05), 0.04).rot("y", deg, c))
        elif rng.random() > 0.1:  # sesekali ompong
            U1.append(box(c + V(0, -hgt * 0.42, 0), (w * 0.56, hgt * 0.62, 0.055), 0.045).rot("y", deg, c).rot("z", rng.uniform(-7, 7), c))
            if rng.random() > 0.2:
                L1.append(box(c + V(0, hgt * 0.25, -0.03), (w * 0.5, hgt * 0.5, 0.05), 0.04).rot("y", deg, c).rot("z", rng.uniform(-9, 9), c))
    if U1:
        hd.add(TEETH, VINIL, U(0, *U1), 70, 0.4)
    if L1:
        jw.add(TEETH, VINIL, U(0, *L1), 60, 0.4)


# ---------------- 16 kepala (satuan: jari-jari ~1) ----------------
HS = 0.2
both = lambda g, k=0: U(k, g(-1), g(1))


def h_monyet(h, j):
    sk = U(0.35, ell((0, 0.2, -0.08), (0.98, 0.9, 0.86)), ell((0, -0.3, 0.05), (0.86, 0.62, 0.78)))
    h.add(C1, KAIN, sk, 40)
    muka = U(0.16, ell((-0.33, 0.3, 0.48), (0.4, 0.42, 0.4)), ell((0.33, 0.3, 0.48), (0.4, 0.42, 0.4)), ell((0, 0.05, 0.5), (0.5, 0.4, 0.42)))
    h.add(CREAM, KAIN, muka, 34)
    split(h, j, ell((0, -0.32, 0.42), (0.86, 0.5, 0.74)).warp(0.015, 5), -0.34, 0.24, CREAM, KAIN, -0.05, n=9, tsize=0.15, arc=62)
    for s in (-1, 1):
        ear = S(ell((s * 1.12, 0.22, -0.1), (0.42, 0.46, 0.17)), ell((s * 1.14, 0.2, 0.14), (0.27, 0.31, 0.2)), 0.08)
        h.add(C1, KAIN, ear.rot("y", s * 20, (s * 1, 0, 0)))
        h.add(CREAM, KAIN, ell((s * 1.12, 0.2, -0.02), (0.27, 0.31, 0.07)).rot("y", s * 20, (s * 1, 0, 0)), 24)
    h.add(BLACK, VINIL, both(lambda s: ell((s * 0.1, -0.03, 1.09), (0.055, 0.04, 0.05)).rot("z", s * 25, (s * .1, -.03, 1))), 26)
    h.add(C1, KAIN, U(0.05, tube([(0, 1.0, 0), (0.02, 1.35, 0.05), (0.22, 1.42, 0.12), (0.2, 1.24, 0.16)], [0.13, 0.09, 0.06, 0.03]),
                      tube([(-0.06, 1.0, 0), (-0.2, 1.24, 0), (-0.34, 1.2, 0.05)], [0.1, 0.06, 0.02])), 40)
    stitches(h, sk, [(-0.5, 0.98, 0.3), (-0.62, 0.7, 0.5), (-0.8, 0.45, 0.4)], 7)
    return {"eye": [0.34, 0.36, 0.82, 0.23], "top": 1.05}


def h_kunti(h, j):
    fc = U(0.3, ell((0, 0.12, 0), (0.66, 0.78, 0.62)), ell((0, -0.5, 0.06), (0.46, 0.52, 0.48)))
    mo = ell((0, -0.52, 0.6), (0.25, 0.36, 0.42))
    h.add(CREAM, VINIL, S(fc, mo, 0.06), 44)
    h.add(MOUTH, VINIL, I(fc.grow(-0.06), ell((0, -0.52, 0.36), (0.34, 0.44, 0.3))), 26)
    h.add(TEETH, VINIL, U(0, *[box((x, -0.24 + abs(x) * 0.35, 0.5 - abs(x) * 0.3), (0.045, 0.07, 0.03), 0.02) for x in (-0.13, -0.04, 0.05, 0.14)]), 40)
    hair = U(0.16, S(ell((0, 0.3, -0.12), (0.84, 0.84, 0.76)), ell((0.06, -0.12, 0.9), (0.42, 1.0, 0.72)), 0.1),
             *[tube([(s * a, 0.55, b), (s * (a + 0.12), -0.5, b + 0.02), (s * (a + 0.04 + w), -1.5, b), (s * (a - 0.05 + w), -2.2 - ln, b + 0.05)], [0.3, 0.27, 0.2, 0.03])
               for s, a, b, w, ln in ((-1, 0.62, 0.2, 0.1, 0.3), (1, 0.64, 0.15, 0.02, 0.0), (-1, 0.55, -0.3, 0.05, 0.1), (1, 0.55, -0.3, 0.12, 0.4), (1, 0.15, -0.55, 0, 0.35), (-1, 0.2, -0.55, 0, 0.2))])
    h.add(BLACK, KAIN, hair, 64, 0.3)
    h.add(BLACK, KAIN, tube([(-0.1, 0.98, 0.45), (0.22, 0.5, 0.74), (0.34, -0.1, 0.72), (0.26, -0.75, 0.62)], [0.12, 0.13, 0.09, 0.02]), 44)
    h.add(ACC, KAIN, both(lambda s: ell((-0.62 + s * 0.13, 0.8, 0.45), (0.16, 0.12, 0.08)).rot("z", s * 25, (-0.62, 0.8, 0.45)), 0.05), 24)
    return {"eye": [0.26, 0.12, 0.6, 0.2], "top": 1.05}


def h_tv(h, j):
    b = box((0, 0, 0), (1.12, 0.88, 0.66), 0.24).warp(0.012, 4)
    h.add(C1, VINIL, S(b, box((-0.16, 0.02, 0.8), (0.8, 0.66, 0.36), 0.2), 0.06), 48)
    scr = I(ell((-0.16, 0.02, 0.1), (1.15, 1.0, 0.6)), box((-0.16, 0.02, 0.3), (0.76, 0.62, 0.5), 0.18), 0.05)
    h.add(BLACK, VINIL, scr, 34)
    h.add(TEETH, NYALA, U(0, *[box((-0.16 + x, -0.27 + x * x * 0.55, 0.66 - x * x * 0.15), (0.055, 0.09 - abs(x) * 0.05, 0.03), 0.015) for x in np.linspace(-0.44, 0.44, 8)]), 60)
    h.add(CREAM, VINIL, U(0, cyl((0.88, 0.45, 0.68), 0.12, 0.09, "z"), cyl((0.88, 0.12, 0.68), 0.12, 0.09, "z")), 34)
    h.add(BLACK, VINIL, U(0, *[box((0.88, -0.2 - i * 0.12, 0.66), (0.12, 0.025, 0.03), 0.02) for i in range(4)]), 40)
    h.add(METAL, LOGAM, U(0, cap((0, 0.8, 0), (-0.62, 1.62, -0.1), 0.028), tube([(0.05, 0.8, 0), (0.45, 1.3, 0), (0.62, 1.32, 0.1), (0.7, 1.05, 0.15)], 0.028), ell((-0.62, 1.62, -0.1), 0.07)), 70)
    h.add(C2, VINIL, ell((0, 0.88, 0), (0.24, 0.12, 0.2)), 20)
    stitches(h, b, [(0.6, 0.95, 0.3), (0.95, 0.7, 0.6)], 5, 0.07, METAL)
    return {"eye": [0.36, 0.2, 0.68, 0.2], "eye_dx": -0.16, "top": 0.9, "screen": 1}


def h_beruang(h, j):
    sk = U(0.3, ell((0, 0.12, -0.05), (1.05, 0.88, 0.84)), ell((0, -0.3, 0), (0.98, 0.6, 0.78)))
    h.add(C1, KAIN, sk, 40)
    split(h, j, U(0.2, ell((0, -0.24, 0.62), (0.6, 0.44, 0.5)), ell((0, -0.42, 0.45), (0.72, 0.36, 0.5))), -0.36, 0.3, C2, KAIN, 0.1, n=7, tsize=0.15, arc=64)
    h.add(BLACK, VINIL, U(0.08, ell((0, 0.06, 1.08), (0.2, 0.12, 0.12)), ell((0, -0.02, 1.1), (0.09, 0.1, 0.08))), 26)
    for s in (-1, 1):
        r = 0.36 if s > 0 else 0.33
        e = ell((s * 0.74, 0.82, -0.1), (r, r, 0.17))
        if s < 0:  # telinga kiri tergigit
            e = S(e, U(0.02, ell((-1.0, 1.12, -0.1), 0.2), ell((-0.8, 1.22, -0.1), 0.15)), 0.02)
        h.add(C1, KAIN, S(e, ell((s * 0.74, 0.8, 0.1), (0.22, 0.22, 0.14)), 0.06), 32)
        h.add(C2, KAIN, ell((s * 0.74, 0.8, -0.02), (0.21, 0.21, 0.06)), 20)
    h.add(C2, KAIN, I(sk.grow(0.03), box((0.62, 0.62, 0.4), (0.28, 0.22, 0.5), 0.03).rot("z", -14, (0.62, 0.62, 0))), 28)
    for y in (0.83, 0.42):
        stitches(h, sk.grow(0.03), [(0.36, y + 0.06, 0.62), (0.9, y - 0.08, 0.4)], 5, 0.055)
    return {"eye": [0.4, 0.26, 0.72, 0.2], "top": 0.95}


def h_kelinci(h, j):
    sk = U(0.3, ell((0, 0.2, -0.05), (0.8, 0.86, 0.74)), both(lambda s: ell((s * 0.4, -0.32, 0.2), (0.5, 0.48, 0.52)), 0.2))
    split(h, j, sk, -0.4, 0.3, C1, KAIN, 0.12, "kelinci", 6, 0.26, 50, 48)
    h.add(BLUSH, VINIL, U(0.05, ell((0, -0.08, 0.79), (0.12, 0.08, 0.08)), ell((0, -0.15, 0.78), (0.05, 0.08, 0.06))), 22)
    h.add(BLACK, KAIN, cap((0, -0.2, 0.78), (0, -0.36, 0.76), 0.018), 20)
    a = tube([(-0.36, 0.85, -0.1), (-0.46, 1.4, -0.12), (-0.4, 1.95, -0.1), (-0.3, 2.35, -0.05)], [0.19, 0.27, 0.24, 0.06])
    b = tube([(0.36, 0.85, -0.1), (0.5, 1.45, -0.1), (0.75, 1.72, 0.05), (1.05, 1.45, 0.2), (1.15, 1.08, 0.25)], [0.19, 0.25, 0.24, 0.23, 0.07])
    for t, zz in ((a, 0.1), (b, 0.1)):
        flat = F(lambda p, t=t: t(p * V(1, 1, 1)) + 0.0, t.lo, t.hi)
        h.add(C1, KAIN, flat, 46)
    h.add(C2, KAIN, U(0, tube([(-0.38, 1.0, 0.06), (-0.46, 1.4, 0.09), (-0.4, 1.9, 0.08), (-0.33, 2.2, 0.03)], [0.06, 0.14, 0.12, 0.03]),
                      tube([(0.38, 1.0, 0.06), (0.5, 1.4, 0.1), (0.74, 1.66, 0.22)], [0.06, 0.13, 0.11])), 50)
    h.add(METAL, LOGAM, U(0, *[cap((s * 0.35, -0.3 - i * 0.07, 0.68), (s * 1.12, -0.2 - i * 0.16, 0.5), 0.024, 0.014) for s in (-1, 1) for i in range(3)]), 150, 0.8)
    stitches(h, sk, [(0.05, 1.05, 0.2), (0.02, 0.7, 0.6), (0, 0.3, 0.72)], 8)
    return {"eye": [0.36, 0.24, 0.62, 0.21], "top": 1.0}


def h_badut(h, j):
    sk = U(0.3, ell((0, 0.25, -0.05), (0.74, 0.92, 0.72)), ell((0, -0.4, 0.05), (0.84, 0.56, 0.72)))
    split(h, j, sk, -0.42, 0.42, CREAM, VINIL, 0.05, n=10, tsize=0.13, arc=66, res=48)
    rim = I(sk.grow(0.025), half(lambda p: np.maximum(np.abs(p[:, 1] - (-0.42 + 0.42 * p[:, 0] ** 2)) - 0.11, 0.2 - p[:, 2])))
    h.add(BLUSH, VINIL, I(rim, half(lambda p: -0.42 + 0.42 * p[:, 0] ** 2 + 0.015 - p[:, 1])), 44)
    j.add(BLUSH, VINIL, I(rim, half(lambda p: p[:, 1] - (-0.42 + 0.42 * p[:, 0] ** 2 - 0.02))), 44)
    h.add(BLUSH, VINIL, ell((0.02, -0.02, 0.82), 0.22), 24)
    for s in (-1, 1):
        h.add(C1, KAIN, U(0.1, ell((s * 0.86, 0.5, -0.1), (0.38, 0.36, 0.4)), ell((s * 1.12, 0.2, -0.12), (0.33, 0.32, 0.34)), ell((s * 0.95, 0.85, -0.15), (0.28, 0.27, 0.28))).warp(0.05, 11, s), 40)
    h.add(C1, KAIN, U(0.08, ell((0, 1.15, 0), (0.24, 0.22, 0.24)), tube([(0, 1.25, 0), (0.1, 1.5, 0), (0.3, 1.5, 0.05)], [0.12, 0.07, 0.02])).warp(0.03, 11), 30)
    h.add(C2, VINIL, I(sk.grow(0.012), both(lambda s: U(0.02, ell((s * 0.34, 0.56, 0.6), (0.07, 0.24, 0.4)), ell((s * 0.34, 0.02, 0.7), (0.05, 0.2, 0.4))))), 46)
    return {"eye": [0.34, 0.3, 0.6, 0.19], "top": 1.1}


def h_kucing(h, j):
    sk = U(0.25, ell((0, 0.02, -0.05), (1.12, 0.74, 0.74)), ell((0, -0.24, 0.16), (0.78, 0.5, 0.62)))
    split(h, j, sk, -0.3, 0.34, C1, KAIN, 0.05, "taring", 9, 0.12, 60, 48)
    for s in (-1, 1):
        ear = U(0.04, cap((s * 0.66, 0.5, -0.12), (s * 0.95, 1.22, -0.18), 0.3, 0.05))
        if s > 0:
            ear = S(ear, ell((1.12, 1.0, -0.1), 0.17), 0.03)
        h.add(C1, KAIN, ear, 34)
        h.add(C2, KAIN, cap((s * 0.68, 0.55, 0.08), (s * 0.9, 1.02, -0.04), 0.17, 0.03), 22)
    belang = lambda p: np.maximum(np.abs(((p[:, 0] + 0.36) % 0.24) - 0.12) - 0.05 * np.clip((p[:, 1] - 0.3) * 4, 0, 1), np.maximum(0.34 - p[:, 1], np.abs(p[:, 0]) - 0.35))
    h.add(BLACK, KAIN, I(sk.grow(0.022), half(belang)), 60)
    h.add(BLUSH, VINIL, ell((0, -0.08, 0.77), (0.1, 0.065, 0.07)), 18)
    h.add(METAL, LOGAM, U(0, *[tube([(s * 0.32, -0.16 - i * 0.05, 0.72), (s * 0.85, -0.08 - i * 0.1, 0.75), (s * 1.4, -0.16 - i * 0.18, 0.55)], 0.022, 5) for s in (-1, 1) for i in range(3)]), 170, 0.8)
    return {"eye": [0.42, 0.14, 0.62, 0.23], "top": 0.75}


def h_robot(h, j):
    b = U(0.08, cyl((0, 0.02, 0), 0.84, 0.62, "y", 0.08), ell((0, 0.6, 0), (0.8, 0.42, 0.8)))
    b2 = S(b, box((0, -0.45, 0.6), (0.52, 0.4, 0.6), 0.06), 0.03)
    h.add(C1, LOGAM, b2, 48)
    h.add(BLACK, VINIL, box((0, -0.4, 0.2), (0.5, 0.3, 0.42), 0.05), 20)
    j.add(C2, LOGAM, I(b.grow(0.01), box((0, -0.5, 0.6), (0.48, 0.3, 0.6), 0.05)), 32)
    h.add(TEETH, VINIL, U(0, *[box((x, -0.16, 0.7 - x * x * 0.6), (0.05, 0.1, 0.04), 0.015) for x in np.linspace(-0.36, 0.36, 6)]), 60)
    j.add(TEETH, VINIL, U(0, *[box((x, -0.2, 0.7 - x * x * 0.6), (0.05, 0.08, 0.04), 0.015) for x in np.linspace(-0.3, 0.3, 5)]), 60)
    h.add(C2, LOGAM, U(0, tor((0, 0.6, 0), 0.84, 0.05), tor((0, -0.56, 0), 0.84, 0.05)), 60, 0.25)
    h.add(METAL, LOGAM, U(0, *[ell((np.sin(a) * 0.86, 0.45, np.cos(a) * 0.86), 0.045) for a in np.radians([-75, -50, 50, 75])],
                          both(lambda s: cyl((s * 0.92, 0.05, 0), 0.2, 0.12, "x"))), 80, 0.3)
    h.add(BLUSH, LOGAM, both(lambda s: cyl((s * 1.12, 0.05, 0), 0.12, 0.12, "x", 0.03, 0.3 if s > 0 else 0.12)), 50)
    h.add(METAL, LOGAM, tube([(0, 0.95, 0), (0.02, 1.2, 0), (-0.12, 1.3, 0), (0.08, 1.42, 0), (-0.08, 1.52, 0)], 0.035, 18), 40)
    return {"eye": [0.34, 0.3, 0.72, 0.21], "top": 1.0}


def h_pocong(h, j):
    sk = U(0.35, ell((0, -0.05, 0), (0.86, 0.95, 0.76)), cap((0, 0.7, -0.02), (0.05, 1.05, -0.05), 0.42, 0.13))
    hole = ell((0, -0.12, 0.72), (0.54, 0.64, 0.42))
    fold = F(lambda p: sk(p) + 0.028 * np.sin(p[:, 1] * 15 + 3.5 * p[:, 0] + 2 * np.sin(p[:, 0] * 3)) * np.clip(1.2 - p[:, 1] * 0.3, 0.3, 1), sk.lo - 0.05, sk.hi + 0.05)
    h.add(CREAM, KAIN, S(fold, hole, 0.1), 60, 0.3)
    fc = ell((0, -0.12, 0.12), (0.62, 0.72, 0.56))
    split(h, j, fc, -0.36, 0.5, C1D, KAIN, 0.1, n=6, tsize=0.12, arc=48, res=34)
    h.add(ACC, KAIN, U(0, tor((0.05, 1.03, -0.05), 0.17, 0.055), tube([(0.2, 1.02, 0), (0.36, 0.85, 0.1), (0.34, 0.6, 0.3)], 0.035, 8)), 40)
    h.add(CREAM, KAIN, U(0.05, *[cap((0.05, 1.1, -0.05), (0.05 + 0.42 * np.sin(a), 1.55 + 0.1 * np.cos(2 * a), -0.05 + 0.3 * np.cos(a)), 0.08, 0.13) for a in np.radians([0, 75, 150, 215, 290])]), 40)
    return {"eye": [0.25, 0.08, 0.6, 0.19], "top": 0.95}


def h_ayam(h, j):
    sk = U(0.35, ell((0, 0.22, 0), (0.72, 0.8, 0.72)), ell((0, -0.5, -0.05), (0.6, 0.55, 0.58)))
    h.add(C1, KAIN, sk, 40)
    h.add(C1, KAIN, U(0.03, *[cap((np.sin(a) * 0.45, -0.7, np.cos(a) * 0.4), (np.sin(a) * 0.72, -1.05, np.cos(a) * 0.66), 0.2, 0.03) for a in np.linspace(0, 2 * np.pi, 10)[:-1]]), 48)
    bk = U(0.05, cap((0, 0.02, 0.55), (0, -0.1, 1.28), 0.33, 0.05))
    cut = half(lambda p: -(p[:, 1] - (0.0 - (p[:, 2] - 0.6) * 0.13)))
    h.add(ACC, VINIL, I(bk, cut), 34)
    j.add(ACC, VINIL, S(I(U(0.05, cap((0, 0.0, 0.5), (0, -0.12, 1.12), 0.27, 0.05)), half(lambda p: p[:, 1] - (-0.02 - (p[:, 2] - 0.6) * 0.13))), ell((0, 0.05, 0.75), (0.15, 0.13, 0.3))), 30)
    j.add(BLUSH, KAIN, both(lambda s: ell((s * 0.13, -0.42, 0.68), (0.13, 0.27, 0.1))), 26)
    h.add(BLUSH, KAIN, U(0.1, ell((0, 1.05, 0.38), (0.11, 0.26, 0.2)), ell((0, 1.22, 0.05), (0.11, 0.34, 0.22)), ell((0, 1.08, -0.28), (0.11, 0.3, 0.2)), ell((0.03, 0.85, -0.52), (0.1, 0.24, 0.16))), 40)
    stitches(h, sk, [(0.7, 0.2, -0.2), (0.6, -0.2, 0.15), (0.45, -0.5, 0.4)], 7)
    return {"eye": [0.42, 0.34, 0.5, 0.26], "top": 1.0}


def h_kodok(h, j):
    sk = U(0.3, ell((0, -0.12, -0.02), (1.25, 0.66, 0.92)), both(lambda s: ell((s * 0.62, 0.42, 0.12), (0.4, 0.42, 0.4))))
    split(h, j, sk, -0.16, 0.1, C1, VINIL, -0.25, n=13, tsize=0.12, arc=80, res=52, lipslot=C2)
    j.add(BLUSH, KAIN, tube([(0.05, -0.2, 0.4), (0.1, -0.13, 0.85), (0.16, -0.32, 1.12), (0.18, -0.7, 1.12)], [0.17, 0.17, 0.15, 0.12]), 34)
    h.add(C1D, VINIL, I(sk.grow(0.03), U(0, *[ell(c, r) for c, r in (((0.2, 0.42, 0.4), 0.13), ((-0.12, 0.5, 0.2), 0.1), ((1.0, 0.1, 0.4), 0.16), ((-1.0, 0.12, 0.35), 0.12), ((-0.85, 0.05, 0.62), 0.08))])), 60)
    h.add(BLACK, VINIL, both(lambda s: ell((s * 0.1, 0.14, 0.86), (0.035, 0.025, 0.04))), 26)
    return {"eye": [0.62, 0.5, 0.42, 0.28], "top": 0.75}


def h_jam(h, j):
    b = cyl((0, 0, -0.05), 1.0, 0.34, "z", 0.12)
    h.add(C1, LOGAM, S(b, cyl((0, 0, 0.4), 0.84, 0.3, "z", 0.05), 0.03), 50)
    face = cyl((0, 0, 0.02), 0.86, 0.12, "z", 0.03)
    h.add(CREAM, VINIL, S(face, I(ell((0, -0.32, 0.16), (0.5, 0.3, 0.25)), half(lambda p: p[:, 1] + 0.32 - 0.35 * p[:, 0] ** 2 + 0.02)), 0.03), 44)
    h.add(MOUTH, VINIL, ell((0, -0.42, 0.02), (0.44, 0.24, 0.1)), 22)
    h.add(TEETH, VINIL, U(0, *[box((x, -0.36 + x * x * 0.35, 0.12), (0.052, 0.075, 0.03), 0.02).rot("z", x * 25, (x, -0.35, 0)) for x in np.linspace(-0.32, 0.32, 6)]), 56)
    h.add(BLACK, VINIL, U(0, *[box((0, 0.74, 0.15), (0.035 if k % 3 else 0.05, 0.05 if k % 3 else 0.09, 0.02), 0.01).rot("z", k * 30) for k in range(12)]), 80, 0.4)
    h.add(BLACK, VINIL, U(0, cap((0, 0, 0.2), (-0.3, 0.42, 0.2), 0.035, 0.012), cap((0, 0, 0.2), (0.62, 0.22, 0.2), 0.03, 0.01), cyl((0, 0, 0.2), 0.07, 0.04, "z")), 60)
    for s in (-1, 1):
        h.add(C2, LOGAM, I(ell((s * 0.62, 1.02, -0.05), (0.42, 0.38, 0.42)), half(lambda p, s=s: 0.86 - p[:, 1] - s * p[:, 0] * -0.0)).rot("z", -s * 32, (s * 0.62, 0.9, 0)), 32)
    h.add(METAL, LOGAM, U(0, cap((0, 0.9, -0.05), (0, 1.35, -0.05), 0.04), ell((0.06, 1.38, -0.05), (0.15, 0.09, 0.09)), tor((0, 1.2, -0.05), 0.42, 0.035, "z")), 50)
    return {"eye": [0.34, 0.24, 0.16, 0.2], "top": 0.95}


def h_lampu(h, j):
    bulb = U(0.25, ell((0, -0.12, 0), (0.74, 0.74, 0.72)), cyl((0, -0.85, 0), 0.36, 0.2))
    split(h, j, bulb, -0.38, 0.36, CREAM, VINIL, 0.1, n=8, tsize=0.12, arc=56, res=44)
    h.add(METAL, LOGAM, U(0, *[tor((0, -0.86 - i * 0.1, 0), 0.36, 0.05) for i in range(3)]), 44)
    sh = S(cyl((0, 0.62, 0), 1.2, 0.52, "y", 0.04, 0.62), cyl((0, 0.55, 0), 1.13, 0.54, "y", 0.04, 0.55), 0.02).rot("z", -9, (0, 0.6, 0)).rot("x", -6, (0, 0.6, 0))
    h.add(C1, KAIN, sh, 60, 0.3)
    h.add(C2, KAIN, U(0, tor((0, 0.12, 0), 1.18, 0.05), tor((0, 1.12, 0), 0.62, 0.045)).rot("z", -9, (0, 0.6, 0)).rot("x", -6, (0, 0.6, 0)), 60, 0.25)
    h.add(C2, KAIN, U(0, *[cap((np.sin(a) * 1.18, 0.08, np.cos(a) * 1.18), (np.sin(a) * 1.2, -0.13, np.cos(a) * 1.2), 0.035, 0.05) for a in np.linspace(0, 2 * np.pi, 19)[:-1]]).rot("z", -9, (0, 0.6, 0)).rot("x", -6, (0, 0.6, 0)), 80, 0.4)
    h.add(METAL, LOGAM, U(0, tube([(0.55, 0.0, 0.5), (0.62, -0.5, 0.52), (0.6, -0.9, 0.5)], 0.024, 6), ell((0.6, -0.95, 0.5), 0.05)), 40)
    return {"eye": [0.3, 0.02, 0.68, 0.18], "top": 1.1}


def h_boneka(h, j):
    sk = U(0.25, ell((0, 0.16, 0), (0.84, 0.86, 0.76)), ell((0, -0.36, 0.1), (0.68, 0.5, 0.62)))
    lubang = ell((0.62, 0.62, 0.42), (0.27, 0.25, 0.3)).warp(0.09, 13)
    m = box((0, -0.62, 0.6), (0.24, 0.3, 0.5), 0.03)
    h.add(CREAM, VINIL, S(S(sk, m, 0.02), lubang, 0.01), 54)
    h.add(BLACK, VINIL, I(sk.grow(-0.09), U(0, ell((0.55, 0.55, 0.35), 0.4), box((0, -0.55, 0.4), (0.3, 0.32, 0.3)))), 26)
    j.add(CREAM, VINIL, I(sk.grow(0.006), box((0, -0.66, 0.6), (0.215, 0.25, 0.5), 0.02)), 26)
    h.add(BLUSH, VINIL, U(0.03, both(lambda s: ell((s * 0.08, -0.31, 0.73), (0.1, 0.05, 0.05)))), 22)
    j.add(BLUSH, VINIL, ell((0, -0.47, 0.72), (0.13, 0.05, 0.05)), 18)
    h.add(BLUSH, VINIL, I(sk.grow(0.008), both(lambda s: ell((s * 0.5, -0.22, 0.6), (0.17, 0.15, 0.3)))), 30)
    rb = S(U(0.12, ell((0, 0.3, -0.12), (0.98, 0.86, 0.86)), both(lambda s: ell((s * 0.82, -0.3, -0.05), (0.3, 0.66, 0.5)))), U(0.1, ell((0, -0.25, 0.75), (0.68, 0.78, 0.66)), lubang.grow(0.05)), 0.06)
    lines = F(lambda p: rb(p) + 0.014 * np.sin(np.arctan2(p[:, 0], p[:, 1] + 1.4) * 60), rb.lo, rb.hi)
    h.add(C1, KAIN, lines, 60, 0.35)
    h.add(C2, KAIN, U(0.03, both(lambda s: cap((-0.5, 1.02, 0.25), (-0.5 + s * 0.34, 1.1 + s * 0.08, 0.2), 0.05, 0.19)), ell((-0.5, 1.02, 0.28), 0.1)), 34)
    retak = [snap(sk, q)[0] for q in ([(0.45, 0.42, 0.75), (0.34, 0.33, 0.8), (0.4, 0.2, 0.8), (0.52, 0.12, 0.7)], [(0.4, 0.62, 0.66), (0.15, 0.68, 0.68), (0.06, 0.56, 0.75), (-0.08, 0.6, 0.7)])]
    h.add(BLACK, VINIL, U(0, *[tube(q, [0.028, 0.02, 0.018, 0.008], 6) for q in retak]), 50)
    return {"eye": [0.32, 0.08, 0.7, 0.2], "top": 1.05}


def h_gajah(h, j):
    sk = U(0.3, both(lambda s: ell((s * 0.26, 0.3, -0.05), (0.62, 0.66, 0.7))), ell((0, -0.2, 0.05), (0.74, 0.62, 0.7)))
    tr = tube([(0, -0.02, 0.6), (0, -0.25, 1.02), (0.03, -0.75, 1.12), (0.1, -1.2, 1.0), (0.3, -1.45, 1.05), (0.5, -1.35, 1.2)], [0.33, 0.28, 0.22, 0.17, 0.14, 0.15], 18)
    trr = F(lambda p: tr(p) + 0.014 * np.sin(p[:, 1] * 32), tr.lo, tr.hi)
    h.add(C1, KAIN, U(0.25, sk, trr), 72, 0.3)
    h.add(BLUSH, VINIL, ell((0.55, -1.34, 1.24), (0.09, 0.09, 0.07)), 16)
    for s in (-1, 1):
        e = I(U(0.2, ell((s * 1.18, 0.3, -0.15), (0.66, 0.72, 0.5)), ell((s * 1.0, -0.2, -0.15), (0.42, 0.55, 0.5))), half(lambda p, s=s: np.abs(p[:, 2] + 0.18 + 0.14 * np.sin(p[:, 0] * 4)) - 0.07), 0.06)
        if s < 0:
            e = S(e, cap((-1.95, 0.5, -0.2), (-1.4, 0.25, -0.2), 0.13, 0.02), 0.03)
        h.add(C1, KAIN, e.rot("y", s * 24, (s * 0.7, 0, 0)), 40)
        h.add(C2, KAIN, I(e.grow(-0.02), ell((s * 1.14, 0.18, 0.0), (0.45, 0.55, 0.2))).rot("y", s * 24, (s * 0.7, 0, 0)).rot("x", -2), 30) if False else None
    h.add(TEETH, VINIL, U(0, tube([(-0.4, -0.4, 0.62), (-0.46, -0.72, 0.95), (-0.4, -0.72, 1.3)], [0.12, 0.1, 0.03], 8), tube([(0.4, -0.4, 0.62), (0.45, -0.62, 0.86)], [0.12, 0.1], 4)), 44)
    j.add(C1D, KAIN, ell((0, -0.68, 0.42), (0.36, 0.17, 0.34)), 24)
    stitches(h, sk, [(0, 0.86, 0.1), (0, 0.75, 0.45), (0, 0.4, 0.62)], 7)
    return {"eye": [0.44, 0.3, 0.62, 0.25], "top": 0.95}


def h_tengkorak(h, j):
    sk = U(0.25, ell((0, 0.26, -0.08), (0.86, 0.8, 0.86)), ell((0, -0.2, 0.3), (0.62, 0.42, 0.5)), both(lambda s: ell((s * 0.55, -0.08, 0.36), (0.24, 0.17, 0.3))))
    sk = S(sk, both(lambda s: ell((s * 0.34, 0.14, 0.78), (0.27, 0.25, 0.3)).rot("z", s * 14, (s * .34, .14, 0))), 0.08)
    sk = S(sk, U(0.03, both(lambda s: cap((s * 0.03, 0.0, 0.85), (s * 0.09, -0.16, 0.8), 0.05, 0.075))), 0.04)
    h.add(CREAM, VINIL, sk, 58, 0.4)
    h.add(BLACK, VINIL, both(lambda s: ell((s * 0.33, 0.14, 0.5), (0.26, 0.23, 0.14))), 26)
    rim = [(x, 0.72 - x * x * 0.75) for x in np.linspace(-0.42, 0.42, 8)]
    h.add(TEETH, VINIL, U(0, *[box((x, -0.56, z), (0.05, 0.12, 0.05), 0.03).rot("z", np.sin(x * 40) * 6, (x, -.5, z)) for x, z in rim if abs(x - 0.18) > 0.05]), 66)
    j.add(TEETH, VINIL, U(0, *[box((x, -0.68, z - 0.02), (0.045, 0.1, 0.05), 0.03) for x, z in rim if abs(x + 0.3) > 0.05]), 66)
    j.add(CREAM, VINIL, U(0.1, tube([(-0.6, -0.25, 0.0), (-0.54, -0.72, 0.25), (0, -0.88, 0.66), (0.54, -0.72, 0.25), (0.6, -0.25, 0.0)], [0.09, 0.14, 0.17, 0.14, 0.09], 16)), 46)
    h.add(C1, KAIN, S(U(0.05, ell((0, 0.36, -0.1), (0.92, 0.82, 0.92))), half(lambda p: p[:, 1] - 0.62 - 0.12 * np.sin(p[:, 0] * 9) - 0.2 * p[:, 0]), 0.03), 46)
    return {"eye": [0.34, 0.14, 0.62, 0.15], "top": 1.1, "hollow": 1}


HEADS = {k[2:]: f for k, f in list(globals().items()) if k.startswith("h_")}


# ---------------- badan (satuan 0.1 tinggi; y=0 pinggul) ----------------
BS = 0.1


def b_tong(b):
    f = S(cyl((0, 1.45, 0), 1.25, 1.45, "y", 0.35, 1.05), ell((0, 3.0, 0), (0.6, 0.3, 0.6)), 0.1)
    slat = F(lambda p: f(p) + 0.035 * (np.abs(np.sin(np.arctan2(p[:, 0], p[:, 2]) * 7)) < 0.12), f.lo, f.hi)
    b.add(C1, KAIN, slat, 56, 0.4)
    b.add(C2, LOGAM, U(0, tor((0, 0.55, 0), 1.24, 0.09), tor((0, 2.3, 0), 1.13, 0.09)), 70, 0.25)
    b.add(ACC, KAIN, I(f.grow(0.05), box((0.25, 1.45, 1.1), (0.42, 0.42, 0.6), 0.05).rot("z", 12, (0.25, 1.45, 0))), 28)
    stitches(b, f.grow(0.05), [(-0.12, 1.95, 1.2), (0.75, 1.75, 1.0)], 6, 0.09)
    return [1.12, 2.45, 0.62, 2.85]


def b_pir(b):
    f = U(0.7, ell((0, 0.9, 0), (1.4, 1.15, 1.2)), ell((0, 2.2, 0), (0.92, 0.95, 0.8)))
    b.add(C1, KAIN, f, 44)
    b.add(C2, KAIN, I(f.grow(0.05), ell((0, 1.05, 1.1), (0.95, 1.15, 1.0))), 38)
    stitches(b, f.grow(0.05), [(0, 2.05, 1), (0, 1.2, 1.3), (0, 0.2, 1.2)], 9, 0.09)
    b.add(C1, KAIN, ell((0, 0.7, -1.25), 0.38), 20)
    return [0.9, 2.45, 0.68, 2.95]


def b_kotak(b):
    f = box((0, 1.45, 0), (1.25, 1.4, 0.85), 0.32)
    b.add(C1, VINIL, S(f, box((0, 1.75, 1.0), (0.85, 0.62, 0.3), 0.12), 0.06), 48)
    b.add(CREAM, VINIL, box((0, 1.75, 0.66), (0.8, 0.57, 0.12), 0.06), 24)
    b.add(BLACK, VINIL, U(0, *[box((0, 1.4 + i * 0.17, 0.79), (0.62, 0.035, 0.03), 0.02) for i in range(5)]), 50)
    b.add(ACC, VINIL, U(0, *[cyl((-0.55 + i * 0.55, 0.62, 0.88), 0.17, 0.1, "z", 0.05) for i in range(3)]), 44)
    b.add(C2, VINIL, U(0, box((0, 0.12, 0), (1.3, 0.13, 0.9), 0.08), box((0, 2.75, 0), (0.7, 0.13, 0.6), 0.1)), 50)
    return [1.22, 2.3, 0.62, 2.85]


def b_ramping(b):
    f = U(0.5, ell((0, 2.75, 0), (0.72, 0.72, 0.5)), cap((0, 0.4, 0), (0, 2.6, 0), 0.42, 0.4), ell((0, 0.25, 0), (0.62, 0.42, 0.5)))
    b.add(C1, KAIN, f, 50)
    b.add(C2, KAIN, I(f.grow(0.04), half(lambda p: np.abs(((p[:, 1] + 0.2) % 0.62) - 0.31) - 0.13)), 60, 0.4)
    b.add(ACC, VINIL, U(0, *[ell((0, y, 0.5), (0.11, 0.11, 0.09)) for y in (1.0, 1.6, 2.2)]), 44)
    return [0.72, 2.95, 0.38, 3.35]


def b_pegas(b):
    t = U(0.3, ell((0, 2.45, 0), (1.0, 0.62, 0.75)))
    w = U(0.3, ell((0, 0.35, 0), (1.0, 0.55, 0.78)))
    b.add(C1, KAIN, S(t, ell((0, 1.8, 0), (0.75, 0.3, 0.6)), 0.08), 36)
    b.add(C1, KAIN, S(w, ell((0, 0.95, 0), (0.75, 0.3, 0.6)), 0.08), 36)
    a = np.linspace(0, 2 * np.pi * 5, 90)
    q = np.stack([0.62 * np.cos(a) + 0.06 * np.sin(a / 5), 0.6 + a / a[-1] * 1.5, 0.52 * np.sin(a)], 1)
    b.add(METAL, LOGAM, U(0, *[cap(q[i], q[i + 1], 0.055) for i in range(89)]), 64, 0.3)
    b.add(C2, KAIN, U(0, I(t.grow(0.04), ell((0, 2.5, 0.8), (0.5, 0.42, 0.6)))), 26)
    return [0.95, 2.5, 0.55, 2.98]


def b_bola(b):
    f = ell((0, 1.4, 0), (1.62, 1.45, 1.45)).warp(0.03, 2.4)
    b.add(C1, KAIN, f, 44)
    b.add(C2, KAIN, I(f.grow(0.05), half(lambda p: np.abs(np.sin(np.arctan2(p[:, 0], p[:, 2]) * 3 + 1.57)) - 0.42)), 56, 0.35)
    b.add(ACC, KAIN, U(0.08, *[ell((np.sin(a) * 0.72, 2.75, np.cos(a) * 0.72), (0.3, 0.13, 0.3)) for a in np.linspace(0, 2 * np.pi, 11)[:-1]]), 50)
    return [1.42, 2.1, 0.75, 2.8]


def b_kodok_monyet(b):
    f = U(0.6, ell((0, 0.95, 0), (1.22, 1.1, 1.0)), ell((0, 2.2, 0), (0.95, 0.85, 0.74)))
    b.add(C1, KAIN, f, 40)
    bib = lambda p: np.maximum(p[:, 1] - 1.35, 0) - np.where((np.abs(p[:, 0]) < 0.62) & (p[:, 2] > 0) & (p[:, 1] < 2.25), 9, 0)
    b.add(ACC, KAIN, I(f.grow(0.07), half(lambda p: np.minimum(p[:, 1] - 1.3, np.maximum(np.maximum(np.abs(p[:, 0]) - 0.62, p[:, 1] - 2.2), -p[:, 2])))), 54, 0.4)
    b.add(ACC, KAIN, I(f.grow(0.075), U(0, cap((-0.5, 2.1, 1), (-0.62, 3.1, 0), 0.13), cap((0.5, 2.1, 1), (0.66, 2.75, 0.7), 0.13), both(lambda s: cap((s * 0.62, 3.0, 0), (s * 0.45, 1.3, -1.1), 0.13)))), 54, 0.4)
    b.add(METAL, LOGAM, both(lambda s: snapcyl(f.grow(0.09), (s * 0.48, 2.05, 0.9), 0.13)), 40)
    b.add(ACC, KAIN, I(f.grow(0.12), box((0, 1.65, 1), (0.36, 0.28, 0.7), 0.06)), 26)
    stitches(b, f.grow(0.12), [(-0.34, 1.4, 1), (0.34, 1.4, 1)], 7, 0.05, TEETH)
    return [0.98, 2.4, 0.62, 2.88]


def snapcyl(f, p, r):
    q, _ = snap(f, p)
    return ell(q[0], (r, r, 0.07))


def b_gaun(b):
    a = lambda p: np.arctan2(p[:, 0], p[:, 2])
    sk0 = cyl((0, 0.55, 0), 1.75, 1.35, "y", 0.1, 0.55)
    rok = F(lambda p: sk0(p) + 0.09 * np.sin(a(p) * 9) * np.clip((1.9 - p[:, 1]) / 2.5, 0, 1), sk0.lo - 0.1, sk0.hi + 0.1)
    b.add(C1, KAIN, S(rok, ell((0, -0.85, 0), (1.5, 0.5, 1.5)), 0.05), 60, 0.35)
    b.add(C1, KAIN, U(0.3, ell((0, 2.2, 0), (0.78, 0.8, 0.6)), both(lambda s: ell((s * 0.72, 2.55, 0), (0.42, 0.38, 0.4)))), 36)
    b.add(C2, KAIN, F(lambda p: tor((0, -0.72, 0), 1.72, 0.12)(p) + 0.09 * np.sin(a(p) * 9), V(-2, -1, -2), V(2, -0.4, 2)), 64, 0.3)
    b.add(C2, KAIN, U(0.05, tor((0, 1.72, 0), 0.62, 0.11), both(lambda s: cap((0, 1.72, -0.7), (s * 0.6, 1.95, -0.85), 0.08, 0.22))), 44)
    b.add(TEETH, KAIN, U(0.06, *[ell((np.sin(q) * 0.5, 2.85, np.cos(q) * 0.42), (0.24, 0.1, 0.22)) for q in np.linspace(0, 2 * np.pi, 9)[:-1]]), 44)
    return [0.95, 2.5, 0.5, 2.98]


BODIES = {k[2:]: f for k, f in list(globals().items()) if k.startswith("b_")}


# ---------------- tangan & kaki (satuan 0.1; bahu/pinggul di nol, sisi +x) ----------------
def hand(a, c, d=(0.12, -1, 0.1), r=0.34, slot=CREAM, kind=KAIN, claw=False):
    """Sarung tangan kartun: telapak, tiga jari gemuk, jempol ke depan."""
    c, d = np.array(c, float), np.array(d, float)
    d /= np.linalg.norm(d)
    s = V(0, 0, 1)
    pl = c + d * r * 0.8
    fs = [ell(pl, (r * 0.72, r * 0.95, r * 1.0))]
    for i, z in enumerate((-0.62, 0.0, 0.62)):
        k = pl + d * r * 0.55 + s * z * r
        L = r * (1.05 if i == 1 else 0.88)
        fs.append(tube([k, k + d * L * 0.6 + s * z * 0.14, k + d * L * 1.05 + s * z * 0.18 + V(-0.13, 0, 0)], [r * 0.34, r * 0.34, r * 0.3], 5))
    th = pl + s * r * 0.75
    fs.append(tube([th, th + s * r * 0.65 + d * r * 0.1 + V(-0.08, 0, 0), th + s * r * 0.85 + d * r * 0.6 + V(-0.16, 0, 0)], [r * 0.33, r * 0.32, r * 0.27], 5))
    a.add(slot, kind, U(0.1, *fs), 40, 0.4)
    a.add(slot, kind, tor(c + d * 0.02, r * 0.62, r * 0.2), 22)
    if claw:
        tips = [pl + d * r * 1.75 + s * z * r * 1.05 + V(-0.13, 0, 0) for z in (-0.72, 0, 0.72)]
        a.add(BLACK, VINIL, U(0, *[cap(q - d * 0.05, q + d * 0.42 + V(-0.12, 0, 0), 0.085, 0.015) for q in tips]), 40)


def shoe(l, c, r=0.5, slot=ACC, kind=VINIL):
    x, y, z = c
    f = U(0.2, ell((x, y + r * 0.5, z - 0.05), (r * 0.72, r * 0.7, r * 0.8)), ell((x + 0.04, y + r * 0.42, z + r * 1.0), (r * 0.86, r * 0.56, r * 0.92)))
    l.add(slot, kind, I(f, half(lambda p: y + 0.08 - p[:, 1])), 34)
    l.add(TEETH, VINIL, I(f.grow(0.05), half(lambda p: np.abs(p[:, 1] - y - 0.07) - 0.07)), 34)


def paw(l, c, r=0.5, slot=C1):
    x, y, z = c
    l.add(slot, KAIN, I(U(0.2, ell((x, y + r * 0.45, z + 0.25), (r * 0.85, r * 0.55, r * 1.25))), half(lambda p: y - p[:, 1])), 34)
    l.add(CREAM, KAIN, U(0, *[ell((x + (i - 1) * r * 0.5, y + r * 0.32, z + 0.25 + r * (1.12 - abs(i - 1) * 0.16)), (r * 0.23, r * 0.24, r * 0.22)) for i in range(3)]), 36)


def coil(a, b, R, r, n):
    a, b = np.array(a, float), np.array(b, float)
    t = np.linspace(0, 1, n * 11)
    q = a + t[:, None] * (b - a) + np.stack([R * np.cos(t * n * 2 * np.pi), 0 * t, R * np.sin(t * n * 2 * np.pi)], 1)
    return U(0, *[cap(q[i], q[i + 1], r) for i in range(len(q) - 1)])


def arm(k, a):
    if k == "pipa":
        a.add(C1, KAIN, U(0.2, tube([(0, 0, 0), (0.42, -0.9, -0.05), (0.52, -1.9, 0.12)], [0.4, 0.36, 0.42]), tor((0.52, -1.95, 0.12), 0.32, 0.12)).warp(0.02, 6), 46)
        hand(a, (0.53, -2.0, 0.14), (0.06, -1, 0.15), 0.36)
    elif k == "pegas":
        a.add(C1, KAIN, ell((0.05, -0.1, 0), (0.42, 0.42, 0.4)), 24)
        a.add(METAL, LOGAM, coil((0.15, -0.35, 0), (0.55, -2.3, 0.1), 0.23, 0.05, 8), 60, 0.3)
        hand(a, (0.56, -2.25, 0.1), (0.1, -1, 0.1), 0.42)
    elif k == "ruas":
        a.add(C1, VINIL, U(0, ell((0.02, 0, 0), 0.34), cap((0.12, -0.3, 0), (0.42, -1.1, -0.05), 0.25, 0.31)), 36)
        a.add(C1, VINIL, cap((0.48, -1.55, 0), (0.55, -2.15, 0.15), 0.32, 0.24), 28)
        a.add(METAL, LOGAM, cyl((0.46, -1.33, -0.03), 0.17, 0.34, "x"), 24)
        hand(a, (0.57, -2.3, 0.18), (0.05, -1, 0.2), 0.33, C2, VINIL)
    elif k == "cakar":
        a.add(C1, KAIN, tube([(0, 0, 0), (0.55, -0.9, -0.15), (0.6, -2.1, 0.2)], [0.34, 0.22, 0.2]), 44)
        hand(a, (0.62, -2.15, 0.22), (0.02, -1, 0.25), 0.4, C1, KAIN, True)
    elif k == "buntet":
        f = tube([(0, 0, 0), (0.5, -0.55, 0.05), (0.85, -1.25, 0.15)], [0.42, 0.4, 0.44])
        a.add(C1, KAIN, f, 34)
        a.add(CREAM, KAIN, I(f.grow(0.04), ell((0.6, -1.35, 0.45), (0.28, 0.28, 0.35))), 22)
        stitches(a, f, [(0.35, -0.3, 0.4), (0.7, -0.75, 0.45)], 5, 0.09)
    elif k == "laba":
        a.add(C1, KAIN, tube([(0, 0, 0), (0.85, -0.7, -0.35), (0.95, -2.2, -0.1), (0.75, -3.5, 0.35)], [0.3, 0.18, 0.15, 0.17], 18), 60)
        hand(a, (0.75, -3.5, 0.36), (-0.05, -1, 0.25), 0.44, C1, KAIN, True)
    else:  # palu: lengan bawah raksasa
        a.add(C1, KAIN, U(0.25, tube([(0, 0, 0), (0.4, -0.75, 0)], [0.32, 0.2]), ell((0.6, -1.6, 0.1), (0.62, 0.9, 0.62))), 40)
        a.add(ACC, KAIN, tor((0.62, -2.25, 0.12), 0.42, 0.16), 26)
        hand(a, (0.62, -2.25, 0.14), (0.02, -1, 0.1), 0.58)


def leg(k, l):
    """Mengembalikan panjang kaki."""
    if k == "pipa":
        l.add(C1, KAIN, U(0.2, tube([(0, 0.2, 0), (0.08, -0.9, 0), (0.1, -1.75, 0)], [0.5, 0.44, 0.48]), tor((0.1, -1.75, 0), 0.38, 0.13)).warp(0.02, 6), 40)
        shoe(l, (0.12, -2.35, 0.1), 0.6)
        return 2.35
    if k == "pegas":
        l.add(METAL, LOGAM, coil((0, 0.1, 0), (0.1, -1.95, 0), 0.26, 0.055, 7), 56, 0.3)
        shoe(l, (0.12, -2.45, 0.05), 0.62)
        return 2.45
    if k == "ruas":
        l.add(C1, VINIL, cap((0, 0.1, 0), (0.05, -0.85, 0.05), 0.36, 0.33), 30)
        l.add(C1, VINIL, cap((0.07, -1.35, 0.03), (0.08, -1.95, 0), 0.34, 0.27), 26)
        l.add(METAL, LOGAM, cyl((0.06, -1.1, 0.04), 0.18, 0.36, "x"), 22)
        paw(l, (0.1, -2.4, 0), 0.52)
        return 2.4
    if k == "cakar":
        l.add(C1, KAIN, tube([(0, 0.15, 0), (0.18, -0.8, 0.28), (0.12, -1.7, -0.22), (0.12, -2.3, 0)], [0.46, 0.36, 0.2, 0.22]), 44)
        paw(l, (0.13, -2.55, 0), 0.5)
        l.add(BLACK, VINIL, U(0, *[cap((0.13 + (i - 1) * 0.25, -2.4, 0.82), (0.13 + (i - 1) * 0.28, -2.5, 1.12), 0.075, 0.015) for i in range(3)]), 34)
        return 2.55
    if k == "buntet":
        l.add(C1, KAIN, cap((0, 0.2, 0), (0.08, -0.85, 0), 0.56, 0.52), 30)
        paw(l, (0.1, -1.4, 0), 0.62)
        return 1.4
    if k == "laba":
        l.add(C1, KAIN, tube([(0, 0.1, 0), (0.55, -0.9, 0.2), (0.35, -2.3, -0.15), (0.3, -3.1, 0)], [0.34, 0.19, 0.16, 0.2], 16), 54)
        paw(l, (0.32, -3.4, 0), 0.48)
        return 3.4
    l.add(C1, KAIN, U(0.25, tube([(0, 0.1, 0), (0.05, -0.8, 0)], [0.36, 0.24]), ell((0.08, -1.4, 0), (0.5, 0.62, 0.5))), 36)
    shoe(l, (0.12, -2.3, 0.1), 0.78)
    return 2.3


# ---------------- mata (satuan jari-jari = 1, menghadap +Z) ----------------
def eyes():
    out = {}
    p = Part(1)  # kancing dijahit
    d = S(cyl((0, 0, 0.12), 1.0, 0.2, "z", 0.12), cyl((0, 0, 0.42), 0.7, 0.16, "z", 0.08), 0.06)
    p.add(BLACK, VINIL, d, 30)
    p.add(TEETH, KAIN, U(0, cap((-0.28, -0.28, 0.3), (0.28, 0.28, 0.3), 0.08), cap((-0.28, 0.28, 0.32), (0.28, -0.28, 0.32), 0.08)), 26)
    out["kancing"] = p
    p = Part(1)  # mata mainan dengan kelopak berat
    ball = ell((0, 0, 0.1), (1, 1, 0.75))
    p.add(WHITE, VINIL, ball, 26)
    p.add(BLACK, VINIL, I(ball.grow(0.035), ell((-0.05, -0.18, 0.85), (0.5, 0.5, 0.6))), 22)
    p.add(GLOW, NYALA, I(ball.grow(0.06), ell((0.14, 0.04, 0.85), (0.13, 0.13, 0.5))), 14)
    p.add(C1D, KAIN, I(ball.grow(0.14), half(lambda q: 0.18 + 0.2 * q[:, 0] - q[:, 1])), 28)
    out["mainan"] = p
    p = Part(1)  # rongga gelap dengan titik cahaya
    p.add(BLACK, VINIL, S(ell((0, 0, 0), (1.02, 1.08, 0.4)), ell((0, 0, 0.5), (0.8, 0.86, 0.45)), 0.08), 28)
    p.add(GLOW, NYALA, ell((0, 0.05, 0.14), 0.17), 14)
    p.add(C1D, KAIN, S(tor((0, 0, 0.05), 1.05, 0.13, "z"), ell((0, 0, 0.3), 0.7)), 34)
    out["rongga"] = p
    p = Part(1)  # melotot: putih besar, pupil sekecil jarum
    ball = ell((0, 0, 0.15), (1.12, 1.18, 0.85))
    p.add(WHITE, VINIL, ball, 28)
    p.add(GLOW, VINIL, I(ball.grow(0.03), ell((0, 0, 0.98), (0.4, 0.4, 0.4))), 20)
    p.add(BLACK, VINIL, I(ball.grow(0.055), ell((0, 0, 0.98), (0.17, 0.17, 0.4))), 16)
    p.add(BLACK, VINIL, tor((0, 0, 0.0), 1.13, 0.11, "z"), 34)
    out["melotot"] = p
    return out


# ---------------- aksesori: kepala (h) atau punggung/dada (b) ----------------
def accessories():
    o = {}

    def H(n):
        o["h_" + n] = Part(HS)
        return o["h_" + n]

    def B(n):
        o["b_" + n] = Part(BS)
        return o["b_" + n]
    p = H("helm")  # y=0 adalah puncak kepala
    d = S(ell((0, -0.25, 0), (0.92, 0.72, 0.98)), half(lambda q: q[:, 1] + 0.22), 0.03)
    p.add(ACC, VINIL, U(0.05, d, cyl((0, -0.22, 0.12), 1.05, 0.05, "y", 0.04), *[cap((x, 0.2, 0.62), (x, 0.3, -0.5), 0.08) for x in (-0.25, 0, 0.25)]), 46)
    p = H("topi_pesta")
    c = cyl((0.12, 0.5, 0), 0.5, 0.68, "y", 0.03, 0.03).rot("z", -14, (0.1, 0, 0))
    p.add(ACC, KAIN, c, 36)
    p.add(C2, KAIN, I(c.grow(0.02), half(lambda q: np.abs(((q[:, 1] + q[:, 0] * 0.9) % 0.4) - 0.2) - 0.08)), 48)
    p.add(TEETH, KAIN, ell((0.27, 1.18, 0), 0.17).warp(0.04, 22), 24)
    p = H("peci")
    p.add(BLACK, KAIN, cyl((0, 0.02, -0.02), 0.7, 0.32, "y", 0.07, 0.62).rot("x", 6).rot("z", 5), 34)
    p = B("dasi")  # di leher, y=0 titik leher
    p.add(ACC, KAIN, U(0.05, *[I(cap((0, -0.12, 0.75), (s * 0.62, -0.1, 0.72), 0.06, 0.34), half(lambda q: np.abs(q[:, 2] - 0.74) - 0.13), 0.08) for s in (-1, 1)], ell((0, -0.12, 0.8), 0.17)), 40)
    p = B("syal")
    p.add(ACC, KAIN, U(0.1, tor((0, -0.05, 0), 0.72, 0.27), tube([(0.35, -0.1, 0.72), (0.5, -0.8, 1.05), (0.42, -1.6, 1.25)], [0.24, 0.23, 0.27])).warp(0.03, 7), 46)
    p = B("kunci_putar")
    p.add(ACC, LOGAM, U(0.06, cap((0, -1.3, -0.7), (0, -1.3, -1.9), 0.12), both(lambda s: tor((s * 0.42, -1.3, -2.0), 0.34, 0.13, "z")), ell((0, -1.3, -1.95), 0.2)), 48)
    p = B("balon")
    p.add(METAL, KAIN, tube([(1.6, -2.3, 0.2), (1.9, 0, 0), (1.7, 2.6, 0)], 0.025, 8), 60)
    p.add(ACC, VINIL, U(0.1, ell((1.7, 3.7, 0), (0.95, 1.12, 0.95)), cap((1.7, 2.75, 0), (1.7, 2.5, 0), 0.06, 0.14)), 34)
    p = B("sayap")
    for s in (-1, 1):
        w = U(0.1, *[tube([(s * 0.3, -0.7 - i * 0.2, -0.75), (s * (1.3 + 0.2 * (2 - i)), 0.3 - i * 0.55, -1.1), (s * (2.1 - i * 0.35), -0.1 - i * 0.75, -1.2)], [0.2, 0.24, 0.1], 7) for i in range(4)])
        p.add(CREAM, KAIN, w, 44)
    p = B("cerobong")
    p.add(METAL, LOGAM, U(0, *[S(cyl((s * 0.5, 0.0 + s * 0.2, -1.0), 0.27, 1.1), cyl((s * 0.5, 1.2 + s * 0.2, -1.0), 0.17, 0.4), 0.03) for s in (-1, 1)]), 50)
    p.add(BLUSH, LOGAM, U(0, *[tor((s * 0.5, 0.85 + s * 0.2, -1.0), 0.27, 0.08) for s in (-1, 1)]), 44)
    p = H("tanduk")
    p.add(TEETH, VINIL, U(0, tube([(-0.5, -0.25, 0), (-0.78, 0.1, 0.02), (-0.7, 0.55, 0.08)], [0.2, 0.16, 0.03], 8), tube([(0.5, -0.25, 0), (0.78, 0.08, 0.02), (0.82, 0.25, 0.05)], [0.2, 0.16, 0.12], 6)), 48)
    p = H("antena")
    p.add(METAL, LOGAM, both(lambda s: tube([(s * 0.2, -0.15, 0), (s * 0.3, 0.45, 0.05), (s * 0.62, 0.75, 0.2)], 0.035, 8)), 56)
    p.add(ACC, VINIL, both(lambda s: ell((s * 0.64, 0.78, 0.21), 0.14)), 40)
    p = B("ransel")
    p.add(ACC, KAIN, U(0.1, box((0, -1.4, -1.15), (0.85, 1.0, 0.45), 0.28)), 32)
    p.add(C2, KAIN, U(0, box((0, -1.8, -1.6), (0.6, 0.42, 0.2), 0.12), box((0, -0.75, -1.25), (0.88, 0.32, 0.5), 0.2)), 34)
    p = B("celemek")
    p.add(TEETH, KAIN, I(cyl((0, -1.7, 0), 1.45, 1.1, "y", 0.05, 1.15), I(half(lambda q: 1.25 - np.linalg.norm(q[:, [0, 2]], axis=1) - 0.05 * q[:, 1] - 0.0), half(lambda q: np.maximum(np.abs(q[:, 0]) - 0.8, -q[:, 2])), 0.03)), 46)
    p = B("rantai")
    a = np.linspace(0, 2 * np.pi, 21)[:-1]
    ln = [tor((np.cos(t) * 1.15, -1.0 + np.cos(t) * 0.9, np.sin(t) * 1.12), 0.16, 0.05, "xyz"[1 + i % 2]) for i, t in enumerate(a)]
    p.add(METAL, LOGAM, U(0, *ln), 90, 0.25)
    p = B("payung")
    p.add(BLACK, LOGAM, tube([(-1.5, -2.4, 0.3), (-1.5, 0, 0.2), (-1.5, 2.9, 0.1)], 0.05, 6), 60)
    k = S(ell((-1.5, 1.9, 0.1), (1.7, 1.3, 1.7)), U(0, half(lambda q: q[:, 1] - 2.3), ell((-1.5, 1.75, 0.1), (1.66, 1.3, 1.66))), 0.02)
    kk = F(lambda q: k(q) + 0.0, V(-3.3, 2.2, -1.7), V(0.3, 3.3, 1.9))
    p.add(ACC, KAIN, kk, 56, 0.35)
    return o


# ---------------- alat & sarung tangan pemain (satuan 0.1, -Z = depan saat ditulis) ----------------
def viewmodels():
    o = {}

    def fist(p, s, z):
        p.add(CREAM, KAIN, U(0.12, ell((s * 0.12, -0.35, z), (0.42, 0.42, 0.5)), *[tube([(s * 0.42, -0.2 - 0.02 * i, z + 0.36 - i * 0.25), (s * 0.1, 0.12, z + 0.38 - i * 0.25), (-s * 0.3, -0.15, z + 0.36 - i * 0.25)], [0.15, 0.15, 0.13], 6) for i in range(4)]), 46, 0.45)
        p.add(C1, KAIN, U(0.15, tube([(s * 0.15, -0.5, z - 0.35), (s * 0.5, -1.0, z - 1.6), (s * 0.95, -1.6, z - 3.4)], [0.4, 0.52, 0.6], 8), tor((s * 0.17, -0.5, z - 0.4), 0.36, 0.13, "z")).warp(0.03, 5), 46)
    p = o["senter"] = Part(BS)
    p.add(BLACK, VINIL, U(0.03, cyl((0, 0, 0.1), 0.25, 1.3, "z", 0.06), cyl((0, 0, 1.45), 0.27, 0.35, "z", 0.05, 0.46)), 44)
    p.add(ACC, VINIL, U(0, tor((0, 0, 1.78), 0.44, 0.06, "z"), box((0, 0.27, 0.75), (0.08, 0.05, 0.16), 0.03)), 40)
    p.add(GLOW, NYALA, cyl((0, 0, 1.76), 0.38, 0.03, "z", 0.02), 26)
    fist(p, 1, -0.2)
    p = o["grabtool"] = Part(BS)
    p.add(ACC, VINIL, U(0.06, box((0, 0.05, 0.5), (0.32, 0.36, 1.0), 0.14), cap((0, -0.1, -0.1), (0, -0.6, -0.35), 0.22)), 40)
    p.add(METAL, LOGAM, U(0, cyl((0, 0.08, 1.8), 0.2, 0.5, "z"), cyl((0, 0.08, 2.25), 0.25, 0.1, "z")), 40)
    p.add(BLUSH, LOGAM, U(0, *[tor((0, 0.08, 1.5 + i * 0.16), 0.24, 0.07, "z") for i in range(4)]), 40)
    p.add(BLACK, VINIL, cyl((-0.42, 0.05, 0.75), 0.42, 0.14, "x", 0.05), 28)
    p.add(TEETH, VINIL, cyl((0, 0.44, 0.7), 0.2, 0.05, "y", 0.03), 22)
    fist(p, -1, -0.1)
    p = o["capit"] = Part(BS)
    p.add(METAL, LOGAM, U(0, ell((0, 0, 0), 0.24), *[tube([(np.cos(a) * 0.12, np.sin(a) * 0.12, 0.1), (np.cos(a) * 0.5, np.sin(a) * 0.5, 0.45), (np.cos(a) * 0.22, np.sin(a) * 0.22, 1.0)], [0.09, 0.09, 0.04], 6) for a in np.radians([90, 210, 330])]), 44)
    return o


# ---------------- tulis ----------------
def job(name):
    try:
        return _job(name)
    except Exception as e:  # jangan mematikan pekerja Pool
        return name, repr(e), None


def _job(name):
    kind, k = name.split(":")
    out, meta = {}, {}
    if kind == "head":
        h, j = Part(HS), Part(HS)
        meta = HEADS[k](h, j)
        out["head_" + k] = h.build([q[2] for q in j.p])
        if j.p:
            out["jaw_" + k] = j.build([q[2] for q in h.p])
    elif kind == "body":
        b = Part(BS)
        sx, sy, hx, ny = BODIES[k](b)
        meta = {"sx": sx * BS, "sy": sy * BS, "hx": hx * BS, "neck": ny * BS}
        out["body_" + k] = b.build()
    elif kind == "limb":
        a, l = Part(BS), Part(BS)
        arm(k, a)
        meta = {"leg": leg(k, l) * BS}
        for n, m in (("arm_" + k, a.build()), ("leg_" + k, l.build())):
            out[n + "_1"], out[n + "_-1"] = m, mirror(m)
        # model +x berubah menjadi -x setelah diputar 180 derajat
    elif kind == "eye":
        out["eye_" + k] = eyes()[k].build()
    elif kind == "acc":
        out["acc_" + k] = accessories()[k].build()
    else:
        out["vm_" + k] = viewmodels()[k].build()
    return name, out, meta


def main():
    from multiprocessing import Pool
    limbs = ["pipa", "pegas", "ruas", "cakar", "buntet", "laba", "palu"]
    names = [f"head:{k}" for k in HEADS] + [f"body:{k}" for k in BODIES] + [f"limb:{k}" for k in limbs]
    names += [f"eye:{k}" for k in eyes()] + [f"acc:{k}" for k in accessories()] + [f"vm:{k}" for k in viewmodels()]
    if len(sys.argv) > 1:
        names = [n for n in names if any(a in n for a in sys.argv[1:])]
    index, blob, tris = {"mesh": {}, "head": {}, "body": {}, "limb": {}}, bytearray(), 0
    bad = []
    with Pool(2) as pool:
        for name, out, meta in pool.imap(job, names):
            if isinstance(out, str):
                bad.append((name, out))
                print('GAGAL', name, out, flush=True)
                continue
            kind, k = name.split(":")
            if meta:
                index[kind][k] = meta
            for n, (v, nr, c, t) in out.items():
                index["mesh"][n] = [len(blob), len(v), t.size]
                blob += v.astype("<f4").tobytes() + nr.astype("<f4").tobytes() + c.astype("<f4").tobytes() + t.astype("<i4").tobytes()
                tris += len(t)
            print(name, {n: len(m[3]) for n, m in out.items()}, flush=True)
    if bad:
        raise SystemExit(f"{len(bad)} bagian gagal")
    (ROOT / "data/parts.bin").write_bytes(bytes(blob))
    (ROOT / "data/parts.json").write_text(json.dumps(index, default=float), encoding="utf-8")
    print("bagian:", len(index["mesh"]), "segitiga:", tris, "MB: %.1f" % (len(blob) / 1e6))


if __name__ == "__main__":
    main()
