"""Build 12 Distinct 3D Badminton Racket Skins in Blender 5.x Headless.

Matches EVERY Locker preview card 1-to-1 + 4 brand-new mythic/epic skins:
  Existing 8 (exact card match):
    1. racket_solar.glb     - V-throat + twin golden flame wings
    2. racket_aero.glb      - V-throat + twin white wind wings
    3. racket_phantom.glb   - V-throat + purple bow + dangling golden crescent moon charm
    4. racket_dragon.glb    - Top golden royal crown + bow + dangling dragon charm
    5. racket_glacier.glb   - Top 3 ice-crystal spikes + 6-spoke snowflake charm on shaft
    6. racket_plasma.glb    - V-throat glowing orb + twin zigzag lightning bolts
    7. racket_sakura.glb    - Pink V-throat + 5-petal sakura blossom & twin ribbons
    8. racket_phoenix.glb   - Top royal crown + 3-layer swept phoenix feathers on both sides
  4 Brand-New Original Skins:
    9. racket_rainbow.glb   - Rainbow Inferno: dark inner frame + huge blazing animated RGB flame crest!
   10. racket_cyber.glb     - Cyber Neon Blade: sharp hexagonal frame + dual glowing shaft + neon edges!
   11. racket_starwand.glb  - Starlight Magic Wand: 5-point star frame + crescent collar + star pommel!
   12. racket_neko.glb      - Neko Paw Pro: round frame + pointed 3D cat ears + paw-pad emblem!

Material slots (styled in PlayerUnit._apply_racket_materials):
  RacketGrip, RacketShaft, RacketFrame, RacketStrings, RacketGlow

Usage:
  & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python tools/blender_build_rackets.py
"""
from __future__ import annotations

import math
import os
from typing import List, Sequence, Tuple

import bmesh
import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
RACKET_DIR = os.path.join(ROOT, "assets", "models", "rackets")
os.makedirs(RACKET_DIR, exist_ok=True)

Vec3 = Tuple[float, float, float]
Vec2 = Tuple[float, float]


class RPart:
    def __init__(self, mat: str) -> None:
        self.mat = mat
        self.pos: List[Vec3] = []
        self.uv: List[Vec2] = []
        self.faces: List[Tuple[int, ...]] = []

    def extend(self, other: "RPart") -> None:
        base = len(self.pos)
        self.pos.extend(other.pos)
        self.uv.extend(other.uv)
        self.faces.extend(tuple(base + i for i in f) for f in other.faces)

    def translate(self, dx: float, dy: float, dz: float) -> "RPart":
        self.pos = [(x + dx, y + dy, z + dz) for x, y, z in self.pos]
        return self

    def rotate_z(self, ang: float) -> "RPart":
        c, s = math.cos(ang), math.sin(ang)
        self.pos = [(x * c - y * s, x * s + y * c, z) for x, y, z in self.pos]
        return self


def make_cyl_y(r0: float, r1: float, y0: float, y1: float, segs: int = 16, mat: str = "RacketShaft", x_off: float = 0.0) -> RPart:
    rp = RPart(mat)
    rings = [(0.001, y0), (r0, y0), (r1, y1), (0.001, y1)]
    for i, (r, y) in enumerate(rings):
        for j in range(segs + 1):
            u = j / segs
            a = u * 2.0 * math.pi
            rp.pos.append((x_off + r * math.sin(a), y, -r * math.cos(a)))
            rp.uv.append((u, i / 3.0))
    stride = segs + 1
    for i in range(3):
        for j in range(segs):
            a = i * stride + j
            rp.faces.append((a, a + 1, a + stride + 1, a + stride))
    return rp


def make_ellipsoid(rx: float, ry: float, rz: float, stacks: int = 8, slices: int = 12, mat: str = "RacketShaft") -> RPart:
    rp = RPart(mat)
    for i in range(stacks + 1):
        v = i / stacks
        phi = (v - 0.5) * math.pi
        cp, sp = math.cos(phi), math.sin(phi)
        for j in range(slices + 1):
            u = j / slices
            th = u * 2.0 * math.pi
            rp.pos.append((rx * cp * math.sin(th), ry * sp, -rz * cp * math.cos(th)))
            rp.uv.append((u, 1.0 - v))
    stride = slices + 1
    for i in range(stacks):
        for j in range(slices):
            a = i * stride + j
            if i == 0:
                rp.faces.append((a, a + stride, a + stride + 1))
            elif i == stacks - 1:
                rp.faces.append((a, a + stride, a + 1))
            else:
                rp.faces.append((a, a + stride, a + stride + 1, a + 1))
    return rp


