"""Generate matching 512x512 cozy anime Locker preview icons for the 4 new racket skins:
  - preview_racket_rainbow.png   (Rainbow Inferno)
  - preview_racket_cyber.png     (Cyber Neon Blade)
  - preview_racket_starwand.png  (Starlight Magic Wand)
  - preview_racket_neko.png      (Neko Paw Pro)
"""
from __future__ import annotations

import math
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
TEX_DIR = os.path.join(ROOT, "assets", "textures")


def _draw_star4(d: ImageDraw.ImageDraw, cx: float, cy: float, r_out: float, r_in: float, fill, outline=None) -> None:
    pts = []
    for k in range(8):
        a = k * math.pi / 4.0
        r = r_out if k % 2 == 0 else r_in
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    d.polygon(pts, fill=fill, outline=outline)


def _make_card_bg(c_top, c_bot, rays=True) -> Image.Image:
    S = 512
    img = Image.new("RGBA", (S, S), (255, 255, 255, 255))
    px = img.load()
    for y in range(S):
        t = y / (S - 1)
        r = int(c_top[0] * (1 - t) + c_bot[0] * t)
        g = int(c_top[1] * (1 - t) + c_bot[1] * t)
        b = int(c_top[2] * (1 - t) + c_bot[2] * t)
        for x in range(S):
            px[x, y] = (r, g, b, 255)
    d = ImageDraw.Draw(img, "RGBA")
    if rays:
        for k in range(16):
            a0 = k * math.pi / 8.0
            a1 = a0 + math.pi / 16.0
            pts = [(256, 256), (256 + 420 * math.cos(a0), 256 + 420 * math.sin(a0)), (256 + 420 * math.cos(a1), 256 + 420 * math.sin(a1))]
            d.polygon(pts, fill=(255, 255, 255, 28))
    # Soft white rounded inner border
    d.rounded_rectangle([20, 20, S - 20, S - 20], radius=34, outline=(255, 255, 255, 220), width=5)
    # Cute corner stars
    for sx, sy, sr in [(95, 115, 18), (415, 130, 14), (400, 355, 20), (110, 340, 12)]:
        _draw_star4(d, sx, sy, sr, sr * 0.35, (255, 246, 170, 240))
    return img


def draw_racket_card(filename: str, bg_top, bg_bot, style: str, frame_col, accent_col) -> None:
    S = 512
    img = _make_card_bg(bg_top, bg_bot)
    # Draw racket upright on separate canvas then tilt 32deg like the other 8 Locker cards!
    rc = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(rc, "RGBA")
    ink = (36, 28, 48, 255)

    # Grip & Shaft
    d.rounded_rectangle([240, 345, 272, 448], radius=10, fill=accent_col, outline=ink, width=6)
    if style == "cyber":
        d.rectangle([244, 245, 253, 350], fill=accent_col, outline=ink, width=4)
        d.rectangle([259, 245, 268, 350], fill=accent_col, outline=ink, width=4)
    else:
        d.rectangle([248, 255, 264, 350], fill=accent_col, outline=ink, width=5)
        d.polygon([(248, 285), (218, 242), (234, 242), (256, 272), (278, 242), (294, 242), (264, 285)], fill=frame_col, outline=ink)

    # Strings grid inside head
    for x in range(180, 336, 14):
        d.line([(x, 86), (x, 248)], fill=(255, 255, 255, 175), width=2)
    for y in range(90, 250, 14):
        d.line([(176, y), (336, y)], fill=(255, 255, 255, 175), width=2)

    if style == "rainbow":
        # Glowing rainbow aura + dramatic top flames!
        glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow, "RGBA")
        gd.ellipse([142, 54, 370, 268], outline=(255, 90, 40, 230), width=24)
        gd.polygon([(256, 18), (222, 82), (290, 82)], fill=(255, 60, 40, 240))
        gd.polygon([(190, 36), (168, 104), (228, 86)], fill=(255, 210, 40, 240))
        gd.polygon([(322, 36), (284, 86), (344, 104)], fill=(50, 240, 140, 240))
        glow = glow.filter(ImageFilter.GaussianBlur(radius=8))
        rc.alpha_composite(glow)
        d = ImageDraw.Draw(rc, "RGBA")
        d.polygon([(256, 24), (228, 78), (284, 78)], fill=(255, 72, 48, 255), outline=ink)
        d.polygon([(196, 42), (176, 98), (224, 82)], fill=(255, 218, 52, 255), outline=ink)
        d.polygon([(316, 42), (288, 82), (336, 98)], fill=(58, 242, 162, 255), outline=ink)
        d.ellipse([156, 68, 356, 258], outline=(40, 224, 255, 255), width=20)
        d.ellipse([164, 76, 348, 250], outline=(24, 24, 34, 255), width=12)
    elif style == "cyber":
        pts = [(256, 62), (348, 114), (348, 218), (256, 268), (164, 218), (164, 114)]
        d.polygon(pts, outline=accent_col, width=18)
        d.polygon(pts, outline=frame_col, width=10)
    elif style == "starwand":
        pts = []
        for k in range(10):
            a = k * math.pi / 5.0 - math.pi / 2.0
            r = 114 if k % 2 == 0 else 72
            pts.append((256 + r * math.cos(a), 168 + r * math.sin(a)))
        d.polygon(pts, outline=ink, width=22)
        d.polygon(pts, outline=frame_col, width=14)
        _draw_star4(d, 256, 456, 24, 10, accent_col, outline=ink)
    else:  # neko
        d.polygon([(176, 128), (186, 52), (236, 96)], fill=frame_col, outline=ink)
        d.polygon([(336, 128), (326, 52), (276, 96)], fill=frame_col, outline=ink)
        d.polygon([(188, 116), (192, 68), (224, 96)], fill=accent_col)
        d.polygon([(324, 116), (320, 68), (288, 96)], fill=accent_col)
        d.ellipse([162, 82, 350, 258], outline=ink, width=22)
        d.ellipse([166, 86, 346, 254], outline=frame_col, width=14)
        d.ellipse([236, 254, 276, 286], fill=accent_col, outline=ink, width=4)

    rc = rc.rotate(-30, resample=Image.Resampling.BICUBIC)
    img.alpha_composite(rc)
    out_p = os.path.join(TEX_DIR, filename)
    img.save(out_p, "PNG", optimize=True)
    print(f"  [PREVIEW OK] {filename}")


def main() -> None:
    draw_racket_card("preview_racket_rainbow.png", (38, 22, 66), (86, 30, 96), "rainbow", (24, 24, 34, 255), (255, 210, 56, 255))
    draw_racket_card("preview_racket_cyber.png", (20, 42, 78), (32, 92, 128), "cyber", (28, 36, 52, 255), (46, 242, 255, 255))
    draw_racket_card("preview_racket_starwand.png", (128, 106, 218), (196, 178, 248), "starwand", (142, 112, 252, 255), (255, 230, 104, 255))
    draw_racket_card("preview_racket_neko.png", (255, 186, 216), (255, 226, 238), "neko", (255, 134, 182, 255), (255, 244, 248, 255))


if __name__ == "__main__":
    main()
