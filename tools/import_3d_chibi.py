"""UE5-Style Image-to-3D Chibi Pipeline for BadmintonPro (Windows / Mobile / Web).

Step A (optional, API batch):
  Set TRIPO_API_KEY (https://platform.tripo3d.ai) or MESHY_API_KEY (https://app.meshy.ai)
  and run:
    python tools/import_3d_chibi.py --tripo
    # or:
    python tools/import_3d_chibi.py --meshy

  OR manually drop sculpted .glb files generated from assets/textures/sprites/chibi_<hero>_front.png
  into:
    assets/models/characters/raw_3d/<hero>.glb   (e.g. yuna.glb, kai.glb, mei.glb ...)

Step B (auto-normalize + split into Godot's 6 animated pivots while preserving 100% PBR textures):
    python tools/import_3d_chibi.py --process

Outputs ready-to-play UE5-style PBR GLBs to:
    assets/models/characters/athlete_<hero>.glb
"""
from __future__ import annotations

import argparse
import base64
import json
import math
import os
import struct
import time
import urllib.request
from typing import Dict, List, Optional, Tuple

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SPRITE_DIR = os.path.join(ROOT, "assets", "textures", "sprites")
CHAR_DIR = os.path.join(ROOT, "assets", "models", "characters")
RAW_3D_DIR = os.path.join(CHAR_DIR, "raw_3d")
HEROES = ["yuna", "kai", "hana", "ren", "yuki", "raiden", "mei", "jin", "sora", "kuro"]

os.makedirs(RAW_3D_DIR, exist_ok=True)


# ===================== GLB PARSER & 6-PIVOT SPLITTER =====================

def _read_glb(path: str) -> Tuple[dict, bytes]:
    with open(path, "rb") as f:
        magic, ver, _ = struct.unpack("<4sII", f.read(12))
        if magic != b"glTF" or ver != 2:
            raise ValueError(f"Not a glTF 2.0 binary: {path}")
        jl, jtype = struct.unpack("<II", f.read(8))
        gltf = json.loads(f.read(jl).decode("utf-8"))
        bl, btype = struct.unpack("<II", f.read(8))
        bin_data = f.read(bl)
    return gltf, bin_data


def _read_accessor(gltf: dict, bin_data: bytes, acc_idx: int) -> List[Tuple[float, ...]]:
    acc = gltf["accessors"][acc_idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = bv.get("byteStride", 0)
    cnt = acc["count"]
    ctype = acc["componentType"]
    atype = acc["type"]
    ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[atype]
    fmt_c = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}[ctype]
    csz = struct.calcsize("<" + fmt_c)
    elem_sz = csz * ncomp
    step = stride if stride > 0 else elem_sz
    fmt = "<" + fmt_c * ncomp
    return [struct.unpack_from(fmt, bin_data, off + i * step) for i in range(cnt)]


def _mat4_mul(a: List[float], b: List[float]) -> List[float]:
    out = [0.0] * 16
    for col in range(4):
        for row in range(4):
            out[col * 4 + row] = sum(a[k * 4 + row] * b[col * 4 + k] for k in range(4))
    return out


def _node_matrix(n: dict) -> List[float]:
    if "matrix" in n:
        return list(n["matrix"])
    tx, ty, tz = n.get("translation", [0.0, 0.0, 0.0])
    qx, qy, qz, qw = n.get("rotation", [0.0, 0.0, 0.0, 1.0])
    sx, sy, sz = n.get("scale", [1.0, 1.0, 1.0])
    xx, yy, zz = qx * qx, qy * qy, qz * qz
    xy, xz, yz = qx * qy, qx * qz, qy * qz
    wx, wy, wz = qw * qx, qw * qy, qw * qz
    return [
        (1 - 2 * (yy + zz)) * sx, (2 * (xy + wz)) * sx, (2 * (xz - wy)) * sx, 0.0,
        (2 * (xy - wz)) * sy, (1 - 2 * (xx + zz)) * sy, (2 * (yz + wx)) * sy, 0.0,
        (2 * (xz + wy)) * sz, (2 * (yz - wx)) * sz, (1 - 2 * (xx + yy)) * sz, 0.0,
        tx, ty, tz, 1.0,
    ]