def make_blade_fin(pts_xy: Sequence[Tuple[float, float]], half_z: float = 0.013, mat: str = "RacketGlow") -> RPart:
    rp = RPart(mat)
    n = len(pts_xy)
    cx = sum(p[0] for p in pts_xy) / n
    cy = sum(p[1] for p in pts_xy) / n
    rp.pos.append((cx, cy, half_z))
    rp.uv.append((0.5, 0.5))
    for x, y in pts_xy:
        rp.pos.append((x, y, half_z * 0.55))
        rp.uv.append((0.5, 0.5))
    b_back = len(rp.pos)
    rp.pos.append((cx, cy, -half_z))
    rp.uv.append((0.5, 0.5))
    for x, y in pts_xy:
        rp.pos.append((x, y, -half_z * 0.55))
        rp.uv.append((0.5, 0.5))
    for i in range(n):
        ni = (i + 1) % n
        rp.faces.append((0, 1 + i, 1 + ni))
        rp.faces.append((b_back, b_back + 1 + ni, b_back + 1 + i))
        rp.faces.append((1 + i, b_back + 1 + i, b_back + 1 + ni, 1 + ni))
    return rp


def make_closed_frame_and_strings(
    loop_pts: Sequence[Tuple[float, float]],
    tube_rx: float = 0.018,
    tube_rz: float = 0.021,
    profile_sides: int = 10,
    outer_glow_rim: bool = False,
) -> Tuple[RPart, RPart, RPart]:
    n = len(loop_pts)
    frame = RPart("RacketFrame")
    glow = RPart("RacketGlow")
    cx = sum(p[0] for p in loop_pts) / n
    cy = sum(p[1] for p in loop_pts) / n

    for i in range(n + 1):
        p_prev = loop_pts[(i - 1) % n]
        p_cur = loop_pts[i % n]
        p_next = loop_pts[(i + 1) % n]
        tx, ty = p_next[0] - p_prev[0], p_next[1] - p_prev[1]
        tl = math.hypot(tx, ty) or 1.0
        nx, ny = ty / tl, -tx / tl
        if nx * (p_cur[0] - cx) + ny * (p_cur[1] - cy) < 0.0:
            nx, ny = -nx, -ny
        for j in range(profile_sides + 1):
            ang = (j / profile_sides) * 2.0 * math.pi
            ca, sa = math.cos(ang), math.sin(ang)
            frame.pos.append((p_cur[0] + nx * ca * tube_rx, p_cur[1] + ny * ca * tube_rx, sa * tube_rz))
            frame.uv.append((i / n, j / profile_sides))
    stride = profile_sides + 1
    for i in range(n):
        for j in range(profile_sides):
            a = i * stride + j
            frame.faces.append((a, a + stride, a + stride + 1, a + 1))

    if outer_glow_rim:
        # Blazing neon outer energy halo wrapping the entire outer rim (like Rainbow Inferno screenshot!)
        for i in range(n + 1):
            p_prev = loop_pts[(i - 1) % n]
            p_cur = loop_pts[i % n]
            p_next = loop_pts[(i + 1) % n]
            tx, ty = p_next[0] - p_prev[0], p_next[1] - p_prev[1]
            tl = math.hypot(tx, ty) or 1.0
            nx, ny = ty / tl, -tx / tl
            if nx * (p_cur[0] - cx) + ny * (p_cur[1] - cy) < 0.0:
                nx, ny = -nx, -ny
            ox, oy = p_cur[0] + nx * (tube_rx + 0.012), p_cur[1] + ny * (tube_rx + 0.012)
            for j in range(9):
                ang = (j / 8.0) * 2.0 * math.pi
                glow.pos.append((ox + nx * math.cos(ang) * 0.013, oy + ny * math.cos(ang) * 0.013, math.sin(ang) * 0.015))
                glow.uv.append((i / n, j / 8.0))
        for i in range(n):
            for j in range(8):
                a = i * 9 + j
                glow.faces.append((a, a + 9, a + 10, a + 1))

    strings = RPart("RacketStrings")
    min_x = min(p[0] for p in loop_pts); max_x = max(p[0] for p in loop_pts)
    min_y = min(p[1] for p in loop_pts); max_y = max(p[1] for p in loop_pts)
    span_x = max(1e-4, max_x - min_x)
    span_y = max(1e-4, max_y - min_y)
    for z_side, flip in [(0.0035, False), (-0.0035, True)]:
        base = len(strings.pos)
        strings.pos.append((cx, cy, z_side))
        strings.uv.append(((cx - min_x) / span_x, (cy - min_y) / span_y))
        for px, py in loop_pts:
            ix, iy = cx + (px - cx) * 0.94, cy + (py - cy) * 0.94
            strings.pos.append((ix, iy, z_side))
            strings.uv.append(((ix - min_x) / span_x, (iy - min_y) / span_y))
        for i in range(n):
            v1, v2 = base + 1 + i, base + 1 + ((i + 1) % n)
            strings.faces.append((base, v2, v1) if flip else (base, v1, v2))

    return frame, strings, glow


