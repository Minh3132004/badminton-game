"""Exact Petit-Planet Proportions Procedural Chibi Builder, Rig & 9-Clip Animator (Blender 5.x).

Calibrated directly from Petit Planet full-body & close-up references:
  - True 2.75-head proportion (total 1.56m):
      * Slim long legs + chunky white-sole sneakers: Y = 0.00 .. 0.58 (37%)
      * Compact A-line torso + narrow soft shoulders: Y = 0.56 .. 0.96 (26%)
      * Round soft chibi head (no wide flat pancake): Y = 0.98 .. 1.50 (34%)
  - Seamless 1-piece T-pose arms (material-assigned per ring, ZERO overlapping-tube outline seams!)
  - Sleek head-hugging anime hair with flat tapered sweeping bangs & cheek sideburns (ZERO octopus spikes!)
  - Fixed front jersey UV orientation (no mirrored numbers!) and clean solid-color sleeves
  - 16-bone T-pose Skeleton3D with EXPLICIT bleed-free weights + 9 baked 30fps NLA clips

Usage:
  & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python tools/blender_build_chibi_heroes.py
"""
from __future__ import annotations

import math
import os
import sys
from typing import Dict, List, Optional, Sequence, Tuple

import bmesh
import bpy
from mathutils import Euler, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CHAR_DIR = os.path.join(ROOT, "assets", "models", "characters")
os.makedirs(CHAR_DIR, exist_ok=True)

Vec3 = Tuple[float, float, float]
Vec2 = Tuple[float, float]
RGB = Tuple[int, int, int]

MAT_ORDER = [
    "ChibiFace",
    "ChibiSkin",
    "ChibiHair",
    "ChibiAccent",
    "ChibiJersey",
    "ChibiShorts",
    "ChibiKneePad",
    "ChibiShoe",
]


# ===================== MATH & MULTI-MAT PART CONTAINER =====================

def rgb_to_lin(c: RGB) -> Tuple[float, float, float, float]:
    def srgb_to_linear(v: float) -> float:
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (srgb_to_linear(c[0] / 255.0), srgb_to_linear(c[1] / 255.0), srgb_to_linear(c[2] / 255.0), 1.0)