def _xform_pt(m: List[float], p: Tuple[float, float, float]) -> Tuple[float, float, float]:
    x, y, z = p
    return (
        m[0] * x + m[4] * y + m[8] * z + m[12],
        m[1] * x + m[5] * y + m[9] * z + m[13],
        m[2] * x + m[6] * y + m[10] * z + m[14],
    )


def _xform_nrm(m: List[float], n: Tuple[float, float, float]) -> Tuple[float, float, float]:
    x, y, z = n
    nx = m[0] * x + m[4] * y + m[8] * z
    ny = m[1] * x + m[5] * y + m[9] * z
    nz = m[2] * x + m[6] * y + m[10] * z
    l = math.sqrt(nx * nx + ny * ny + nz * nz)
    return (nx / l, ny / l, nz / l) if l > 1e-8 else (0.0, 1.0, 0.0)


def _compute_chibi_skin_weights(px: float, py: float, pz: float) -> Tuple[Tuple[int, int, int, int], Tuple[float, float, float, float]]:
    """Compute smooth watertight 4-bone skin weights for a 14-bone 1.56m chibi skeleton:
      0  Root          ( 0.000, 0.00, 0.0)
      1  Pelvis        ( 0.000, 0.36, 0.0)
      2  Chest         ( 0.000, 0.54, 0.0)
      3  Head          ( 0.000, 0.78, 0.0)
      4  LeftUpperArm  (-0.170, 0.66, 0.0)
      5  LeftForearm   (-0.270, 0.55, 0.0)
      6  LeftHand      (-0.365, 0.44, 0.0)
      7  RightUpperArm ( 0.170, 0.66, 0.0)
      8  RightForearm  ( 0.270, 0.55, 0.0)
      9  RightHand     ( 0.365, 0.44, 0.0)
      10 LeftThigh     (-0.105, 0.35, 0.0)
      11 LeftShin      (-0.105, 0.18, 0.0)
      12 RightThigh    ( 0.105, 0.35, 0.0)
      13 RightShin     ( 0.105, 0.18, 0.0)
    """
    def smoothstep(e0: float, e1: float, x: float) -> float:
        t = max(0.0, min(1.0, (x - e0) / max(1e-5, e1 - e0)))
        return t * t * (3.0 - 2.0 * t)

    # Head weight (above neck y=0.73..0.84)
    w_head = smoothstep(0.73, 0.84, py)

    # Legs (below hip y=0.36, strictly inside |x| < 0.21 so hanging hands NEVER get pulled by leg bones!)
    w_leg_zone = 1.0 - smoothstep(0.28, 0.37, py)
    w_leg_zone *= (1.0 - smoothstep(0.18, 0.24, abs(px)))
    side_r = smoothstep(-0.035, 0.035, px)
    side_l = 1.0 - side_r
    w_shin_frac = 1.0 - smoothstep(0.14, 0.22, py)
    w_thigh_frac = 1.0 - w_shin_frac

    w_lthigh = w_leg_zone * side_l * w_thigh_frac
    w_lshin = w_leg_zone * side_l * w_shin_frac
    w_rthigh = w_leg_zone * side_r * w_thigh_frac
    w_rshin = w_leg_zone * side_r * w_shin_frac

    # Arms: sloped V-boundary following exact gap between torso/skirt and hanging arms!
    # At shoulder (py=0.64): x_sep=0.165; at skirt hem (py=0.34): x_sep=0.255 -> ZERO skirt pulling!
    arm_y = smoothstep(0.20, 0.28, py) * (1.0 - smoothstep(0.70, 0.77, py))
    ax = abs(px)
    x_sep = 0.165 + max(0.0, 0.64 - py) * 0.30
    arm_mask = arm_y * smoothstep(x_sep, x_sep + 0.045, ax)
    w_upper_f = 1.0
    w_fore_f = 0.0
    w_hand_f = 0.0

    if px < 0.0:
        w_lupper, w_lfore, w_lhand = arm_mask * w_upper_f, arm_mask * w_fore_f, arm_mask * w_hand_f
        w_rupper = w_rfore = w_rhand = 0.0
    else:
        w_rupper, w_rfore, w_rhand = arm_mask * w_upper_f, arm_mask * w_fore_f, arm_mask * w_hand_f
        w_lupper = w_lfore = w_lhand = 0.0

    # Remaining core weight split smoothly between Pelvis (lower torso) and Chest (upper torso)
    used = w_head + w_lthigh + w_lshin + w_rthigh + w_rshin + arm_mask
    core = max(0.0, 1.0 - used)
    chest_f = smoothstep(0.42, 0.58, py)
    w_chest = core * chest_f
    w_pelvis = core * (1.0 - chest_f)

    cand = [
        (1, w_pelvis),
        (2, w_chest),
        (3, w_head),
        (4, w_lupper),
        (5, w_lfore),
        (6, w_lhand),
        (7, w_rupper),
        (8, w_rfore),
        (9, w_rhand),
        (10, w_lthigh),
        (11, w_lshin),
        (12, w_rthigh),
        (13, w_rshin),
    ]
    cand.sort(key=lambda kv: kv[1], reverse=True)
    top4 = cand[:4]
    s = sum(w for _, w in top4)
    if s < 1e-6:
        return (2, 0, 0, 0), (1.0, 0.0, 0.0, 0.0)
    j = tuple(int(k) for k, _ in top4)
    w = tuple(float(v / s) for _, v in top4)
    return j, w


