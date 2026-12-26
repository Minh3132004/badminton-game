"""Generate all 10 portrait-accurate Chibi 3D character models (.glb) + 1024x1024
supersampled anime face & jersey textures (.png) for BadmintonPro (Windows, Mobile, Web).

Preserves the exact 6-pivot Godot rig contract expected by PlayerUnit:
  ChibiRoot
    ├── HeadPivot (0, 0.99, 0)       -> Head, Ears, Hair, HairAccent
    ├── TorsoPivot (0, 0.34, 0)      -> Torso, Shorts
    ├── LeftHandPivot (-0.34, 0.57, -0.05)  -> LeftHand
    ├── RightHandPivot (0.34, 0.57, -0.05)  -> RightHand
    ├── LeftLegPivot (-0.105, 0.34, 0)      -> LeftLeg, LeftKneePad, LeftShoe
    └── RightLegPivot (0.105, 0.34, 0)      -> RightLeg, RightKneePad, RightShoe

Material slot names:
  ChibiFace, ChibiSkin, ChibiHair, ChibiAccent,
  ChibiJersey, ChibiShorts, ChibiKneePad, ChibiShoe
"""
from __future__ import annotations

import json
import math
import os
import struct
from typing import Dict, List, Optional, Sequence, Tuple

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CHAR_DIR = os.path.join(ROOT, "assets", "models", "characters")
TEX_DIR = os.path.join(ROOT, "assets", "textures")
FONT_CANDIDATES = [
    os.path.join(ROOT, "assets", "fonts", "Baloo2-ExtraBold.ttf"),
    os.path.join(ROOT, "assets", "fonts", "BeVietnamPro-ExtraBold.ttf"),
    os.path.join(ROOT, "assets", "fonts", "Baloo2-Bold.ttf"),
]

os.makedirs(CHAR_DIR, exist_ok=True)
os.makedirs(TEX_DIR, exist_ok=True)

Vec3 = Tuple[float, float, float]
Vec2 = Tuple[float, float]
RGB = Tuple[int, int, int]
RGBf = Tuple[float, float, float]


def rgb_to_f(c: RGB) -> RGBf:
    return (c[0] / 255.0, c[1] / 255.0, c[2] / 255.0)


