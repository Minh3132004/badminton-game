"""Hunter-Saga Style Procedural Chibi Builder, Rig & 9-Clip Animator (Blender 5.x Headless).

Builds clean, watertight, T-pose quad/sculpted chibi meshes for all 10 heroes with:
  - Hunter-Saga proportions (~2.3 head ratio, 1.56m tall, plump readable silhouette)
  - Exact 8 material slots matching PlayerUnit._apply_chibi_materials:
      ChibiFace, ChibiSkin, ChibiHair, ChibiAccent,
      ChibiJersey, ChibiShorts, ChibiKneePad, ChibiShoe
  - Clean planar face UV (face_<hero>.png) and cylindrical jersey UV (jersey_<hero>.png)
  - 16-bone humanoid Skeleton3D with EXPLICIT per-part skin weights (ZERO weight bleed!)
  - Facing +Y in Blender -> -Z in Godot (export_yup=True) with ZERO 180deg flip hack
  - 9 baked 30fps cartoon badminton NLA animation clips:
      Idle, Run, Jump, Smash, Clear, Lunge, Serve, Victory, Defeat

Usage:
  & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python tools/blender_build_chibi_heroes.py
  & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python tools/blender_build_chibi_heroes.py -- --heroes kai yuna
"""
from __future__ import annotations

import math
import os
import sys
from typing import Dict, List, Optional, Sequence, Tuple

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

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


# ===================== PURE-MATH MESH BUILDER (GODOT COORDS -> BLENDER) =====================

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
    """Geometry container in Godot space (+X right, +Y up, -Z front) with explicit per-vertex weights."""

    def __init__(self, mat_name: str = "ChibiSkin") -> None:
        self.mat_name = mat_name
        self.pos: List[Vec3] = []
        self.uv: List[Vec2] = []
        self.faces: List[Tuple[int, ...]] = []
        self.weights: List[Dict[str, float]] = []

    def extend(self, other: "PartMesh") -> None:
        base = len(self.pos)
        self.pos.extend(other.pos)
        self.uv.extend(other.uv)
        self.faces.extend(tuple(base + i for i in f) for f in other.faces)
        self.weights.extend(dict(w) for w in other.weights)

    def translate(self, dx: float, dy: float, dz: float) -> "PartMesh":
        self.pos = [(x + dx, y + dy, z + dz) for x, y, z in self.pos]
        return self

    def scale(self, sx: float, sy: float, sz: float) -> "PartMesh":
        self.pos = [(x * sx, y * sy, z * sz) for x, y, z in self.pos]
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
        m.weights = [dict(w) for w in self.weights]
        return m

    def assign_constant_weight(self, bone_name: str) -> "PartMesh":
        self.weights = [{bone_name: 1.0} for _ in self.pos]
        return self

    def assign_weight_fn(self, fn) -> "PartMesh":
        self.weights = [fn(x, y, z) for x, y, z in self.pos]
        return self


def make_ellipsoid(rx: float, ry: float, rz: float, stacks: int = 12, slices: int = 18, mat: str = "ChibiSkin") -> PartMesh:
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
    stride = slices + 1
    for i in range(stacks):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            if i == 0:
                pm.faces.append((a, c, d))
            elif i == stacks - 1:
                pm.faces.append((a, c, b))
            else:
                pm.faces.append((a, c, d, b))
    return pm


def make_loft_y(profile: Sequence[Tuple[float, float, float, float]], slices: int = 24, mat: str = "ChibiSkin", u_offset: float = 0.0) -> PartMesh:
    """Loft closed rings along Y: each profile item is (rx, rz, y, v_uv)."""
    pm = PartMesh(mat)
    n = len(profile)
    for i, (rx, rz, y, vv) in enumerate(profile):
        for j in range(slices + 1):
            u = j / slices
            ang = (u - u_offset) * 2.0 * math.pi
            ct, st = math.cos(ang), math.sin(ang)
            pm.pos.append((rx * st, y, -rz * ct))
            pm.uv.append((u, vv))
            pm.weights.append({})
    stride = slices + 1
    for i in range(n - 1):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            pm.faces.append((a, b, d, c))
    return pm


def make_tube_x(profile: Sequence[Tuple[float, float, float]], slices: int = 16, mat: str = "ChibiSkin", sign_x: float = 1.0) -> PartMesh:
    """Loft an arm tube strictly along +X (sign_x=+1) or -X (sign_x=-1).
    Each profile item is (x_abs, ry, rz).
    """
    pm = PartMesh(mat)
    n = len(profile)
    for i, (xa, ry, rz) in enumerate(profile):
        x = xa * sign_x
        v = i / max(1, n - 1)
        for j in range(slices + 1):
            u = j / slices
            ang = u * 2.0 * math.pi
            cy, sy = math.cos(ang), math.sin(ang)
            pm.pos.append((x, ry * sy, -rz * cy))
            pm.uv.append((u, v))
            pm.weights.append({})
    stride = slices + 1
    for i in range(n - 1):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            if sign_x > 0.0:
                pm.faces.append((a, c, d, b))
            else:
                pm.faces.append((a, b, d, c))
    return pm


# ===================== HEAD, EARS & 10 ANIME HAIRSTYLES =====================

def make_chibi_head() -> PartMesh:
    """Hunter-Saga plump Nendoroid-style head with soft chubby cheeks & clean front face UV."""
    pm = PartMesh("ChibiFace")
    stacks, slices = 24, 32
    rx, ry, rz = 0.312, 0.278, 0.290
    for i in range(stacks + 1):
        v = i / stacks
        phi = (v - 0.5) * math.pi
        cp, sp = math.cos(phi), math.sin(phi)
        cheek_band = math.exp(-((sp + 0.24) / 0.32) ** 2)
        chin_taper = 1.0 - 0.14 * max(0.0, -sp - 0.52) / 0.48
        forehead_soft = 1.0 - 0.04 * max(0.0, sp - 0.35)
        for j in range(slices + 1):
            u = j / slices
            th = u * 2.0 * math.pi
            ct, st = math.cos(th), math.sin(th)
            front_mask = max(0.0, ct)
            side_mask = abs(st)
            cheek_out = 0.028 * cheek_band * (0.45 + 0.55 * side_mask) * (0.35 + 0.65 * front_mask)
            x = (rx * chin_taper * forehead_soft + cheek_out) * cp * st
            y = ry * sp
            z_raw = -(rz * chin_taper + cheek_out * 0.45) * cp * ct
            z = -0.18 + (z_raw + 0.18) * 0.88 if z_raw < -0.18 else z_raw
            pm.pos.append((x, y, z))
            if z < 0.02:
                fu = max(0.04, min(0.96, 0.5 + x / 0.53))
                fv = max(0.04, min(0.96, 0.455 - y / 0.48))
                pm.uv.append((fu, fv))
            else:
                pm.uv.append((0.02, 0.02))
            pm.weights.append({"Head": 1.0})
    stride = slices + 1
    for i in range(stacks):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            if i == 0:
                pm.faces.append((a, c, d))
            elif i == stacks - 1:
                pm.faces.append((a, c, b))
            else:
                pm.faces.append((a, c, d, b))
    return pm


def make_chibi_ears() -> PartMesh:
    ear_r = make_ellipsoid(0.056, 0.072, 0.042, stacks=10, slices=14, mat="ChibiSkin")
    ear_r.rotate_xyz(0.0, 0.24, -0.12).translate(0.302, -0.028, 0.015)
    ear_l = ear_r.mirror_x()
    out = PartMesh("ChibiSkin")
    out.extend(ear_r)
    out.extend(ear_l)
    return out.assign_constant_weight("Head")