def process_raw_glb(raw_path: str, out_path: str, flip_z: bool = True, target_height: float = 1.56) -> None:
    """Normalize any Image-to-3D sculpted PBR GLB into a 100% WATERTIGHT, SMOOTH-SKINNED
    14-bone Hunter-Saga-grade Skeleton3D GLB (Root, Pelvis, Chest, Head, L/R UpperArm,
    Forearm, Hand, Thigh, Shin) preserving 100% of embedded PBR textures, UVs, and normals!
    """
    gltf, bin_data = _read_glb(raw_path)

    prims = []
    ident = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]

    def walk(ni: int, parent_m: List[float]) -> None:
        node = gltf["nodes"][ni]
        m = _mat4_mul(parent_m, _node_matrix(node))
        if "mesh" in node:
            mesh = gltf["meshes"][node["mesh"]]
            for pr in mesh.get("primitives", []):
                attrs = pr["attributes"]
                if "POSITION" not in attrs:
                    continue
                pos = [_xform_pt(m, p) for p in _read_accessor(gltf, bin_data, attrs["POSITION"])]
                nrm = [_xform_nrm(m, n) for n in _read_accessor(gltf, bin_data, attrs["NORMAL"])] if "NORMAL" in attrs else [(0.0, 1.0, 0.0)] * len(pos)
                uv = [(u[0], u[1]) for u in _read_accessor(gltf, bin_data, attrs["TEXCOORD_0"])] if "TEXCOORD_0" in attrs else [(0.0, 0.0)] * len(pos)
                if "indices" in pr:
                    idx = [i[0] for i in _read_accessor(gltf, bin_data, pr["indices"])]
                else:
                    idx = list(range(len(pos)))
                mat_id = pr.get("material", 0)
                prims.append((pos, nrm, uv, idx, mat_id))
        for ch in node.get("children", []):
            walk(ch, m)

    scene_idx = gltf.get("scene", 0)
    for root_ni in gltf["scenes"][scene_idx].get("nodes", []):
        walk(root_ni, ident)

    if not prims:
        raise RuntimeError(f"No mesh geometry found in {raw_path}")

    all_pts = [p for pos, _, _, _, _ in prims for p in pos]
    min_x = min(p[0] for p in all_pts); max_x = max(p[0] for p in all_pts)
    min_y = min(p[1] for p in all_pts); max_y = max(p[1] for p in all_pts)
    min_z = min(p[2] for p in all_pts); max_z = max(p[2] for p in all_pts)
    cx = 0.5 * (min_x + max_x)
    cz = 0.5 * (min_z + max_z)
    h = max(1e-4, max_y - min_y)
    sc = target_height / h
    rz_sign = -1.0 if flip_z else 1.0  # Tripo/TRELLIS export facing +Z; Godot faces -Z!

    out_bin = bytearray()
    out_bvs: List[dict] = []
    out_accs: List[dict] = []
    out_images: List[dict] = []

    def add_bv(raw: bytes, target: Optional[int] = None) -> int:
        while len(out_bin) % 4 != 0:
            out_bin.append(0)
        off = len(out_bin)
        out_bin.extend(raw)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(raw)}
        if target is not None:
            bv["target"] = target
        out_bvs.append(bv)
        return len(out_bvs) - 1

    for img in gltf.get("images", []):
        if "bufferView" in img:
            old_bv = gltf["bufferViews"][img["bufferView"]]
            raw_img = bin_data[old_bv.get("byteOffset", 0) : old_bv.get("byteOffset", 0) + old_bv["byteLength"]]
            new_bv = add_bv(raw_img)
            new_img = dict(img)
            new_img["bufferView"] = new_bv
            out_images.append(new_img)
        else:
            out_images.append(dict(img))

    mesh_prims = []
    for pos, nrm, uv, idx, mat_id in prims:
        npos = [((p[0] - cx) * sc * rz_sign, (p[1] - min_y) * sc, (p[2] - cz) * sc * rz_sign) for p in pos]
        nnrm = [(n[0] * rz_sign, n[1], n[2] * rz_sign) for n in nrm]
        joints_list = []
        weights_list = []
        for px, py, pz in npos:
            j, w = _compute_chibi_skin_weights(px, py, pz)
            joints_list.append(j)
            weights_list.append(w)

        bv_p = add_bv(b"".join(struct.pack("<3f", *p) for p in npos), 34962)
        bv_n = add_bv(b"".join(struct.pack("<3f", *n) for n in nnrm), 34962)
        bv_u = add_bv(b"".join(struct.pack("<2f", *u) for u in uv), 34962)
        bv_j = add_bv(b"".join(struct.pack("<4B", *j) for j in joints_list), 34962)
        bv_w = add_bv(b"".join(struct.pack("<4f", *w) for w in weights_list), 34962)
        use_u32 = len(npos) > 65535
        bv_i = add_bv(b"".join(struct.pack("<I" if use_u32 else "<H", k) for k in idx), 34963)
        xs = [p[0] for p in npos]; ys = [p[1] for p in npos]; zs = [p[2] for p in npos]

        ap = len(out_accs); out_accs.append({"bufferView": bv_p, "componentType": 5126, "count": len(npos), "type": "VEC3", "min": [min(xs), min(ys), min(zs)], "max": [max(xs), max(ys), max(zs)]})
        an = len(out_accs); out_accs.append({"bufferView": bv_n, "componentType": 5126, "count": len(nnrm), "type": "VEC3"})
        au = len(out_accs); out_accs.append({"bufferView": bv_u, "componentType": 5126, "count": len(uv), "type": "VEC2"})
        aj = len(out_accs); out_accs.append({"bufferView": bv_j, "componentType": 5121, "count": len(joints_list), "type": "VEC4"})
        aw = len(out_accs); out_accs.append({"bufferView": bv_w, "componentType": 5126, "count": len(weights_list), "type": "VEC4"})
        ai = len(out_accs); out_accs.append({"bufferView": bv_i, "componentType": 5125 if use_u32 else 5123, "count": len(idx), "type": "SCALAR"})
        mesh_prims.append({
            "attributes": {"POSITION": ap, "NORMAL": an, "TEXCOORD_0": au, "JOINTS_0": aj, "WEIGHTS_0": aw},
            "indices": ai,
            "material": mat_id,
        })

    # 14-bone world positions for inverseBindMatrices
    bone_world_pos = [
        (0.0, 0.0, 0.0),      # 0  Root
        (0.0, 0.36, 0.0),     # 1  Pelvis
        (0.0, 0.54, 0.0),     # 2  Chest
        (0.0, 0.78, 0.0),     # 3  Head
        (-0.170, 0.66, 0.0),  # 4  LeftUpperArm
        (-0.270, 0.55, 0.0),  # 5  LeftForearm
        (-0.365, 0.44, 0.0),  # 6  LeftHand
        (0.170, 0.66, 0.0),   # 7  RightUpperArm
        (0.270, 0.55, 0.0),   # 8  RightForearm
        (0.365, 0.44, 0.0),   # 9  RightHand
        (-0.105, 0.35, 0.0),  # 10 LeftThigh
        (-0.105, 0.18, 0.0),  # 11 LeftShin
        (0.105, 0.35, 0.0),   # 12 RightThigh
        (0.105, 0.18, 0.0),   # 13 RightShin
    ]
    ibm_raw = bytearray()
    for bx, by, bz in bone_world_pos:
        mat = [1, 0, 0, 0,  0, 1, 0, 0,  0, 0, 1, 0,  -bx, -by, -bz, 1]
        ibm_raw.extend(struct.pack("<16f", *mat))
    bv_ibm = add_bv(bytes(ibm_raw))
    a_ibm = len(out_accs)
    out_accs.append({"bufferView": bv_ibm, "componentType": 5126, "count": 14, "type": "MAT4"})

    out_meshes = [{"name": "SculptedChibiMesh", "primitives": mesh_prims}]
    # Node indices: 0=ChibiRoot, 1=SculptedBody(skin 0), 2..15=14 Bones (Root..RightShin)
    out_nodes = [
        {"name": "ChibiRoot", "children": [1, 2]},
        {"name": "SculptedBody", "mesh": 0, "skin": 0},
        {"name": "Root", "translation": [0.0, 0.0, 0.0], "children": [3]},                          # node 2 (bone 0)
        {"name": "Pelvis", "translation": [0.0, 0.36, 0.0], "children": [4, 12, 14]},               # node 3 (bone 1)
        {"name": "Chest", "translation": [0.0, 0.18, 0.0], "children": [5, 6, 9]},                  # node 4 (bone 2)
        {"name": "Head", "translation": [0.0, 0.24, 0.0]},                                          # node 5 (bone 3)
        {"name": "LeftUpperArm", "translation": [-0.170, 0.12, 0.0], "children": [7]},              # node 6 (bone 4)
        {"name": "LeftForearm", "translation": [-0.100, -0.11, 0.0], "children": [8]},              # node 7 (bone 5)
        {"name": "LeftHand", "translation": [-0.095, -0.11, 0.0]},                                  # node 8 (bone 6)
        {"name": "RightUpperArm", "translation": [0.170, 0.12, 0.0], "children": [10]},             # node 9 (bone 7)
        {"name": "RightForearm", "translation": [0.100, -0.11, 0.0], "children": [11]},             # node 10 (bone 8)
        {"name": "RightHand", "translation": [0.095, -0.11, 0.0]},                                  # node 11 (bone 9)
        {"name": "LeftThigh", "translation": [-0.105, -0.01, 0.0], "children": [13]},               # node 12 (bone 10)
        {"name": "LeftShin", "translation": [0.0, -0.17, 0.0]},                                     # node 13 (bone 11)
        {"name": "RightThigh", "translation": [0.105, -0.01, 0.0], "children": [15]},               # node 14 (bone 12)
        {"name": "RightShin", "translation": [0.0, -0.17, 0.0]},                                    # node 15 (bone 13)
    ]
    out_skins = [{
        "name": "ChibiSkinRig14",
        "inverseBindMatrices": a_ibm,
        "skeleton": 2,
        "joints": list(range(2, 16)),
    }]

    while len(out_bin) % 4 != 0:
        out_bin.append(0)

    out_gltf = {
        "asset": {"version": "2.0", "generator": "badminton-hunter-saga-14bone-rig"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": out_nodes,
        "meshes": out_meshes,
        "skins": out_skins,
        "materials": gltf.get("materials", []),
        "accessors": out_accs,
        "bufferViews": out_bvs,
        "buffers": [{"byteLength": len(out_bin)}],
    }
    if out_images:
        out_gltf["images"] = out_images
    if "textures" in gltf:
        out_gltf["textures"] = gltf["textures"]
    if "samplers" in gltf:
        out_gltf["samplers"] = gltf["samplers"]

    jb = json.dumps(out_gltf, separators=(",", ":")).encode("utf-8")
    while len(jb) % 4 != 0:
        jb += b" "
    tot = 12 + 8 + len(jb) + 8 + len(out_bin)
    out = bytearray()
    out.extend(struct.pack("<4sII", b"glTF", 2, tot))
    out.extend(struct.pack("<II", len(jb), 0x4E4F534A))
    out.extend(jb)
    out.extend(struct.pack("<II", len(out_bin), 0x004E4942))
    out.extend(out_bin)
    with open(out_path, "wb") as f:
        f.write(out)
    print(f"  [OK] Skinned 14-Bone Chibi GLB -> {os.path.basename(out_path)} ({len(out)//1024} KB)")


# ===================== OPTIONAL BATCH API CLIENT (TRIPO3D / MESHY) =====================

def _http_json(url: str, headers: dict, payload: Optional[dict] = None) -> dict:
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(url, data=data, headers=headers, method="POST" if data else "GET")
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read().decode("utf-8"))