def make_base_handle(v_throat: bool = True, dual_shaft: bool = False, glow_shaft: bool = False) -> Tuple[RPart, RPart, RPart]:
    grip = make_cyl_y(0.027, 0.025, -0.050, 0.175, 16, "RacketGrip")
    grip.extend(make_cyl_y(0.032, 0.029, -0.058, -0.032, 16, "RacketGrip"))
    shaft = RPart("RacketShaft")
    glow = RPart("RacketGlow")
    s_mat = "RacketGlow" if glow_shaft else "RacketShaft"
    target = glow if glow_shaft else shaft

    target.extend(make_cyl_y(0.025, 0.015, 0.165, 0.220, 14, s_mat))
    if dual_shaft:
        target.extend(make_cyl_y(0.011, 0.011, 0.210, 0.455, 12, s_mat, x_off=-0.022))
        target.extend(make_cyl_y(0.011, 0.011, 0.210, 0.455, 12, s_mat, x_off=0.022))
    elif v_throat:
        target.extend(make_cyl_y(0.014, 0.014, 0.210, 0.345, 14, s_mat))
        for sx in (-1.0, 1.0):
            target.extend(make_blade_fin([(sx * 0.006, 0.325), (sx * 0.072, 0.460), (sx * 0.048, 0.468), (sx * 0.002, 0.352)], 0.013, s_mat))
    else:
        target.extend(make_cyl_y(0.013, 0.013, 0.210, 0.448, 14, s_mat))
        target.extend(make_cyl_y(0.022, 0.026, 0.422, 0.456, 14, s_mat))
    return grip, shaft, glow


# ===================== SILHOUETTE GENERATORS =====================

def loop_oval(rx: float = 0.162, ry: float = 0.200, cy: float = 0.630, n: int = 44) -> List[Tuple[float, float]]:
    return [(rx * math.cos(i / n * 2 * math.pi), cy + ry * math.sin(i / n * 2 * math.pi)) for i in range(n)]


def loop_hex() -> List[Tuple[float, float]]:
    verts = [(0.0, 0.428), (0.156, 0.500), (0.172, 0.740), (0.0, 0.848), (-0.172, 0.740), (-0.156, 0.500)]
    pts = []
    for i in range(6):
        a, b = verts[i], verts[(i + 1) % 6]
        for k in range(5):
            t = k / 5.0
            pts.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return pts


def loop_star_wand() -> List[Tuple[float, float]]:
    pts = []
    for i in range(50):
        a = (i / 50.0) * 2.0 * math.pi + math.pi * 0.5
        star_w = 0.5 + 0.5 * math.cos(5.0 * (a - math.pi * 0.5))
        r = 0.136 + 0.082 * (star_w ** 1.35)
        pts.append((r * math.cos(a), 0.635 + r * 1.05 * math.sin(a)))
    return pts


def add_royal_crown(target: RPart, y_base: float = 0.822, mat: str = "RacketGlow") -> None:
    target.extend(make_blade_fin([
        (-0.068, y_base), (-0.082, y_base + 0.088), (-0.032, y_base + 0.044),
        (0.0, y_base + 0.105), (0.032, y_base + 0.044), (0.082, y_base + 0.088), (0.068, y_base),
    ], 0.015, mat))


def add_twin_wings(target: RPart, y_mid: float = 0.435, mat: str = "RacketGlow") -> None:
    for sx in (-1.0, 1.0):
        # 3-scallop stylized anime wing flaring off throat (matches Solar Flame & Aero Swift cards!)
        target.extend(make_blade_fin([
            (sx * 0.055, y_mid - 0.015), (sx * 0.155, y_mid + 0.085), (sx * 0.215, y_mid + 0.055),
            (sx * 0.195, y_mid + 0.010), (sx * 0.155, y_mid - 0.035), (sx * 0.060, y_mid - 0.040),
        ], 0.014, mat))


