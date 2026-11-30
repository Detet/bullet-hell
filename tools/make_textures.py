"""Generate the game's base textures into assets/.

Run:  python tools/make_textures.py   (needs Pillow + numpy)
Everything is procedural, so change colors/sizes here and re-run.
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)
random.seed(7)


def save(img, name):
    img.save(os.path.join(OUT, name))


def tileable_noise(size, scale, octaves=4):
    """Sum of wrapped value-noise layers -> seamless 0..1 field."""
    acc = np.zeros((size, size))
    amp, total = 1.0, 0.0
    for o in range(octaves):
        cells = scale * (2 ** o)
        grid = rng.random((cells, cells))
        xs = np.linspace(0, cells, size, endpoint=False)
        x0 = np.floor(xs).astype(int)
        t = xs - x0
        t = t * t * (3 - 2 * t)
        x1 = (x0 + 1) % cells
        a = grid[x0][:, x0] * (1 - t)[None, :] + grid[x0][:, x1] * t[None, :]
        b = grid[x1][:, x0] * (1 - t)[None, :] + grid[x1][:, x1] * t[None, :]
        acc += amp * (a * (1 - t)[:, None] + b * t[:, None])
        total += amp
        amp *= 0.5
    return acc / total


def ground():
    s = 256
    n = tileable_noise(s, 4)
    fine = tileable_noise(s, 32, 2)
    base = np.array([62, 104, 58]) / 255
    dark = np.array([40, 74, 44]) / 255
    dry = np.array([110, 120, 64]) / 255
    m = n[..., None]
    col = dark * (1 - m) + base * m
    dry_mask = np.clip((tileable_noise(s, 2) - 0.6) * 4, 0, 1)[..., None]
    col = col * (1 - dry_mask * 0.6) + dry * dry_mask * 0.6
    col *= (0.88 + fine[..., None] * 0.24)
    img = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8), "RGB")
    d = ImageDraw.Draw(img)
    for _ in range(260):  # grass blades, drawn wrapped so the tile stays seamless
        x, y = random.randrange(s), random.randrange(s)
        h = random.randint(3, 7)
        c = (90 + random.randint(0, 40), 140 + random.randint(0, 40), 70)
        for ox in (-s, 0, s):
            for oy in (-s, 0, s):
                d.line([(x + ox, y + oy), (x + ox + random.choice([-1, 0, 1]), y + oy - h)], fill=c)
    for _ in range(14):  # tiny flowers
        x, y = random.randrange(4, s - 4), random.randrange(4, s - 4)
        c = random.choice([(240, 230, 120), (230, 140, 200), (250, 250, 250)])
        d.ellipse([x - 1, y - 1, x + 1, y + 1], fill=c)
    save(img, "ground.png")


def forest_floor():
    s = 256
    n = tileable_noise(s, 6)
    col = np.array([22, 44, 28]) / 255 * (0.7 + 0.6 * n[..., None])
    save(Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8), "RGB"), "forest_floor.png")


def shaded_blob(w, h, color, outline=(20, 16, 28), light=(-0.5, -0.6), spec=True):
    """Ellipse with soft light, rim shadow and outline - our basic 'ball of stuff'."""
    ys, xs = np.mgrid[0:h, 0:w]
    nx = (xs - w / 2 + 0.5) / (w / 2 - 1)
    ny = (ys - h / 2 + 0.5) / (h / 2 - 1)
    r = np.sqrt(nx ** 2 + ny ** 2)
    inside = r <= 1
    nz = np.sqrt(np.clip(1 - r ** 2, 0, 1))
    lx, ly = light
    lz = math.sqrt(max(0, 1 - lx * lx - ly * ly))
    lam = np.clip(nx * lx + ny * ly + nz * lz, 0, 1)
    c = np.array(color) / 255
    rgb = c * (0.35 + 0.75 * lam[..., None])
    if spec:
        sp = np.clip(lam, 0, 1) ** 24
        rgb = rgb + sp[..., None] * 0.6
    rgb = np.clip(rgb, 0, 1)
    edge = (r > 1 - 2.2 / min(w, h) * 2) & inside
    rgb[edge] = np.array(outline) / 255
    a = inside.astype(float)
    arr = np.dstack([rgb, a])
    return Image.fromarray((arr * 255).astype(np.uint8), "RGBA")


def paste_c(dst, src, cx, cy):
    dst.alpha_composite(src, (int(cx - src.width / 2), int(cy - src.height / 2)))


def character(name, body, accent, extra):
    img = Image.new("RGBA", (40, 48), (0, 0, 0, 0))
    paste_c(img, shaded_blob(26, 26, body), 20, 30)          # body
    paste_c(img, shaded_blob(18, 18, (236, 200, 170)), 20, 14)  # head
    d = ImageDraw.Draw(img)
    d.rectangle([14, 22, 25, 24], fill=accent)               # belt / scarf
    d.point([(17, 14), (23, 14)], fill=(20, 16, 28))         # eyes
    extra(img, d)
    save(img, name + ".png")


def knight_extra(img, d):
    paste_c(img, shaded_blob(20, 12, (170, 175, 190)), 20, 9)  # helmet
    d.rectangle([16, 11, 24, 12], fill=(40, 40, 60))


def ranger_extra(img, d):
    d.polygon([(10, 12), (20, 0), (30, 12)], fill=(60, 120, 60), outline=(20, 30, 20))  # hood


def mage_extra(img, d):
    d.polygon([(11, 10), (20, -2), (29, 10)], fill=(90, 60, 170), outline=(30, 20, 50))  # hat
    d.ellipse([18, 1, 22, 5], fill=(255, 220, 90))


def blob(w, h, color, eyes=True, angry=False):
    """Glossy slime: dome with flat squashed bottom, rim light and big highlight."""
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    body = shaded_blob(w - 2, int(h * 1.25), color)
    body = body.crop((0, 0, body.width, h - 2))   # cut the bottom -> sits on the ground
    img.alpha_composite(body, (1, 1))
    d = ImageDraw.Draw(img)
    d.line([(4, h - 3), (w - 5, h - 3)], fill=(20, 16, 28), width=2)
    hl = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(hl).ellipse([w * 0.2, h * 0.15, w * 0.42, h * 0.32], fill=(255, 255, 255, 170))
    img.alpha_composite(hl.filter(ImageFilter.GaussianBlur(1)))
    if eyes:
        ey = int(h * 0.5)
        for ex in (int(w * 0.36), int(w * 0.62)):
            d.ellipse([ex - 3, ey - 4, ex + 3, ey + 3], fill=(255, 255, 255))
            d.ellipse([ex - 1, ey - 2, ex + 2, ey + 2], fill=(20, 16, 28))
        if angry:
            d.line([(w * 0.28, ey - 7), (w * 0.44, ey - 4)], fill=(20, 16, 28), width=2)
            d.line([(w * 0.72, ey - 7), (w * 0.56, ey - 4)], fill=(20, 16, 28), width=2)
    return img


def enemies():
    save(blob(30, 26, (110, 210, 90)), "blob_green.png")
    save(blob(58, 50, (70, 160, 80), angry=True), "blob_big.png")
    img = blob(34, 30, (160, 90, 200))
    ImageDraw.Draw(img).ellipse([13, 19, 21, 25], fill=(60, 10, 50))   # spitting mouth
    save(img, "blob_spitter.png")
    save(blob(32, 28, (220, 80, 60), angry=True), "blob_jumper.png")
    img = blob(30, 26, (130, 225, 210))
    d = ImageDraw.Draw(img)
    d.line([(15, 4), (15, 12)], fill=(255, 255, 255), width=3)          # little white cross: mender
    d.line([(11, 8), (19, 8)], fill=(255, 255, 255), width=3)
    save(img, "blob_mender.png")
    save(blob(22, 18, (250, 215, 80), angry=True), "blob_dart.png")
    img = blob(34, 30, (80, 130, 210))
    ImageDraw.Draw(img).arc([4, 2, 30, 26], 200, 340, fill=(40, 60, 120), width=3)  # shell ridge
    save(img, "blob_shell.png")
    img = blob(32, 28, (250, 150, 40), angry=True)
    d = ImageDraw.Draw(img)
    d.line([(16, 2), (18, -4)], fill=(60, 40, 20), width=2)              # fuse
    save(img, "blob_boomer.png")
    img = Image.new("RGBA", (12, 34), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, 11, 33], 4, fill=(190, 190, 205), outline=(30, 30, 50), width=2)
    d.line([(6, 4), (6, 29)], fill=(230, 200, 80), width=2)
    save(img, "shield.png")


def props():
    # rock
    img = Image.new("RGBA", (64, 52), (0, 0, 0, 0))
    paste_c(img, shaded_blob(60, 44, (120, 118, 125)), 32, 28)
    paste_c(img, shaded_blob(30, 24, (140, 138, 145)), 22, 22)
    save(img, "rock.png")
    # tree: trunk + layered canopy, origin at the bottom so it y-sorts on its base
    img = Image.new("RGBA", (96, 120), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([42, 70, 54, 112], fill=(100, 70, 45), outline=(40, 28, 20))
    for (x, y, s, c) in [(48, 60, 80, (40, 100, 50)), (34, 46, 50, (55, 125, 60)), (60, 40, 50, (60, 135, 65)), (48, 30, 44, (75, 155, 75))]:
        paste_c(img, shaded_blob(s, int(s * 0.85), c), x, y)
    save(img, "tree.png")
    img = Image.new("RGBA", (80, 130), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([35, 100, 45, 124], fill=(90, 60, 40), outline=(40, 28, 20))
    for i, (y, w) in enumerate([(70, 74), (48, 60), (26, 44), (6, 28)]):
        c = (30 + i * 8, 85 + i * 14, 55 + i * 6)
        d.polygon([(40, y), (40 + w // 2, y + 40), (40 - w // 2, y + 40)], fill=c, outline=(15, 35, 25))
        d.polygon([(40, y), (40 - w // 2, y + 40), (40 - w // 4, y + 40)], fill=(c[0] - 10, c[1] - 25, c[2] - 10))
    save(img, "pine.png")
    # crystal (decor at capture zones)
    img = Image.new("RGBA", (32, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(16, 0), (28, 18), (16, 47), (4, 18)], fill=(150, 220, 255), outline=(30, 60, 90))
    d.polygon([(16, 0), (16, 47), (4, 18)], fill=(100, 170, 230))
    save(img, "crystal.png")


def pickups_and_fx():
    img = Image.new("RGBA", (14, 18), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(7, 0), (13, 9), (7, 17), (1, 9)], fill=(90, 230, 255), outline=(20, 70, 110))
    d.line([(7, 2), (4, 9)], fill=(220, 255, 255))
    save(img, "shard.png")
    coin = shaded_blob(14, 14, (240, 190, 50), outline=(110, 70, 10))
    save(coin, "coin.png")
    # soft shadow
    w, h = 64, 24
    ys, xs = np.mgrid[0:h, 0:w]
    r = np.sqrt(((xs - w / 2) / (w / 2)) ** 2 + ((ys - h / 2) / (h / 2)) ** 2)
    a = np.clip(1 - r, 0, 1) ** 0.8 * 0.45
    arr = np.dstack([np.zeros((h, w, 3)), a])
    save(Image.fromarray((arr * 255).astype(np.uint8), "RGBA"), "shadow.png")
    # glowing projectile
    s = 16
    ys, xs = np.mgrid[0:s, 0:s]
    r = np.sqrt((xs - s / 2 + 0.5) ** 2 + (ys - s / 2 + 0.5) ** 2) / (s / 2)
    a = np.clip(1 - r, 0, 1) ** 1.5
    core = np.clip(1 - r * 2.2, 0, 1)
    rgb = np.dstack([np.ones_like(r), np.ones_like(r), np.ones_like(r)]) * (0.6 + 0.4 * core[..., None])
    save(Image.fromarray((np.dstack([rgb, a]) * 255).astype(np.uint8), "RGBA"), "glow.png")


def decor():
    # grass tuft: a few curved blades, origin at the bottom
    img = Image.new("RGBA", (24, 20), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for i in range(7):
        x = 4 + i * 2.5
        h = random.randint(9, 18)
        lean = random.uniform(-4, 4)
        c = (70 + random.randint(0, 50), 130 + random.randint(0, 50), 60 + random.randint(0, 20))
        d.line([(x, 19), (x + lean * 0.5, 19 - h * 0.6), (x + lean, 19 - h)], fill=c, width=2)
    save(img, "tuft.png")
    for name, col in (("flower_a", (245, 225, 110)), ("flower_b", (235, 140, 200)), ("flower_c", (250, 250, 255))):
        img = Image.new("RGBA", (16, 20), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        d.line([(8, 19), (8, 8)], fill=(70, 130, 60), width=2)
        for a in range(5):
            ang = a / 5 * math.tau
            cx, cy = 8 + math.cos(ang) * 3, 6 + math.sin(ang) * 3
            d.ellipse([cx - 2.5, cy - 2.5, cx + 2.5, cy + 2.5], fill=col)
        d.ellipse([6, 4, 10, 8], fill=(240, 170, 60))
        save(img, name + ".png")
    # leaf for falling-leaf particles
    img = Image.new("RGBA", (12, 8), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([0, 1, 11, 7], fill=(255, 255, 255))
    d.line([(1, 4), (10, 4)], fill=(200, 200, 200))
    save(img, "leaf.png")
    # soft radial light (for PointLight2D)
    s_ = 256
    ys, xs = np.mgrid[0:s_, 0:s_]
    r = np.sqrt((xs - s_ / 2 + 0.5) ** 2 + (ys - s_ / 2 + 0.5) ** 2) / (s_ / 2)
    a = np.clip(1 - r, 0, 1) ** 2
    arr = np.dstack([np.ones_like(r), np.ones_like(r), np.ones_like(r), a])
    save(Image.fromarray((arr * 255).astype(np.uint8), "RGBA"), "light.png")


ground()
forest_floor()
decor()
character("knight", (160, 70, 60), (230, 190, 60), knight_extra)
character("ranger", (70, 130, 70), (140, 90, 50), ranger_extra)
character("mage", (90, 70, 170), (240, 200, 90), mage_extra)
enemies()
props()
pickups_and_fx()
print("textures written to", os.path.abspath(OUT))