def run_meshy_batch(api_key: str) -> None:
    headers = {"Authorization": f"Bearer {api_key}", "Content-Type": "application/json"}
    for hero in HEROES:
        out_raw = os.path.join(RAW_3D_DIR, f"{hero}.glb")
        if os.path.exists(out_raw):
            print(f"  [SKIP] {hero}.glb already exists")
            continue
        img_p = os.path.join(SPRITE_DIR, f"chibi_{hero}_front.png")
        b64 = base64.b64encode(open(img_p, "rb").read()).decode("ascii")
        res = _http_json("https://api.meshy.ai/openapi/v1/image-to-3d", headers, {
            "image_url": f"data:image/png;base64,{b64}",
            "ai_model": "meshy-4",
            "topology": "triangle",
            "target_polycount": 15000,
            "should_texture": True,
            "enable_pbr": True,
        })
        tid = res["result"]
        print(f"  [MESHY] {hero} task={tid} ...")
        while True:
            st = _http_json(f"https://api.meshy.ai/openapi/v1/image-to-3d/{tid}", headers)
            if st.get("status") == "SUCCEEDED":
                glb_url = st["model_urls"]["glb"]
                urllib.request.urlretrieve(glb_url, out_raw)
                print(f"  [DL] {out_raw}")
                break
            if st.get("status") in ("FAILED", "EXPIRED"):
                raise RuntimeError(f"Meshy failed for {hero}: {st}")
            time.sleep(5)


