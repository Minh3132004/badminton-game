"""Slice 2-pose horizontal chibi turnaround sheets (raw_<hero>.png: Left=Front, Right=Back
on solid white background) into crisp transparent 512x512 PNG sprites:
  assets/textures/sprites/chibi_<hero>_front.png
  assets/textures/sprites/chibi_<hero>_back.png

Uses border flood-fill with adaptive white tolerance + alpha edge decontamination so
white jerseys/socks/eyes inside the dark anime outline stay 100% opaque!
"""
from __future__ import annotations

import collections
import glob
import os
from typing import Tuple

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SPRITE_DIR = os.path.join(ROOT, "assets", "textures", "sprites")
os.makedirs(SPRITE_DIR, exist_ok=True)


def remove_white_bg_floodfill(img: Image.Image, thresh: int = 236) -> Image.Image:
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    visited = bytearray(w * h)
    q: collections.deque[Tuple[int, int]] = collections.deque()

    def is_bg(r: int, g: int, b: int) -> bool:
        return r >= thresh and g >= thresh and b >= thresh and (max(r, g, b) - min(r, g, b) <= 22)

    for x in range(w):
        for y in (0, h - 1):
            r, g, b, _ = px[x, y]
            if is_bg(r, g, b):
                visited[y * w + x] = 1
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            idx = y * w + x
            if not visited[idx]:
                r, g, b, _ = px[x, y]
                if is_bg(r, g, b):
                    visited[idx] = 1
                    q.append((x, y))

    while q:
        x, y = q.popleft()
        px[x, y] = (0, 0, 0, 0)
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                idx = ny * w + nx
                if not visited[idx]:
                    r, g, b, _ = px[nx, ny]
                    if is_bg(r, g, b):
                        visited[idx] = 1
                        q.append((nx, ny))

    # Clean 1px semi-white halo pixels bordering transparent background
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            r, g, b, a = px[x, y]
            if a > 0 and r > 205 and g > 205 and b > 205:
                if any(px[nx, ny][3] == 0 for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))):
                    lum = (r + g + b) / 3.0
                    na = int(max(0.0, min(255.0, (245.0 - lum) * 6.0)))
                    px[x, y] = (r, g, b, na)

    return rgba


def fit_grounded_square(im: Image.Image, size: int = 512, pad_x: int = 24, pad_top: int = 18, pad_bot: int = 8) -> Image.Image:
    bbox = im.getbbox()
    if bbox is None:
        return Image.new("RGBA", (size, size), (0, 0, 0, 0))
    crop = im.crop(bbox)
    cw, ch = crop.size
    avail_w = size - pad_x * 2
    avail_h = size - pad_top - pad_bot
    scale = min(avail_w / max(1, cw), avail_h / max(1, ch))
    nw, nh = max(1, int(cw * scale)), max(1, int(ch * scale))
    resized = crop.resize((nw, nh), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    # Feet anchored cleanly near bottom edge!
    ox = (size - nw) // 2
    oy = size - pad_bot - nh
    out.alpha_composite(resized, (ox, oy))
    return out


def process_raw_sheet(raw_path: str) -> None:
    name = os.path.basename(raw_path)
    key = name[len("raw_") : -len(".png")]
    im = Image.open(raw_path).convert("RGBA")
    w, h = im.size
    mid = w // 2
    left = remove_white_bg_floodfill(im.crop((0, 0, mid, h)))
    right = remove_white_bg_floodfill(im.crop((mid, 0, w, h)))
    front = fit_grounded_square(left, 512)
    back = fit_grounded_square(right, 512)
    fp = os.path.join(SPRITE_DIR, f"chibi_{key}_front.png")
    bp = os.path.join(SPRITE_DIR, f"chibi_{key}_back.png")
    front.save(fp, "PNG", optimize=True)
    back.save(bp, "PNG", optimize=True)
    print(f"  [OK] {key}: chibi_{key}_front.png & chibi_{key}_back.png")


def main() -> None:
    raws = sorted(glob.glob(os.path.join(SPRITE_DIR, "raw_*.png")))
    if not raws:
        print(f"[SliceChibi] No raw_*.png sheets found in {SPRITE_DIR}")
        return
    print(f"[SliceChibi] Processing {len(raws)} turnaround sheets...")
    for p in raws:
        process_raw_sheet(p)
    print("[SliceChibi] Done!")


if __name__ == "__main__":
    main()