def add_bow_and_charm(shaft: RPart, glow: RPart, charm: str) -> None:
    # Cute 3D ribbon bow on shaft at y=0.33
    for sx in (-1.0, 1.0):
        shaft.extend(make_ellipsoid(0.036, 0.022, 0.016, 6, 10, "RacketShaft").translate(sx * 0.030, 0.330, 0.016))
    if charm == "moon":
        # Dangling golden crescent moon charm (matches Phantom Carbon card!)
        pts = [
            (0.02, 0.29), (0.075, 0.27), (0.095, 0.21), (0.065, 0.16),
            (0.01, 0.165), (0.048, 0.20), (0.045, 0.25),
        ]
        glow.extend(make_blade_fin(pts, 0.012, "RacketGlow").translate(0.0, 0.0, 0.016))
    elif charm == "dragon":
        # Dangling golden dragon charm (matches Dragon Gold card!)
        pts = [(0.02, 0.30), (0.075, 0.27), (0.095, 0.21), (0.055, 0.16), (0.090, 0.13), (0.035, 0.13), (0.015, 0.22)]
        glow.extend(make_blade_fin(pts, 0.014, "RacketGlow").translate(0.0, 0.0, 0.016))


def build_racket_parts(style: str) -> List[RPart]:
    if style == "solar":
        grip, shaft, glow = make_base_handle(v_throat=True)
        frame, strings, g2 = make_closed_frame_and_strings(loop_oval(0.162, 0.200), 0.019, 0.022)
        glow.extend(g2)
        add_twin_wings(glow, y_mid=0.435, mat="RacketGlow")
        return [grip, shaft, frame, strings, glow]

    if style == "aero":
        grip, shaft, glow = make_base_handle(v_throat=True)
        frame, strings, g2 = make_closed_frame_and_strings(loop_oval(0.158, 0.205), 0.017, 0.020)
        glow.extend(g2)
        add_twin_wings(shaft, y_mid=0.440, mat="RacketShaft")
        return [grip, shaft, frame, strings, glow]

    if style == "phantom":
        grip, shaft, glow = make_base_handle(v_throat=True)
        frame, strings, g2 = make_closed_frame_and_strings(loop_oval(0.160, 0.200), 0.018, 0.021)
        glow.extend(g2)
        add_bow_and_charm(shaft, glow, "moon")
        return [grip, shaft, frame, strings, glow]

    if style == "dragon":
        grip, shaft, glow = make_base_handle(v_throat=True)
        frame, strings, g2 = make_closed_frame_and_strings(loop_oval(0.162, 0.202), 0.019, 0.022)
        glow.extend(g2)
        add_royal_crown(glow, y_base=0.822, mat="RacketGlow")
        add_bow_and_charm(shaft, glow, "dragon")
        return [grip, shaft, frame, strings, glow]

    if style == "glacier":
        grip, shaft, glow = make_base_handle(v_throat=True)
        frame, strings, g2 = make_closed_frame_and_strings(loop_oval(0.160, 0.202), 0.019, 0.022)
        glow.extend(g2)
        # 3 crystal ice spikes at top tip (matches Glacier Edge card!)
        glow.extend(make_blade_fin([(-0.055, 0.822), (-0.068, 0.880), (-0.025, 0.835), (0.0, 0.915), (0.025, 0.835), (0.068, 0.880), (0.055, 0.822)], 0.015, "RacketGlow"))
        # 6-spoke crystal snowflake charm beside shaft!
        for k in range(6):
            a = (k / 6.0) * 2.0 * math.pi
            glow.extend(make_ellipsoid(0.010, 0.048, 0.010, 6, 8, "RacketGlow").rotate_z(a).translate(0.062, 0.345, 0.014))
        return [grip, shaft, frame, strings, glow]

    if style == "plasma":
        grip, shaft, glow = make_base_handle(v_throat=True)
        frame, strings, g2 = make_closed_frame_and_strings(loop_oval(0.162, 0.202), 0.019, 0.022)
        glow.extend(g2)
        # Glowing plasma core orb at V-throat + twin yellow zigzag lightning bolts (matches Plasma Volt card!)
        glow.extend(make_ellipsoid(0.026, 0.026, 0.026, 8, 12, "RacketGlow").translate(0.0, 0.355, 0.012))
        for sx in (-1.0, 1.0):
            bolt = make_blade_fin([
                (sx * 0.085, 0.36), (sx * 0.165, 0.44), (sx * 0.120, 0.45),
                (sx * 0.185, 0.53), (sx * 0.105, 0.48), (sx * 0.135, 0.46),
            ], 0.014, "RacketGlow")
            glow.extend(bolt)
        return [grip, shaft, frame, strings, glow]

    if style == "sakura":
        grip, shaft, glow = make_base_handle(v_throat=True)
        frame, strings, g2 = make_closed_frame_and_strings(loop_oval(0.162, 0.200), 0.019, 0.022)
        glow.extend(g2)
        # Big 5-petal sakura blossom + twin ribbon tails right on V-throat (matches Sakura Bloom card!)
        for k in range(5):
            a = (k / 5.0) * 2.0 * math.pi
            glow.extend(make_ellipsoid(0.022, 0.042, 0.016, 6, 8, "RacketGlow").translate(0.0, 0.028, 0.0).rotate_z(a).translate(0.0, 0.390, 0.018))
        for sx in (-1.0, 1.0):
            shaft.extend(make_blade_fin([(0.0, 0.380), (sx * 0.068, 0.295), (sx * 0.032, 0.285), (0.0, 0.365)], 0.011, "RacketShaft").translate(0.0, 0.0, 0.012))
        return [grip, shaft, frame, strings, glow]

    if style == "phoenix":
        grip, shaft, glow = make_base_handle(v_throat=True)
        frame, strings, g2 = make_closed_frame_and_strings(loop_oval(0.164, 0.204), 0.020, 0.023)
        glow.extend(g2)
        # Royal crown on top + 3-layer sweeping flame feathers on both sides (matches Imperial Phoenix card!)
        add_royal_crown(glow, y_base=0.824, mat="RacketGlow")
        for sx in (-1.0, 1.0):
            for fy, fx_out, dy in [(0.40, 0.165, 0.035), (0.45, 0.195, 0.055), (0.50, 0.175, 0.065)]:
                glow.extend(make_blade_fin([(sx * 0.075, fy - 0.012), (sx * fx_out, fy + dy), (sx * 0.075, fy + 0.022)], 0.013, "RacketGlow"))
        return [grip, shaft, frame, strings, glow]

    if style == "rainbow":
        # RAINBOW INFERNO — directly inspired by user's uploaded blazing RGB flame racket!
        grip, shaft, glow = make_base_handle(v_throat=True, glow_shaft=True)
        frame, strings, g2 = make_closed_frame_and_strings(loop_oval(0.172, 0.212, 0.635), 0.022, 0.024, outer_glow_rim=True)
        glow.extend(g2)
        # Massive blazing flame crest erupting off top & upper-left/right of the frame!
        flame_spikes = [
            [(-0.08, 0.82), (-0.02, 0.99), (0.04, 0.84)],
            [(0.02, 0.83), (0.11, 0.97), (0.12, 0.80)],
            [(-0.14, 0.76), (-0.27, 0.90), (-0.11, 0.83)],
            [(0.13, 0.75), (0.26, 0.88), (0.16, 0.69)],
            [(-0.17, 0.64), (-0.29, 0.72), (-0.16, 0.74)],
            [(0.17, 0.62), (0.28, 0.70), (0.17, 0.72)],
        ]
        for sp in flame_spikes:
            glow.extend(make_blade_fin(sp, 0.018, "RacketGlow"))
        # Glowing pommel ring
        glow.extend(make_cyl_y(0.036, 0.036, -0.064, -0.034, 14, "RacketGlow"))
        return [grip, shaft, frame, strings, glow]

    if style == "cyber":
        # CYBER NEON BLADE — sharp hexagonal stealth frame + dual glowing shaft + neon outer rim!
        grip, shaft, glow = make_base_handle(dual_shaft=True, glow_shaft=True)
        frame, strings, g2 = make_closed_frame_and_strings(loop_hex(), 0.020, 0.023, profile_sides=6, outer_glow_rim=True)
        glow.extend(g2)
        for sx in (-1.0, 1.0):
            glow.extend(make_blade_fin([(sx * 0.160, 0.68), (sx * 0.235, 0.76), (sx * 0.145, 0.80)], 0.015, "RacketGlow"))
        return [grip, shaft, frame, strings, glow]

    if style == "starwand":
        # STARLIGHT MAGIC WAND — 5-point star frame + crescent collar + glowing star pommel!
        grip, shaft, glow = make_base_handle(v_throat=False)
        frame, strings, g2 = make_closed_frame_and_strings(loop_star_wand(), 0.019, 0.021, outer_glow_rim=True)
        glow.extend(g2)
        for sx in (-1.0, 1.0):
            glow.extend(make_blade_fin([(0.0, 0.415), (sx * 0.125, 0.455), (sx * 0.085, 0.505), (0.0, 0.455)], 0.014, "RacketGlow"))
        for k in range(5):
            a = (k / 5.0) * 2.0 * math.pi
            glow.extend(make_ellipsoid(0.016, 0.038, 0.014, 6, 8, "RacketGlow").translate(0.0, 0.022, 0.0).rotate_z(a).translate(0.0, -0.072, 0.0))
        return [grip, shaft, frame, strings, glow]

    # "neko" — NEKO PAW PRO
    grip, shaft, glow = make_base_handle(v_throat=True)
    frame, strings, g2 = make_closed_frame_and_strings(loop_oval(0.166, 0.178, 0.620), 0.020, 0.022)
    glow.extend(g2)
    for sx in (-1.0, 1.0):
        frame.extend(make_blade_fin([(sx * 0.055, 0.775), (sx * 0.155, 0.895), (sx * 0.162, 0.730)], 0.018, "RacketFrame"))
        glow.extend(make_blade_fin([(sx * 0.078, 0.785), (sx * 0.140, 0.862), (sx * 0.144, 0.752)], 0.020, "RacketGlow"))
    glow.extend(make_ellipsoid(0.030, 0.024, 0.022, 6, 10, "RacketGlow").translate(0.0, 0.405, 0.015))
    for tx, ty in [(-0.028, 0.436), (0.0, 0.446), (0.028, 0.436)]:
        glow.extend(make_ellipsoid(0.012, 0.013, 0.015, 6, 8, "RacketGlow").translate(tx, ty, 0.016))
    return [grip, shaft, frame, strings, glow]


