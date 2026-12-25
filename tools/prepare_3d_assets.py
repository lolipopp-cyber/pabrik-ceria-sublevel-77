#!/usr/bin/env python3
"""Ikon, tekstur PBR karat seamless, dan 4 stiker cat UV.
Bila tex_rust_factory.png / uv_clues_sheet.png ada di assets/raw, file itu dipakai;
bila tidak, versi prosedural dibuat sebagai gantinya."""
import math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
RAW, OUT, TEX = ROOT / "assets/raw", ROOT / "assets", ROOT / "assets/textures"
TEX.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(77)
N = 512


def noise(beta, lo=1):
    """Noise spektral: periodik, jadi otomatis seamless."""
    f = np.hypot(np.fft.fftfreq(N)[:, None] * N, np.fft.fftfreq(N)[None, :] * N)
    amp = np.where(f >= lo, 1 / np.maximum(f, 1) ** beta, 0)
    z = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * amp).real
    return (z - z.min()) / (z.max() - z.min())


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def icons():
    im = Image.open(RAW / "icon_raw.png").convert("RGB")
    w, h = im.size
    top = int(h * 0.06)
    sq = im.crop((0, top, w, top + w))
    for s in (1024, 512, 192):
        sq.resize((s, s), Image.LANCZOS).save(OUT / f"icon_{s}.png")
    # Ikon adaptif Android: wajah harus muat di zona aman 66%.
    fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    inner = sq.resize((330, 330), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", (330, 330), 0)
    ImageDraw.Draw(mask).ellipse((8, 8, 322, 322), fill=255)
    inner.putalpha(mask.filter(ImageFilter.GaussianBlur(6)))
    fg.paste(inner, (51, 51), inner)
    fg.save(OUT / "icon_fg.png")
    Image.new("RGB", (432, 432), (18, 22, 20)).save(OUT / "icon_bg.png")


def rust():
    src = RAW / "tex_rust_factory.png"
    if src.exists():
        a = np.asarray(Image.open(src).convert("RGB").resize((N, N), Image.LANCZOS), float) / 255
        w = np.minimum(np.arange(N), np.arange(N)[::-1]) / (N / 2)
        for ax in (0, 1):  # campur tepi dengan versi tergeser
            m = smooth(0, 0.35, w).reshape((-1, 1, 1) if ax == 0 else (1, -1, 1))
            a = a * m + np.roll(a, N // 2, ax) * (1 - m)
        height = a.mean(2)
        rough = np.clip(0.95 - height * 0.4, 0, 1)
    else:
        big, mid, fine = noise(1.7), noise(1.2, 4), noise(0.5, 30)
        r = smooth(0.46, 0.6, big * 0.65 + mid * 0.35)
        y = np.arange(N)[:, None] / N
        streak = np.repeat(noise(1.0)[:1], N, 0) * (0.5 + 0.5 * np.sin(2 * np.pi * (y + mid * 0.2)))
        paint = np.array([0.36, 0.42, 0.37]) * (0.75 + 0.35 * mid[..., None])
        rus = np.array([0.40, 0.19, 0.08]) * (0.45 + 0.95 * fine[..., None])
        a = paint * (1 - r[..., None]) + rus * r[..., None]
        a *= 1 - 0.45 * smooth(0.35, 0.75, streak)[..., None]
        height = 0.55 + 0.12 * mid - 0.25 * r + 0.18 * r * fine
        # sambungan pelat + paku keling, periodik 256 px
        gx, gy = np.meshgrid(np.arange(N) % 256, np.arange(N) % 256)
        seam = np.minimum(np.minimum(gx, 256 - gx), np.minimum(gy, 256 - gy))
        groove = 1 - smooth(1, 4, seam)
        height -= 0.3 * groove
        a *= 1 - 0.65 * groove[..., None]
        for c in range(16, 256, 32):
            for px, py in ((c, 12), (12, c)):
                d = np.hypot(gx - px, gy - py)
                height += 0.22 * (1 - smooth(1, 5, d))
                a *= 1 - 0.35 * ((d > 4) & (d < 7))[..., None]
        rough = np.clip(0.5 + 0.4 * r + 0.1 * fine, 0, 1)
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 5
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 5
    n = np.dstack([-dx, dy, np.ones_like(dx)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    save = lambda x, f: Image.fromarray((np.clip(x, 0, 1) * 255).astype("uint8")).save(TEX / f)
    save(a, "rust_albedo.png")
    save(n * 0.5 + 0.5, "rust_normal.png")
    save(rough, "rust_roughness.png")
    # noise untuk shader maskot: R=noda besar, G=butiran, B=retakan
    ridge = 1 - np.abs(noise(1.5) - 0.5) * 2
    save(np.dstack([noise(1.6), noise(0.7, 12), smooth(0.965, 0.995, ridge)]), "grime_noise.png")


def clues():
    src = RAW / "uv_clues_sheet.png"
    if src.exists():
        g = Image.open(src).convert("L")
        w, h = g.size
        for i in range(4):
            q = g.crop(((i % 2) * w // 2, (i // 2) * h // 2, (i % 2 + 1) * w // 2, (i // 2 + 1) * h // 2))
            q = q.resize((256, 256))
            Image.merge("LA", (Image.new("L", q.size, 255), q)).convert("RGBA").save(TEX / f"uv_clue_{i}.png")
        return
    for i in range(4):
        m = Image.new("L", (256, 256), 0)
        d = ImageDraw.Draw(m)
        if i == 0:  # mata
            d.arc((28, 60, 228, 240), 205, 335, 255, 16)
            d.arc((28, 16, 228, 196), 25, 155, 255, 16)
            d.ellipse((100, 98, 156, 154), fill=255)
        elif i == 1:  # senyum
            d.ellipse((66, 60, 96, 110), fill=255)
            d.ellipse((160, 60, 190, 110), fill=255)
            d.arc((40, 40, 216, 214), 15, 165, 255, 18)
        elif i == 2:  # petir
            d.polygon([(150, 24), (72, 140), (122, 140), (100, 232), (186, 108), (134, 108)], fill=255)
        else:  # spiral
            p = [(128 + t * 4.6 * math.cos(t), 128 + t * 4.6 * math.sin(t)) for t in np.arange(0.5, 20, 0.12)]
            d.line(p, fill=255, width=16, joint="curve")
        for _ in range(3):  # lelehan cat
            box = m.getbbox()
            x = int(rng.integers(box[0] + 15, box[2] - 15))
            col = np.nonzero(np.asarray(m)[:, x])[0]
            if len(col):
                d.line((x, col.max() - 4, x, min(250, col.max() + int(rng.integers(12, 45)))), fill=230, width=7)
        a = np.asarray(m.filter(ImageFilter.GaussianBlur(1.6)), float) / 255
        a *= 0.55 + 0.45 * smooth(0.3, 0.5, noise(0.9, 6)[:256, :256])
        rgba = np.dstack([np.ones((256, 256, 3)), a])
        Image.fromarray((rgba * 255).astype("uint8")).save(TEX / f"uv_clue_{i}.png")


if __name__ == "__main__":
    icons(); rust(); clues()
    print("aset OK:", sorted(p.name for p in TEX.glob("*.png")))
