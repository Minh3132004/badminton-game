"""Generate crisp Hunter-Saga-style 256x256 anime expression overlays & floating 3D mood icons:
  assets/textures/expressions/
    - expr_blink.png      (curved closed anime eyelids for natural auto-blinking)
    - expr_happy.png      (joyful ^ ^ curved smile eyes + rosy blush sparkles)
    - expr_action.png     (fierce angled anime focus brows + battle glint)
    - expr_dizzy.png      (flustered > < closed eyes + sweat drop)
    - mood_sparkle.png    (golden anime star sparkle for skill ready / perfect hit)
    - mood_sweat.png      (anime blue sweatdrop for low stamina / close call)
    - mood_joy.png        (pink-gold musical note / heart pop for point win)
"""
from __future__ import annotations

import math
import os
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
EXPR_DIR = os.path.join(ROOT, "assets", "textures", "expressions")
os.makedirs(EXPR_DIR, exist_ok=True)

INK = (44, 28, 38, 255)


def _new(size: int = 512) -> tuple[Image.Image, ImageDraw.ImageDraw]:
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def _save(im: Image.Image, name: str, out_sz: int = 256) -> None:
    im.resize((out_sz, out_sz), Image.Resampling.LANCZOS).save(
        os.path.join(EXPR_DIR, name), "PNG", optimize=True
    )


def make_blink() -> None:
    im, d = _new(512)
    # Soft warm-peach closed eyelid cover + crisp dark curved lashes
    for side in (-1, 1):
        cx, cy = 256 + side * 116, 258
        d.ellipse([cx - 64, cy - 58, cx + 64, cy + 54], fill=(252, 224, 206, 232))
        d.arc([cx - 58, cy - 18, cx + 58, cy + 44], 15, 165, fill=INK, width=14)
        # Cute outer eyelash tick
        wx = cx + side * 56
        d.line([(wx - side * 8, cy + 16), (wx + side * 18, cy + 6)], fill=INK, width=10)
    _save(im, "expr_blink.png")


def make_happy() -> None:
    im, d = _new(512)
    for side in (-1, 1):
        cx, cy = 256 + side * 116, 256
        d.ellipse([cx - 66, cy - 60, cx + 66, cy + 56], fill=(252, 224, 206, 235))
        # Joyful ^ ^ arched eyes!
        d.arc([cx - 54, cy - 28, cx + 54, cy + 52], 195, 345, fill=INK, width=15)
        # Rosy blush dot under eye
        bx = 256 + side * 150
        d.ellipse([bx - 30, cy + 36, bx + 30, cy + 66], fill=(255, 136, 158, 175))
    _save(im, "expr_happy.png")


def make_action() -> None:
    im, d = _new(512)
    # Fierce angled anime focus eyebrows + glowing battle spark in eyes
    for side in (-1, 1):
        cx, cy = 256 + side * 114, 176
        d.line([(cx - side * 52, cy + 22), (cx + side * 54, cy - 16)], fill=INK, width=16)
        # Crisp bright battle glint in upper corner of eye
        gx, gy = 256 + side * 116, 242
        for k in range(4):
            a = k * math.pi * 0.5
            d.line([(gx - math.cos(a) * 16, gy - math.sin(a) * 16), (gx + math.cos(a) * 16, gy + math.sin(a) * 16)], fill=(255, 255, 255, 235), width=5)
    _save(im, "expr_action.png")


def make_dizzy() -> None:
    im, d = _new(512)
    for side in (-1, 1):
        cx, cy = 256 + side * 116, 258
        d.ellipse([cx - 66, cy - 60, cx + 66, cy + 56], fill=(252, 224, 206, 235))
        # Cute > < squeezed shut eyes!
        s = side
        d.line([(cx + s * 42, cy - 28), (cx - s * 36, cy + 2), (cx + s * 42, cy + 32)], fill=INK, width=14, joint="curve")
    _save(im, "expr_dizzy.png")


def make_mood_sparkle() -> None:
    im, d = _new(512)
    # Big 4-point golden star + mini companion star
    def star4(cx, cy, ro, ri, col):
        pts = []
        for k in range(8):
            a = k * math.pi / 4.0
            r = ro if k % 2 == 0 else ri
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
        d.polygon(pts, fill=col, outline=INK)

    star4(236, 260, 148, 46, (255, 224, 62, 255))
    star4(236, 260, 96, 26, (255, 252, 204, 255))
    star4(382, 134, 68, 22, (112, 238, 255, 255))
    _save(im, "mood_sparkle.png")


def make_mood_sweat() -> None:
    im, d = _new(512)
    # Classic glossy blue anime sweatdrop
    d.polygon([(256, 72), (144, 300), (368, 300)], fill=(128, 218, 255, 255))
    d.ellipse([136, 212, 376, 444], fill=(128, 218, 255, 255))
    # Dark anime outline around teardrop
    d.arc([136, 212, 376, 444], -18, 198, fill=INK, width=16)
    d.line([(146, 286), (256, 72), (366, 286)], fill=INK, width=16)
    # Glossy white highlight
    d.ellipse([186, 256, 232, 342], fill=(255, 255, 255, 240))
    _save(im, "mood_sweat.png")


def make_mood_joy() -> None:
    im, d = _new(512)
    # Cute pink-gold anime heart + sparkle
    pts = []
    for i in range(64):
        t = (i / 64.0) * 2.0 * math.pi
        x = 16.0 * (math.sin(t) ** 3)
        y = -(13.0 * math.cos(t) - 5.0 * math.cos(2 * t) - 2.0 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((256 + x * 9.5, 268 + y * 9.5))
    d.polygon(pts, fill=(255, 114, 168, 255), outline=INK)
    d.line(pts + [pts[0]], fill=INK, width=14)
    d.ellipse([172, 184, 218, 224], fill=(255, 232, 244, 235))
    _save(im, "mood_joy.png")


def main() -> None:
    make_blink()
    make_happy()
    make_action()
    make_dizzy()
    make_mood_sparkle()
    make_mood_sweat()
    make_mood_joy()
    print("[ExprGen] Generated 7 Hunter-Saga anime expression & mood overlays!")


if __name__ == "__main__":
    main()