def run_sf3d_free_batch(heroes: List[str], hf_token: Optional[str] = None) -> None:
    """100% FREE fast PBR Image-to-3D via Stability AI Stable-Fast-3D on HuggingFace Spaces."""
    import shutil
    from gradio_client import Client, handle_file

    client = Client("stabilityai/stable-fast-3d", token=hf_token)
    for hero in heroes:
        out_raw = os.path.join(RAW_3D_DIR, f"{hero}.glb")
        if os.path.exists(out_raw) and os.path.getsize(out_raw) > 50_000:
            print(f"  [SKIP] {hero}.glb already exists ({os.path.getsize(out_raw)//1024} KB)")
            continue
        front_p = os.path.join(SPRITE_DIR, f"chibi_{hero}_front.png")
        print(f"  [SF3D] Generating PBR 3D mesh for {hero} ...")
        res = client.predict(
            input_image=handle_file(front_p),
            foreground_ratio=0.88,
            remesh_option="None",
            vertex_count=-1,
            texture_size=1024,
            api_name="/run_button",
        )
        glb_path = res[1] if isinstance(res, (list, tuple)) else res
        if isinstance(glb_path, dict):
            glb_path = glb_path.get("value") or glb_path.get("path")
        shutil.copy2(str(glb_path), out_raw)
        print(f"  [OK] Downloaded {out_raw} ({os.path.getsize(out_raw)//1024} KB)")