def v_add(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_sub(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_mul(a: Vec3, s: float) -> Vec3:
    return (a[0] * s, a[1] * s, a[2] * s)


def v_dot(a: Vec3, b: Vec3) -> float:
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def v_cross(a: Vec3, b: Vec3) -> Vec3:
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def v_len(a: Vec3) -> float:
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def v_norm(a: Vec3) -> Vec3:
    l = v_len(a)
    return (a[0] / l, a[1] / l, a[2] / l) if l > 1e-8 else (0.0, 1.0, 0.0)


def catmull_rom(pts: Sequence[Vec3], samples: int) -> List[Vec3]:
    if len(pts) < 2:
        return list(pts)
    p = [pts[0]] + list(pts) + [pts[-1]]
    segs = len(pts) - 1
    out: List[Vec3] = []
    for k in range(samples + 1):
        t_all = (k / samples) * segs
        i = min(int(t_all), segs - 1)
        t = t_all - i
        p0, p1, p2, p3 = p[i], p[i + 1], p[i + 2], p[i + 3]
        t2, t3 = t * t, t * t * t
        x = 0.5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2 + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
        y = 0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2 + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
        z = 0.5 * ((2 * p1[2]) + (-p0[2] + p2[2]) * t + (2 * p0[2] - 5 * p1[2] + 4 * p2[2] - p3[2]) * t2 + (-p0[2] + 3 * p1[2] - 3 * p2[2] + p3[2]) * t3)
        out.append((x, y, z))
    return out


class MeshBuilder:
    def __init__(self) -> None:
        self.pos: List[Vec3] = []
        self.norm: List[Vec3] = []
        self.uv: List[Vec2] = []
        self.idx: List[int] = []

    def extend(self, other: "MeshBuilder") -> None:
        base = len(self.pos)
        self.pos.extend(other.pos)
        self.norm.extend(other.norm)
        self.uv.extend(other.uv)
        self.idx.extend(base + i for i in other.idx)

    def translate(self, dx: float, dy: float, dz: float) -> "MeshBuilder":
        self.pos = [(x + dx, y + dy, z + dz) for x, y, z in self.pos]
        return self

    def scale(self, sx: float, sy: float, sz: float) -> "MeshBuilder":
        self.pos = [(x * sx, y * sy, z * sz) for x, y, z in self.pos]
        isx = 1.0 / sx if abs(sx) > 1e-6 else 1.0
        isy = 1.0 / sy if abs(sy) > 1e-6 else 1.0
        isz = 1.0 / sz if abs(sz) > 1e-6 else 1.0
        self.norm = [v_norm((nx * isx, ny * isy, nz * isz)) for nx, ny, nz in self.norm]
        return self

    def mirror_x(self) -> "MeshBuilder":
        m = MeshBuilder()
        m.pos = [(-x, y, z) for x, y, z in self.pos]
        m.norm = [(-nx, ny, nz) for nx, ny, nz in self.norm]
        m.uv = list(self.uv)
        for i in range(0, len(self.idx), 3):
            m.idx.extend([self.idx[i], self.idx[i + 2], self.idx[i + 1]])
        return m

    def rotate_xyz(self, rx: float, ry: float, rz: float) -> "MeshBuilder":
        cx, sx = math.cos(rx), math.sin(rx)
        cy, sy = math.cos(ry), math.sin(ry)
        cz, sz = math.cos(rz), math.sin(rz)

        def rot(v: Vec3) -> Vec3:
            x, y, z = v
            # X
            y, z = y * cx - z * sx, y * sx + z * cx
            # Y
            x, z = x * cy + z * sy, -x * sy + z * cy
            # Z
            x, y = x * cz - y * sz, x * sz + y * cz
            return (x, y, z)

        self.pos = [rot(p) for p in self.pos]
        self.norm = [v_norm(rot(n)) for n in self.norm]
        return self

    def recompute_smooth_normals(self) -> "MeshBuilder":
        acc = [[0.0, 0.0, 0.0] for _ in range(len(self.pos))]
        for i in range(0, len(self.idx), 3):
            ia, ib, ic = self.idx[i], self.idx[i + 1], self.idx[i + 2]
            a, b, c = self.pos[ia], self.pos[ib], self.pos[ic]
            n = v_cross(v_sub(b, a), v_sub(c, a))
            for k in (ia, ib, ic):
                acc[k][0] += n[0]
                acc[k][1] += n[1]
                acc[k][2] += n[2]
        self.norm = [v_norm((v[0], v[1], v[2])) for v in acc]
        return self


# ===================== PRIMITIVE & SCULPTED MESH BUILDERS =====================

def make_ellipsoid(rx: float, ry: float, rz: float, stacks: int = 16, slices: int = 24) -> MeshBuilder:
    mb = MeshBuilder()
    for i in range(stacks + 1):
        v = i / stacks
        phi = (v - 0.5) * math.pi  # -pi/2 .. pi/2
        cp, sp = math.cos(phi), math.sin(phi)
        for j in range(slices + 1):
            u = j / slices
            th = u * 2.0 * math.pi
            ct, st = math.cos(th), math.sin(th)
            x = rx * cp * st
            y = ry * sp
            z = -rz * cp * ct
            nx, ny, nz = v_norm((cp * st / max(rx, 1e-4), sp / max(ry, 1e-4), -cp * ct / max(rz, 1e-4)))
            mb.pos.append((x, y, z))
            mb.norm.append((nx, ny, nz))
            mb.uv.append((u, 1.0 - v))
    stride = slices + 1
    for i in range(stacks):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            mb.idx.extend([a, c, b, b, c, d])
    return mb


def make_chibi_head(stacks: int = 24, slices: int = 32) -> MeshBuilder:
    """Cute Nendoroid-proportioned head with soft chubby cheeks & gentle rounded chin.
    Front is -Z, planar face UV centered at (0.5, 0.5), back clamped to pure skin (0.02, 0.02).
    """
    mb = MeshBuilder()
    rx, ry, rz = 0.305, 0.272, 0.285
    for i in range(stacks + 1):
        v = i / stacks
        phi = (v - 0.5) * math.pi  # -pi/2 (chin) .. +pi/2 (crown)
        cp, sp = math.cos(phi), math.sin(phi)
        # Chibi cheek fullness below eye line, gently tapered chin, slightly rounder crown
        cheek_band = math.exp(-((sp + 0.24) / 0.32) ** 2)
        chin_taper = 1.0 - 0.14 * max(0.0, -sp - 0.52) / 0.48
        forehead_soft = 1.0 - 0.04 * max(0.0, sp - 0.35)
        for j in range(slices + 1):
            u = j / slices
            th = u * 2.0 * math.pi  # 0 = front (-Z)
            ct, st = math.cos(th), math.sin(th)
            # Soft cheek bulge on front-sides
            front_mask = max(0.0, ct)
            side_mask = abs(st)
            cheek_out = 0.026 * cheek_band * (0.45 + 0.55 * side_mask) * (0.35 + 0.65 * front_mask)
            x = (rx * chin_taper * forehead_soft + cheek_out) * cp * st
            y = ry * sp
            # Gently flatten face plane slightly so anime eyes sit cleanly without wrap distortion
            z_raw = -(rz * chin_taper + cheek_out * 0.45) * cp * ct
            if z_raw < -0.18:
                z = -0.18 + (z_raw + 0.18) * 0.88
            else:
                z = z_raw
            mb.pos.append((x, y, z))
            mb.norm.append(v_norm((x / rx, y / ry, z / rz)))
            if z < 0.02:
                fu = 0.5 + x / 0.52
                fv = 0.455 - y / 0.47
                fu = max(0.04, min(0.96, fu))
                fv = max(0.04, min(0.96, fv))
                mb.uv.append((fu, fv))
            else:
                mb.uv.append((0.02, 0.02))
    stride = slices + 1
    for i in range(stacks):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            mb.idx.extend([a, c, b, b, c, d])
    mb.recompute_smooth_normals()
    return mb


def make_chibi_ears() -> MeshBuilder:
    ear_r = make_ellipsoid(0.056, 0.072, 0.042, stacks=10, slices=14)
    ear_r.rotate_xyz(0.0, 0.24, -0.12)
    ear_r.translate(0.295, -0.028, 0.015)
    ear_l = ear_r.mirror_x()
    out = MeshBuilder()
    out.extend(ear_r)
    out.extend(ear_l)
    return out


def make_hair_strand(
    pts: Sequence[Vec3],
    w0: float,
    w_mid: float,
    w1: float,
    thick: float,
    segs_len: int = 10,
    segs_ring: int = 8,
    bias_out: Optional[Vec3] = None,
) -> MeshBuilder:
    """Sculpted tapered almond-cross-section anime hair strand along a 3D Catmull-Rom spline."""
    curve = catmull_rom(pts, segs_len)
    mb = MeshBuilder()
    n = len(curve)
    for i, p in enumerate(curve):
        t = i / max(1, n - 1)
        # Smooth width curve: root -> mid bulge -> tapered point
        if t < 0.35:
            u_s = t / 0.35
            w = w0 + (w_mid - w0) * (3 * u_s * u_s - 2 * u_s * u_s * u_s)
        else:
            u_s = (t - 0.35) / 0.65
            w = w_mid * (1.0 - u_s * u_s) + w1 * (u_s * u_s)
        th = thick * max(0.08, (1.0 - 0.85 * t * t))
        if i == n - 1:
            w = max(0.002, w1)
            th = max(0.002, thick * 0.08)

        # Tangent
        if i == 0:
            tan = v_norm(v_sub(curve[1], curve[0]))
        elif i == n - 1:
            tan = v_norm(v_sub(curve[-1], curve[-2]))
        else:
            tan = v_norm(v_sub(curve[i + 1], curve[i - 1]))

        # Outward radial direction from head center (or custom bias)
        ref = bias_out if bias_out is not None else v_norm((p[0], p[1] - 0.02, p[2]))
        side = v_cross(tan, ref)
        if v_len(side) < 1e-4:
            side = v_cross(tan, (0.0, 1.0, 0.0))
        if v_len(side) < 1e-4:
            side = (1.0, 0.0, 0.0)
        side = v_norm(side)
        out_dir = v_norm(v_cross(side, tan))

        for j in range(segs_ring + 1):
            ang = (j / segs_ring) * 2.0 * math.pi
            ca, sa = math.cos(ang), math.sin(ang)
            # Almond/lens cross-section: crisp edges on sides, rounded outer back
            off = v_add(v_mul(side, ca * w), v_mul(out_dir, sa * th))
            pos = v_add(p, off)
            nm = v_norm(v_add(v_mul(side, ca / max(w, 1e-4)), v_mul(out_dir, sa / max(th, 1e-4))))
            mb.pos.append(pos)
            mb.norm.append(nm)
            mb.uv.append((j / segs_ring, t))

    stride = segs_ring + 1
    for i in range(n - 1):
        for j in range(segs_ring):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            mb.idx.extend([a, b, c, b, d, c])
    return mb


def make_hair_cap(
    back_drop: float = -0.14,
    side_drop: float = -0.06,
    front_line: float = 0.09,
    puff: float = 1.08,
    back_flare: float = 0.0,
    stacks: int = 16,
    slices: int = 28,
) -> MeshBuilder:
    """Smooth sculpted base hair helmet hugging the chibi head without bald spots."""
    mb = MeshBuilder()
    rx, ry, rz = 0.312 * puff, 0.285 * puff, 0.296 * puff
    for i in range(stacks + 1):
        v = i / stacks  # 0 = crown top, 1 = bottom hem
        for j in range(slices + 1):
            u = j / slices
            th = u * 2.0 * math.pi  # 0 = front (-Z), pi = back (+Z)
            ct, st = math.cos(th), math.sin(th)
            # Target bottom y depends on azimuth (higher on forehead, lower on sides & back)
            back_w = max(0.0, -ct)
            front_w = max(0.0, ct)
            side_w = abs(st)
            y_bot = front_line * front_w + back_drop * back_w + side_drop * side_w * (1.0 - 0.4 * front_w)
            y_top = ry + 0.025
            # Smooth spherical angle from crown down to hem
            phi_top = math.pi * 0.5
            phi_bot = math.asin(max(-0.92, min(0.85, y_bot / max(ry, 1e-4))))
            phi = phi_top + (phi_bot - phi_top) * v
            cp, sp = math.cos(phi), math.sin(phi)
            flare = 1.0 + back_flare * (v ** 1.8) * (0.4 + 0.6 * back_w + 0.3 * side_w)
            x = rx * cp * st * flare
            y = ry * sp + 0.02 * (1.0 - v)
            z = -rz * cp * ct * flare
            if y < y_bot and v > 0.85:
                y = y_bot
            mb.pos.append((x, y, z))
            mb.norm.append(v_norm((x, y, z)))
            mb.uv.append((u, v))
    stride = slices + 1
    for i in range(stacks):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            mb.idx.extend([a, b, c, b, d, c])
    mb.recompute_smooth_normals()
    return mb


def make_headband(y_center: float = 0.105, band_h: float = 0.072, tilt_x: float = 0.10, rx: float = 0.335, rz: float = 0.318) -> MeshBuilder:
    """Snug athletic headband wrapping the forehead + 2 cute flowing back ties."""
    mb = MeshBuilder()
    segs = 36
    # Thick ribbon ring (4-point cross section for clean silhouette & outline)
    ring_prof = [(-0.012, -band_h * 0.5), (0.014, -band_h * 0.48), (0.016, band_h * 0.48), (-0.012, band_h * 0.5)]
    n_p = len(ring_prof)
    for i in range(segs + 1):
        u = i / segs
        th = u * 2.0 * math.pi
        ct, st = math.cos(th), math.sin(th)
        cx = rx * st
        cz = -rz * ct
        cy = y_center + tilt_x * ct
        out = v_norm((st / rx, 0.0, -ct / rz))
        for j in range(n_p + 1):
            dr, dy = ring_prof[j % n_p]
            px = cx + out[0] * dr
            py = cy + dy
            pz = cz + out[2] * dr
            mb.pos.append((px, py, pz))
            mb.norm.append(out)
            mb.uv.append((u, j / n_p))
    stride = n_p + 1
    for i in range(segs):
        for j in range(n_p):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            mb.idx.extend([a, c, b, b, c, d])

    # Knot + 2 cute flowing ribbons at back (+Z)
    knot = make_ellipsoid(0.048, 0.042, 0.040, 8, 12).translate(0.0, y_center - tilt_x, rz + 0.015)
    mb.extend(knot)
    tie_r = make_hair_strand(
        [(0.015, y_center - tilt_x, rz + 0.01), (0.09, y_center - tilt_x - 0.03, rz + 0.13), (0.16, y_center - tilt_x - 0.12, rz + 0.24)],
        w0=0.026, w_mid=0.036, w1=0.012, thick=0.012, segs_len=8, segs_ring=6, bias_out=(0.0, 0.5, 0.86)
    )
    mb.extend(tie_r)
    mb.extend(tie_r.mirror_x())
    mb.recompute_smooth_normals()
    return mb


def make_scrunchie(center: Vec3, radius: float = 0.088, tube_r: float = 0.034) -> MeshBuilder:
    """Cute ruffled hair scrunchie torus for Sunny Yuna's high ponytail."""
    mb = MeshBuilder()
    segs, tsegs = 28, 10
    for i in range(segs + 1):
        u = i / segs
        a = u * 2.0 * math.pi
        ca, sa = math.cos(a), math.sin(a)
        ruffle = 1.0 + 0.22 * math.sin(a * 9.0)
        for j in range(tsegs + 1):
            v = j / tsegs
            b = v * 2.0 * math.pi
            cb, sb = math.cos(b), math.sin(b)
            r = radius + tube_r * ruffle * cb
            x = r * ca
            y = r * sa
            z = tube_r * ruffle * sb
            mb.pos.append((x, y, z))
            mb.norm.append(v_norm((ca * cb, sa * cb, sb)))
            mb.uv.append((u, v))
    stride = tsegs + 1
    for i in range(segs):
        for j in range(tsegs):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            mb.idx.extend([a, c, b, b, c, d])
    mb.rotate_xyz(-0.55, 0.26, 0.0)
    mb.translate(*center)
    return mb


def make_sakura_clip(center: Vec3) -> MeshBuilder:
    """Cute 5-petal sakura blossom hairpin on right temple for Sakura Mei."""
    mb = MeshBuilder()
    for k in range(5):
        ang = (k / 5.0) * 2.0 * math.pi + 0.15
        petal = make_ellipsoid(0.036, 0.056, 0.016, 8, 10)
        petal.translate(0.0, 0.044, 0.0)
        petal.rotate_xyz(0.0, 0.0, ang)
        mb.extend(petal)
    core = make_ellipsoid(0.022, 0.022, 0.020, 6, 10).translate(0.0, 0.0, -0.008)
    mb.extend(core)
    mb.rotate_xyz(0.18, -0.78, -0.22)
    mb.translate(*center)
    return mb


def make_snowflake_clip(center: Vec3) -> MeshBuilder:
    """Crystalline 6-spoke snowflake hair clip on right temple for Frost Yuki."""
    mb = MeshBuilder()
    for k in range(6):
        ang = (k / 6.0) * 2.0 * math.pi
        arm = make_ellipsoid(0.015, 0.068, 0.014, 6, 8)
        arm.translate(0.0, 0.048, 0.0)
        arm.rotate_xyz(0.0, 0.0, ang)
        mb.extend(arm)
        # Side crystal tines
        for s in (-1.0, 1.0):
            tine = make_ellipsoid(0.010, 0.028, 0.012, 5, 6)
            tine.rotate_xyz(0.0, 0.0, s * 0.72)
            tine.translate(s * 0.018, 0.064, 0.0)
            tine.rotate_xyz(0.0, 0.0, ang)
            mb.extend(tine)
    gem = make_ellipsoid(0.026, 0.026, 0.022, 8, 10).translate(0.0, 0.0, -0.008)
    mb.extend(gem)
    mb.rotate_xyz(0.15, -0.75, -0.18)
    mb.translate(*center)
    return mb


def make_star_clip(center: Vec3) -> MeshBuilder:
    """Cute 4-point celestial star hairpin for Nova Sora."""
    mb = MeshBuilder()
    for k in range(4):
        ang = (k / 4.0) * 2.0 * math.pi
        ray = make_ellipsoid(0.018, 0.064, 0.016, 6, 8)
        ray.translate(0.0, 0.040, 0.0)
        ray.rotate_xyz(0.0, 0.0, ang)
        mb.extend(ray)
    mb.extend(make_ellipsoid(0.026, 0.026, 0.022, 6, 8))
    mb.rotate_xyz(0.22, -0.68, -0.15)
    mb.translate(*center)
    return mb


# ===================== 10 UNIQUE HERO HAIRSTYLES =====================

def add_layered_bangs(mb: MeshBuilder, count: int = 7, y_top: float = 0.22, y_tip: float = 0.055, z_front: float = -0.315, spread_x: float = 0.24, w_mid: float = 0.044, thick: float = 0.024, part_shift: float = 0.0) -> None:
    for k in range(count):
        u = (k / max(1, count - 1)) * 2.0 - 1.0  # -1..1
        bx = u * spread_x
        arch_z = z_front + 0.065 * (u * u)
        tip_x = bx + part_shift * (0.04 if bx >= 0 else -0.02) + u * 0.018
        tip_y = y_tip + 0.028 * (u * u) - (0.018 if k % 2 == 0 else 0.0)
        pts = [
            (bx * 0.55, y_top + 0.04, arch_z + 0.08),
            (bx * 0.92, (y_top + tip_y) * 0.55, arch_z - 0.012),
            (tip_x, tip_y, arch_z + 0.008),
        ]
        mb.extend(make_hair_strand(pts, w0=w_mid * 0.85, w_mid=w_mid, w1=0.004, thick=thick, segs_len=8, segs_ring=8))


def add_spiky_crown(mb: MeshBuilder, spikes: Sequence[Tuple[Vec3, Vec3, Vec3, float, float]]) -> None:
    for p0, p1, p2, wm, th in spikes:
        mb.extend(make_hair_strand([p0, p1, p2], w0=wm * 1.32, w_mid=wm * 1.25, w1=0.005, thick=th * 1.15, segs_len=8, segs_ring=8))


def build_hair_yuna() -> Tuple[MeshBuilder, MeshBuilder]:
    """Sunny Yuna: warm brown bangs + cheek side locks + high playful ponytail + yellow scrunchie."""
    hair = make_hair_cap(back_drop=-0.12, side_drop=-0.04, front_line=0.09, puff=1.09)
    add_layered_bangs(hair, count=7, y_top=0.23, y_tip=0.068, z_front=-0.318, spread_x=0.22, w_mid=0.048, thick=0.026)

    # Cute cheek-framing side locks (symmetric, framing cheeks without covering eyes)
    for s in (-1.0, 1.0):
        hair.extend(make_hair_strand(
            [(s * 0.25, 0.16, -0.14), (s * 0.33, -0.01, -0.11), (s * 0.28, -0.19, -0.10)],
            w0=0.042, w_mid=0.048, w1=0.005, thick=0.025, segs_len=9
        ))
        hair.extend(make_hair_strand(
            [(s * 0.29, 0.10, -0.02), (s * 0.35, -0.06, 0.00), (s * 0.30, -0.20, -0.01)],
            w0=0.038, w_mid=0.044, w1=0.005, thick=0.024, segs_len=9
        ))

    # High voluminous ponytail rising from upper-back-right and cascading down
    tie_pos = (0.13, 0.27, 0.19)
    tail_defs = [
        ((0.13, 0.27, 0.21), (0.24, 0.38, 0.37), (0.31, 0.18, 0.51), (0.27, -0.14, 0.48), 0.086, 0.060),
        ((0.10, 0.28, 0.20), (0.18, 0.41, 0.34), (0.20, 0.24, 0.50), (0.15, -0.10, 0.52), 0.074, 0.050),
        ((0.15, 0.25, 0.21), (0.29, 0.31, 0.36), (0.37, 0.10, 0.46), (0.34, -0.16, 0.39), 0.066, 0.046),
        ((0.11, 0.23, 0.22), (0.22, 0.23, 0.38), (0.27, 0.02, 0.46), (0.22, -0.22, 0.40), 0.068, 0.048),
        ((0.08, 0.26, 0.21), (0.10, 0.33, 0.38), (0.08, 0.14, 0.48), (0.04, -0.15, 0.44), 0.058, 0.042),
    ]
    for p0, p1, p2, p3, wm, th in tail_defs:
        hair.extend(make_hair_strand([p0, p1, p2, p3], w0=wm * 0.65, w_mid=wm, w1=0.006, thick=th, segs_len=12, segs_ring=8, bias_out=(0.2, 0.6, 0.78)))

    accent = make_scrunchie(tie_pos, radius=0.098, tube_r=0.038)
    return hair, accent


def build_hair_kai() -> Tuple[MeshBuilder, MeshBuilder]:
    """Striker Kai: energetic dark navy spiky hair + bright cyan headband."""
    hair = make_hair_cap(back_drop=-0.10, side_drop=-0.02, front_line=0.11, puff=1.13)
    add_layered_bangs(hair, count=5, y_top=0.16, y_tip=0.068, z_front=-0.328, spread_x=0.20, w_mid=0.046, thick=0.024)

    spikes = [
        # Top spiky crown fanning dynamically
        ((0.0, 0.26, -0.05), (0.03, 0.38, -0.09), (0.06, 0.47, -0.04), 0.062, 0.042),
        ((-0.09, 0.25, -0.08), (-0.15, 0.37, -0.12), (-0.21, 0.44, -0.08), 0.058, 0.038),
        ((0.10, 0.25, -0.06), (0.18, 0.37, -0.09), (0.25, 0.43, -0.03), 0.058, 0.038),
        ((-0.18, 0.20, -0.05), (-0.28, 0.31, -0.06), (-0.37, 0.36, -0.02), 0.054, 0.036),
        ((0.18, 0.20, -0.05), (0.29, 0.31, -0.05), (0.38, 0.35, 0.00), 0.054, 0.036),
        ((-0.24, 0.14, 0.04), (-0.35, 0.20, 0.05), (-0.42, 0.21, 0.08), 0.050, 0.034),
        ((0.24, 0.14, 0.04), (0.35, 0.20, 0.05), (0.42, 0.21, 0.08), 0.050, 0.034),
        # Back & crown spikes
        ((0.0, 0.24, 0.12), (0.0, 0.36, 0.22), (0.0, 0.41, 0.32), 0.064, 0.042),
        ((-0.13, 0.20, 0.15), (-0.21, 0.29, 0.26), (-0.26, 0.31, 0.36), 0.056, 0.038),
        ((0.13, 0.20, 0.15), (0.21, 0.29, 0.26), (0.26, 0.31, 0.36), 0.056, 0.038),
        ((-0.18, 0.08, 0.22), (-0.26, 0.06, 0.33), (-0.31, 0.02, 0.39), 0.050, 0.034),
        ((0.18, 0.08, 0.22), (0.26, 0.06, 0.33), (0.31, 0.02, 0.39), 0.050, 0.034),
        ((0.0, 0.05, 0.25), (0.0, 0.01, 0.36), (0.0, -0.06, 0.40), 0.058, 0.036),
    ]
    add_spiky_crown(hair, spikes)
    accent = make_headband(y_center=0.115, band_h=0.074, tilt_x=0.06)
    return hair, accent


def build_hair_hana() -> Tuple[MeshBuilder, MeshBuilder]:
    """Phantom Hana: sleek black short bob flaring slightly at chin + mint-cyan side streak."""
    hair = make_hair_cap(back_drop=-0.19, side_drop=-0.16, front_line=0.08, puff=1.09, back_flare=0.12)
    add_layered_bangs(hair, count=6, y_top=0.24, y_tip=0.045, z_front=-0.318, spread_x=0.22, w_mid=0.048, thick=0.026, part_shift=0.5)

    # Bob strands ringing sides & back with crisp inward-then-flared anime tips (open front framing face)
    for k in range(10):
        ang = math.pi * 0.28 + (k / 9.0) * (math.pi * 1.44)
        st, ct = math.sin(ang), math.cos(ang)
        r0, r1, r2 = 0.29, 0.36, 0.34
        p0 = (r0 * st, 0.14, -r0 * ct)
        p1 = (r1 * st, -0.04, -r1 * ct)
        p2 = (r2 * st, -0.22, -r2 * ct)
        hair.extend(make_hair_strand([p0, p1, p2], w0=0.058, w_mid=0.066, w1=0.008, thick=0.030, segs_len=9))

    # Signature mint-cyan front-left highlight streak (matches portrait!)
    accent = make_hair_strand(
        [(-0.14, 0.24, -0.22), (-0.28, 0.07, -0.25), (-0.33, -0.10, -0.21), (-0.27, -0.21, -0.16)],
        w0=0.034, w_mid=0.046, w1=0.005, thick=0.026, segs_len=10, segs_ring=8
    )
    return hair, accent


def build_hair_ren() -> Tuple[MeshBuilder, MeshBuilder]:
    """Iron Ren: neat silver-white 7/3 parted athletic cut with swept center fringe."""
    hair = make_hair_cap(back_drop=-0.11, side_drop=-0.03, front_line=0.10, puff=1.08)
    # 7/3 parted swept bangs (parted on his right / viewer left)
    fringe = [
        ((-0.10, 0.25, -0.22), (-0.04, 0.14, -0.32), (0.04, 0.035, -0.31), 0.052, 0.028),
        ((-0.02, 0.26, -0.22), (0.08, 0.16, -0.31), (0.16, 0.06, -0.29), 0.050, 0.026),
        ((0.08, 0.24, -0.20), (0.19, 0.14, -0.28), (0.26, 0.04, -0.23), 0.046, 0.024),
        ((-0.14, 0.23, -0.20), (-0.22, 0.13, -0.27), (-0.27, 0.03, -0.21), 0.046, 0.024),
        ((-0.18, 0.18, -0.15), (-0.29, 0.07, -0.16), (-0.31, -0.06, -0.11), 0.042, 0.024),
        ((0.18, 0.18, -0.15), (0.29, 0.07, -0.16), (0.31, -0.06, -0.11), 0.042, 0.024),
    ]
    add_spiky_crown(hair, fringe)

    # Neat swept crown & back tufts
    tufts = [
        ((-0.05, 0.27, -0.04), (0.04, 0.36, -0.02), (0.14, 0.37, 0.05), 0.064, 0.036),
        ((-0.15, 0.24, -0.02), (-0.25, 0.31, 0.02), (-0.32, 0.30, 0.08), 0.056, 0.034),
        ((0.12, 0.24, 0.02), (0.24, 0.30, 0.08), (0.33, 0.26, 0.14), 0.056, 0.034),
        ((0.0, 0.22, 0.16), (0.0, 0.26, 0.29), (0.0, 0.18, 0.36), 0.066, 0.038),
        ((-0.15, 0.15, 0.18), (-0.23, 0.14, 0.29), (-0.26, 0.04, 0.33), 0.056, 0.034),
        ((0.15, 0.15, 0.18), (0.23, 0.14, 0.29), (0.26, 0.04, 0.33), 0.056, 0.034),
    ]
    add_spiky_crown(hair, tufts)

    # Subtle shaded silver under-lock at nape (so HairAccent material slot stays valid)
    accent = make_hair_strand(
        [(0.0, 0.02, 0.26), (0.0, -0.08, 0.29), (0.0, -0.15, 0.26)],
        w0=0.08, w_mid=0.07, w1=0.02, thick=0.018, segs_len=6
    )
    return hair, accent


def build_hair_yuki() -> Tuple[MeshBuilder, MeshBuilder]:
    """Frost Yuki: fluffy pastel sky-blue wavy bob + 6-point snowflake hair clip."""
    hair = make_hair_cap(back_drop=-0.21, side_drop=-0.18, front_line=0.08, puff=1.12, back_flare=0.16)
    add_layered_bangs(hair, count=7, y_top=0.24, y_tip=0.048, z_front=-0.322, spread_x=0.23, w_mid=0.044, thick=0.025)

    # Soft wavy fluffy bob locks curling gently outward at tips (open front framing face)
    for k in range(12):
        ang = math.pi * 0.27 + (k / 11.0) * (math.pi * 1.46)
        st, ct = math.sin(ang), math.cos(ang)
        wave = 0.025 if k % 2 == 0 else -0.015
        p0 = (0.30 * st, 0.14, -0.30 * ct)
        p1 = ((0.37 + wave) * st, -0.04, -(0.37 + wave) * ct)
        p2 = ((0.39 + wave) * st, -0.23, -(0.39 + wave) * ct)
        hair.extend(make_hair_strand([p0, p1, p2], w0=0.056, w_mid=0.066, w1=0.010, thick=0.032, segs_len=10))

    # Cute stray side wisp on left (matches portrait)
    hair.extend(make_hair_strand(
        [(-0.24, 0.18, -0.15), (-0.36, 0.12, -0.13), (-0.43, 0.07, -0.10)],
        w0=0.032, w_mid=0.030, w1=0.004, thick=0.018, segs_len=7
    ))

    accent = make_snowflake_clip((0.26, 0.15, -0.22))
    return hair, accent


def build_hair_raiden() -> Tuple[MeshBuilder, MeshBuilder]:
    """Volt Raiden: electric spiky indigo hair + yellow headband + lightning-tip spikes."""
    hair = make_hair_cap(back_drop=-0.10, side_drop=-0.02, front_line=0.11, puff=1.13)
    add_layered_bangs(hair, count=5, y_top=0.16, y_tip=0.068, z_front=-0.328, spread_x=0.21, w_mid=0.046, thick=0.024)

    spikes = [
        ((0.0, 0.26, -0.05), (0.04, 0.40, -0.08), (0.08, 0.50, -0.02), 0.064, 0.042),
        ((-0.10, 0.25, -0.07), (-0.18, 0.39, -0.10), (-0.26, 0.47, -0.04), 0.060, 0.040),
        ((0.11, 0.25, -0.05), (0.21, 0.39, -0.07), (0.30, 0.46, 0.00), 0.060, 0.040),
        ((-0.20, 0.19, -0.04), (-0.33, 0.30, -0.04), (-0.43, 0.35, 0.01), 0.056, 0.036),
        ((0.20, 0.19, -0.04), (0.33, 0.30, -0.04), (0.43, 0.35, 0.01), 0.056, 0.036),
        ((-0.24, 0.12, 0.05), (-0.37, 0.18, 0.07), (-0.45, 0.19, 0.10), 0.050, 0.034),
        ((0.24, 0.12, 0.05), (0.37, 0.18, 0.07), (0.45, 0.19, 0.10), 0.050, 0.034),
        ((0.0, 0.24, 0.12), (0.0, 0.38, 0.22), (0.0, 0.44, 0.34), 0.066, 0.044),
        ((-0.14, 0.20, 0.15), (-0.23, 0.31, 0.26), (-0.29, 0.33, 0.37), 0.058, 0.038),
        ((0.14, 0.20, 0.15), (0.23, 0.31, 0.26), (0.29, 0.33, 0.37), 0.058, 0.038),
        ((0.0, 0.05, 0.25), (0.0, 0.00, 0.36), (0.0, -0.07, 0.41), 0.058, 0.036),
    ]
    add_spiky_crown(hair, spikes)

    accent = make_headband(y_center=0.112, band_h=0.076, tilt_x=0.05)
    # Golden lightning crest tips on top spikes (matching portrait's yellow-tipped crown!)
    gold_tips = [
        ((0.04, 0.40, -0.08), (0.07, 0.47, -0.04), (0.10, 0.54, 0.00), 0.034, 0.024),
        ((-0.18, 0.38, -0.09), (-0.24, 0.44, -0.05), (-0.30, 0.50, -0.02), 0.032, 0.022),
        ((0.20, 0.38, -0.06), (0.27, 0.44, -0.01), (0.34, 0.49, 0.03), 0.032, 0.022),
    ]
    add_spiky_crown(accent, gold_tips)
    return hair, accent


def build_hair_mei() -> Tuple[MeshBuilder, MeshBuilder]:
    """Sakura Mei: soft rounded pastel pink bob curving inward + 5-petal sakura clip."""
    hair = make_hair_cap(back_drop=-0.20, side_drop=-0.18, front_line=0.078, puff=1.11, back_flare=0.05)
    add_layered_bangs(hair, count=8, y_top=0.24, y_tip=0.048, z_front=-0.320, spread_x=0.23, w_mid=0.042, thick=0.025)

    # Rounded inward-cupping chin-length bob strands (open front framing face cleanly)
    for k in range(12):
        ang = math.pi * 0.27 + (k / 11.0) * (math.pi * 1.46)
        st, ct = math.sin(ang), math.cos(ang)
        p0 = (0.30 * st, 0.14, -0.30 * ct)
        p1 = (0.37 * st, -0.04, -0.37 * ct)
        p2 = (0.32 * st, -0.22, -0.32 * ct)  # curves gently inward under chin
        hair.extend(make_hair_strand([p0, p1, p2], w0=0.058, w_mid=0.068, w1=0.010, thick=0.032, segs_len=10))

    accent = make_sakura_clip((0.26, 0.15, -0.22))
    return hair, accent


def build_hair_jin() -> Tuple[MeshBuilder, MeshBuilder]:
    """Viper Jin: dark pine spiky forward-swept hair + neon emerald headband."""
    hair = make_hair_cap(back_drop=-0.10, side_drop=-0.02, front_line=0.105, puff=1.13)
    add_layered_bangs(hair, count=6, y_top=0.16, y_tip=0.065, z_front=-0.328, spread_x=0.22, w_mid=0.044, thick=0.024)

    spikes = [
        ((-0.02, 0.26, -0.06), (-0.06, 0.39, -0.10), (-0.11, 0.47, -0.06), 0.060, 0.040),
        ((0.08, 0.26, -0.06), (0.14, 0.38, -0.10), (0.19, 0.45, -0.05), 0.058, 0.038),
        ((-0.16, 0.22, -0.06), (-0.27, 0.32, -0.08), (-0.36, 0.36, -0.04), 0.054, 0.036),
        ((0.17, 0.22, -0.06), (0.28, 0.31, -0.07), (0.37, 0.34, -0.02), 0.054, 0.036),
        ((-0.24, 0.14, 0.03), (-0.35, 0.19, 0.03), (-0.42, 0.17, 0.06), 0.048, 0.032),
        ((0.24, 0.14, 0.03), (0.35, 0.19, 0.03), (0.42, 0.17, 0.06), 0.048, 0.032),
        ((0.0, 0.24, 0.12), (0.0, 0.35, 0.24), (0.0, 0.39, 0.35), 0.062, 0.040),
        ((-0.14, 0.18, 0.16), (-0.23, 0.25, 0.28), (-0.29, 0.25, 0.38), 0.054, 0.036),
        ((0.14, 0.18, 0.16), (0.23, 0.25, 0.28), (0.29, 0.25, 0.38), 0.054, 0.036),
        ((0.0, 0.04, 0.25), (0.0, -0.02, 0.35), (0.0, -0.09, 0.39), 0.056, 0.034),
    ]
    add_spiky_crown(hair, spikes)
    accent = make_headband(y_center=0.112, band_h=0.074, tilt_x=0.05)
    return hair, accent


def build_hair_sora() -> Tuple[MeshBuilder, MeshBuilder]:
    """Nova Sora: fluffy layered silver-lavender short hair + cute ahoge + celestial star pin."""
    hair = make_hair_cap(back_drop=-0.14, side_drop=-0.06, front_line=0.085, puff=1.10)
    add_layered_bangs(hair, count=8, y_top=0.24, y_tip=0.045, z_front=-0.320, spread_x=0.23, w_mid=0.042, thick=0.024, part_shift=0.35)

    # Fluffy soft layered side & back locks (open front framing face cleanly)
    for k in range(10):
        ang = math.pi * 0.28 + (k / 9.0) * (math.pi * 1.44)
        st, ct = math.sin(ang), math.cos(ang)
        p0 = (0.30 * st, 0.15, -0.30 * ct)
        p1 = (0.36 * st, 0.02, -0.36 * ct)
        p2 = (0.34 * st, -0.14, -0.34 * ct)
        hair.extend(make_hair_strand([p0, p1, p2], w0=0.052, w_mid=0.058, w1=0.008, thick=0.028, segs_len=8))

    # Cute fluffy top tufts + playful ahoge on crown (matches portrait!)
    tufts = [
        ((0.02, 0.28, -0.02), (0.08, 0.38, -0.01), (0.17, 0.40, 0.02), 0.038, 0.024),  # ahoge
        ((-0.10, 0.26, -0.04), (-0.19, 0.34, -0.04), (-0.27, 0.33, 0.00), 0.054, 0.032),
        ((0.12, 0.25, -0.02), (0.22, 0.32, 0.01), (0.30, 0.30, 0.06), 0.052, 0.032),
    ]
    add_spiky_crown(hair, tufts)
    accent = make_star_clip((0.25, 0.16, -0.22))
    return hair, accent


def build_hair_kuro() -> Tuple[MeshBuilder, MeshBuilder]:
    """Emperor Kuro: tall flame-spiky espresso hair + golden-rimmed tips + regal gold headband."""
    hair = make_hair_cap(back_drop=-0.11, side_drop=-0.02, front_line=0.11, puff=1.13)
    add_layered_bangs(hair, count=6, y_top=0.16, y_tip=0.066, z_front=-0.328, spread_x=0.22, w_mid=0.046, thick=0.024)

    spikes = [
        ((0.0, 0.26, -0.05), (0.02, 0.42, -0.07), (0.05, 0.54, -0.01), 0.068, 0.044),
        ((-0.10, 0.25, -0.07), (-0.17, 0.41, -0.09), (-0.24, 0.51, -0.03), 0.062, 0.040),
        ((0.10, 0.25, -0.06), (0.19, 0.41, -0.07), (0.28, 0.50, 0.00), 0.062, 0.040),
        ((-0.20, 0.20, -0.04), (-0.32, 0.33, -0.04), (-0.43, 0.39, 0.02), 0.056, 0.038),
        ((0.20, 0.20, -0.04), (0.32, 0.33, -0.04), (0.43, 0.39, 0.02), 0.056, 0.038),
        ((-0.24, 0.12, 0.05), (-0.36, 0.19, 0.07), (-0.45, 0.21, 0.11), 0.052, 0.034),
        ((0.24, 0.12, 0.05), (0.36, 0.19, 0.07), (0.45, 0.21, 0.11), 0.052, 0.034),
        ((0.0, 0.24, 0.12), (0.0, 0.40, 0.22), (0.0, 0.48, 0.34), 0.068, 0.044),
        ((-0.14, 0.20, 0.15), (-0.23, 0.33, 0.26), (-0.30, 0.37, 0.37), 0.060, 0.040),
        ((0.14, 0.20, 0.15), (0.23, 0.33, 0.26), (0.30, 0.37, 0.37), 0.060, 0.040),
        ((0.0, 0.05, 0.25), (0.0, 0.00, 0.36), (0.0, -0.08, 0.42), 0.060, 0.038),
    ]
    add_spiky_crown(hair, spikes)

    accent = make_headband(y_center=0.115, band_h=0.078, tilt_x=0.05)
    # Subtle regal gold flame crest tips on crown
    flame_tips = [
        ((0.02, 0.43, -0.06), (0.04, 0.50, -0.02), (0.06, 0.57, 0.01), 0.034, 0.024),
        ((-0.17, 0.41, -0.08), (-0.22, 0.48, -0.04), (-0.27, 0.54, -0.01), 0.030, 0.022),
        ((0.19, 0.41, -0.06), (0.25, 0.47, -0.01), (0.31, 0.53, 0.02), 0.030, 0.022),
    ]
    add_spiky_crown(accent, flame_tips)
    return hair, accent


# ===================== CUTE CHIBI BODY PARTS =====================

def make_chibi_torso(female: bool = False) -> MeshBuilder:
    """Rounded athletic chibi torso (y=0.0..0.445), cylindrical UV matching jersey_*.png
    (front -Z at u=0.25, back +Z at u=0.75, top at v=0.125, bottom at v=0.92).
    """
    profile = [
        # (rx, rz, y, v_uv)
        (0.001, 0.001, 0.00, 0.96),
        (0.168 if female else 0.178, 0.136 if female else 0.144, 0.02, 0.92),
        (0.158 if female else 0.174, 0.132 if female else 0.144, 0.12, 0.74),
        (0.168 if female else 0.184, 0.140 if female else 0.150, 0.25, 0.50),
        (0.174 if female else 0.188, 0.138 if female else 0.148, 0.36, 0.28),
        (0.132 if female else 0.146, 0.106 if female else 0.114, 0.425, 0.15),
        (0.068, 0.064, 0.445, 0.11),
        (0.001, 0.001, 0.448, 0.08),
    ]
    slices = 28
    mb = MeshBuilder()
    n = len(profile)
    for i, (rx, rz, y, vv) in enumerate(profile):
        for j in range(slices + 1):
            u = j / slices  # 0.25 = front (-Z), 0.75 = back (+Z)
            ang = (u - 0.25) * 2.0 * math.pi  # 0 at u=0.25 (-Z)
            ct, st = math.cos(ang), math.sin(ang)
            x = rx * st
            z = -rz * ct
            mb.pos.append((x, y, z))
            mb.norm.append(v_norm((st / max(rx, 1e-4), 0.0, -ct / max(rz, 1e-4))))
            mb.uv.append((u, vv))
    stride = slices + 1
    for i in range(n - 1):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            mb.idx.extend([a, b, c, b, d, c])
    mb.recompute_smooth_normals()
    return mb


def make_chibi_shorts(female: bool = False) -> MeshBuilder:
    """Pleated badminton skirt for female heroes; sporty shorts for male heroes."""
    slices = 28
    if female:
        # Cute A-line pleated badminton skirt (y = -0.075 .. 0.115)
        profile = [
            (0.001, 0.001, -0.075, 0.0),
            (0.228, 0.194, -0.072, 1.0),
            (0.212, 0.178, -0.010, 0.7),
            (0.184, 0.152, 0.060, 0.35),
            (0.174, 0.144, 0.112, 0.0),
            (0.001, 0.001, 0.115, 0.0),
        ]
    else:
        profile = [
            (0.001, 0.001, -0.062, 0.0),
            (0.186, 0.152, -0.058, 0.0),
            (0.194, 0.158, 0.020, 0.0),
            (0.186, 0.152, 0.112, 0.0),
            (0.001, 0.001, 0.115, 0.0),
        ]
    mb = MeshBuilder()
    n = len(profile)
    for i, (rx, rz, y, pleat_w) in enumerate(profile):
        for j in range(slices + 1):
            u = j / slices
            ang = u * 2.0 * math.pi
            ct, st = math.cos(ang), math.sin(ang)
            pl = 1.0 + (0.055 * pleat_w * math.sin(ang * 12.0)) if female else 1.0
            x = rx * pl * st
            z = -rz * pl * ct
            mb.pos.append((x, y, z))
            mb.norm.append(v_norm((st, 0.0, -ct)))
            mb.uv.append((u, i / max(1, n - 1)))
    stride = slices + 1
    for i in range(n - 1):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            mb.idx.extend([a, b, c, b, d, c])
    mb.recompute_smooth_normals()
    return mb


def make_chibi_hand() -> MeshBuilder:
    """Cute rounded chibi mitten hand with subtle thumb silhouette."""
    mb = make_ellipsoid(0.088, 0.086, 0.090, stacks=12, slices=16)
    thumb = make_ellipsoid(0.042, 0.040, 0.048, stacks=8, slices=10).translate(-0.055, 0.015, -0.042)
    mb.extend(thumb)
    return mb


def make_chibi_leg() -> MeshBuilder:
    mb = MeshBuilder()
    profile = [
        (0.001, -0.285),
        (0.056, -0.280),
        (0.062, -0.180),
        (0.070, -0.060),
        (0.068, 0.000),
        (0.001, 0.004),
    ]
    slices = 16
    n = len(profile)
    for i, (r, y) in enumerate(profile):
        for j in range(slices + 1):
            u = j / slices
            ang = u * 2.0 * math.pi
            x, z = r * math.sin(ang), -r * math.cos(ang)
            mb.pos.append((x, y, z))
            mb.norm.append(v_norm((math.sin(ang), 0.0, -math.cos(ang))))
            mb.uv.append((u, i / max(1, n - 1)))
    stride = slices + 1
    for i in range(n - 1):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            mb.idx.extend([a, b, c, b, d, c])
    mb.recompute_smooth_normals()
    return mb


def make_chibi_kneepad() -> MeshBuilder:
    mb = make_ellipsoid(0.072, 0.056, 0.078, stacks=10, slices=16)
    mb.translate(0.0, -0.165, -0.004)
    return mb


def make_chibi_shoe() -> MeshBuilder:
    """Cute chunky rounded anime badminton sneaker (toe points -Z, sole rests at y=-0.348)."""
    mb = make_ellipsoid(0.078, 0.056, 0.112, stacks=12, slices=18)
    # Flatten sole cleanly & plump toe box
    new_pos: List[Vec3] = []
    for x, y, z in mb.pos:
        if y < -0.032:
            y = -0.032 + (y + 0.032) * 0.25
        if z < -0.02:
            x *= 1.08
            y += 0.008 * max(0.0, -z / 0.112)
        new_pos.append((x, y - 0.302, z - 0.026))
    mb.pos = new_pos
    mb.recompute_smooth_normals()
    return mb


# ===================== GLB WRITER (EXACT 6-PIVOT CONTRACT) =====================

def write_character_glb(
    out_path: str,
    hair_mesh: MeshBuilder,
    accent_mesh: MeshBuilder,
    female: bool,
    colors: Dict[str, RGB],
) -> None:
    head_mesh = make_chibi_head()
    ears_mesh = make_chibi_ears()
    torso_mesh = make_chibi_torso(female=female)
    shorts_mesh = make_chibi_shorts(female=female)
    hand_mesh = make_chibi_hand()
    leg_mesh = make_chibi_leg()
    kneepad_mesh = make_chibi_kneepad()
    shoe_mesh = make_chibi_shoe()

    # Exact material order & names expected by PlayerUnit._apply_chibi_materials
    mat_defs = [
        ("ChibiFace", colors["skin"]),
        ("ChibiSkin", colors["skin"]),
        ("ChibiHair", colors["hair"]),
        ("ChibiAccent", colors["accent"]),
        ("ChibiJersey", colors["jersey"]),
        ("ChibiShorts", colors["shorts"]),
        ("ChibiKneePad", colors["kneepad"]),
        ("ChibiShoe", colors["shoe"]),
    ]
    mat_index = {name: i for i, (name, _) in enumerate(mat_defs)}

    mesh_defs = [
        ("HeadMesh", head_mesh, "ChibiFace"),
        ("EarsMesh", ears_mesh, "ChibiSkin"),
        ("HairMesh", hair_mesh, "ChibiHair"),
        ("HairAccentMesh", accent_mesh, "ChibiAccent"),
        ("TorsoMesh", torso_mesh, "ChibiJersey"),
        ("ShortsMesh", shorts_mesh, "ChibiShorts"),
        ("HandMesh", hand_mesh, "ChibiSkin"),
        ("LegMesh", leg_mesh, "ChibiSkin"),
        ("KneePadMesh", kneepad_mesh, "ChibiKneePad"),
        ("ShoeMesh", shoe_mesh, "ChibiShoe"),
    ]

    bin_buf = bytearray()
    bvs: List[dict] = []
    accs: List[dict] = []
    meshes: List[dict] = []

    def add_bv(raw: bytes, target: int) -> int:
        while len(bin_buf) % 4 != 0:
            bin_buf.append(0)
        off = len(bin_buf)
        bin_buf.extend(raw)
        bvs.append({"buffer": 0, "byteOffset": off, "byteLength": len(raw), "target": target})
        return len(bvs) - 1

    for mname, mb, mat_name in mesh_defs:
        bv_p = add_bv(b"".join(struct.pack("<3f", *p) for p in mb.pos), 34962)
        bv_n = add_bv(b"".join(struct.pack("<3f", *n) for n in mb.norm), 34962)
        bv_u = add_bv(b"".join(struct.pack("<2f", *u) for u in mb.uv), 34962)
        use_u32 = len(mb.pos) > 65535
        if use_u32:
            bv_i = add_bv(b"".join(struct.pack("<I", k) for k in mb.idx), 34963)
            icomp = 5125
        else:
            bv_i = add_bv(b"".join(struct.pack("<H", k) for k in mb.idx), 34963)
            icomp = 5123

        xs = [p[0] for p in mb.pos]
        ys = [p[1] for p in mb.pos]
        zs = [p[2] for p in mb.pos]

        ap = len(accs)
        accs.append({"bufferView": bv_p, "componentType": 5126, "count": len(mb.pos), "type": "VEC3",
                     "min": [min(xs), min(ys), min(zs)], "max": [max(xs), max(ys), max(zs)]})
        an = len(accs)
        accs.append({"bufferView": bv_n, "componentType": 5126, "count": len(mb.norm), "type": "VEC3"})
        au = len(accs)
        accs.append({"bufferView": bv_u, "componentType": 5126, "count": len(mb.uv), "type": "VEC2"})
        ai = len(accs)
        accs.append({"bufferView": bv_i, "componentType": icomp, "count": len(mb.idx), "type": "SCALAR"})

        meshes.append({
            "name": mname,
            "primitives": [{
                "attributes": {"POSITION": ap, "NORMAL": an, "TEXCOORD_0": au},
                "indices": ai,
                "material": mat_index[mat_name],
            }],
        })

    mats = [
        {
            "name": name,
            "pbrMetallicRoughness": {
                "baseColorFactor": [*rgb_to_f(col), 1.0],
                "metallicFactor": 0.0,
                "roughnessFactor": 0.85,
            },
        }
        for name, col in mat_defs
    ]

    nodes = [
        {"name": "ChibiRoot", "children": [1, 6, 9, 11, 13, 17]},
        {"name": "HeadPivot", "translation": [0.0, 0.99, 0.0], "children": [2, 3, 4, 5]},
        {"name": "Head", "mesh": 0},
        {"name": "Ears", "mesh": 1},
        {"name": "Hair", "mesh": 2},
        {"name": "HairAccent", "mesh": 3},
        {"name": "TorsoPivot", "translation": [0.0, 0.34, 0.0], "children": [7, 8]},
        {"name": "Torso", "mesh": 4},
        {"name": "Shorts", "mesh": 5},
        {"name": "LeftHandPivot", "translation": [-0.34, 0.57, -0.05], "children": [10]},
        {"name": "LeftHand", "mesh": 6},
        {"name": "RightHandPivot", "translation": [0.34, 0.57, -0.05], "children": [12]},
        {"name": "RightHand", "mesh": 6},
        {"name": "LeftLegPivot", "translation": [-0.105, 0.34, 0.0], "children": [14, 15, 16]},
        {"name": "LeftLeg", "mesh": 7},
        {"name": "LeftKneePad", "mesh": 8},
        {"name": "LeftShoe", "mesh": 9},
        {"name": "RightLegPivot", "translation": [0.105, 0.34, 0.0], "children": [18, 19, 20]},
        {"name": "RightLeg", "mesh": 7},
        {"name": "RightKneePad", "mesh": 8},
        {"name": "RightShoe", "mesh": 9},
    ]

    while len(bin_buf) % 4 != 0:
        bin_buf.append(0)

    gltf = {
        "asset": {"version": "2.0", "generator": "badminton-chibi-hero-gen-v2"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": mats,
        "accessors": accs,
        "bufferViews": bvs,
        "buffers": [{"byteLength": len(bin_buf)}],
    }
    jb = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(jb) % 4 != 0:
        jb += b" "
    tot = 12 + 8 + len(jb) + 8 + len(bin_buf)
    out = bytearray()
    out.extend(struct.pack("<4sII", b"glTF", 2, tot))
    out.extend(struct.pack("<II", len(jb), 0x4E4F534A))
    out.extend(jb)
    out.extend(struct.pack("<II", len(bin_buf), 0x004E4942))
    out.extend(bin_buf)
    with open(out_path, "wb") as f:
        f.write(out)


# ===================== 1024x1024 ANIME FACE & JERSEY TEXTURES =====================

def _blend(c1: RGB, c2: RGB, t: float) -> RGB:
    return (
        int(c1[0] * (1.0 - t) + c2[0] * t),
        int(c1[1] * (1.0 - t) + c2[1] * t),
        int(c1[2] * (1.0 - t) + c2[2] * t),
    )


def _draw_star4(draw: ImageDraw.ImageDraw, cx: float, cy: float, r_out: float, r_in: float, fill: Tuple[int, int, int, int]) -> None:
    pts = []
    for k in range(8):
        ang = (k / 8.0) * 2.0 * math.pi
        r = r_out if k % 2 == 0 else r_in
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    draw.polygon(pts, fill=fill)


def draw_anime_face(
    path: str,
    skin: RGB,
    eye_top: RGB,
    eye_mid: RGB,
    eye_glow: RGB,
    brow_col: RGB,
    action: bool = False,
    female: bool = False,
    mouth_style: str = "happy",
    sharp_brows: bool = False,
    star_eye: bool = True,
    bandaid: bool = False,
    sweat_drop: bool = False,
) -> None:
    """Draw 1024x1024 high-craft anime chibi face (supersampled at 2048 -> Lanczos 1024)."""
    S = 2048
    img = Image.new("RGBA", (S, S), (*skin, 255))
    d = ImageDraw.Draw(img)
    ink = (42, 28, 36, 255)  # Warm dark plum-brown anime lineart (never harsh pure black)

    # Soft radial rosy cheek blush layer (transparent pink RGB so GaussianBlur never halos gray!)
    blush_col = (255, 134, 152) if female else (246, 146, 156)
    blush_layer = Image.new("RGBA", (S, S), (*blush_col, 0))
    bd = ImageDraw.Draw(blush_layer)
    for side in (-1, 1):
        bx = 1024 + side * 490
        by = 1235
        bd.ellipse([bx - 160, by - 88, bx + 160, by + 88], fill=(*blush_col, 145))
    blush_layer = blush_layer.filter(ImageFilter.GaussianBlur(radius=42))
    img.alpha_composite(blush_layer)
    d = ImageDraw.Draw(img)

    # Delicate anime blush hatch lines
    hatch_col = (242, 118, 138, 170)
    for side in (-1, 1):
        bx = 1024 + side * 485
        by = 1232
        for k in (-1, 0, 1):
            hx = bx + k * 42
            d.line([(hx - 14, by + 22), (hx + 16, by - 22)], fill=hatch_col, width=10)

    # Big glossy anime eyes
    for side in (-1, 1):
        cx = 1024 + side * 345
        cy = 1045
        rx = 158 if female else 150
        ry = 172 if female else 154

        # White sclera
        d.ellipse([cx - rx, cy - ry + 14, cx + rx, cy + ry - 8], fill=(254, 253, 255, 255))
        # Subtle cool-lavender top sclera shadow
        d.pieslice([cx - rx, cy - ry + 14, cx + rx, cy + ry - 8], 195, 345, fill=(228, 224, 240, 255))

        # Clip iris cleanly inside sclera
        iris_rx = int(rx * 0.78)
        iris_ry = int(ry * 0.84)
        icx = cx - side * 8
        icy = cy + 8

        # Outer dark iris border
        d.ellipse([icx - iris_rx - 8, icy - iris_ry - 6, icx + iris_rx + 8, icy + iris_ry + 8], fill=ink)
        # Mid iris base
        d.ellipse([icx - iris_rx, icy - iris_ry, icx + iris_rx, icy + iris_ry], fill=(*eye_mid, 255))
        # Dark upper iris gradient band
        d.chord([icx - iris_rx, icy - iris_ry, icx + iris_rx, icy + iris_ry], 185, 355, fill=(*eye_top, 255))
        # Glowing lower crescent (classic cute anime eye luminosity!)
        d.chord([icx - iris_rx + 18, icy - iris_ry + 44, icx + iris_rx - 18, icy + iris_ry - 14], 15, 165, fill=(*eye_glow, 255))
        # Deep pupil center
        prx, pry = int(iris_rx * 0.44), int(iris_ry * 0.46)
        d.ellipse([icx - prx, icy - pry + 8, icx + prx, icy + pry + 8], fill=(*eye_top, 255))

        # Glossy anime specular highlights
        # Large upper-left highlight
        d.ellipse([icx - 76, icy - 88, icx - 10, icy - 20], fill=(255, 255, 255, 255))
        # Smaller lower-right highlight
        d.ellipse([icx + 28, icy + 36, icx + 64, icy + 72], fill=(255, 255, 255, 240))
        if star_eye:
            _draw_star4(d, icx + 56, icy - 48, 28, 9, (255, 255, 255, 245))

        # Thick curved upper eyelash + cute outer wing
        lash_w = 34 if female else 28
        d.arc([cx - rx - 14, cy - ry - 4, cx + rx + 14, cy + ry - 18], 195, 345, fill=ink, width=lash_w)
        # Outer lash wing
        wing_x = cx + side * (rx + 4)
        wing_y = cy - 44
        if female:
            d.polygon([
                (wing_x - side * 18, wing_y - 16),
                (wing_x + side * 52, wing_y - 44),
                (wing_x + side * 14, wing_y + 18),
            ], fill=ink)
        else:
            d.line([(wing_x - side * 12, wing_y - 6), (wing_x + side * 24, wing_y - 22)], fill=ink, width=18)

        # Delicate lower lash line
        d.arc([cx - rx + 24, cy - ry + 26, cx + rx - 24, cy + ry - 4], 25, 155, fill=(72, 52, 62, 180), width=10)
        # Subtle eyelid crease line
        d.arc([cx - rx + 18, cy - ry - 42, cx + rx - 18, cy + ry - 70], 210, 330, fill=(138, 96, 84, 150), width=8)

        # Eyebrows
        by = cy - ry - 66
        if action:
            # Fierce angled smash brows
            d.line([(cx - side * 102, by + 44), (cx + side * 98, by - 34)], fill=(*brow_col, 255), width=28)
            d.ellipse([cx - side * 102 - 12, by + 44 - 12, cx - side * 102 + 12, by + 44 + 12], fill=(*brow_col, 255))
        elif sharp_brows:
            d.line([(cx - side * 100, by + 22), (cx + side * 98, by - 16)], fill=(*brow_col, 255), width=24)
        else:
            d.arc([cx - 108, by - 24, cx + 108, by + 84], 205, 335, fill=(*brow_col, 255), width=22)

    # Cute tiny anime nose
    nose_col = _blend(skin, (130, 82, 68), 0.45)
    d.arc([1006, 1185, 1042, 1226], 30, 150, fill=(*nose_col, 220), width=10)

    # Expressive Mouth
    if action:
        # Dynamic open anime shout!
        d.chord([864, 1280, 1184, 1510], 0, 180, fill=(214, 72, 92, 255), outline=ink, width=16)
        d.chord([910, 1412, 1138, 1508], 180, 360, fill=(248, 126, 142, 255))
        d.rectangle([896, 1388, 1152, 1424], fill=(255, 255, 255, 255))
        d.line([(864, 1395), (1184, 1395)], fill=ink, width=16)
    elif mouth_style == "happy":
        # Cheerful open chibi smile (Yuna, Yuki, Mei, Raiden)
        d.chord([884, 1295, 1164, 1495], 0, 180, fill=(218, 86, 106, 255), outline=ink, width=15)
        d.chord([926, 1408, 1122, 1492], 180, 360, fill=(252, 142, 156, 255))
        d.line([(884, 1395), (1164, 1395)], fill=ink, width=15)
    elif mouth_style == "grin":
        # Energetic toothy grin (Kai)
        d.chord([870, 1295, 1178, 1485], 0, 180, fill=(255, 255, 255, 255), outline=ink, width=16)
        d.line([(870, 1390), (1178, 1390)], fill=ink, width=16)
    elif mouth_style == "smirk":
        # Cool confident anime smirk (Hana, Jin, Kuro)
        d.arc([900, 1295, 1152, 1435], 18, 150, fill=ink, width=16)
    else:
        # Gentle warm smile (Ren, Sora)
        d.arc([920, 1315, 1128, 1430], 22, 158, fill=ink, width=15)

    # Signature character face details!
    if bandaid:
        # Phantom Hana's cute beige cheek band-aid on viewer-right cheek
        ba = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        bad = ImageDraw.Draw(ba)
        bad.rounded_rectangle([1400, 1210, 1600, 1292], radius=24, fill=(238, 204, 164, 255), outline=ink, width=10)
        bad.rectangle([1466, 1216, 1534, 1286], fill=(224, 186, 146, 255))
        for px in (1432, 1568):
            for py in (1236, 1266):
                bad.ellipse([px - 5, py - 5, px + 5, py + 5], fill=(168, 132, 98, 220))
        ba = ba.rotate(14, center=(1500, 1250), resample=Image.Resampling.BICUBIC)
        img.alpha_composite(ba)

    if sweat_drop:
        # Viper Jin's subtle anime cheek sweat drop
        d.polygon([(1496, 1210), (1468, 1282), (1524, 1282)], fill=(230, 248, 255, 235))
        d.ellipse([1468, 1258, 1524, 1316], fill=(230, 248, 255, 235), outline=(142, 188, 212, 220), width=6)

    out = img.resize((1024, 1024), Image.Resampling.LANCZOS)
    out.save(path, "PNG", optimize=True)


def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for fp in FONT_CANDIDATES:
        if os.path.exists(fp):
            return ImageFont.truetype(fp, size)
    return ImageFont.load_default()


def draw_anime_jersey(
    path: str,
    main_col: RGB,
    stripe_col: RGB,
    trim_col: RGB,
    number_str: str,
    num_fill: RGB = (255, 255, 255),
    num_outline: RGB = (32, 26, 38),
    filigree: bool = False,
) -> None:
    """1024x1024 crisp anime badminton jersey matching TorsoMesh UV (front u=0.25, back u=0.75)."""
    S = 1024
    img = Image.new("RGBA", (S, S), (*stripe_col, 255))
    d = ImageDraw.Draw(img)
    ink = (34, 28, 42, 255)

    # Front panel (x=64..448, center=256) and Back panel (x=576..960, center=768)
    d.rectangle([0, 96, S, 960], fill=(*stripe_col, 255))
    d.rectangle([64, 96, 448, 960], fill=(*main_col, 255), outline=ink, width=8)
    d.rectangle([576, 96, 960, 960], fill=(*main_col, 255), outline=ink, width=8)

    # Dynamic diagonal shoulder accent stripes
    for base_x in (64, 576):
        d.polygon([(base_x, 96), (base_x + 110, 96), (base_x, 260)], fill=(*trim_col, 255), outline=ink)
        d.polygon([(base_x + 384, 96), (base_x + 274, 96), (base_x + 384, 260)], fill=(*trim_col, 255), outline=ink)
        # Waist accent band
        d.rectangle([base_x + 4, 856, base_x + 380, 908], fill=(*stripe_col, 255))
        d.line([(base_x + 4, 856), (base_x + 380, 856)], fill=ink, width=6)

    # Crisp V-neck collar on front
    d.polygon([(164, 96), (348, 96), (256, 254)], fill=(*trim_col, 255), outline=ink)
    d.polygon([(192, 96), (320, 96), (256, 212)], fill=(252, 226, 206, 255), outline=ink)

    # Royal gold filigree accent for Emperor Kuro
    if filigree:
        for cx in (256, 768):
            d.arc([cx - 140, 220, cx - 20, 340], 180, 360, fill=(*trim_col, 255), width=12)
            d.arc([cx + 20, 220, cx + 140, 340], 180, 360, fill=(*trim_col, 255), width=12)

    font_front = _load_font(205)
    font_back = _load_font(248)
    for cx, cy, fnt in [(256, 560, font_front), (768, 520, font_back)]:
        bbox = d.textbbox((0, 0), number_str, font=fnt)
        tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
        tx = cx - tw // 2 - bbox[0]
        ty = cy - th // 2 - bbox[1]
        for ox in range(-10, 11, 2):
            for oy in range(-10, 11, 2):
                if ox * ox + oy * oy <= 110:
                    d.text((tx + ox, ty + oy), number_str, font=fnt, fill=(*num_outline, 255))
        d.text((tx, ty), number_str, font=fnt, fill=(*num_fill, 255))

    img.save(path, "PNG", optimize=True)


# ===================== ALL 10 HERO DEFINITIONS =====================

HEROES = [
    {
        "key": "yuna",
        "female": True,
        "hair_fn": build_hair_yuna,
        "colors": {
            "skin": (254, 229, 210),
            "hair": (126, 74, 46),
            "accent": (248, 206, 74),  # Yellow scrunchie
            "jersey": (232, 68, 62),
            "shorts": (214, 52, 52),
            "kneepad": (248, 246, 242),
            "shoe": (242, 86, 68),
        },
        "face": dict(eye_top=(92, 46, 16), eye_mid=(186, 118, 36), eye_glow=(252, 212, 92), brow_col=(110, 62, 36), mouth_style="happy", sharp_brows=False, star_eye=True),
        "jersey": dict(main_col=(228, 64, 56), stripe_col=(246, 198, 64), trim_col=(255, 224, 112), number_str="11"),
    },
    {
        "key": "kai",
        "female": False,
        "hair_fn": build_hair_kai,
        "colors": {
            "skin": (250, 224, 202),
            "hair": (46, 54, 70),
            "accent": (58, 198, 238),  # Cyan headband
            "jersey": (34, 108, 214),
            "shorts": (26, 62, 138),
            "kneepad": (244, 248, 255),
            "shoe": (44, 152, 246),
        },
        "face": dict(eye_top=(82, 46, 18), eye_mid=(176, 112, 38), eye_glow=(246, 198, 88), brow_col=(42, 48, 64), mouth_style="grin", sharp_brows=True, star_eye=False),
        "jersey": dict(main_col=(32, 104, 210), stripe_col=(244, 248, 255), trim_col=(72, 202, 248), number_str="07"),
    },
    {
        "key": "hana",
        "female": True,
        "hair_fn": build_hair_hana,
        "colors": {
            "skin": (252, 230, 214),
            "hair": (34, 38, 46),
            "accent": (88, 234, 198),  # Mint-cyan streak
            "jersey": (28, 34, 44),
            "shorts": (24, 28, 38),
            "kneepad": (42, 52, 66),
            "shoe": (52, 218, 182),
        },
        "face": dict(eye_top=(52, 58, 72), eye_mid=(118, 128, 146), eye_glow=(204, 216, 230), brow_col=(34, 38, 46), mouth_style="smirk", sharp_brows=True, star_eye=False, bandaid=True),
        "jersey": dict(main_col=(28, 34, 44), stripe_col=(68, 224, 184), trim_col=(92, 240, 202), number_str="01"),
    },
    {
        "key": "ren",
        "female": False,
        "hair_fn": build_hair_ren,
        "colors": {
            "skin": (250, 226, 208),
            "hair": (220, 226, 236),
            "accent": (152, 162, 182),
            "jersey": (248, 248, 252),
            "shorts": (36, 48, 76),
            "kneepad": (236, 240, 248),
            "shoe": (214, 58, 66),
        },
        "face": dict(eye_top=(58, 64, 80), eye_mid=(124, 134, 154), eye_glow=(204, 212, 228), brow_col=(118, 126, 142), mouth_style="calm", sharp_brows=False, star_eye=False),
        "jersey": dict(main_col=(248, 249, 252), stripe_col=(38, 52, 82), trim_col=(214, 48, 58), number_str="09", num_fill=(206, 42, 54), num_outline=(32, 44, 72)),
    },
    {
        "key": "yuki",
        "female": True,
        "hair_fn": build_hair_yuki,
        "colors": {
            "skin": (254, 234, 224),
            "hair": (152, 214, 252),
            "accent": (228, 248, 255),  # Crystal snowflake clip
            "jersey": (86, 194, 242),
            "shorts": (46, 134, 206),
            "kneepad": (240, 250, 255),
            "shoe": (182, 234, 255),
        },
        "face": dict(eye_top=(28, 92, 168), eye_mid=(76, 178, 246), eye_glow=(198, 244, 255), brow_col=(82, 146, 204), mouth_style="happy", sharp_brows=False, star_eye=True),
        "jersey": dict(main_col=(82, 192, 240), stripe_col=(236, 250, 255), trim_col=(255, 255, 255), number_str="07"),
    },
    {
        "key": "raiden",
        "female": False,
        "hair_fn": build_hair_raiden,
        "colors": {
            "skin": (250, 224, 202),
            "hair": (44, 60, 102),
            "accent": (255, 214, 56),  # Yellow headband + lightning tips
            "jersey": (34, 48, 88),
            "shorts": (26, 38, 72),
            "kneepad": (255, 216, 62),
            "shoe": (255, 208, 48),
        },
        "face": dict(eye_top=(112, 72, 12), eye_mid=(214, 152, 28), eye_glow=(255, 234, 96), brow_col=(40, 54, 94), mouth_style="happy", sharp_brows=False, star_eye=True),
        "jersey": dict(main_col=(34, 48, 88), stripe_col=(255, 214, 56), trim_col=(255, 226, 92), number_str="19"),
    },
    {
        "key": "mei",
        "female": True,
        "hair_fn": build_hair_mei,
        "colors": {
            "skin": (255, 236, 228),
            "hair": (248, 164, 194),
            "accent": (255, 206, 224),  # 5-petal sakura clip
            "jersey": (246, 156, 186),
            "shorts": (236, 118, 158),
            "kneepad": (255, 244, 248),
            "shoe": (250, 142, 178),
        },
        "face": dict(eye_top=(148, 36, 82), eye_mid=(224, 88, 138), eye_glow=(255, 192, 216), brow_col=(186, 94, 128), mouth_style="happy", sharp_brows=False, star_eye=True),
        "jersey": dict(main_col=(246, 152, 184), stripe_col=(255, 242, 247), trim_col=(255, 255, 255), number_str="23"),
    },
    {
        "key": "jin",
        "female": False,
        "hair_fn": build_hair_jin,
        "colors": {
            "skin": (248, 222, 202),
            "hair": (32, 54, 44),
            "accent": (84, 242, 162),  # Neon mint-emerald headband
            "jersey": (28, 38, 36),
            "shorts": (22, 32, 30),
            "kneepad": (64, 232, 146),
            "shoe": (52, 224, 136),
        },
        "face": dict(eye_top=(18, 96, 52), eye_mid=(48, 188, 102), eye_glow=(158, 252, 194), brow_col=(28, 48, 38), mouth_style="smirk", sharp_brows=True, star_eye=False, sweat_drop=True),
        "jersey": dict(main_col=(26, 36, 34), stripe_col=(72, 236, 148), trim_col=(96, 248, 168), number_str="08"),
    },
    {
        "key": "sora",
        "female": False,
        "hair_fn": build_hair_sora,
        "colors": {
            "skin": (252, 232, 224),
            "hair": (208, 202, 234),
            "accent": (252, 212, 92),  # Celestial star pin
            "jersey": (74, 58, 146),
            "shorts": (54, 42, 114),
            "kneepad": (232, 226, 252),
            "shoe": (132, 108, 226),
        },
        "face": dict(eye_top=(74, 38, 138), eye_mid=(146, 96, 228), eye_glow=(224, 192, 255), brow_col=(118, 104, 166), mouth_style="calm", sharp_brows=False, star_eye=True),
        "jersey": dict(main_col=(74, 58, 146), stripe_col=(244, 198, 78), trim_col=(255, 220, 112), number_str="99"),
    },
    {
        "key": "kuro",
        "female": False,
        "hair_fn": build_hair_kuro,
        "colors": {
            "skin": (248, 222, 200),
            "hair": (46, 30, 28),
            "accent": (244, 194, 54),  # Regal gold headband + flame tips
            "jersey": (32, 24, 28),
            "shorts": (152, 32, 34),
            "kneepad": (244, 194, 54),
            "shoe": (212, 54, 42),
        },
        "face": dict(eye_top=(114, 56, 12), eye_mid=(218, 138, 26), eye_glow=(255, 224, 88), brow_col=(44, 28, 24), mouth_style="smirk", sharp_brows=True, star_eye=False),
        "jersey": dict(main_col=(30, 22, 26), stripe_col=(168, 34, 38), trim_col=(246, 196, 56), number_str="01", filigree=True),
    },
]


def main() -> None:
    print(f"[ChibiGen] Generating 10 portrait-accurate Chibi GLBs + 1024x1024 anime textures...")
    for h in HEROES:
        key = h["key"]
        hair_mesh, accent_mesh = h["hair_fn"]()
        glb_path = os.path.join(CHAR_DIR, f"athlete_{key}.glb")
        write_character_glb(glb_path, hair_mesh, accent_mesh, h["female"], h["colors"])

        face_cfg = h["face"]
        draw_anime_face(
            os.path.join(TEX_DIR, f"face_{key}.png"),
            skin=h["colors"]["skin"],
            female=h["female"],
            action=False,
            **face_cfg,
        )
        draw_anime_face(
            os.path.join(TEX_DIR, f"face_{key}_action.png"),
            skin=h["colors"]["skin"],
            female=h["female"],
            action=True,
            **face_cfg,
        )
        draw_anime_jersey(os.path.join(TEX_DIR, f"jersey_{key}.png"), **h["jersey"])
        kb = os.path.getsize(glb_path) // 1024
        print(f"  [OK] athlete_{key}.glb ({kb} KB) + face/action/jersey 1024px")
    print("[ChibiGen] All 10 heroes generated successfully!")


if __name__ == "__main__":
    main()