def make_hair_strand(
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
    curve = catmull_rom(pts, segs_len)
    pm = PartMesh(mat)
    n = len(curve)
    for i, p in enumerate(curve):
        t = i / max(1, n - 1)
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

    stride = segs_ring + 1
    for i in range(n - 1):
        for j in range(segs_ring):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            pm.faces.append((a, b, d, c))
    return pm


def make_hair_cap(
    back_drop: float = -0.14,
    side_drop: float = -0.06,
    front_line: float = 0.09,
    puff: float = 1.09,
    back_flare: float = 0.0,
    stacks: int = 16,
    slices: int = 28,
) -> PartMesh:
    pm = PartMesh("ChibiHair")
    rx, ry, rz = 0.318 * puff, 0.290 * puff, 0.302 * puff
    for i in range(stacks + 1):
        v = i / stacks
        for j in range(slices + 1):
            u = j / slices
            th = u * 2.0 * math.pi
            ct, st = math.cos(th), math.sin(th)
            back_w = max(0.0, -ct)
            front_w = max(0.0, ct)
            side_w = abs(st)
            y_bot = front_line * front_w + back_drop * back_w + side_drop * side_w * (1.0 - 0.4 * front_w)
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
            pm.pos.append((x, y, z))
            pm.uv.append((u, v))
            pm.weights.append({"Head": 1.0})
    stride = slices + 1
    for i in range(stacks):
        for j in range(slices):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            if i == 0:
                pm.faces.append((a, d, c))
            else:
                pm.faces.append((a, b, d, c))
    return pm


def make_headband(y_center: float = 0.105, band_h: float = 0.072, tilt_x: float = 0.10, rx: float = 0.342, rz: float = 0.324) -> PartMesh:
    pm = PartMesh("ChibiAccent")
    segs = 36
    ring_prof = [(-0.012, -band_h * 0.5), (0.014, -band_h * 0.48), (0.016, band_h * 0.48), (-0.012, band_h * 0.5)]
    n_p = len(ring_prof)
    for i in range(segs + 1):
        u = i / segs
        th = u * 2.0 * math.pi
        ct, st = math.cos(th), math.sin(th)
        cx, cz = rx * st, -rz * ct
        cy = y_center + tilt_x * ct
        out = v_norm((st / rx, 0.0, -ct / rz))
        for j in range(n_p + 1):
            dr, dy = ring_prof[j % n_p]
            pm.pos.append((cx + out[0] * dr, cy + dy, cz + out[2] * dr))
            pm.uv.append((u, j / n_p))
            pm.weights.append({"Head": 1.0})
    stride = n_p + 1
    for i in range(segs):
        for j in range(n_p):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            pm.faces.append((a, c, d, b))

    pm.extend(make_ellipsoid(0.048, 0.042, 0.040, 8, 12, "ChibiAccent").translate(0.0, y_center - tilt_x, rz + 0.015).assign_constant_weight("Head"))
    tie_r = make_hair_strand(
        [(0.015, y_center - tilt_x, rz + 0.01), (0.09, y_center - tilt_x - 0.03, rz + 0.13), (0.16, y_center - tilt_x - 0.12, rz + 0.24)],
        w0=0.026, w_mid=0.036, w1=0.012, thick=0.012, segs_len=8, segs_ring=6, bias_out=(0.0, 0.5, 0.86), mat="ChibiAccent"
    )
    pm.extend(tie_r)
    pm.extend(tie_r.mirror_x())
    return pm


def make_scrunchie(center: Vec3, radius: float = 0.092, tube_r: float = 0.036) -> PartMesh:
    pm = PartMesh("ChibiAccent")
    segs, tsegs = 26, 10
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
            pm.pos.append((r * ca, r * sa, tube_r * ruffle * sb))
            pm.uv.append((u, v))
            pm.weights.append({"Head": 1.0})
    stride = tsegs + 1
    for i in range(segs):
        for j in range(tsegs):
            a = i * stride + j
            b = a + 1
            c = a + stride
            d = c + 1
            pm.faces.append((a, c, d, b))
    pm.rotate_xyz(-0.55, 0.26, 0.0).translate(*center)
    return pm


def make_sakura_clip(center: Vec3) -> PartMesh:
    pm = PartMesh("ChibiAccent")
    for k in range(5):
        ang = (k / 5.0) * 2.0 * math.pi + 0.15
        petal = make_ellipsoid(0.036, 0.056, 0.016, 8, 10, "ChibiAccent").translate(0.0, 0.044, 0.0).rotate_xyz(0.0, 0.0, ang)
        pm.extend(petal)
    pm.extend(make_ellipsoid(0.022, 0.022, 0.020, 6, 10, "ChibiAccent").translate(0.0, 0.0, -0.008))
    return pm.rotate_xyz(0.18, -0.78, -0.22).translate(*center).assign_constant_weight("Head")


def make_snowflake_clip(center: Vec3) -> PartMesh:
    pm = PartMesh("ChibiAccent")
    for k in range(6):
        ang = (k / 6.0) * 2.0 * math.pi
        arm = make_ellipsoid(0.015, 0.068, 0.014, 6, 8, "ChibiAccent").translate(0.0, 0.048, 0.0).rotate_xyz(0.0, 0.0, ang)
        pm.extend(arm)
        for s in (-1.0, 1.0):
            tine = make_ellipsoid(0.010, 0.028, 0.012, 5, 6, "ChibiAccent").rotate_xyz(0.0, 0.0, s * 0.72).translate(s * 0.018, 0.064, 0.0).rotate_xyz(0.0, 0.0, ang)
            pm.extend(tine)
    pm.extend(make_ellipsoid(0.026, 0.026, 0.022, 8, 10, "ChibiAccent").translate(0.0, 0.0, -0.008))
    return pm.rotate_xyz(0.15, -0.75, -0.18).translate(*center).assign_constant_weight("Head")


def make_star_clip(center: Vec3) -> PartMesh:
    pm = PartMesh("ChibiAccent")
    for k in range(4):
        ang = (k / 4.0) * 2.0 * math.pi
        pm.extend(make_ellipsoid(0.018, 0.064, 0.016, 6, 8, "ChibiAccent").translate(0.0, 0.040, 0.0).rotate_xyz(0.0, 0.0, ang))
    pm.extend(make_ellipsoid(0.026, 0.026, 0.022, 6, 8, "ChibiAccent"))
    return pm.rotate_xyz(0.22, -0.68, -0.15).translate(*center).assign_constant_weight("Head")


def add_layered_bangs(pm: PartMesh, count: int = 7, y_top: float = 0.22, y_tip: float = 0.055, z_front: float = -0.322, spread_x: float = 0.24, w_mid: float = 0.044, thick: float = 0.024, part_shift: float = 0.0) -> None:
    for k in range(count):
        u = (k / max(1, count - 1)) * 2.0 - 1.0
        bx = u * spread_x
        arch_z = z_front + 0.065 * (u * u)
        tip_x = bx + part_shift * (0.04 if bx >= 0 else -0.02) + u * 0.018
        tip_y = y_tip + 0.028 * (u * u) - (0.018 if k % 2 == 0 else 0.0)
        pts = [
            (bx * 0.55, y_top + 0.04, arch_z + 0.08),
            (bx * 0.92, (y_top + tip_y) * 0.55, arch_z - 0.012),
            (tip_x, tip_y, arch_z + 0.008),
        ]
        pm.extend(make_hair_strand(pts, w0=w_mid * 0.85, w_mid=w_mid, w1=0.004, thick=thick, segs_len=8, segs_ring=8, mat=pm.mat_name))


def add_spiky_crown(pm: PartMesh, spikes: Sequence[Tuple[Vec3, Vec3, Vec3, float, float]]) -> None:
    for p0, p1, p2, wm, th in spikes:
        pm.extend(make_hair_strand([p0, p1, p2], w0=wm * 1.32, w_mid=wm * 1.25, w1=0.005, thick=th * 1.15, segs_len=8, segs_ring=8, mat=pm.mat_name))


def build_hair_yuna() -> Tuple[PartMesh, PartMesh]:
    hair = make_hair_cap(back_drop=-0.12, side_drop=-0.04, front_line=0.09, puff=1.09)
    add_layered_bangs(hair, count=7, y_top=0.23, y_tip=0.068, z_front=-0.324, spread_x=0.22, w_mid=0.048, thick=0.026)
    for s in (-1.0, 1.0):
        hair.extend(make_hair_strand([(s * 0.25, 0.16, -0.14), (s * 0.34, -0.01, -0.11), (s * 0.29, -0.19, -0.10)], 0.042, 0.048, 0.005, 0.025, 9))
        hair.extend(make_hair_strand([(s * 0.29, 0.10, -0.02), (s * 0.36, -0.06, 0.00), (s * 0.31, -0.20, -0.01)], 0.038, 0.044, 0.005, 0.024, 9))
    tie_pos = (0.13, 0.27, 0.19)
    for p0, p1, p2, p3, wm, th in [
        ((0.13, 0.27, 0.21), (0.24, 0.38, 0.37), (0.31, 0.18, 0.51), (0.27, -0.14, 0.48), 0.086, 0.060),
        ((0.10, 0.28, 0.20), (0.18, 0.41, 0.34), (0.20, 0.24, 0.50), (0.15, -0.10, 0.52), 0.074, 0.050),
        ((0.15, 0.25, 0.21), (0.29, 0.31, 0.36), (0.37, 0.10, 0.46), (0.34, -0.16, 0.39), 0.066, 0.046),
        ((0.11, 0.23, 0.22), (0.22, 0.23, 0.38), (0.27, 0.02, 0.46), (0.22, -0.22, 0.40), 0.068, 0.048),
        ((0.08, 0.26, 0.21), (0.10, 0.33, 0.38), (0.08, 0.14, 0.48), (0.04, -0.15, 0.44), 0.058, 0.042),
    ]:
        hair.extend(make_hair_strand([p0, p1, p2, p3], wm * 0.65, wm, 0.006, th, 11, 8, bias_out=(0.2, 0.6, 0.78)))
    return hair, make_scrunchie(tie_pos, 0.098, 0.038)


def build_hair_kai() -> Tuple[PartMesh, PartMesh]:
    hair = make_hair_cap(back_drop=-0.10, side_drop=-0.02, front_line=0.11, puff=1.13)
    add_layered_bangs(hair, count=5, y_top=0.16, y_tip=0.068, z_front=-0.332, spread_x=0.20, w_mid=0.046, thick=0.024)
    add_spiky_crown(hair, [
        ((0.0, 0.26, -0.05), (0.03, 0.38, -0.09), (0.06, 0.47, -0.04), 0.062, 0.042),
        ((-0.09, 0.25, -0.08), (-0.15, 0.37, -0.12), (-0.21, 0.44, -0.08), 0.058, 0.038),
        ((0.10, 0.25, -0.06), (0.18, 0.37, -0.09), (0.25, 0.43, -0.03), 0.058, 0.038),
        ((-0.18, 0.20, -0.05), (-0.28, 0.31, -0.06), (-0.37, 0.36, -0.02), 0.054, 0.036),
        ((0.18, 0.20, -0.05), (0.29, 0.31, -0.05), (0.38, 0.35, 0.00), 0.054, 0.036),
        ((-0.24, 0.14, 0.04), (-0.35, 0.20, 0.05), (-0.42, 0.21, 0.08), 0.050, 0.034),
        ((0.24, 0.14, 0.04), (0.35, 0.20, 0.05), (0.42, 0.21, 0.08), 0.050, 0.034),
        ((0.0, 0.24, 0.12), (0.0, 0.36, 0.22), (0.0, 0.41, 0.32), 0.064, 0.042),
        ((-0.13, 0.20, 0.15), (-0.21, 0.29, 0.26), (-0.26, 0.31, 0.36), 0.056, 0.038),
        ((0.13, 0.20, 0.15), (0.21, 0.29, 0.26), (0.26, 0.31, 0.36), 0.056, 0.038),
        ((-0.18, 0.08, 0.22), (-0.26, 0.06, 0.33), (-0.31, 0.02, 0.39), 0.050, 0.034),
        ((0.18, 0.08, 0.22), (0.26, 0.06, 0.33), (0.31, 0.02, 0.39), 0.050, 0.034),
        ((0.0, 0.05, 0.25), (0.0, 0.01, 0.36), (0.0, -0.06, 0.40), 0.058, 0.036),
    ])
    return hair, make_headband(y_center=0.115, band_h=0.074, tilt_x=0.06)


def build_hair_hana() -> Tuple[PartMesh, PartMesh]:
    hair = make_hair_cap(back_drop=-0.19, side_drop=-0.16, front_line=0.08, puff=1.09, back_flare=0.12)
    add_layered_bangs(hair, count=6, y_top=0.24, y_tip=0.045, z_front=-0.324, spread_x=0.22, w_mid=0.048, thick=0.026, part_shift=0.5)
    for k in range(10):
        ang = math.pi * 0.28 + (k / 9.0) * (math.pi * 1.44)
        st, ct = math.sin(ang), math.cos(ang)
        hair.extend(make_hair_strand([(0.29 * st, 0.14, -0.29 * ct), (0.36 * st, -0.04, -0.36 * ct), (0.34 * st, -0.22, -0.34 * ct)], 0.058, 0.066, 0.008, 0.030, 9))
    accent = make_hair_strand([(-0.14, 0.24, -0.22), (-0.28, 0.07, -0.25), (-0.33, -0.10, -0.21), (-0.27, -0.21, -0.16)], 0.034, 0.046, 0.005, 0.026, 10, 8, mat="ChibiAccent")
    return hair, accent


def build_hair_ren() -> Tuple[PartMesh, PartMesh]:
    hair = make_hair_cap(back_drop=-0.11, side_drop=-0.03, front_line=0.10, puff=1.08)
    add_spiky_crown(hair, [
        ((-0.10, 0.25, -0.22), (-0.04, 0.14, -0.32), (0.04, 0.035, -0.31), 0.052, 0.028),
        ((-0.02, 0.26, -0.22), (0.08, 0.16, -0.31), (0.16, 0.06, -0.29), 0.050, 0.026),
        ((0.08, 0.24, -0.20), (0.19, 0.14, -0.28), (0.26, 0.04, -0.23), 0.046, 0.024),
        ((-0.14, 0.23, -0.20), (-0.22, 0.13, -0.27), (-0.27, 0.03, -0.21), 0.046, 0.024),
        ((-0.18, 0.18, -0.15), (-0.29, 0.07, -0.16), (-0.31, -0.06, -0.11), 0.042, 0.024),
        ((0.18, 0.18, -0.15), (0.29, 0.07, -0.16), (0.31, -0.06, -0.11), 0.042, 0.024),
        ((-0.05, 0.27, -0.04), (0.04, 0.36, -0.02), (0.14, 0.37, 0.05), 0.064, 0.036),
        ((-0.15, 0.24, -0.02), (-0.25, 0.31, 0.02), (-0.32, 0.30, 0.08), 0.056, 0.034),
        ((0.12, 0.24, 0.02), (0.24, 0.30, 0.08), (0.33, 0.26, 0.14), 0.056, 0.034),
        ((0.0, 0.22, 0.16), (0.0, 0.26, 0.29), (0.0, 0.18, 0.36), 0.066, 0.038),
        ((-0.15, 0.15, 0.18), (-0.23, 0.14, 0.29), (-0.26, 0.04, 0.33), 0.056, 0.034),
        ((0.15, 0.15, 0.18), (0.23, 0.14, 0.29), (0.26, 0.04, 0.33), 0.056, 0.034),
    ])
    accent = make_hair_strand([(0.0, 0.02, 0.26), (0.0, -0.08, 0.29), (0.0, -0.15, 0.26)], 0.08, 0.07, 0.02, 0.018, 6, mat="ChibiAccent")
    return hair, accent


def build_hair_yuki() -> Tuple[PartMesh, PartMesh]:
    hair = make_hair_cap(back_drop=-0.21, side_drop=-0.18, front_line=0.08, puff=1.12, back_flare=0.16)
    add_layered_bangs(hair, count=7, y_top=0.24, y_tip=0.048, z_front=-0.326, spread_x=0.23, w_mid=0.044, thick=0.025)
    for k in range(12):
        ang = math.pi * 0.27 + (k / 11.0) * (math.pi * 1.46)
        st, ct = math.sin(ang), math.cos(ang)
        wave = 0.025 if k % 2 == 0 else -0.015
        hair.extend(make_hair_strand([(0.30 * st, 0.14, -0.30 * ct), ((0.37 + wave) * st, -0.04, -(0.37 + wave) * ct), ((0.39 + wave) * st, -0.23, -(0.39 + wave) * ct)], 0.056, 0.066, 0.010, 0.032, 10))
    hair.extend(make_hair_strand([(-0.24, 0.18, -0.15), (-0.36, 0.12, -0.13), (-0.43, 0.07, -0.10)], 0.032, 0.030, 0.004, 0.018, 7))
    return hair, make_snowflake_clip((0.26, 0.15, -0.22))


def build_hair_raiden() -> Tuple[PartMesh, PartMesh]:
    hair = make_hair_cap(back_drop=-0.10, side_drop=-0.02, front_line=0.11, puff=1.13)
    add_layered_bangs(hair, count=5, y_top=0.16, y_tip=0.068, z_front=-0.332, spread_x=0.21, w_mid=0.046, thick=0.024)
    add_spiky_crown(hair, [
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
    ])
    accent = make_headband(y_center=0.112, band_h=0.076, tilt_x=0.05)
    add_spiky_crown(accent, [
        ((0.04, 0.40, -0.08), (0.07, 0.47, -0.04), (0.10, 0.54, 0.00), 0.034, 0.024),
        ((-0.18, 0.38, -0.09), (-0.24, 0.44, -0.05), (-0.30, 0.50, -0.02), 0.032, 0.022),
        ((0.20, 0.38, -0.06), (0.27, 0.44, -0.01), (0.34, 0.49, 0.03), 0.032, 0.022),
    ])
    return hair, accent


def build_hair_mei() -> Tuple[PartMesh, PartMesh]:
    hair = make_hair_cap(back_drop=-0.20, side_drop=-0.18, front_line=0.078, puff=1.11, back_flare=0.05)
    add_layered_bangs(hair, count=8, y_top=0.24, y_tip=0.048, z_front=-0.324, spread_x=0.23, w_mid=0.042, thick=0.025)
    for k in range(12):
        ang = math.pi * 0.27 + (k / 11.0) * (math.pi * 1.46)
        st, ct = math.sin(ang), math.cos(ang)
        hair.extend(make_hair_strand([(0.30 * st, 0.14, -0.30 * ct), (0.37 * st, -0.04, -0.37 * ct), (0.32 * st, -0.22, -0.32 * ct)], 0.058, 0.068, 0.010, 0.032, 10))
    return hair, make_sakura_clip((0.26, 0.15, -0.22))


def build_hair_jin() -> Tuple[PartMesh, PartMesh]:
    hair = make_hair_cap(back_drop=-0.10, side_drop=-0.02, front_line=0.105, puff=1.13)
    add_layered_bangs(hair, count=6, y_top=0.16, y_tip=0.065, z_front=-0.332, spread_x=0.22, w_mid=0.044, thick=0.024)
    add_spiky_crown(hair, [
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
    ])
    return hair, make_headband(y_center=0.112, band_h=0.074, tilt_x=0.05)


def build_hair_sora() -> Tuple[PartMesh, PartMesh]:
    hair = make_hair_cap(back_drop=-0.14, side_drop=-0.06, front_line=0.085, puff=1.10)
    add_layered_bangs(hair, count=8, y_top=0.24, y_tip=0.045, z_front=-0.324, spread_x=0.23, w_mid=0.042, thick=0.024, part_shift=0.35)
    for k in range(10):
        ang = math.pi * 0.28 + (k / 9.0) * (math.pi * 1.44)
        st, ct = math.sin(ang), math.cos(ang)
        hair.extend(make_hair_strand([(0.30 * st, 0.15, -0.30 * ct), (0.36 * st, 0.02, -0.36 * ct), (0.34 * st, -0.14, -0.34 * ct)], 0.052, 0.058, 0.008, 0.028, 8))
    add_spiky_crown(hair, [
        ((0.02, 0.28, -0.02), (0.08, 0.38, -0.01), (0.17, 0.40, 0.02), 0.038, 0.024),
        ((-0.10, 0.26, -0.04), (-0.19, 0.34, -0.04), (-0.27, 0.33, 0.00), 0.054, 0.032),
        ((0.12, 0.25, -0.02), (0.22, 0.32, 0.01), (0.30, 0.30, 0.06), 0.052, 0.032),
    ])
    return hair, make_star_clip((0.25, 0.16, -0.22))


def build_hair_kuro() -> Tuple[PartMesh, PartMesh]:
    hair = make_hair_cap(back_drop=-0.11, side_drop=-0.02, front_line=0.11, puff=1.13)
    add_layered_bangs(hair, count=6, y_top=0.16, y_tip=0.066, z_front=-0.332, spread_x=0.22, w_mid=0.046, thick=0.024)
    add_spiky_crown(hair, [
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
    ])
    accent = make_headband(y_center=0.115, band_h=0.078, tilt_x=0.05)
    add_spiky_crown(accent, [
        ((0.02, 0.43, -0.06), (0.04, 0.50, -0.02), (0.06, 0.57, 0.01), 0.034, 0.024),
        ((-0.17, 0.41, -0.08), (-0.22, 0.48, -0.04), (-0.27, 0.54, -0.01), 0.030, 0.022),
        ((0.19, 0.41, -0.06), (0.25, 0.47, -0.01), (0.31, 0.53, 0.02), 0.030, 0.022),
    ])
    return hair, accent


# ===================== HUNTER-SAGA T-POSE BODY BUILDERS =====================

def build_body_parts(female: bool, hair_fn) -> List[PartMesh]:
    """Assemble full Hunter-Saga T-pose chibi body (feet at Y=0, head center at Y=1.04,
    total height ~1.56m) with explicit, bleed-free bone weights for all 16 bones.
    """
    parts: List[PartMesh] = []

    # 1. Head + Ears + Hair + Hair Accent (centered at Y = 1.04)
    head_y = 1.04
    parts.append(make_chibi_head().translate(0.0, head_y, 0.0))
    parts.append(make_chibi_ears().translate(0.0, head_y, 0.0))
    hair, accent = hair_fn()
    parts.append(hair.translate(0.0, head_y, 0.0))
    parts.append(accent.translate(0.0, head_y, 0.0))

    # 2. Neck (connects Chest to Head cleanly, zero gap on tilt)
    neck = make_loft_y([
        (0.072, 0.068, 0.72, 0.0),
        (0.066, 0.062, 0.78, 0.5),
        (0.068, 0.064, 0.85, 1.0),
    ], slices=16, mat="ChibiSkin")
    neck.assign_weight_fn(lambda x, y, z: {
        "Chest": 1.0 - smoothstep(0.75, 0.82, y),
        "Head": smoothstep(0.75, 0.82, y),
    })
    parts.append(neck)

    # 3. Athletic Chibi Torso (Y = 0.37 .. 0.77, cylindrical UV matching jersey_*.png)
    rx_s = 0.94 if female else 1.0
    torso_prof = [
        (0.002, 0.002, 0.368, 0.97),
        (0.168 * rx_s, 0.138 * rx_s, 0.385, 0.92),
        (0.164 * rx_s, 0.136 * rx_s, 0.475, 0.72),
        (0.178 * rx_s, 0.146 * rx_s, 0.585, 0.48),
        (0.184 * rx_s, 0.144 * rx_s, 0.685, 0.26),
        (0.142 * rx_s, 0.112 * rx_s, 0.745, 0.14),
        (0.076, 0.070, 0.770, 0.10),
        (0.002, 0.002, 0.773, 0.08),
    ]
    torso = make_loft_y(torso_prof, slices=28, mat="ChibiJersey", u_offset=0.25)
    torso.assign_weight_fn(lambda x, y, z: {
        "Pelvis": 1.0 - smoothstep(0.45, 0.56, y),
        "Chest": smoothstep(0.45, 0.56, y),
    })
    parts.append(torso)

    # 4. Shorts (Male: waist + dual leg cuffs) or Pleated Badminton Skirt (Female)
    if female:
        skirt = PartMesh("ChibiShorts")
        slices = 32
        prof = [
            (0.002, 0.002, 0.268, 0.0),
            (0.228, 0.194, 0.272, 1.0),
            (0.214, 0.180, 0.325, 0.72),
            (0.186, 0.154, 0.388, 0.32),
            (0.174, 0.144, 0.438, 0.0),
            (0.002, 0.002, 0.442, 0.0),
        ]
        for i, (rx, rz, y, pw) in enumerate(prof):
            for j in range(slices + 1):
                u = j / slices
                ang = u * 2.0 * math.pi
                ct, st = math.cos(ang), math.sin(ang)
                pl = 1.0 + 0.055 * pw * math.sin(ang * 12.0)
                x, z = rx * pl * st, -rz * pl * ct
                skirt.pos.append((x, y, z))
                skirt.uv.append((u, i / max(1, len(prof) - 1)))
                # Pelvis core + gentle thigh follow at lower hem
                hem = 1.0 - smoothstep(0.27, 0.37, y)
                w_th = 0.28 * hem
                if x < -0.02:
                    skirt.weights.append({"Pelvis": 1.0 - w_th, "LeftThigh": w_th})
                elif x > 0.02:
                    skirt.weights.append({"Pelvis": 1.0 - w_th, "RightThigh": w_th})
                else:
                    skirt.weights.append({"Pelvis": 1.0})
        stride = slices + 1
        for i in range(len(prof) - 1):
            for j in range(slices):
                a = i * stride + j
                skirt.faces.append((a, a + 1, a + stride + 1, a + stride))
        parts.append(skirt)
    else:
        # Sporty waist band + dual separated short cuffs (zero crotch pinch!)
        waist = make_loft_y([
            (0.002, 0.002, 0.325, 0.0),
            (0.186, 0.152, 0.332, 0.25),
            (0.190, 0.156, 0.385, 0.65),
            (0.180, 0.148, 0.442, 1.0),
            (0.002, 0.002, 0.445, 1.0),
        ], slices=24, mat="ChibiShorts").assign_constant_weight("Pelvis")
        parts.append(waist)
        for sx, th_bone in [(-1.0, "LeftThigh"), (1.0, "RightThigh")]:
            cuff = make_loft_y([
                (0.002, 0.002, 0.252, 0.0),
                (0.094, 0.096, 0.256, 0.15),
                (0.096, 0.098, 0.315, 0.55),
                (0.092, 0.094, 0.372, 1.0),
            ], slices=18, mat="ChibiShorts").translate(sx * 0.098, 0.0, 0.0)
            cuff.assign_weight_fn(lambda x, y, z, b=th_bone: {
                "Pelvis": smoothstep(0.31, 0.37, y),
                b: 1.0 - smoothstep(0.31, 0.37, y),
            })
            parts.append(cuff)

    # 5. T-Pose Arms (Y = 0.67, extending strictly along ±X -> ZERO torso/shorts bleed!)
    arm_y = 0.67
    for sx, side in [(-1.0, "Left"), (1.0, "Right")]:
        b_up = f"{side}UpperArm"
        b_fo = f"{side}Forearm"
        b_ha = f"{side}Hand"

        # Sporty jersey sleeve cap (|X| = 0.140 .. 0.235)
        sleeve = make_tube_x([
            (0.135, 0.070, 0.070),
            (0.165, 0.072, 0.072),
            (0.205, 0.068, 0.068),
            (0.232, 0.064, 0.064),
            (0.236, 0.054, 0.054),
        ], slices=16, mat="ChibiJersey", sign_x=sx).translate(0.0, arm_y, 0.0)
        sleeve.assign_weight_fn(lambda x, y, z, bu=b_up: {
            "Chest": 1.0 - smoothstep(0.145, 0.195, abs(x)),
            bu: smoothstep(0.145, 0.195, abs(x)),
        })
        parts.append(sleeve)

        # Smooth quad arm tube (UpperArm + Elbow loops + Forearm: |X| = 0.205 .. 0.455)
        arm_tube = make_tube_x([
            (0.205, 0.056, 0.056),
            (0.250, 0.054, 0.054),
            (0.292, 0.052, 0.052),
            (0.310, 0.051, 0.051),  # elbow center
            (0.328, 0.050, 0.050),
            (0.375, 0.048, 0.048),
            (0.422, 0.045, 0.045),
            (0.452, 0.044, 0.044),  # wrist
        ], slices=16, mat="ChibiSkin", sign_x=sx).translate(0.0, arm_y, 0.0)

        def arm_w(x: float, y: float, z: float, bu=b_up, bf=b_fo, bh=b_ha) -> Dict[str, float]:
            ax = abs(x)
            t_elb = smoothstep(0.288, 0.332, ax)
            t_wri = smoothstep(0.436, 0.460, ax)
            w_u = (1.0 - t_elb)
            w_f = t_elb * (1.0 - t_wri)
            w_h = t_wri
            return {bu: w_u, bf: w_f, bh: w_h}

        arm_tube.assign_weight_fn(arm_w)
        parts.append(arm_tube)

        # Sporty wristband (ChibiAccent) at wrist
        band = make_tube_x([
            (0.408, 0.046, 0.046),
            (0.412, 0.052, 0.052),
            (0.444, 0.051, 0.051),
            (0.448, 0.045, 0.045),
        ], slices=16, mat="ChibiAccent", sign_x=sx).translate(0.0, arm_y, 0.0)
        band.assign_weight_fn(lambda x, y, z, bf=b_fo, bh=b_ha: {
            bf: 1.0 - smoothstep(0.435, 0.455, abs(x)),
            bh: smoothstep(0.435, 0.455, abs(x)),
        })
        parts.append(band)

        # Plump chibi clenched fist + thumb (centered at |X| = 0.492 -> RightHand socket sits right inside!)
        fist = make_ellipsoid(0.056, 0.052, 0.056, stacks=10, slices=14, mat="ChibiSkin")
        thumb = make_ellipsoid(0.026, 0.024, 0.032, stacks=7, slices=10, mat="ChibiSkin").translate(-sx * 0.014, 0.026, -0.040)
        fist.extend(thumb)
        fist.translate(sx * 0.492, arm_y, 0.0).assign_constant_weight(b_ha)
        parts.append(fist)

    # 6. Legs, Athletic Socks/KneePads & Chunky Hunter-Saga Sneakers (X = ±0.098, Y = 0.00 .. 0.36)
    for sx, side in [(-1.0, "Left"), (1.0, "Right")]:
        b_th = f"{side}Thigh"
        b_sh = f"{side}Shin"
        b_ft = f"{side}Foot"
        lx = sx * 0.098

        leg = make_loft_y([
            (0.050, 0.050, 0.085, 0.0),
            (0.054, 0.054, 0.130, 0.20),
            (0.059, 0.059, 0.180, 0.40),
            (0.062, 0.062, 0.200, 0.50),  # knee center
            (0.065, 0.065, 0.225, 0.60),
            (0.069, 0.069, 0.295, 0.82),
            (0.070, 0.070, 0.355, 1.0),
        ], slices=16, mat="ChibiSkin").translate(lx, 0.0, 0.0)

        def leg_w(x: float, y: float, z: float, bt=b_th, bs=b_sh, bf=b_ft) -> Dict[str, float]:
            t_knee = smoothstep(0.178, 0.222, y)
            t_ank = smoothstep(0.075, 0.105, y)
            w_t = t_knee
            w_s = (1.0 - t_knee) * t_ank
            w_f = (1.0 - t_ank)
            return {bt: w_t, bs: w_s, bf: w_f}

        leg.assign_weight_fn(leg_w)
        parts.append(leg)

        # Athletic sock cuff (ChibiKneePad) at ankle/lower shin
        sock = make_loft_y([
            (0.054, 0.054, 0.082, 0.0),
            (0.062, 0.062, 0.092, 0.2),
            (0.064, 0.064, 0.145, 0.85),
            (0.057, 0.057, 0.152, 1.0),
        ], slices=16, mat="ChibiKneePad").translate(lx, 0.0, 0.0)
        sock.assign_weight_fn(lambda x, y, z, bs=b_sh, bf=b_ft: {
            bs: smoothstep(0.080, 0.105, y),
            bf: 1.0 - smoothstep(0.080, 0.105, y),
        })
        parts.append(sock)

        # Chunky rounded anime badminton sneaker (sole resting at Y = 0.00, toe pointing -Z)
        shoe = make_ellipsoid(0.076, 0.054, 0.114, stacks=12, slices=18, mat="ChibiShoe")
        new_pos: List[Vec3] = []
        for x, y, z in shoe.pos:
            if y < -0.032:
                y = -0.032 + (y + 0.032) * 0.22
            if z < -0.02:
                x *= 1.08
                y += 0.008 * max(0.0, -z / 0.114)
            new_pos.append((x + lx, y + 0.044, z - 0.026))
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
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf is not None:
            bsdf.inputs["Base Color"].default_value = rgb_to_lin(col_map[name])
            bsdf.inputs["Metallic"].default_value = 0.0
            bsdf.inputs["Roughness"].default_value = 0.85
        mats[name] = mat
    return mats


def build_blender_mesh(parts: List[PartMesh], mats: Dict[str, bpy.types.Material]) -> bpy.types.Object:
    """Convert all PartMesh objects into a single clean, smooth-shaded, multi-material Blender mesh
    oriented facing +Y (so glTF export_yup=True faces -Z Godot forward) with explicit vertex groups.
    """
    mesh = bpy.data.meshes.new("ChibiBodyMesh")
    obj = bpy.data.objects.new("ChibiBody", mesh)
    bpy.context.collection.objects.link(obj)

    mat_idx_map: Dict[str, int] = {}
    for mname in MAT_ORDER:
        mat_idx_map[mname] = len(obj.data.materials)
        obj.data.materials.append(mats[mname])

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    all_weights: List[Dict[str, float]] = []

    for part in parts:
        mi = mat_idx_map[part.mat_name]
        bm_verts = []
        for (gx, gy, gz), w in zip(part.pos, part.weights):
            # Godot (gx, gy, gz) -> Blender (bx=gx, by=-gz, bz=gy)
            v = bm.verts.new((gx, -gz, gy))
            bm_verts.append(v)
            all_weights.append(w)

        for f_idx in part.faces:
            fverts = [bm_verts[i] for i in f_idx]
            # Deduplicate degenerate pole verts
            uniq = []
            for fv in fverts:
                if fv not in uniq:
                    uniq.append(fv)
            if len(uniq) < 3:
                continue
            try:
                face = bm.faces.new(uniq)
                face.material_index = mi
                face.smooth = True
                # Map UVs (flip V because glTF exporter flips Blender V -> 1-V)
                idx_lookup = {bm_verts[i]: part.uv[i] for i in f_idx}
                for loop in face.loops:
                    u, v_gltf = idx_lookup[loop.vert]
                    loop[uv_layer].uv = (u, 1.0 - v_gltf)
            except ValueError:
                pass

    bm.verts.index_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    # Assign explicit bleed-free vertex weights!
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
    """16-bone T-pose Hunter-Saga armature (Blender Z-up, +Y front, +X right)."""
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

    # Spine (Z-up)
    add_bone("Root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.18))
    add_bone("Pelvis", (0.0, 0.0, 0.36), (0.0, 0.0, 0.51), "Root")
    add_bone("Chest", (0.0, 0.0, 0.51), (0.0, 0.0, 0.76), "Pelvis", True)
    add_bone("Head", (0.0, 0.0, 0.78), (0.0, 0.0, 1.32), "Chest")

    # T-pose Left Arm (-X)
    add_bone("LeftUpperArm", (-0.155, 0.0, 0.67), (-0.310, 0.0, 0.67), "Chest")
    add_bone("LeftForearm", (-0.310, 0.0, 0.67), (-0.450, 0.0, 0.67), "LeftUpperArm", True)
    add_bone("LeftHand", (-0.450, 0.0, 0.67), (-0.525, 0.0, 0.67), "LeftForearm", True)

    # T-pose Right Arm (+X) -> RightHand sits dead-center inside clenched fist (0.492)!
    add_bone("RightUpperArm", (0.155, 0.0, 0.67), (0.310, 0.0, 0.67), "Chest")
    add_bone("RightForearm", (0.310, 0.0, 0.67), (0.450, 0.0, 0.67), "RightUpperArm", True)
    add_bone("RightHand", (0.450, 0.0, 0.67), (0.525, 0.0, 0.67), "RightForearm", True)

    # Legs (Z-down)
    add_bone("LeftThigh", (-0.098, 0.0, 0.355), (-0.098, 0.0, 0.200), "Pelvis")
    add_bone("LeftShin", (-0.098, 0.0, 0.200), (-0.098, 0.0, 0.082), "LeftThigh", True)
    add_bone("LeftFoot", (-0.098, 0.0, 0.082), (-0.098, 0.115, 0.030), "LeftShin", True)

    add_bone("RightThigh", (0.098, 0.0, 0.355), (0.098, 0.0, 0.200), "Pelvis")
    add_bone("RightShin", (0.098, 0.0, 0.200), (0.098, 0.0, 0.082), "RightThigh", True)
    add_bone("RightFoot", (0.098, 0.0, 0.082), (0.098, 0.115, 0.030), "RightShin", True)

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def bind_mesh_to_armature(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object) -> None:
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj


def _char_rot_to_bone_quat(arm_obj: bpy.types.Object, bname: str, char_euler_deg: Tuple[float, float, float]):
    """Convert a character-space Euler (X=right, Y=forward, Z=up) into bone-local basis quaternion
    by conjugating with the bone's rest orientation: R_basis = R_rest^T @ R_char @ R_rest.
    """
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
        # Pelvis rest +Y points world +Z, so character-space Z bounce maps to Pelvis local Y!
        rest_inv = arm_obj.data.bones["Pelvis"].matrix_local.to_3x3().transposed()
        pb["Pelvis"].location = rest_inv @ Vector(pelvis_loc)
        pb["Pelvis"].keyframe_insert(data_path="location", frame=frame)

    for bname, deg_xyz in poses.items():
        if bname in pb:
            pb[bname].rotation_quaternion = _char_rot_to_bone_quat(arm_obj, bname, deg_xyz)

    for b in pb:
        b.keyframe_insert(data_path="rotation_quaternion", frame=frame)


def create_badminton_animations(arm_obj: bpy.types.Object) -> None:
    """Create 9 crisp Hunter-Saga cartoon badminton NLA clips in character space:
      +X = Right, +Y = Forward (facing net), +Z = Up.
      - Pelvis/Chest/Head: -X leans forward, +Z turns left, -Z turns right.
      - RightArm (T-pose +X): +Y lowers down, -Y raises overhead, +Z swings forward, -Z pulls back.
      - LeftArm  (T-pose -X): -Y lowers down, +Y raises overhead, -Z swings forward, +Z pulls back.
      - Thigh/Shin (down -Z): +X lifts forward, -X bends knee / swings back.
    """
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

    # Athletic Hunter-Saga ready stance (arms naturally down & forward, knees springy!)
    ready = {
        "Pelvis": (-6, 0, 0),
        "Chest": (-8, 0, 6),
        "Head": (8, 0, -6),
        "RightUpperArm": (0, 44, 34),
        "RightForearm": (0, -28, 42),
        "RightHand": (0, -10, 8),
        "LeftUpperArm": (0, -52, -26),
        "LeftForearm": (0, 22, -32),
        "LeftThigh": (16, 0, 4),
        "LeftShin": (-28, 0, 0),
        "LeftFoot": (12, 0, 0),
        "RightThigh": (14, 0, -4),
        "RightShin": (-26, 0, 0),
        "RightFoot": (12, 0, 0),
    }

    # 1. Idle (30 frames = bouncy chibi split-step ready)
    idle_down = dict(ready)
    idle_down.update({
        "Chest": (-12, 0, 6),
        "Head": (10, 0, -4),
        "RightUpperArm": (0, 48, 38),
        "RightForearm": (0, -34, 46),
        "LeftUpperArm": (0, -56, -28),
        "LeftThigh": (26, 0, 5),
        "LeftShin": (-44, 0, 0),
        "LeftFoot": (18, 0, 0),
        "RightThigh": (24, 0, -5),
        "RightShin": (-42, 0, 0),
        "RightFoot": (18, 0, 0),
    })
    build_action("Idle", [
        (0, (0, 0, 0.0), ready),
        (15, (0, 0, -0.045), idle_down),
        (30, (0, 0, 0.0), ready),
    ])

    # 2. Run (20 frames = energetic chibi sprint)
    run_l = {
        "Pelvis": (-12, 4, -8),
        "Chest": (-14, -5, 12),
        "Head": (12, 0, -4),
        "LeftThigh": (52, 0, 3),
        "LeftShin": (-72, 0, 0),
        "RightThigh": (-38, 0, -3),
        "RightShin": (-26, 0, 0),
        "LeftUpperArm": (0, -48, 34),
        "LeftForearm": (0, 20, -46),
        "RightUpperArm": (0, 40, 44),
        "RightForearm": (0, -28, 48),
    }
    run_mid = {
        "Pelvis": (-14, 0, 0),
        "Chest": (-14, 0, 0),
        "Head": (12, 0, 0),
        "LeftThigh": (16, 0, 3),
        "LeftShin": (-40, 0, 0),
        "RightThigh": (16, 0, -3),
        "RightShin": (-40, 0, 0),
        "LeftUpperArm": (0, -52, -16),
        "LeftForearm": (0, 20, -36),
        "RightUpperArm": (0, 44, 38),
        "RightForearm": (0, -26, 44),
    }
    run_r = {
        "Pelvis": (-12, -4, 8),
        "Chest": (-14, 5, -12),
        "Head": (12, 0, 4),
        "LeftThigh": (-38, 0, 3),
        "LeftShin": (-26, 0, 0),
        "RightThigh": (52, 0, -3),
        "RightShin": (-72, 0, 0),
        "LeftUpperArm": (0, -44, -46),
        "LeftForearm": (0, 22, -44),
        "RightUpperArm": (0, 48, 22),
        "RightForearm": (0, -24, 38),
    }
    build_action("Run", [
        (0, (0, 0, 0.03), run_l),
        (5, (0, 0, -0.04), run_mid),
        (10, (0, 0, 0.03), run_r),
        (15, (0, 0, -0.04), run_mid),
        (20, (0, 0, 0.03), run_l),
    ])

    # 3. Jump (airborne V-tuck jump-smash coil)
    jump_pose = {
        "Pelvis": (10, 0, -16),
        "Chest": (14, -4, -22),
        "Head": (-8, 0, 20),
        "RightUpperArm": (0, -58, -18),
        "RightForearm": (0, -42, 24),
        "LeftUpperArm": (0, 36, -34),
        "LeftForearm": (0, 18, -22),
        "LeftThigh": (50, 0, 6),
        "LeftShin": (-82, 0, 0),
        "RightThigh": (28, 0, -6),
        "RightShin": (-68, 0, 0),
    }
    build_action("Jump", [
        (0, (0, 0, 0.0), jump_pose),
        (15, (0, 0, 0.04), jump_pose),
    ])

    # 4. Smash (explosive overhead whip)
    smash_coil = {
        "Pelvis": (10, -4, -22),
        "Chest": (18, -6, -36),
        "Head": (-10, 0, 32),
        "RightUpperArm": (0, -66, -24),
        "RightForearm": (0, -52, 22),
        "RightHand": (0, -24, 0),
        "LeftUpperArm": (0, 44, -36),
        "LeftForearm": (0, 16, -20),
        "LeftThigh": (46, 0, 6),
        "LeftShin": (-74, 0, 0),
        "RightThigh": (-22, 0, -6),
        "RightShin": (-48, 0, 0),
    }
    smash_hit = {
        "Pelvis": (-10, 4, 20),
        "Chest": (-18, 6, 36),
        "Head": (10, 0, -22),
        "RightUpperArm": (0, -28, 56),
        "RightForearm": (0, -8, 16),
        "RightHand": (0, 28, 18),
        "LeftUpperArm": (0, -48, 34),
        "LeftForearm": (0, 22, -38),
        "LeftThigh": (-26, 0, 6),
        "LeftShin": (-36, 0, 0),
        "RightThigh": (46, 0, -6),
        "RightShin": (-68, 0, 0),
    }
    smash_follow = {
        "Pelvis": (-14, 4, 26),
        "Chest": (-22, 6, 44),
        "Head": (12, 0, -28),
        "RightUpperArm": (0, 38, 72),
        "RightForearm": (0, 16, 44),
        "RightHand": (0, 32, 22),
        "LeftUpperArm": (0, -52, 42),
        "LeftForearm": (0, 24, -40),
        "LeftThigh": (16, 0, 5),
        "LeftShin": (-28, 0, 0),
        "RightThigh": (18, 0, -5),
        "RightShin": (-30, 0, 0),
    }
    build_action("Smash", [
        (0, (0, 0, 0.0), smash_coil),
        (5, (0, 0, 0.0), smash_hit),
        (11, (0, 0, -0.05), smash_follow),
        (20, (0, 0, 0.0), ready),
    ])

    # 5. Clear (crisp overhead clear / drive)
    clear_coil = dict(smash_coil)
    clear_coil.update({"RightUpperArm": (0, -52, -16), "Chest": (12, -4, -28)})
    build_action("Clear", [
        (0, (0, 0, 0.0), clear_coil),
        (5, (0, 0, 0.0), smash_hit),
        (11, (0, 0, -0.03), smash_follow),
        (18, (0, 0, 0.0), ready),
    ])

    # 6. Lunge (deep split-lunge scoop)
    lunge_pose = {
        "Pelvis": (-18, 0, 14),
        "Chest": (-24, 4, 22),
        "Head": (18, 0, -14),
        "RightUpperArm": (0, 24, 66),
        "RightForearm": (0, -10, 18),
        "RightHand": (0, 24, 14),
        "LeftUpperArm": (0, -34, 48),
        "LeftForearm": (0, 18, -22),
        "LeftThigh": (60, 0, 6),
        "LeftShin": (-76, 0, 0),
        "RightThigh": (-48, 0, -6),
        "RightShin": (-36, 0, 0),
    }
    build_action("Lunge", [
        (0, (0, 0, -0.04), ready),
        (5, (0, 0, -0.14), lunge_pose),
        (12, (0, 0, -0.10), lunge_pose),
        (20, (0, 0, 0.0), ready),
    ])

    # 7. Serve (underhand badminton serve toss)
    serve_back = {
        "Pelvis": (-8, 0, -16),
        "Chest": (-10, 0, -24),
        "Head": (8, 0, 18),
        "LeftUpperArm": (0, -26, -54),
        "LeftForearm": (0, 16, -24),
        "RightUpperArm": (0, 52, -32),
        "RightForearm": (0, -16, 22),
        "LeftThigh": (24, 0, 5),
        "LeftShin": (-36, 0, 0),
        "RightThigh": (-14, 0, -5),
        "RightShin": (-24, 0, 0),
    }
    serve_fwd = {
        "Pelvis": (-8, 0, 14),
        "Chest": (-10, 0, 22),
        "Head": (8, 0, -14),
        "LeftUpperArm": (0, -10, -66),
        "LeftForearm": (0, 14, -20),
        "RightUpperArm": (0, 24, 58),
        "RightForearm": (0, -20, 30),
        "LeftThigh": (24, 0, 5),
        "LeftShin": (-36, 0, 0),
        "RightThigh": (-14, 0, -5),
        "RightShin": (-24, 0, 0),
    }
    build_action("Serve", [
        (0, (0, 0, -0.03), serve_back),
        (7, (0, 0, -0.02), serve_fwd),
        (15, (0, 0, 0.0), ready),
    ])

    # 8. Victory (joyful jump + double fist pump!)
    vic_up = {
        "Pelvis": (6, 0, 0),
        "Chest": (10, 4, 8),
        "Head": (8, 6, -4),
        "RightUpperArm": (0, -64, 18),
        "RightForearm": (0, -26, 28),
        "LeftUpperArm": (0, 62, -18),
        "LeftForearm": (0, 26, -28),
        "LeftThigh": (34, 0, 6),
        "LeftShin": (-64, 0, 0),
        "RightThigh": (28, 0, -6),
        "RightShin": (-56, 0, 0),
    }
    build_action("Victory", [
        (0, (0, 0, -0.04), ready),
        (8, (0, 0, 0.14), vic_up),
        (16, (0, 0, -0.04), ready),
        (24, (0, 0, 0.14), vic_up),
        (32, (0, 0, -0.04), ready),
    ])

    # 9. Defeat (cute slumped head-shake)
    def_l = {
        "Pelvis": (-10, 0, 0),
        "Chest": (-20, 0, 0),
        "Head": (-18, 0, -16),
        "RightUpperArm": (0, 62, 16),
        "RightForearm": (0, -10, 14),
        "LeftUpperArm": (0, -62, -16),
        "LeftForearm": (0, 10, -14),
    }
    def_r = dict(def_l)
    def_r["Head"] = (-18, 0, 16)
    build_action("Defeat", [
        (0, (0, 0, -0.05), def_l),
        (12, (0, 0, -0.05), def_r),
        (24, (0, 0, -0.05), def_l),
    ])

    bpy.ops.object.mode_set(mode="OBJECT")


# ===================== 10 HERO PRESETS =====================

HEROES = [
    {"key": "yuna", "female": True, "hair_fn": build_hair_yuna, "colors": {
        "skin": (254, 229, 210), "hair": (126, 74, 46), "accent": (248, 206, 74),
        "jersey": (232, 68, 62), "shorts": (214, 52, 52), "kneepad": (248, 246, 242), "shoe": (242, 86, 68),
    }},
    {"key": "kai", "female": False, "hair_fn": build_hair_kai, "colors": {
        "skin": (250, 224, 202), "hair": (46, 54, 70), "accent": (58, 198, 238),
        "jersey": (34, 108, 214), "shorts": (26, 62, 138), "kneepad": (244, 248, 255), "shoe": (44, 152, 246),
    }},
    {"key": "hana", "female": True, "hair_fn": build_hair_hana, "colors": {
        "skin": (252, 230, 214), "hair": (34, 38, 46), "accent": (88, 234, 198),
        "jersey": (28, 34, 44), "shorts": (24, 28, 38), "kneepad": (42, 52, 66), "shoe": (52, 218, 182),
    }},
    {"key": "ren", "female": False, "hair_fn": build_hair_ren, "colors": {
        "skin": (250, 226, 208), "hair": (220, 226, 236), "accent": (152, 162, 182),
        "jersey": (248, 248, 252), "shorts": (36, 48, 76), "kneepad": (236, 240, 248), "shoe": (214, 58, 66),
    }},
    {"key": "yuki", "female": True, "hair_fn": build_hair_yuki, "colors": {
        "skin": (254, 234, 224), "hair": (152, 214, 252), "accent": (228, 248, 255),
        "jersey": (86, 194, 242), "shorts": (46, 134, 206), "kneepad": (240, 250, 255), "shoe": (182, 234, 255),
    }},
    {"key": "raiden", "female": False, "hair_fn": build_hair_raiden, "colors": {
        "skin": (250, 224, 202), "hair": (44, 60, 102), "accent": (255, 214, 56),
        "jersey": (34, 48, 88), "shorts": (26, 38, 72), "kneepad": (255, 216, 62), "shoe": (255, 208, 48),
    }},
    {"key": "mei", "female": True, "hair_fn": build_hair_mei, "colors": {
        "skin": (255, 236, 228), "hair": (248, 164, 194), "accent": (255, 206, 224),
        "jersey": (246, 156, 186), "shorts": (236, 118, 158), "kneepad": (255, 244, 248), "shoe": (250, 142, 178),
    }},
    {"key": "jin", "female": False, "hair_fn": build_hair_jin, "colors": {
        "skin": (248, 222, 202), "hair": (32, 54, 44), "accent": (84, 242, 162),
        "jersey": (28, 38, 36), "shorts": (22, 32, 30), "kneepad": (64, 232, 146), "shoe": (52, 224, 136),
    }},
    {"key": "sora", "female": False, "hair_fn": build_hair_sora, "colors": {
        "skin": (252, 232, 224), "hair": (208, 202, 234), "accent": (252, 212, 92),
        "jersey": (74, 58, 146), "shorts": (54, 42, 114), "kneepad": (232, 226, 252), "shoe": (132, 108, 226),
    }},
    {"key": "kuro", "female": False, "hair_fn": build_hair_kuro, "colors": {
        "skin": (248, 222, 200), "hair": (46, 30, 28), "accent": (244, 194, 54),
        "jersey": (32, 24, 28), "shorts": (152, 32, 34), "kneepad": (244, 194, 54), "shoe": (212, 54, 42),
    }},
]


def build_hero(hero_cfg: dict) -> None:
    key = hero_cfg["key"]
    out_p = os.path.join(CHAR_DIR, f"athlete_{key}.glb")
    clear_scene()
    mats = create_materials(hero_cfg["colors"])
    parts = build_body_parts(hero_cfg["female"], hero_cfg["hair_fn"])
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
    print(f"  [HUNTER-SAGA OK] athlete_{key}.glb ({os.path.getsize(out_p) // 1024} KB) | 16 bones | 9 clips")


def main() -> None:
    argv = sys.argv
    selected = None
    if "--" in argv:
        extra = argv[argv.index("--") + 1 :]
        if "--heroes" in extra:
            idx = extra.index("--heroes")
            selected = set(extra[idx + 1 :])

    targets = [h for h in HEROES if selected is None or h["key"] in selected]
    print(f"[BlenderHunterSaga] Building {len(targets)} cartoon chibi heroes...")
    for h in targets:
        build_hero(h)
    print("[BlenderHunterSaga] All done!")


if __name__ == "__main__":
    main()