def run_trellis_free_batch(heroes: List[str], hf_token: Optional[str] = None) -> None:
    """100% FREE UE5-grade PBR Image-to-3D via Microsoft TRELLIS on HuggingFace Spaces."""
    import shutil
    from gradio_client import Client, handle_file

    client = Client("trellis-community/TRELLIS", token=hf_token)
    client.predict(api_name="/start_session")
    for hero in heroes:
        out_raw = os.path.join(RAW_3D_DIR, f"{hero}.glb")
        if os.path.exists(out_raw) and os.path.getsize(out_raw) > 50_000:
            print(f"  [SKIP] {hero}.glb already exists ({os.path.getsize(out_raw)//1024} KB)")
            continue
        front_p = os.path.join(SPRITE_DIR, f"chibi_{hero}_front.png")
        print(f"  [TRELLIS] Generating UE5 PBR 3D mesh for {hero} ...")
        prep = client.predict(image=handle_file(front_p), api_name="/preprocess_image")
        res = client.predict(
            image=handle_file(prep["path"] if isinstance(prep, dict) else prep),
            multiimages=[],
            seed=42,
            ss_guidance_strength=7.5,
            ss_sampling_steps=12,
            slat_guidance_strength=3.0,
            slat_sampling_steps=12,
            multiimage_algo="stochastic",
            mesh_simplify=0.95,
            texture_size=1024,
            api_name="/generate_and_extract_glb",
        )
        glb_path = res[2] if (isinstance(res, (list, tuple)) and len(res) > 2 and res[2]) else res[1]
        if isinstance(glb_path, dict):
            glb_path = glb_path.get("value") or glb_path.get("path")
        shutil.copy2(str(glb_path), out_raw)
        print(f"  [OK] Downloaded {out_raw} ({os.path.getsize(out_raw)//1024} KB)")