def v_add(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_sub(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_mul(a: Vec3, s: float) -> Vec3:
    return (a[0] * s, a[1] * s, a[2] * s)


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


def smoothstep(e0: float, e1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - e0) / max(1e-5, e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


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


class PartMesh:
    """Geometry container in Godot space (+X right, +Y up, -Z front) with per-face material support."""

    def __init__(self, mat_name: str = "ChibiSkin") -> None:
        self.mat_name = mat_name
        self.pos: List[Vec3] = []
        self.uv: List[Vec2] = []
        self.faces: List[Tuple[int, ...]] = []
        self.face_mats: List[str] = []
        self.weights: List[Dict[str, float]] = []
        self.ao: List[float] = []

    def add_face(self, idxs: Tuple[int, ...], mat: Optional[str] = None) -> None:
        self.faces.append(idxs)
        self.face_mats.append(mat if mat is not None else self.mat_name)

    def extend(self, other: "PartMesh") -> None:
        base = len(self.pos)
        self.pos.extend(other.pos)
        self.uv.extend(other.uv)
        self.faces.extend(tuple(base + i for i in f) for f in other.faces)
        self.face_mats.extend(other.face_mats)
        self.weights.extend(dict(w) for w in other.weights)
        self.ao.extend(other.ao)

    def translate(self, dx: float, dy: float, dz: float) -> "PartMesh":
        self.pos = [(x + dx, y + dy, z + dz) for x, y, z in self.pos]
        return self

    def rotate_xyz(self, rx: float, ry: float, rz: float) -> "PartMesh":
        cx, sx = math.cos(rx), math.sin(rx)
        cy, sy = math.cos(ry), math.sin(ry)
        cz, sz = math.cos(rz), math.sin(rz)

        def rot(v: Vec3) -> Vec3:
            x, y, z = v
            y, z = y * cx - z * sx, y * sx + z * cx
            x, z = x * cy + z * sy, -x * sy + z * cy
            x, y = x * cz - y * sz, x * sz + y * cz
            return (x, y, z)

        self.pos = [rot(p) for p in self.pos]
        return self

    def mirror_x(self) -> "PartMesh":
        m = PartMesh(self.mat_name)
        m.pos = [(-x, y, z) for x, y, z in self.pos]
        m.uv = list(self.uv)
        m.faces = [tuple(reversed(f)) for f in self.faces]
        m.face_mats = list(self.face_mats)
        m.weights = [dict(w) for w in self.weights]
        m.ao = list(self.ao)
        return m

    def assign_constant_weight(self, bone_name: str) -> "PartMesh":
        self.weights = [{bone_name: 1.0} for _ in self.pos]
        return self

    def assign_weight_fn(self, fn) -> "PartMesh":
        self.weights = [fn(x, y, z) for x, y, z in self.pos]
        return self

    def assign_ao_fn(self, fn) -> "PartMesh":
        self.ao = [max(0.65, min(1.0, float(fn(x, y, z)))) for x, y, z in self.pos]
        return self


def make_ellipsoid(rx: float, ry: float, rz: float, stacks: int = 12, slices: int = 18, mat: str = "ChibiSkin", ao_val: float = 1.0) -> PartMesh:
    pm = PartMesh(mat)
    for i in range(stacks + 1):
        v = i / stacks
        phi = (v - 0.5) * math.pi
        cp, sp = math.cos(phi), math.sin(phi)
        for j in range(slices + 1):
            u = j / slices
            th = u * 2.0 * math.pi
            ct, st = math.cos(th), math.sin(th)
            pm.pos.append((rx * cp * st, ry * sp, -rz * cp * ct))
            pm.uv.append((u, 1.0 - v))
            pm.weights.append({})
            pm.ao.append(ao_val)
    stride = slices + 1
    for i in range(stacks):
        for j in range(slices):
            a = i * stride + j
            b, c, d = a + 1, a + stride, a + stride + 1
            if i == 0:
                pm.add_face((a, c, d))
            elif i == stacks - 1:
                pm.add_face((a, c, b))
            else:
                pm.add_face((a, c, d, b))
    return pm


def make_loft_y(profile: Sequence[Tuple[float, float, float, float]], slices: int = 24, mat: str = "ChibiSkin", front_u_center: Optional[float] = None, ao_val: float = 1.0) -> PartMesh:
    """Loft rings along Y: profile = (rx, rz, y, v_uv).
    When front_u_center=0.25, u increases left-to-right across the front (-Z) so jersey numbers read upright!
    """
    pm = PartMesh(mat)
    n = len(profile)
    for i, (rx, rz, y, vv) in enumerate(profile):
        for j in range(slices + 1):
            u = j / slices
            if front_u_center is not None:
                # Front (-Z) is at u=0.25; viewer-left (+X) has u<0.25, viewer-right (-X) has u>0.25 so numbers read upright!
                ang = (u - front_u_center) * 2.0 * math.pi
                ct, st = math.cos(ang), math.sin(ang)
                x = -rx * st
                z = -rz * ct
            else:
                ang = u * 2.0 * math.pi
                ct, st = math.cos(ang), math.sin(ang)
                x = rx * st
                z = -rz * ct
            pm.pos.append((x, y, z))
            pm.uv.append((u, vv))
            pm.weights.append({})
            pm.ao.append(ao_val)
    stride = slices + 1
    for i in range(n - 1):
        for j in range(slices):
            a = i * stride + j
            if front_u_center is not None:
                pm.add_face((a, a + stride, a + stride + 1, a + 1))
            else:
                pm.add_face((a, a + 1, a + stride + 1, a + stride))
    return pm


# ===================== HEAD, EARS & SLEEK PETIT-PLANET HAIR =====================

def make_petit_head() -> PartMesh:
    """True Petit-Planet soft round head (rx=0.278, ry=0.258, rz=0.268):
    Balanced roundness (NOT a flat wide pancake!), soft lower cheeks, gentle chin,
    clean front UV mapped so big eyes fill the lower face just like reference #2!
    """
    pm = PartMesh("ChibiFace")
    stacks, slices = 26, 36
    rx, ry, rz = 0.278, 0.258, 0.268
    for i in range(stacks + 1):
        v = i / stacks
        phi = (v - 0.5) * math.pi
        cp, sp = math.cos(phi), math.sin(phi)
        cheek_band = math.exp(-((sp + 0.28) / 0.34) ** 2)
        chin_taper = 1.0 - 0.16 * max(0.0, -sp - 0.52) / 0.48
        for j in range(slices + 1):
            u = j / slices
            th = u * 2.0 * math.pi
            ct, st = math.cos(th), math.sin(th)
            front_mask = max(0.0, ct)
            side_mask = abs(st)
            cheek_out = 0.022 * cheek_band * (0.45 + 0.55 * side_mask) * (0.35 + 0.65 * front_mask)
            x = (rx * chin_taper + cheek_out) * cp * st
            y = ry * sp
            z_raw = -(rz * chin_taper + cheek_out * 0.35) * cp * ct
            z = -0.175 + (z_raw + 0.175) * 0.86 if z_raw < -0.175 else z_raw
            pm.pos.append((x, y, z))
            if z < 0.02:
                # Tight face UV projection -> big Petit-Planet eyes fill the face cleanly!
                fu = max(0.03, min(0.97, 0.5 + x / 0.47))
                fv = max(0.03, min(0.97, 0.48 - y / 0.44))
                pm.uv.append((fu, fv))
            else:
                pm.uv.append((0.02, 0.02))
            pm.weights.append({"Head": 1.0})
            bang_ao = 1.0 - 0.14 * smoothstep(0.03, 0.14, y) * front_mask
            chin_ao = 1.0 - 0.10 * (1.0 - smoothstep(-0.26, -0.18, y))
            pm.ao.append(min(bang_ao, chin_ao))
    stride = slices + 1
    for i in range(stacks):
        for j in range(slices):
            a = i * stride + j
            b, c, d = a + 1, a + stride, a + stride + 1
            if i == 0:
                pm.add_face((a, c, d))
            elif i == stacks - 1:
                pm.add_face((a, c, b))
            else:
                pm.add_face((a, c, d, b))
    return pm


def make_petit_ears(with_earrings: bool = False) -> Tuple[PartMesh, Optional[PartMesh]]:
    ear_r = make_ellipsoid(0.050, 0.062, 0.036, 10, 14, "ChibiSkin", ao_val=0.96)
    ear_r.rotate_xyz(0.0, 0.22, -0.10).translate(0.270, -0.048, 0.014)
    ear_l = ear_r.mirror_x()
    ears = PartMesh("ChibiSkin")
    ears.extend(ear_r)
    ears.extend(ear_l)
    ears.assign_constant_weight("Head")

    earrings = None
    if with_earrings:
        earrings = PartMesh("ChibiAccent")
        for sx in (-1.0, 1.0):
            earrings.extend(make_star_charm(0.038, 0.016).translate(sx * 0.282, -0.120, 0.008))
        earrings.assign_constant_weight("Head")
    return ears, earrings


def make_star_charm(radius: float = 0.045, thick: float = 0.018) -> PartMesh:
    pm = PartMesh("ChibiAccent")
    for k in range(5):
        ang = (k / 5.0) * 2.0 * math.pi + math.pi * 0.5
        arm = make_ellipsoid(radius * 0.34, radius * 0.70, thick, 6, 8, "ChibiAccent")
        arm.translate(0.0, radius * 0.40, 0.0).rotate_xyz(0.0, 0.0, ang)
        pm.extend(arm)
    pm.extend(make_ellipsoid(radius * 0.44, radius * 0.44, thick * 1.1, 6, 10, "ChibiAccent"))
    return pm.assign_constant_weight("Head")


def make_hair_ribbon(
    pts: Sequence[Vec3],
    w0: float,
    w_mid: float,
    w1: float,
    thick: float,
    segs_len: int = 10,
    segs_ring: int = 8,
    bias_out: Optional[Vec3] = None,
    mat: str = "ChibiHair",
) -> PartMesh:
    """Flat-ish almond/lens cross-section anime hair lock tapering to a crisp soft point!
    Hugged tightly to the head silhouette — NEVER bulky round sausages!
    """
    curve = catmull_rom(pts, segs_len)
    pm = PartMesh(mat)
    n = len(curve)
    for i, p in enumerate(curve):
        t = i / max(1, n - 1)
        if t < 0.32:
            u_s = t / 0.32
            w = w0 + (w_mid - w0) * (3 * u_s * u_s - 2 * u_s * u_s * u_s)
        else:
            u_s = (t - 0.32) / 0.68
            w = w_mid * (1.0 - u_s * u_s) + w1 * (u_s * u_s)
        th = thick * max(0.08, (1.0 - 0.88 * t * t))
        if i == n - 1:
            w = max(0.002, w1)
            th = max(0.002, thick * 0.08)

        if i == 0:
            tan = v_norm(v_sub(curve[1], curve[0]))
        elif i == n - 1:
            tan = v_norm(v_sub(curve[-1], curve[-2]))
        else:
            tan = v_norm(v_sub(curve[i + 1], curve[i - 1]))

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
            off = v_add(v_mul(side, ca * w), v_mul(out_dir, sa * th))
            pm.pos.append(v_add(p, off))
            pm.uv.append((j / segs_ring, t))
            pm.weights.append({"Head": 1.0})
            pm.ao.append(0.90 + 0.10 * max(0.0, sa))

    stride = segs_ring + 1
    for i in range(n - 1):
        for j in range(segs_ring):
            a = i * stride + j
            pm.add_face((a, a + 1, a + stride + 1, a + stride))
    return pm


def make_sleek_hair_cap(back_drop: float = -0.17, side_drop: float = -0.11, front_line: float = 0.06, puff: float = 1.11, back_flare: float = 0.04) -> PartMesh:
    """Smooth, voluminous Petit-Planet hair dome hugging the head cleanly with cheek framing."""
    pm = PartMesh("ChibiHair")
    stacks, slices = 18, 32
    rx, ry, rz = 0.286 * puff, 0.268 * puff, 0.278 * puff
    for i in range(stacks + 1):
        v = i / stacks
        for j in range(slices + 1):
            u = j / slices
            th = u * 2.0 * math.pi
            ct, st = math.cos(th), math.sin(th)
            back_w = max(0.0, -ct)
            front_w = max(0.0, ct)
            side_w = abs(st)
            y_bot = front_line * front_w + back_drop * back_w + side_drop * side_w * (1.0 - 0.35 * front_w)
            phi_top = math.pi * 0.5
            phi_bot = math.asin(max(-0.92, min(0.85, y_bot / max(ry, 1e-4))))
            phi = phi_top + (phi_bot - phi_top) * v
            cp, sp = math.cos(phi), math.sin(phi)
            flare = 1.0 + back_flare * (v ** 1.7) * (0.4 + 0.6 * back_w + 0.3 * side_w)
            x = rx * cp * st * flare
            y = ry * sp + 0.025 * (1.0 - v)
            z = -rz * cp * ct * flare
            if y < y_bot and v > 0.85:
                y = y_bot
            pm.pos.append((x, y, z))
            pm.uv.append((u, v))
            pm.weights.append({"Head": 1.0})
            pm.ao.append(0.88 + 0.12 * (1.0 - v))
    stride = slices + 1
    for i in range(stacks):
        for j in range(slices):
            a = i * stride + j
            if i == 0:
                pm.add_face((a, a + stride + 1, a + stride))
            else:
                pm.add_face((a, a + 1, a + stride + 1, a + stride))
    return pm


def add_cheek_sideburns(pm: PartMesh, length: float = -0.19) -> None:
    """Signature Petit-Planet side locks curving gently inward along both cheeks (framing face cleanly!)."""
    for s in (-1.0, 1.0):
        pm.extend(make_hair_ribbon(
            [(s * 0.22, 0.16, -0.15), (s * 0.295, -0.01, -0.14), (s * 0.255, length, -0.11)],
            w0=0.054, w_mid=0.058, w1=0.004, thick=0.020, segs_len=9, mat=pm.mat_name
        ))
        pm.extend(make_hair_ribbon(
            [(s * 0.25, 0.11, -0.05), (s * 0.315, -0.05, -0.04), (s * 0.275, length + 0.02, -0.02)],
            w0=0.052, w_mid=0.056, w1=0.004, thick=0.020, segs_len=9, mat=pm.mat_name
        ))


def add_swept_parted_bangs(pm: PartMesh, style: str = "center_part") -> None:
    """Flat, tapered, curved anime bangs hugging the forehead (ZERO bowl-cut scallop!)."""
    if style == "center_part":
        # Like the teal-haired character in ref #2: soft 5/5 curtain bangs framing forehead & cheeks!
        for s in (-1.0, 1.0):
            pm.extend(make_hair_ribbon(
                [(s * 0.02, 0.24, -0.20), (s * 0.11, 0.14, -0.285), (s * 0.21, 0.01, -0.255), (s * 0.25, -0.12, -0.18)],
                w0=0.062, w_mid=0.072, w1=0.005, thick=0.022, segs_len=10, mat=pm.mat_name
            ))
            pm.extend(make_hair_ribbon(
                [(s * 0.06, 0.25, -0.19), (s * 0.17, 0.15, -0.265), (s * 0.26, 0.02, -0.21), (s * 0.28, -0.13, -0.13)],
                w0=0.055, w_mid=0.064, w1=0.005, thick=0.020, segs_len=10, mat=pm.mat_name
            ))
    elif style == "side_sweep":
        # Like the green-haired character in ref #2: asymmetrical lush sweeping bang + side lock!
        pm.extend(make_hair_ribbon(
            [(0.06, 0.26, -0.20), (-0.06, 0.13, -0.295), (-0.17, -0.01, -0.275), (-0.23, -0.12, -0.20)],
            w0=0.088, w_mid=0.098, w1=0.006, thick=0.026, segs_len=10, mat=pm.mat_name
        ))
        pm.extend(make_hair_ribbon(
            [(0.04, 0.25, -0.21), (0.04, 0.14, -0.292), (-0.03, 0.02, -0.288)],
            w0=0.056, w_mid=0.062, w1=0.004, thick=0.020, segs_len=9, mat=pm.mat_name
        ))
        pm.extend(make_hair_ribbon(
            [(0.09, 0.24, -0.19), (0.19, 0.13, -0.265), (0.26, 0.00, -0.215)],
            w0=0.062, w_mid=0.068, w1=0.004, thick=0.020, segs_len=9, mat=pm.mat_name
        ))
    else:
        # Soft tapered M-bangs (5 distinct pointed anime locks with breathing room over brows!)
        locks = [
            ((-0.14, 0.23, -0.20), (-0.20, 0.12, -0.270), (-0.23, 0.01, -0.240), 0.054),
            ((-0.07, 0.25, -0.21), (-0.11, 0.14, -0.290), (-0.12, 0.02, -0.278), 0.058),
            ((0.00, 0.26, -0.21), (0.01, 0.15, -0.294), (0.02, 0.035, -0.285), 0.054),
            ((0.07, 0.25, -0.21), (0.12, 0.14, -0.290), (0.14, 0.02, -0.275), 0.058),
            ((0.14, 0.23, -0.20), (0.20, 0.12, -0.270), (0.23, 0.01, -0.240), 0.054),
        ]
        for p0, p1, p2, wm in locks:
            pm.extend(make_hair_ribbon([p0, p1, p2], w0=wm * 0.9, w_mid=wm, w1=0.004, thick=0.020, segs_len=9, mat=pm.mat_name))


def add_ahoge(pm: PartMesh, x0: float = 0.02, dir_x: float = 1.0) -> None:
    pm.extend(make_hair_ribbon(
        [(x0, 0.285, -0.02), (x0 + dir_x * 0.06, 0.375, -0.01), (x0 + dir_x * 0.14, 0.355, 0.03)],
        w0=0.024, w_mid=0.026, w1=0.003, thick=0.014, segs_len=8, mat=pm.mat_name
    ))


# ===================== CLEAN PETIT-PLANET 3D HEADWEAR =====================

def make_headphones() -> PartMesh:
    """Signature Petit-Planet over-ear studio headphones (like green-haired character in ref #1-#4!)."""
    pm = PartMesh("ChibiAccent")
    segs = 28
    for i in range(segs + 1):
        u = i / segs
        ang = -math.pi * 0.50 + u * math.pi * 1.00
        cx = 0.335 * math.sin(ang)
        cy = 0.325 * math.cos(ang) + 0.01
        for j in range(9):
            b = (j / 8.0) * 2.0 * math.pi
            dx, dy, dz = 0.018 * math.sin(ang) * math.cos(b), 0.018 * math.cos(ang) * math.cos(b), 0.032 * math.sin(b)
            pm.pos.append((cx + dx, cy + dy, 0.01 + dz))
            pm.uv.append((u, j / 8.0))
            pm.weights.append({"Head": 1.0})
            pm.ao.append(0.98)
    for i in range(segs):
        for j in range(8):
            a = i * 9 + j
            pm.add_face((a, a + 1, a + 10, a + 9))
    for sx in (-1.0, 1.0):
        cup = make_ellipsoid(0.044, 0.082, 0.072, 10, 14, "ChibiAccent").translate(sx * 0.335, -0.035, 0.01)
        pm.extend(cup)
    return pm.assign_constant_weight("Head")


def make_beret() -> PartMesh:
    """Cozy Petit-Planet tilted beret (like teal-haired character in ref #2!)."""
    pm = PartMesh("ChibiAccent")
    cap = make_ellipsoid(0.305, 0.135, 0.295, 12, 24, "ChibiAccent").rotate_xyz(0.14, 0.0, -0.10).translate(0.02, 0.245, 0.03)
    stem = make_ellipsoid(0.016, 0.038, 0.016, 6, 8, "ChibiAccent").translate(0.04, 0.385, 0.05)
    pm.extend(cap)
    pm.extend(stem)
    return pm.assign_constant_weight("Head")


def make_bunny_headband() -> PartMesh:
    pm = PartMesh("ChibiAccent")
    segs = 26
    for i in range(segs + 1):
        u = i / segs
        ang = -math.pi * 0.45 + u * math.pi * 0.90
        cx, cy = 0.315 * math.sin(ang), 0.290 * math.cos(ang) + 0.01
        for j in range(9):
            b = (j / 8.0) * 2.0 * math.pi
            pm.pos.append((cx + 0.016 * math.sin(ang) * math.cos(b), cy + 0.016 * math.cos(ang) * math.cos(b), -0.01 + 0.026 * math.sin(b)))
            pm.uv.append((u, j / 8.0))
            pm.weights.append({"Head": 1.0})
            pm.ao.append(0.98)
    for i in range(segs):
        for j in range(8):
            a = i * 9 + j
            pm.add_face((a, a + 1, a + 10, a + 9))
    for sx, tilt in [(-1.0, 0.12), (1.0, -0.15)]:
        ear = make_ellipsoid(0.052, 0.165, 0.032, 10, 14, "ChibiAccent")
        ear.translate(0.0, 0.145, 0.0).rotate_xyz(-0.06, 0.0, tilt).translate(sx * 0.105, 0.275, -0.01)
        pm.extend(ear)
    return pm.assign_constant_weight("Head")


def make_plush_bow(center: Vec3, scale_f: float = 1.0) -> PartMesh:
    pm = PartMesh("ChibiAccent")
    for sx in (-1.0, 1.0):
        loop = make_ellipsoid(0.088 * scale_f, 0.054 * scale_f, 0.034 * scale_f, 8, 12, "ChibiAccent")
        loop.rotate_xyz(0.0, 0.0, -sx * 0.20).translate(sx * 0.072 * scale_f, 0.012 * scale_f, 0.0)
        pm.extend(loop)
    pm.extend(make_ellipsoid(0.032 * scale_f, 0.034 * scale_f, 0.034 * scale_f, 6, 8, "ChibiAccent"))
    return pm.rotate_xyz(-0.18, -0.22, -0.14).translate(*center).assign_constant_weight("Head")


def make_headband(y_center: float = 0.115, band_h: float = 0.052) -> PartMesh:
    pm = PartMesh("ChibiAccent")
    segs = 32
    rx, rz = 0.320, 0.305
    ring_prof = [(-0.010, -band_h * 0.5), (0.014, -band_h * 0.48), (0.015, band_h * 0.48), (-0.010, band_h * 0.5)]
    n_p = len(ring_prof)
    for i in range(segs + 1):
        u = i / segs
        th = u * 2.0 * math.pi
        ct, st = math.cos(th), math.sin(th)
        cx, cz, cy = rx * st, -rz * ct, y_center + 0.045 * ct
        out = v_norm((st / rx, 0.0, -ct / rz))
        for j in range(n_p + 1):
            dr, dy = ring_prof[j % n_p]
            pm.pos.append((cx + out[0] * dr, cy + dy, cz + out[2] * dr))
            pm.uv.append((u, j / n_p))
            pm.weights.append({"Head": 1.0})
            pm.ao.append(0.98)
    stride = n_p + 1
    for i in range(segs):
        for j in range(n_p):
            a = i * stride + j
            pm.add_face((a, a + stride, a + stride + 1, a + 1))
    return pm


# ===================== 10 SLEEK PETIT-PLANET HAIRSTYLES (ZERO OCTOPUS SPIKES!) =====================

def build_hair_yuna() -> Tuple[PartMesh, PartMesh]:
    hair = make_sleek_hair_cap(back_drop=-0.16, side_drop=-0.10, front_line=0.06, puff=1.12)
    add_swept_parted_bangs(hair, "m_bangs")
    add_cheek_sideburns(hair, -0.20)
    add_ahoge(hair, 0.02, 1.0)
    for p0, p1, p2, p3, wm in [
        ((0.10, 0.22, 0.22), (0.20, 0.28, 0.36), (0.24, 0.06, 0.44), (0.19, -0.22, 0.40), 0.088),
        ((0.07, 0.23, 0.21), (0.12, 0.30, 0.34), (0.12, 0.10, 0.44), (0.08, -0.20, 0.42), 0.074),
        ((0.12, 0.20, 0.22), (0.25, 0.20, 0.34), (0.29, -0.02, 0.38), (0.24, -0.22, 0.32), 0.068),
    ]:
        hair.extend(make_hair_ribbon([p0, p1, p2, p3], wm * 0.65, wm, 0.008, 0.044, 11, 8, bias_out=(0.2, 0.6, 0.78)))
    return hair, make_plush_bow((0.10, 0.26, 0.23), 1.05)


def build_hair_kai() -> Tuple[PartMesh, PartMesh]:
    hair = make_sleek_hair_cap(back_drop=-0.15, side_drop=-0.09, front_line=0.07, puff=1.13)
    add_swept_parted_bangs(hair, "side_sweep")
    add_cheek_sideburns(hair, -0.16)
    add_ahoge(hair, 0.03, 1.0)
    return hair, make_headband(y_center=0.12, band_h=0.052)


def build_hair_hana() -> Tuple[PartMesh, PartMesh]:
    hair = make_sleek_hair_cap(back_drop=-0.22, side_drop=-0.19, front_line=0.06, puff=1.12, back_flare=0.10)
    add_swept_parted_bangs(hair, "m_bangs")
    add_cheek_sideburns(hair, -0.22)
    for k in range(10):
        ang = math.pi * 0.28 + (k / 9.0) * (math.pi * 1.44)
        st, ct = math.sin(ang), math.cos(ang)
        hair.extend(make_hair_ribbon([(0.27 * st, 0.14, -0.27 * ct), (0.33 * st, -0.04, -0.33 * ct), (0.31 * st, -0.22, -0.31 * ct)], 0.062, 0.068, 0.010, 0.028, 9))
    accent = make_hair_ribbon([(-0.14, 0.22, -0.20), (-0.26, 0.05, -0.23), (-0.30, -0.14, -0.18)], 0.036, 0.044, 0.005, 0.022, 9, 8, mat="ChibiAccent")
    accent.extend(make_beret())
    return hair, accent


def build_hair_ren() -> Tuple[PartMesh, PartMesh]:
    hair = make_sleek_hair_cap(back_drop=-0.15, side_drop=-0.09, front_line=0.06, puff=1.12)
    add_swept_parted_bangs(hair, "center_part")
    add_cheek_sideburns(hair, -0.16)
    add_ahoge(hair, -0.02, -1.0)
    return hair, make_beret()


def build_hair_yuki() -> Tuple[PartMesh, PartMesh]:
    hair = make_sleek_hair_cap(back_drop=-0.20, side_drop=-0.17, front_line=0.06, puff=1.13, back_flare=0.12)
    add_swept_parted_bangs(hair, "center_part")
    add_cheek_sideburns(hair, -0.21)
    for k in range(10):
        ang = math.pi * 0.28 + (k / 9.0) * (math.pi * 1.44)
        st, ct = math.sin(ang), math.cos(ang)
        hair.extend(make_hair_ribbon([(0.27 * st, 0.14, -0.27 * ct), (0.34 * st, -0.04, -0.34 * ct), (0.34 * st, -0.21, -0.34 * ct)], 0.062, 0.068, 0.010, 0.028, 9))
    return hair, make_bunny_headband()


def build_hair_raiden() -> Tuple[PartMesh, PartMesh]:
    hair = make_sleek_hair_cap(back_drop=-0.15, side_drop=-0.09, front_line=0.07, puff=1.13)
    add_swept_parted_bangs(hair, "side_sweep")
    add_cheek_sideburns(hair, -0.16)
    add_ahoge(hair, 0.04, 1.0)
    return hair, make_headphones()


def build_hair_mei() -> Tuple[PartMesh, PartMesh]:
    hair = make_sleek_hair_cap(back_drop=-0.22, side_drop=-0.19, front_line=0.06, puff=1.13, back_flare=0.05)
    add_swept_parted_bangs(hair, "m_bangs")
    add_cheek_sideburns(hair, -0.22)
    for k in range(10):
        ang = math.pi * 0.28 + (k / 9.0) * (math.pi * 1.44)
        st, ct = math.sin(ang), math.cos(ang)
        hair.extend(make_hair_ribbon([(0.27 * st, 0.14, -0.27 * ct), (0.34 * st, -0.04, -0.34 * ct), (0.29 * st, -0.22, -0.29 * ct)], 0.064, 0.070, 0.010, 0.030, 9))
    return hair, make_plush_bow((0.18, 0.24, -0.14), 1.0)


def build_hair_jin() -> Tuple[PartMesh, PartMesh]:
    hair = make_sleek_hair_cap(back_drop=-0.15, side_drop=-0.09, front_line=0.06, puff=1.13)
    add_swept_parted_bangs(hair, "side_sweep")
    add_cheek_sideburns(hair, -0.17)
    add_ahoge(hair, 0.02, 1.0)
    return hair, make_headphones()


def build_hair_sora() -> Tuple[PartMesh, PartMesh]:
    hair = make_sleek_hair_cap(back_drop=-0.16, side_drop=-0.10, front_line=0.06, puff=1.12)
    add_swept_parted_bangs(hair, "center_part")
    add_cheek_sideburns(hair, -0.17)
    add_ahoge(hair, 0.02, -1.0)
    return hair, make_beret()


def build_hair_kuro() -> Tuple[PartMesh, PartMesh]:
    """Emperor Kuro: sleek swept dark prince hair (NO octopus spikes!) + crisp gold headband + subtle crown pin."""
    hair = make_sleek_hair_cap(back_drop=-0.16, side_drop=-0.10, front_line=0.065, puff=1.13)
    add_swept_parted_bangs(hair, "side_sweep")
    add_cheek_sideburns(hair, -0.17)
    add_ahoge(hair, 0.03, 1.0)
    # Sleek layered back locks hugging nape cleanly
    for s in (-1.0, 0.0, 1.0):
        hair.extend(make_hair_ribbon(
            [(s * 0.10, 0.14, 0.22), (s * 0.14, 0.00, 0.30), (s * 0.12, -0.16, 0.27)],
            0.062, 0.068, 0.008, 0.026, 8, mat="ChibiHair"
        ))
    accent = make_headband(y_center=0.12, band_h=0.048)
    accent.extend(make_star_charm(0.042, 0.018).rotate_xyz(-0.14, -0.35, 0.10).translate(0.16, 0.14, -0.285))
    return hair, accent


# ===================== TRUE 2.75-HEAD PETIT-PLANET BODY =====================

def build_body_parts(female: bool, hair_fn, star_earrings: bool = False) -> List[PartMesh]:
    """Assemble true 2.75-head Petit-Planet body (1.56m):
      - Head center: Y = 1.24 (span 0.98 .. 1.50)
      - Neck: Y = 0.92 .. 1.02
      - Compact A-line torso: Y = 0.54 .. 0.94 (narrow shoulders, flared hem)
      - Seamless 1-piece T-pose arms at Y = 0.85 (|X| = 0.115 .. 0.515) -> ZERO outline cuts!
      - Slim long legs + chunky white-sole sneakers: Y = 0.00 .. 0.56
    """
    parts: List[PartMesh] = []

    # 1. Head + Ears + Sleek Hair + Headwear (Y = 1.24)
    head_y = 1.24
    parts.append(make_petit_head().translate(0.0, head_y, 0.0))
    ears, earrings = make_petit_ears(with_earrings=star_earrings)
    parts.append(ears.translate(0.0, head_y, 0.0))
    if earrings is not None:
        parts.append(earrings.translate(0.0, head_y, 0.0))
    hair, accent = hair_fn()
    parts.append(hair.translate(0.0, head_y, 0.0))
    parts.append(accent.translate(0.0, head_y, 0.0))

    # 2. Slim Neck (Y = 0.91 .. 1.02)
    neck = make_loft_y([
        (0.056, 0.054, 0.91, 0.0),
        (0.050, 0.048, 0.96, 0.5),
        (0.054, 0.052, 1.02, 1.0),
    ], slices=16, mat="ChibiSkin")
    neck.assign_weight_fn(lambda x, y, z: {
        "Chest": 1.0 - smoothstep(0.94, 1.00, y),
        "Head": smoothstep(0.94, 1.00, y),
    })
    neck.assign_ao_fn(lambda x, y, z: 0.80 + 0.16 * (1.0 - smoothstep(0.94, 1.01, y)))
    parts.append(neck)

    # 3. Compact A-Line Layered Shirt/Jersey (Y = 0.54 .. 0.94)
    rx_s = 0.94 if female else 1.00
    torso_prof = [
        (0.002, 0.002, 0.542, 0.98),
        (0.148 * rx_s, 0.120 * rx_s, 0.548, 0.94),
        (0.168 * rx_s, 0.138 * rx_s, 0.556, 0.90),  # crisp A-line flared hem!
        (0.156 * rx_s, 0.128 * rx_s, 0.650, 0.68),
        (0.146 * rx_s, 0.120 * rx_s, 0.760, 0.44),
        (0.142 * rx_s, 0.116 * rx_s, 0.860, 0.22),  # soft narrow shoulders
        (0.106 * rx_s, 0.090 * rx_s, 0.918, 0.12),
        (0.062, 0.058, 0.942, 0.08),
        (0.002, 0.002, 0.945, 0.06),
    ]
    torso = make_loft_y(torso_prof, slices=30, mat="ChibiJersey", front_u_center=0.25)
    torso.assign_weight_fn(lambda x, y, z: {
        "Pelvis": 1.0 - smoothstep(0.62, 0.74, y),
        "Chest": smoothstep(0.62, 0.74, y),
    })
    torso.assign_ao_fn(lambda x, y, z: 0.86 + 0.14 * smoothstep(0.55, 0.63, y))
    parts.append(torso)

    # 3B. Clean Flat Collar Ring (no chunky lollipop tie!)
    collar = make_loft_y([
        (0.098 * rx_s, 0.084 * rx_s, 0.906, 0.0),
        (0.104 * rx_s, 0.088 * rx_s, 0.922, 0.5),
        (0.068, 0.064, 0.944, 1.0),
    ], slices=22, mat="ChibiAccent").assign_constant_weight("Chest")
    parts.append(collar)

    # 4. Pleated Skirt (Female) or Tailored Knee-Length Shorts (Male) — Y = 0.36 .. 0.58
    if female:
        skirt = PartMesh("ChibiShorts")
        slices = 44
        prof = [
            (0.002, 0.002, 0.368, 0.0),
            (0.214, 0.180, 0.372, 1.0),
            (0.194, 0.164, 0.440, 0.72),
            (0.166, 0.138, 0.515, 0.32),
            (0.150, 0.126, 0.572, 0.0),
            (0.002, 0.002, 0.576, 0.0),
        ]
        for i, (rx, rz, y, pw) in enumerate(prof):
            for j in range(slices + 1):
                u = j / slices
                ang = u * 2.0 * math.pi
                ct, st = math.cos(ang), math.sin(ang)
                pleat = math.sin(ang * 16.0)
                pl = 1.0 + 0.062 * pw * pleat
                x, z = rx * pl * st, -rz * pl * ct
                skirt.pos.append((x, y, z))
                skirt.uv.append((u, i / max(1, len(prof) - 1)))
                hem = 1.0 - smoothstep(0.37, 0.50, y)
                w_th = 0.28 * hem
                if x < -0.02:
                    skirt.weights.append({"Pelvis": 1.0 - w_th, "LeftThigh": w_th})
                elif x > 0.02:
                    skirt.weights.append({"Pelvis": 1.0 - w_th, "RightThigh": w_th})
                else:
                    skirt.weights.append({"Pelvis": 1.0})
                skirt.ao.append((0.82 + 0.18 * (1.0 - smoothstep(0.50, 0.57, y))) * (0.90 + 0.10 * (0.5 + 0.5 * pleat)))
        stride = slices + 1
        for i in range(len(prof) - 1):
            for j in range(slices):
                a = i * stride + j
                skirt.add_face((a, a + 1, a + stride + 1, a + stride))
        parts.append(skirt)
    else:
        waist = make_loft_y([
            (0.002, 0.002, 0.460, 0.0),
            (0.156, 0.130, 0.468, 0.25),
            (0.158, 0.132, 0.520, 0.65),
            (0.148, 0.124, 0.575, 1.0),
            (0.002, 0.002, 0.578, 1.0),
        ], slices=24, mat="ChibiShorts").assign_constant_weight("Pelvis")
        parts.append(waist)
        for sx, th_bone in [(-1.0, "LeftThigh"), (1.0, "RightThigh")]:
            cuff = make_loft_y([
                (0.002, 0.002, 0.345, 0.0),
                (0.082, 0.084, 0.350, 0.15),
                (0.084, 0.086, 0.425, 0.55),
                (0.080, 0.082, 0.515, 1.0),
            ], slices=18, mat="ChibiShorts").translate(sx * 0.082, 0.0, 0.0)
            cuff.assign_weight_fn(lambda x, y, z, b=th_bone: {
                "Pelvis": smoothstep(0.45, 0.52, y),
                b: 1.0 - smoothstep(0.45, 0.52, y),
            })
            parts.append(cuff)

    # 5. SEAMLESS 1-PIECE T-POSE ARMS (Y = 0.85, |X| = 0.115 .. 0.495)
    # Single continuous quad tube with per-ring material assignment -> ZERO outline seam lines!
    arm_y = 0.85
    for sx, side in [(-1.0, "Left"), (1.0, "Right")]:
        b_up = f"{side}UpperArm"
        b_fo = f"{side}Forearm"
        b_ha = f"{side}Hand"

        # (x_abs, radius, ring_material_after_this_ring)
        arm_rings = [
            (0.115, 0.058, "ChibiShorts"),  # solid colored sleeve matching outfit (NO jersey text on sleeve!)
            (0.155, 0.058, "ChibiShorts"),
            (0.205, 0.054, "ChibiShorts"),
            (0.232, 0.052, "ChibiAccent"),  # clean sleeve trim band
            (0.248, 0.051, "ChibiSkin"),    # smooth step to slim arm
            (0.252, 0.042, "ChibiSkin"),
            (0.295, 0.040, "ChibiSkin"),
            (0.320, 0.039, "ChibiSkin"),    # elbow
            (0.345, 0.038, "ChibiSkin"),
            (0.395, 0.036, "ChibiSkin"),
            (0.432, 0.035, "ChibiAccent"),  # wristband
            (0.456, 0.036, "ChibiSkin"),    # wrist
            (0.464, 0.034, "ChibiSkin"),
        ]
        slices = 16
        arm_pm = PartMesh("ChibiSkin")
        for i, (xa, rad, _) in enumerate(arm_rings):
            x = xa * sx
            v = i / max(1, len(arm_rings) - 1)
            for j in range(slices + 1):
                u = j / slices
                ang = u * 2.0 * math.pi
                arm_pm.pos.append((x, arm_y + rad * math.sin(ang), -rad * math.cos(ang)))
                arm_pm.uv.append((u, v))
                t_sh = smoothstep(0.125, 0.165, xa)
                t_el = smoothstep(0.298, 0.342, xa)
                t_wr = smoothstep(0.445, 0.468, xa)
                arm_pm.weights.append({
                    "Chest": 1.0 - t_sh,
                    b_up: t_sh * (1.0 - t_el),
                    b_fo: t_el * (1.0 - t_wr),
                    b_ha: t_wr,
                })
                arm_pm.ao.append(0.95)
        stride = slices + 1
        for i in range(len(arm_rings) - 1):
            seg_mat = arm_rings[i][2]
            for j in range(slices):
                a = i * stride + j
                if sx > 0.0:
                    arm_pm.add_face((a, a + stride, a + stride + 1, a + 1), mat=seg_mat)
                else:
                    arm_pm.add_face((a, a + 1, a + stride + 1, a + stride), mat=seg_mat)
        parts.append(arm_pm)

        # Petite cute chibi fist (centered at |X| = 0.495)
        fist = make_ellipsoid(0.044, 0.042, 0.044, 10, 14, "ChibiSkin")
        thumb = make_ellipsoid(0.020, 0.018, 0.024, 7, 10, "ChibiSkin").translate(-sx * 0.010, 0.020, -0.032)
        fist.extend(thumb)
        fist.translate(sx * 0.495, arm_y, 0.0).assign_constant_weight(b_ha)
        parts.append(fist)

    # 6. SLIM LONG PETIT-PLANET LEGS + SOCKS + CHUNKY WHITE-SOLE SNEAKERS (Y = 0.00 .. 0.56!)
    for sx, side in [(-1.0, "Left"), (1.0, "Right")]:
        b_th = f"{side}Thigh"
        b_sh = f"{side}Shin"
        b_ft = f"{side}Foot"
        lx = sx * 0.082

        # Seamless 1-piece slim leg + sock (Y = 0.10 .. 0.55)
        leg_rings = [
            (0.044, 0.100, "ChibiKneePad"),  # ankle inside shoe
            (0.046, 0.155, "ChibiKneePad"),  # sock cuff
            (0.047, 0.215, "ChibiKneePad"),
            (0.044, 0.222, "ChibiSkin"),     # slim calf
            (0.048, 0.295, "ChibiSkin"),
            (0.050, 0.335, "ChibiSkin"),     # knee
            (0.053, 0.375, "ChibiSkin"),
            (0.058, 0.460, "ChibiSkin"),     # thigh
            (0.062, 0.545, "ChibiSkin"),
        ]
        slices = 16
        leg_pm = PartMesh("ChibiSkin")
        for i, (rad, y, _) in enumerate(leg_rings):
            v = i / max(1, len(leg_rings) - 1)
            for j in range(slices + 1):
                u = j / slices
                ang = u * 2.0 * math.pi
                leg_pm.pos.append((lx + rad * math.sin(ang), y, -rad * math.cos(ang)))
                leg_pm.uv.append((u, v))
                t_kn = smoothstep(0.305, 0.365, y)
                t_an = smoothstep(0.095, 0.130, y)
                leg_pm.weights.append({
                    b_th: t_kn,
                    b_sh: (1.0 - t_kn) * t_an,
                    b_ft: 1.0 - t_an,
                })
                leg_pm.ao.append(0.95)
        stride = slices + 1
        for i in range(len(leg_rings) - 1):
            seg_mat = leg_rings[i][2]
            for j in range(slices):
                a = i * stride + j
                leg_pm.add_face((a, a + 1, a + stride + 1, a + stride), mat=seg_mat)
        parts.append(leg_pm)

        # Chunky Petit-Planet 2-layer sneaker (thick white sole + plump upper, Y = 0.00 .. 0.125)
        sole = make_ellipsoid(0.072, 0.024, 0.114, 8, 18, "ChibiKneePad", ao_val=0.94)
        sole.pos = [(x + lx, max(0.0, y + 0.022), z - 0.026) for x, y, z in sole.pos]
        sole.assign_constant_weight(b_ft)
        parts.append(sole)

        shoe = make_ellipsoid(0.066, 0.056, 0.106, 12, 18, "ChibiShoe")
        new_pos: List[Vec3] = []
        for x, y, z in shoe.pos:
            if y < -0.024:
                y = -0.024 + (y + 0.024) * 0.20
            if z < -0.02:
                x *= 1.08
                y += 0.010 * max(0.0, -z / 0.106)
            new_pos.append((x + lx, y + 0.064, z - 0.024))
        shoe.pos = new_pos
        shoe.assign_constant_weight(b_ft)
        parts.append(shoe)

    return parts


# ===================== BLENDER SCENE, ARMATURE & ANIMATION =====================

def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def create_materials(colors: Dict[str, RGB]) -> Dict[str, bpy.types.Material]:
    col_map = {
        "ChibiFace": colors["skin"],
        "ChibiSkin": colors["skin"],
        "ChibiHair": colors["hair"],
        "ChibiAccent": colors["accent"],
        "ChibiJersey": colors["jersey"],
        "ChibiShorts": colors["shorts"],
        "ChibiKneePad": colors["kneepad"],
        "ChibiShoe": colors["shoe"],
    }
    mats: Dict[str, bpy.types.Material] = {}
    for name in MAT_ORDER:
        mat = bpy.data.materials.new(name=name)
        if not mat.use_nodes:
            mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf is not None:
            bsdf.inputs["Base Color"].default_value = rgb_to_lin(col_map[name])
            bsdf.inputs["Metallic"].default_value = 0.0
            bsdf.inputs["Roughness"].default_value = 0.85
        mats[name] = mat
    return mats


def build_blender_mesh(parts: List[PartMesh], mats: Dict[str, bpy.types.Material]) -> bpy.types.Object:
    mesh = bpy.data.meshes.new("ChibiBodyMesh")
    obj = bpy.data.objects.new("ChibiBody", mesh)
    bpy.context.collection.objects.link(obj)

    mat_idx_map: Dict[str, int] = {}
    for mname in MAT_ORDER:
        mat_idx_map[mname] = len(obj.data.materials)
        obj.data.materials.append(mats[mname])

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    col_layer = bm.loops.layers.color.new("Color")
    all_weights: List[Dict[str, float]] = []

    for part in parts:
        bm_verts = []
        for (gx, gy, gz), w in zip(part.pos, part.weights):
            v = bm.verts.new((gx, -gz, gy))
            bm_verts.append(v)
            all_weights.append(w)

        for f_idx, f_mat in zip(part.faces, part.face_mats):
            fverts = [bm_verts[i] for i in f_idx]
            uniq = []
            for fv in fverts:
                if fv not in uniq:
                    uniq.append(fv)
            if len(uniq) < 3:
                continue
            try:
                face = bm.faces.new(uniq)
                face.material_index = mat_idx_map[f_mat]
                face.smooth = True
                uv_lookup = {bm_verts[i]: part.uv[i] for i in f_idx}
                ao_lookup = {bm_verts[i]: part.ao[i] for i in f_idx}
                for loop in face.loops:
                    u, v_gltf = uv_lookup[loop.vert]
                    loop[uv_layer].uv = (u, 1.0 - v_gltf)
                    a = ao_lookup[loop.vert]
                    loop[col_layer] = (a, a, a, 1.0)
            except ValueError:
                pass

    bm.verts.index_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    vg_cache: Dict[str, bpy.types.VertexGroup] = {}
    for v_idx, wdict in enumerate(all_weights):
        tot = sum(val for val in wdict.values() if val > 1e-4)
        if tot <= 1e-6:
            continue
        for bname, val in wdict.items():
            if val <= 1e-4:
                continue
            vg = vg_cache.get(bname)
            if vg is None:
                vg = obj.vertex_groups.new(name=bname)
                vg_cache[bname] = vg
            vg.add([v_idx], val / tot, "REPLACE")

    return obj


def build_armature() -> bpy.types.Object:
    """16-bone T-pose 2.75-head Petit-Planet armature (Blender Z-up, +Y front, +X right)."""
    arm_data = bpy.data.armatures.new("ChibiArmatureData")
    arm_obj = bpy.data.objects.new("ChibiArmature", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name: str, head: Vec3, tail: Vec3, parent: Optional[str] = None, connected: bool = False):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.roll = 0.0
        if parent is not None:
            b.parent = eb[parent]
            b.use_connect = connected
        return b

    add_bone("Root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.22))
    add_bone("Pelvis", (0.0, 0.0, 0.54), (0.0, 0.0, 0.69), "Root")
    add_bone("Chest", (0.0, 0.0, 0.69), (0.0, 0.0, 0.94), "Pelvis", True)
    add_bone("Head", (0.0, 0.0, 0.96), (0.0, 0.0, 1.50), "Chest")

    add_bone("LeftUpperArm", (-0.135, 0.0, 0.85), (-0.320, 0.0, 0.85), "Chest")
    add_bone("LeftForearm", (-0.320, 0.0, 0.85), (-0.456, 0.0, 0.85), "LeftUpperArm", True)
    add_bone("LeftHand", (-0.456, 0.0, 0.85), (-0.525, 0.0, 0.85), "LeftForearm", True)

    add_bone("RightUpperArm", (0.135, 0.0, 0.85), (0.320, 0.0, 0.85), "Chest")
    add_bone("RightForearm", (0.320, 0.0, 0.85), (0.456, 0.0, 0.85), "RightUpperArm", True)
    add_bone("RightHand", (0.456, 0.0, 0.85), (0.525, 0.0, 0.85), "RightForearm", True)

    add_bone("LeftThigh", (-0.082, 0.0, 0.54), (-0.082, 0.0, 0.335), "Pelvis")
    add_bone("LeftShin", (-0.082, 0.0, 0.335), (-0.082, 0.0, 0.110), "LeftThigh", True)
    add_bone("LeftFoot", (-0.082, 0.0, 0.110), (-0.082, 0.115, 0.035), "LeftShin", True)

    add_bone("RightThigh", (0.082, 0.0, 0.54), (0.082, 0.0, 0.335), "Pelvis")
    add_bone("RightShin", (0.082, 0.0, 0.335), (0.082, 0.0, 0.110), "RightThigh", True)
    add_bone("RightFoot", (0.082, 0.0, 0.110), (0.082, 0.115, 0.035), "RightShin", True)

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def bind_mesh_to_armature(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object) -> None:
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj


def _char_rot_to_bone_quat(arm_obj: bpy.types.Object, bname: str, char_euler_deg: Tuple[float, float, float]):
    rest_m = arm_obj.data.bones[bname].matrix_local.to_3x3()
    r_char = Euler(tuple(math.radians(a) for a in char_euler_deg), "XYZ").to_matrix()
    r_basis = rest_m.transposed() @ r_char @ rest_m
    return r_basis.to_quaternion()


def _set_pose(arm_obj: bpy.types.Object, frame: int, poses: Dict[str, Tuple[float, float, float]], pelvis_loc: Vec3 = (0.0, 0.0, 0.0)) -> None:
    pb = arm_obj.pose.bones
    for b in pb:
        b.rotation_mode = "QUATERNION"
        b.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        b.location = Vector((0.0, 0.0, 0.0))

    if "Pelvis" in pb:
        rest_inv = arm_obj.data.bones["Pelvis"].matrix_local.to_3x3().transposed()
        pb["Pelvis"].location = rest_inv @ Vector(pelvis_loc)
        pb["Pelvis"].keyframe_insert(data_path="location", frame=frame)

    for bname, deg_xyz in poses.items():
        if bname in pb:
            pb[bname].rotation_quaternion = _char_rot_to_bone_quat(arm_obj, bname, deg_xyz)

    for b in pb:
        b.keyframe_insert(data_path="rotation_quaternion", frame=frame)


def create_badminton_animations(arm_obj: bpy.types.Object) -> None:
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()

    def build_action(name: str, keyframes: list) -> None:
        act = bpy.data.actions.new(name=name)
        arm_obj.animation_data.action = act
        for frame, ploc, poses in keyframes:
            _set_pose(arm_obj, frame, poses, ploc)
        if hasattr(act, "fcurves"):
            for fc in act.fcurves:
                for kp in fc.keyframe_points:
                    kp.interpolation = "BEZIER"
                    kp.handle_left_type = "AUTO_CLAMPED"
                    kp.handle_right_type = "AUTO_CLAMPED"
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, int(keyframes[0][0]), act)
        strip.name = name
        arm_obj.animation_data.action = None

    ready = {
        "Pelvis": (-5, 0, 0), "Chest": (-7, 0, 6), "Head": (7, 0, -6),
        "RightUpperArm": (0, 48, 32), "RightForearm": (0, -28, 40), "RightHand": (0, -10, 8),
        "LeftUpperArm": (0, -56, -22), "LeftForearm": (0, 20, -28),
        "LeftThigh": (12, 0, 3), "LeftShin": (-22, 0, 0), "LeftFoot": (10, 0, 0),
        "RightThigh": (10, 0, -3), "RightShin": (-20, 0, 0), "RightFoot": (10, 0, 0),
    }
    idle_down = dict(ready)
    idle_down.update({
        "Chest": (-10, 0, 6), "Head": (9, 3, -4),
        "RightUpperArm": (0, 52, 36), "RightForearm": (0, -34, 44), "LeftUpperArm": (0, -60, -24),
        "LeftThigh": (20, 0, 4), "LeftShin": (-36, 0, 0), "LeftFoot": (16, 0, 0),
        "RightThigh": (18, 0, -4), "RightShin": (-34, 0, 0), "RightFoot": (16, 0, 0),
    })
    build_action("Idle", [(0, (0, 0, 0.0), ready), (15, (0, 0, -0.045), idle_down), (30, (0, 0, 0.0), ready)])

    run_l = {
        "Pelvis": (-10, 4, -8), "Chest": (-12, -5, 12), "Head": (10, 0, -4),
        "LeftThigh": (48, 0, 3), "LeftShin": (-68, 0, 0), "RightThigh": (-36, 0, -3), "RightShin": (-24, 0, 0),
        "LeftUpperArm": (0, -50, 32), "LeftForearm": (0, 20, -42),
        "RightUpperArm": (0, 44, 42), "RightForearm": (0, -28, 46),
    }
    run_mid = {
        "Pelvis": (-12, 0, 0), "Chest": (-12, 0, 0), "Head": (10, 0, 0),
        "LeftThigh": (14, 0, 3), "LeftShin": (-36, 0, 0), "RightThigh": (14, 0, -3), "RightShin": (-36, 0, 0),
        "LeftUpperArm": (0, -54, -14), "LeftForearm": (0, 18, -32),
        "RightUpperArm": (0, 48, 36), "RightForearm": (0, -26, 42),
    }
    run_r = {
        "Pelvis": (-10, -4, 8), "Chest": (-12, 5, -12), "Head": (10, 0, 4),
        "LeftThigh": (-36, 0, 3), "LeftShin": (-24, 0, 0), "RightThigh": (48, 0, -3), "RightShin": (-68, 0, 0),
        "LeftUpperArm": (0, -46, -42), "LeftForearm": (0, 20, -40),
        "RightUpperArm": (0, 52, 20), "RightForearm": (0, -24, 36),
    }
    build_action("Run", [(0, (0, 0, 0.03), run_l), (5, (0, 0, -0.04), run_mid), (10, (0, 0, 0.03), run_r), (15, (0, 0, -0.04), run_mid), (20, (0, 0, 0.03), run_l)])

    jump_pose = {
        "Pelvis": (10, 0, -16), "Chest": (14, -4, -22), "Head": (-8, 0, 20),
        "RightUpperArm": (0, -58, -18), "RightForearm": (0, -42, 24),
        "LeftUpperArm": (0, 36, -34), "LeftForearm": (0, 18, -22),
        "LeftThigh": (48, 0, 6), "LeftShin": (-78, 0, 0), "RightThigh": (26, 0, -6), "RightShin": (-64, 0, 0),
    }
    build_action("Jump", [(0, (0, 0, 0.0), jump_pose), (15, (0, 0, 0.04), jump_pose)])

    smash_coil = {
        "Pelvis": (10, -4, -22), "Chest": (18, -6, -36), "Head": (-10, 0, 32),
        "RightUpperArm": (0, -66, -24), "RightForearm": (0, -52, 22), "RightHand": (0, -24, 0),
        "LeftUpperArm": (0, 44, -36), "LeftForearm": (0, 16, -20),
        "LeftThigh": (44, 0, 6), "LeftShin": (-70, 0, 0), "RightThigh": (-20, 0, -6), "RightShin": (-46, 0, 0),
    }
    smash_hit = {
        "Pelvis": (-10, 4, 20), "Chest": (-18, 6, 36), "Head": (10, 0, -22),
        "RightUpperArm": (0, -28, 56), "RightForearm": (0, -8, 16), "RightHand": (0, 28, 18),
        "LeftUpperArm": (0, -48, 34), "LeftForearm": (0, 22, -38),
        "LeftThigh": (-24, 0, 6), "LeftShin": (-34, 0, 0), "RightThigh": (44, 0, -6), "RightShin": (-64, 0, 0),
    }
    smash_follow = {
        "Pelvis": (-14, 4, 26), "Chest": (-22, 6, 44), "Head": (12, 0, -28),
        "RightUpperArm": (0, 40, 70), "RightForearm": (0, 16, 42), "RightHand": (0, 32, 22),
        "LeftUpperArm": (0, -54, 40), "LeftForearm": (0, 22, -38),
        "LeftThigh": (14, 0, 5), "LeftShin": (-24, 0, 0), "RightThigh": (16, 0, -5), "RightShin": (-26, 0, 0),
    }
    build_action("Smash", [(0, (0, 0, 0.0), smash_coil), (5, (0, 0, 0.0), smash_hit), (11, (0, 0, -0.05), smash_follow), (20, (0, 0, 0.0), ready)])

    clear_coil = dict(smash_coil)
    clear_coil.update({"RightUpperArm": (0, -52, -16), "Chest": (12, -4, -28)})
    build_action("Clear", [(0, (0, 0, 0.0), clear_coil), (5, (0, 0, 0.0), smash_hit), (11, (0, 0, -0.03), smash_follow), (18, (0, 0, 0.0), ready)])

    lunge_pose = {
        "Pelvis": (-16, 0, 14), "Chest": (-22, 4, 22), "Head": (16, 0, -14),
        "RightUpperArm": (0, 26, 64), "RightForearm": (0, -10, 18), "RightHand": (0, 24, 14),
        "LeftUpperArm": (0, -36, 46), "LeftForearm": (0, 18, -22),
        "LeftThigh": (56, 0, 6), "LeftShin": (-72, 0, 0), "RightThigh": (-46, 0, -6), "RightShin": (-34, 0, 0),
    }
    build_action("Lunge", [(0, (0, 0, -0.04), ready), (5, (0, 0, -0.15), lunge_pose), (12, (0, 0, -0.11), lunge_pose), (20, (0, 0, 0.0), ready)])

    serve_back = {
        "Pelvis": (-8, 0, -16), "Chest": (-10, 0, -24), "Head": (8, 0, 18),
        "LeftUpperArm": (0, -28, -52), "LeftForearm": (0, 16, -24),
        "RightUpperArm": (0, 54, -30), "RightForearm": (0, -16, 22),
        "LeftThigh": (20, 0, 5), "LeftShin": (-32, 0, 0), "RightThigh": (-14, 0, -5), "RightShin": (-22, 0, 0),
    }
    serve_fwd = {
        "Pelvis": (-8, 0, 14), "Chest": (-10, 0, 22), "Head": (8, 0, -14),
        "LeftUpperArm": (0, -12, -64), "LeftForearm": (0, 14, -20),
        "RightUpperArm": (0, 26, 56), "RightForearm": (0, -20, 28),
        "LeftThigh": (20, 0, 5), "LeftShin": (-32, 0, 0), "RightThigh": (-14, 0, -5), "RightShin": (-22, 0, 0),
    }
    build_action("Serve", [(0, (0, 0, -0.03), serve_back), (7, (0, 0, -0.02), serve_fwd), (15, (0, 0, 0.0), ready)])

    vic_up = {
        "Pelvis": (6, 0, 0), "Chest": (10, 4, 8), "Head": (8, 6, -4),
        "RightUpperArm": (0, -64, 18), "RightForearm": (0, -26, 28),
        "LeftUpperArm": (0, 62, -18), "LeftForearm": (0, 26, -28),
        "LeftThigh": (32, 0, 6), "LeftShin": (-60, 0, 0), "RightThigh": (26, 0, -6), "RightShin": (-52, 0, 0),
    }
    build_action("Victory", [(0, (0, 0, -0.04), ready), (8, (0, 0, 0.14), vic_up), (16, (0, 0, -0.04), ready), (24, (0, 0, 0.14), vic_up), (32, (0, 0, -0.04), ready)])

    def_l = {
        "Pelvis": (-10, 0, 0), "Chest": (-20, 0, 0), "Head": (-18, 0, -16),
        "RightUpperArm": (0, 66, 14), "RightForearm": (0, -8, 12),
        "LeftUpperArm": (0, -66, -14), "LeftForearm": (0, 8, -12),
    }
    def_r = dict(def_l)
    def_r["Head"] = (-18, 0, 16)
    build_action("Defeat", [(0, (0, 0, -0.05), def_l), (12, (0, 0, -0.05), def_r), (24, (0, 0, -0.05), def_l)])

    bpy.ops.object.mode_set(mode="OBJECT")


# ===================== 10 HERO PRESETS =====================

HEROES = [
    {"key": "yuna", "female": True, "earrings": True, "hair_fn": build_hair_yuna, "colors": {
        "skin": (255, 236, 224), "hair": (132, 82, 54), "accent": (255, 212, 82),
        "jersey": (240, 82, 76), "shorts": (218, 58, 62), "kneepad": (252, 250, 248), "shoe": (246, 98, 82),
    }},
    {"key": "kai", "female": False, "earrings": False, "hair_fn": build_hair_kai, "colors": {
        "skin": (254, 234, 220), "hair": (48, 56, 74), "accent": (72, 206, 248),
        "jersey": (44, 120, 224), "shorts": (34, 72, 148), "kneepad": (248, 252, 255), "shoe": (58, 164, 252),
    }},
    {"key": "hana", "female": True, "earrings": True, "hair_fn": build_hair_hana, "colors": {
        "skin": (255, 238, 228), "hair": (42, 46, 56), "accent": (96, 240, 204),
        "jersey": (38, 46, 58), "shorts": (30, 36, 48), "kneepad": (244, 248, 252), "shoe": (66, 226, 192),
    }},
    {"key": "ren", "female": False, "earrings": False, "hair_fn": build_hair_ren, "colors": {
        "skin": (254, 236, 224), "hair": (136, 196, 174), "accent": (52, 44, 48),
        "jersey": (250, 250, 254), "shorts": (44, 58, 88), "kneepad": (246, 248, 254), "shoe": (224, 68, 76),
    }},
    {"key": "yuki", "female": True, "earrings": True, "hair_fn": build_hair_yuki, "colors": {
        "skin": (255, 240, 234), "hair": (146, 214, 255), "accent": (246, 252, 255),
        "jersey": (96, 200, 248), "shorts": (56, 144, 214), "kneepad": (248, 253, 255), "shoe": (166, 228, 255),
    }},
    {"key": "raiden", "female": False, "earrings": False, "hair_fn": build_hair_raiden, "colors": {
        "skin": (254, 234, 220), "hair": (52, 68, 114), "accent": (255, 218, 68),
        "jersey": (44, 60, 104), "shorts": (34, 46, 84), "kneepad": (255, 224, 86), "shoe": (255, 212, 62),
    }},
    {"key": "mei", "female": True, "earrings": True, "hair_fn": build_hair_mei, "colors": {
        "skin": (255, 240, 234), "hair": (252, 172, 202), "accent": (255, 224, 236),
        "jersey": (250, 166, 196), "shorts": (238, 124, 166), "kneepad": (255, 248, 252), "shoe": (252, 152, 188),
    }},
    {"key": "jin", "female": False, "earrings": False, "hair_fn": build_hair_jin, "colors": {
        "skin": (254, 234, 220), "hair": (82, 148, 52), "accent": (240, 242, 246),
        "jersey": (36, 48, 44), "shorts": (28, 40, 36), "kneepad": (244, 252, 248), "shoe": (64, 232, 146),
    }},
    {"key": "sora", "female": False, "earrings": True, "hair_fn": build_hair_sora, "colors": {
        "skin": (255, 238, 232), "hair": (122, 116, 174), "accent": (246, 248, 255),
        "jersey": (86, 70, 158), "shorts": (64, 52, 126), "kneepad": (246, 244, 255), "shoe": (146, 124, 236),
    }},
    {"key": "kuro", "female": False, "earrings": False, "hair_fn": build_hair_kuro, "colors": {
        "skin": (254, 234, 220), "hair": (54, 36, 34), "accent": (252, 204, 68),
        "jersey": (40, 30, 36), "shorts": (164, 40, 44), "kneepad": (252, 212, 82), "shoe": (222, 64, 52),
    }},
]


def build_hero(hero_cfg: dict) -> None:
    key = hero_cfg["key"]
    out_p = os.path.join(CHAR_DIR, f"athlete_{key}.glb")
    clear_scene()
    mats = create_materials(hero_cfg["colors"])
    parts = build_body_parts(hero_cfg["female"], hero_cfg["hair_fn"], hero_cfg.get("earrings", False))
    mesh_obj = build_blender_mesh(parts, mats)
    arm_obj = build_armature()
    bind_mesh_to_armature(mesh_obj, arm_obj)
    create_badminton_animations(arm_obj)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_p,
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_nla_strips=True,
        export_skins=True,
        export_yup=True,
        export_apply=False,
    )
    print(f"  [PETIT-2.75H OK] athlete_{key}.glb ({os.path.getsize(out_p) // 1024} KB)")


def main() -> None:
    argv = sys.argv
    selected = None
    if "--" in argv:
        extra = argv[argv.index("--") + 1 :]
        if "--heroes" in extra:
            idx = extra.index("--heroes")
            selected = set(extra[idx + 1 :])
    targets = [h for h in HEROES if selected is None or h["key"] in selected]
    print(f"[BlenderPetitPlanet2.75H] Building {len(targets)} true-proportion chibi heroes...")
    for h in targets:
        build_hero(h)
    print("[BlenderPetitPlanet2.75H] All done!")


if __name__ == "__main__":
    main()