def export_racket_glb(style: str) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = build_racket_parts(style)
    mat_colors = {
        "RacketGrip": (0.14, 0.16, 0.22, 1.0),
        "RacketShaft": (1.0, 0.84, 0.22, 1.0),
        "RacketFrame": (0.95, 0.30, 0.24, 1.0),
        "RacketStrings": (0.98, 0.98, 1.0, 1.0),
        "RacketGlow": (1.0, 0.65, 0.15, 1.0),
    }
    objs = []
    for rp in parts:
        if not rp.pos or not rp.faces:
            continue
        mesh = bpy.data.meshes.new(f"{rp.mat}Mesh")
        obj = bpy.data.objects.new(rp.mat, mesh)
        bpy.context.collection.objects.link(obj)
        mat = bpy.data.materials.new(name=rp.mat)
        if not mat.use_nodes:
            mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf is not None:
            bsdf.inputs["Base Color"].default_value = mat_colors[rp.mat]
        obj.data.materials.append(mat)

        bm = bmesh.new()
        uv_layer = bm.loops.layers.uv.new("UVMap")
        verts = [bm.verts.new((gx, -gz, gy)) for (gx, gy, gz) in rp.pos]
        for f_idx in rp.faces:
            fv = []
            for i in f_idx:
                if verts[i] not in fv:
                    fv.append(verts[i])
            if len(fv) < 3:
                continue
            try:
                face = bm.faces.new(fv)
                face.smooth = True
                uv_map = {verts[i]: rp.uv[i] for i in f_idx}
                for loop in face.loops:
                    u, v = uv_map[loop.vert]
                    loop[uv_layer].uv = (u, 1.0 - v)
            except ValueError:
                pass
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        objs.append(obj)

    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    out_p = os.path.join(RACKET_DIR, f"racket_{style}.glb")
    bpy.ops.export_scene.gltf(filepath=out_p, export_format="GLB", use_selection=True, export_yup=True)
    print(f"  [RACKET OK] racket_{style}.glb ({os.path.getsize(out_p) // 1024} KB)")


def main() -> None:
    styles = ["solar", "aero", "phantom", "dragon", "glacier", "plasma", "sakura", "phoenix", "rainbow", "cyber", "starwand", "neko"]
    print(f"[BlenderRackets] Building {len(styles)} distinct 3D badminton racket skins...")
    for s in styles:
        export_racket_glb(s)
    print("[BlenderRackets] All 12 rackets built!")


if __name__ == "__main__":
    main()