def run_hunyuan_free_batch(heroes: List[str], hf_token: Optional[str] = None) -> None:
    """100% FREE UE5-grade PBR Image-to-3D via Tencent Hunyuan3D-2.1 on HuggingFace Spaces."""
    import shutil
    from gradio_client import Client, handle_file

    client = Client("tencent/Hunyuan3D-2.1", token=hf_token)
    for hero in heroes:
        out_raw = os.path.join(RAW_3D_DIR, f"{hero}.glb")
        if os.path.exists(out_raw) and os.path.getsize(out_raw) > 50_000:
            print(f"  [SKIP] {hero}.glb already exists ({os.path.getsize(out_raw)//1024} KB)")
            continue
        front_p = os.path.join(SPRITE_DIR, f"chibi_{hero}_front.png")
        print(f"  [HUNYUAN3D-2.1] Generating UE5 PBR 3D mesh for {hero} ...")
        res = client.predict(
            image=handle_file(front_p),
            mv_image_front=None,
            mv_image_back=None,
            mv_image_left=None,
            mv_image_right=None,
            steps=30,
            guidance_scale=5.0,
            seed=1234,
            octree_resolution=256,
            check_box_rembg=False,
            num_chunks=8000,
            randomize_seed=False,
            api_name="/generation_all",
        )
        # res = (white_mesh_glb, textured_pbr_glb, html, stats, seed)
        tex_glb = res[1] if (isinstance(res, (list, tuple)) and len(res) > 1 and res[1]) else res[0]
        if isinstance(tex_glb, dict):
            tex_glb = tex_glb.get("value") or tex_glb.get("path")
        shutil.copy2(str(tex_glb), out_raw)
        print(f"  [OK] Downloaded {out_raw} ({os.path.getsize(out_raw)//1024} KB)")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sf3d-free", action="store_true", help="100% FREE fast PBR 3D via HuggingFace stabilityai/stable-fast-3d")
    ap.add_argument("--trellis-free", action="store_true", help="100% FREE PBR 3D via HuggingFace trellis-community/TRELLIS")
    ap.add_argument("--hunyuan-free", action="store_true", help="100% FREE PBR 3D via HuggingFace tencent/Hunyuan3D-2.1")
    ap.add_argument("--meshy", action="store_true", help="Batch convert 10 sprites via MESHY_API_KEY")
    ap.add_argument("--process", action="store_true", help="Normalize & 6-pivot split all GLBs in assets/models/characters/raw_3d/")
    ap.add_argument("--heroes", nargs="*", default=None, help="Subset of hero keys (e.g. yuna kai)")
    ap.add_argument("--no-flip-z", action="store_true", help="Do not rotate 180deg around Y")
    args = ap.parse_args()

    target_heroes = args.heroes if args.heroes else HEROES

    if args.sf3d_free:
        run_sf3d_free_batch(target_heroes, os.environ.get("HF_TOKEN") or None)

    if args.trellis_free:
        run_trellis_free_batch(target_heroes, os.environ.get("HF_TOKEN") or None)

    if args.hunyuan_free:
        run_hunyuan_free_batch(target_heroes, os.environ.get("HF_TOKEN") or None)

    if args.meshy:
        key = os.environ.get("MESHY_API_KEY", "").strip()
        if not key:
            raise SystemExit("Missing MESHY_API_KEY environment variable.")
        run_meshy_batch(key)

    if args.process or (not args.meshy and not args.hunyuan_free and not args.trellis_free and not args.sf3d_free):
        found = 0
        for hero in target_heroes:
            raw_p = os.path.join(RAW_3D_DIR, f"{hero}.glb")
            if os.path.exists(raw_p):
                found += 1
                process_raw_glb(raw_p, os.path.join(CHAR_DIR, f"athlete_{hero}.glb"), flip_z=not args.no_flip_z)
        if found == 0:
            print(f"[Info] Drop raw 3D .glb files (yuna.glb..kuro.glb) into: {RAW_3D_DIR}")
            print("       Then run: python tools/import_3d_chibi.py --process")


if __name__ == "__main__":
    main()
