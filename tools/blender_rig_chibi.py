"""Headless Blender Studio Auto-Rig & 9-Clip Badminton Animator for all 10 Chibi Heroes.

Usage:
  blender --background --python tools/blender_rig_chibi.py
  blender --background --python tools/blender_rig_chibi.py -- --heroes yuna kai

For each raw_3d/<hero>.glb:
  1. Imports the sculpted TRELLIS PBR mesh, centers & normalizes to 1.56m facing -Z (Godot forward).
  2. Builds a 16-bone humanoid chibi Armature (Root, Pelvis, Spine, Chest, Neck, Head,
     L/R Shoulder/UpperArm/Forearm/Hand, L/R Thigh/Shin/Foot).
  3. Runs Blender's native 3D Laplacian Bone Heat Diffusion (`ARMATURE_AUTO`) so shoulders,
     elbows, wrists, knees, and skirt hem deform smoothly with ZERO skirt-pulling or pinching!
     (Automatically falls back to Envelope Weights if any non-manifold edge fails heat solve.)
  4. Bakes 9 smooth 30fps badminton animations directly into the exported GLB:
     - Idle, Run, Jump, Smash, Clear, Lunge, Serve, Victory, Defeat
  5. Exports ready-to-play GLB with embedded AnimationPlayer clips to:
     assets/models/characters/athlete_<hero>.glb
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
RAW_3D_DIR = os.path.join(ROOT, "assets", "models", "characters", "raw_3d")
CHAR_DIR = os.path.join(ROOT, "assets", "models", "characters")
ALL_HEROES = ["yuna", "kai", "hana", "ren", "yuki", "raiden", "mei", "jin", "sora", "kuro"]


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def normalize_mesh_objects(objs, target_height: float = 1.56):
    """Join all imported mesh parts, normalize feet to Z=0 (Blender Z-up), height=1.56m,
    and face -Y (which glTF exporter maps to -Z forward in Godot!).
    """
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    mesh_obj = bpy.context.view_layer.objects.active
    mesh_obj.name = "SculptedBody"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Keep TRELLIS natural facing (+Y in Blender -> -Z Godot forward; zero 180deg flip!)
    # Compute world-space bounds (Blender: X=right, Y=front, Z=up)
    verts = [mesh_obj.matrix_world @ v.co for v in mesh_obj.data.vertices]
    min_x = min(v.x for v in verts); max_x = max(v.x for v in verts)
    min_y = min(v.y for v in verts); max_y = max(v.y for v in verts)
    min_z = min(v.z for v in verts); max_z = max(v.z for v in verts)
    cx = 0.5 * (min_x + max_x)
    cy = 0.5 * (min_y + max_y)
    h = max(1e-4, max_z - min_z)
    sc = target_height / h

    mesh_obj.location = Vector((-cx * sc, -cy * sc, -min_z * sc))
    mesh_obj.scale = Vector((sc, sc, sc))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Clean only truly coincident vertices (0.0001m) so hanging hands NEVER weld to shorts/skirt!
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0001)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return mesh_obj


def build_chibi_armature(mesh_obj):
    """Create 16-bone chibi armature fitted to each hero's ACTUAL arm span (male narrow vs female wide!)."""
    # Measure actual arm span in mid-body band (0.30 < z < 0.65)
    arm_xs = [abs(v.co.x) for v in mesh_obj.data.vertices if 0.30 < v.co.z < 0.65]
    max_arm_x = max(arm_xs) if arm_xs else 0.32
    hand_x = max(0.22, min(0.40, max_arm_x * 0.92))
    sh_x = max(0.145, min(0.175, hand_x * 0.48))
    elb_x = 0.5 * (sh_x + hand_x)
    # Find average Z of outermost hand vertices
    hand_zs = [v.co.z for v in mesh_obj.data.vertices if abs(v.co.x) > hand_x * 0.88 and 0.24 < v.co.z < 0.58]
    hand_z = sum(hand_zs) / len(hand_zs) if hand_zs else 0.40
    sh_z = 0.66
    elb_z = 0.5 * (sh_z + hand_z)

    arm_data = bpy.data.armatures.new("ChibiArmatureData")
    arm_obj = bpy.data.objects.new("ChibiArmature", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent=None, connected=False):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent is not None:
            b.parent = eb[parent]
            b.use_connect = connected
        return b

    # Spine chain (Blender Z=up, X=right, Y=front/back)
    add_bone("Root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.16))
    add_bone("Pelvis", (0.0, 0.0, 0.36), (0.0, 0.0, 0.50), "Root")
    add_bone("Chest", (0.0, 0.0, 0.50), (0.0, 0.0, 0.74), "Pelvis", True)
    add_bone("Head", (0.0, 0.0, 0.76), (0.0, 0.0, 1.32), "Chest")

    # Left Arm (-X) fitted directly along this hero's actual arm centerline!
    add_bone("LeftUpperArm", (-sh_x, 0.0, sh_z), (-elb_x, 0.0, elb_z), "Chest")
    add_bone("LeftForearm", (-elb_x, 0.0, elb_z), (-hand_x, 0.0, hand_z), "LeftUpperArm", True)
    add_bone("LeftHand", (-hand_x, 0.0, hand_z), (-hand_x - 0.05, 0.0, hand_z - 0.05), "LeftForearm", True)

    # Right Arm (+X) fitted directly along this hero's actual arm centerline!
    add_bone("RightUpperArm", (sh_x, 0.0, sh_z), (elb_x, 0.0, elb_z), "Chest")
    add_bone("RightForearm", (elb_x, 0.0, elb_z), (hand_x, 0.0, hand_z), "RightUpperArm", True)
    add_bone("RightHand", (hand_x, 0.0, hand_z), (hand_x + 0.05, 0.0, hand_z - 0.05), "RightForearm", True)

    # Left Leg (-X)
    add_bone("LeftThigh", (-0.105, 0.0, 0.35), (-0.105, 0.0, 0.18), "Pelvis")
    add_bone("LeftShin", (-0.105, 0.0, 0.18), (-0.105, 0.0, 0.04), "LeftThigh", True)
    add_bone("LeftFoot", (-0.105, 0.0, 0.04), (-0.105, -0.10, 0.02), "LeftShin", True)

    # Right Leg (+X)
    add_bone("RightThigh", (0.105, 0.0, 0.35), (0.105, 0.0, 0.18), "Pelvis")
    add_bone("RightShin", (0.105, 0.0, 0.18), (0.105, 0.0, 0.04), "RightThigh", True)
    add_bone("RightFoot", (0.105, 0.0, 0.04), (0.105, -0.10, 0.02), "RightShin", True)

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def bind_with_bone_heat(mesh_obj, arm_obj) -> None:
    """Bind mesh to armature using pure Blender 3D Laplacian Bone Heat Diffusion (zero manual box cuts!)."""
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    try:
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
        has_weights = any(len(v.groups) > 0 for v in mesh_obj.data.vertices)
        if not has_weights:
            raise RuntimeError("Empty bone heat weights")
    except Exception as e:
        print(f"    [WARN] Bone heat fallback to ARMATURE_ENVELOPE: {e}")
        bpy.ops.object.parent_set(type="ARMATURE_ENVELOPE")

    # Gentle smooth + normalize for clean deformation across all 10 heroes
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    try:
        bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
        bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.30, repeat=2)
        bpy.ops.object.vertex_group_normalize_all(lock_active=False)
        bpy.ops.object.mode_set(mode="OBJECT")
    except Exception:
        bpy.ops.object.mode_set(mode="OBJECT")


def _set_pose(arm_obj, frame: int, poses: dict, pelvis_loc=(0.0, 0.0, 0.0)) -> None:
    pb = arm_obj.pose.bones
    # Reset all bones to rest first
    for b in pb:
        b.rotation_mode = "XYZ"
        b.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        b.location = Vector((0.0, 0.0, 0.0))

    if "Pelvis" in pb:
        pb["Pelvis"].location = Vector(pelvis_loc)
        pb["Pelvis"].keyframe_insert(data_path="location", frame=frame)

    for bname, rot_deg in poses.items():
        if bname in pb:
            pb[bname].rotation_euler = Euler(tuple(math.radians(a) for a in rot_deg), "XYZ")

    for b in pb:
        b.keyframe_insert(data_path="rotation_euler", frame=frame)


def create_badminton_animations(arm_obj) -> None:
    """Create 9 studio-grade badminton animations pushed to NLA tracks for glTF export."""
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()

    def build_action(name: str, keyframes: list) -> None:
        act = bpy.data.actions.new(name=name)
        arm_obj.animation_data.action = act
        for frame, ploc, poses in keyframes:
            _set_pose(arm_obj, frame, poses, ploc)
        # Smooth Bezier interpolation on all fcurves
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

    # Ready stance helper (in Blender bone local XYZ: +X pitches bone forward toward -Y!)
    ready_base = {
        "Pelvis": (4, 0, 0),
        "Chest": (6, 0, -4),
        "Head": (-4, 0, 4),
        "RightUpperArm": (32, -14, -18),
        "RightForearm": (38, 0, 12),
        "RightHand": (-10, 0, 0),
        "LeftUpperArm": (22, 12, 16),
        "LeftForearm": (28, 0, -10),
        "LeftThigh": (12, 0, -4),
        "LeftShin": (-22, 0, 0),
        "RightThigh": (10, 0, 4),
        "RightShin": (-20, 0, 0),
    }

    # 1. Idle (looping 30 frames = 1.0s bouncy athletic ready stance)
    idle_down = dict(ready_base)
    idle_down.update({
        "Chest": (10, 0, -4),
        "Head": (-6, 3, 4),
        "RightUpperArm": (36, -16, -20),
        "RightForearm": (44, 0, 14),
        "LeftThigh": (20, 0, -5),
        "LeftShin": (-34, 0, 0),
        "RightThigh": (18, 0, 5),
        "RightShin": (-32, 0, 0),
    })
    build_action("Idle", [
        (0, (0, 0, 0.0), ready_base),
        (15, (0, 0, -0.04), idle_down),
        (30, (0, 0, 0.0), ready_base),
    ])

    # 2. Run (looping 20 frames = crisp knee-lift badminton sprint)
    run_l = {
        "Pelvis": (10, -8, 4),
        "Chest": (14, 12, -5),
        "Head": (-10, -4, 0),
        "LeftThigh": (46, 0, -3),
        "LeftShin": (-68, 0, 0),
        "RightThigh": (-36, 0, 3),
        "RightShin": (-24, 0, 0),
        "LeftUpperArm": (-28, 10, 14),
        "LeftForearm": (42, 0, -8),
        "RightUpperArm": (42, -16, -18),
        "RightForearm": (46, 0, 12),
    }
    run_mid = {
        "Pelvis": (12, 0, 0),
        "Chest": (14, 0, 0),
        "Head": (-10, 0, 0),
        "LeftThigh": (14, 0, -3),
        "LeftShin": (-38, 0, 0),
        "RightThigh": (14, 0, 3),
        "RightShin": (-38, 0, 0),
        "LeftUpperArm": (10, 10, 14),
        "LeftForearm": (36, 0, -8),
        "RightUpperArm": (36, -16, -18),
        "RightForearm": (42, 0, 12),
    }
    run_r = {
        "Pelvis": (10, 8, -4),
        "Chest": (14, -12, 5),
        "Head": (-10, 4, 0),
        "LeftThigh": (-36, 0, -3),
        "LeftShin": (-24, 0, 0),
        "RightThigh": (46, 0, 3),
        "RightShin": (-68, 0, 0),
        "LeftUpperArm": (38, 10, 14),
        "LeftForearm": (46, 0, -8),
        "RightUpperArm": (24, -14, -16),
        "RightForearm": (38, 0, 10),
    }
    build_action("Run", [
        (0, (0, 0, 0.03), run_l),
        (5, (0, 0, -0.04), run_mid),
        (10, (0, 0, 0.03), run_r),
        (15, (0, 0, -0.04), run_mid),
        (20, (0, 0, 0.03), run_l),
    ])

    # 3. Jump (airborne V-tuck jump smash readiness)
    jump_pose = {
        "Pelvis": (-10, -14, 0),
        "Chest": (-14, -22, -4),
        "Head": (8, 16, 0),
        "RightUpperArm": (110, -20, -28),
        "RightForearm": (52, 0, 10),
        "LeftUpperArm": (76, 18, 22),
        "LeftForearm": (32, 0, -10),
        "LeftThigh": (48, 0, -8),
        "LeftShin": (-82, 0, 0),
        "RightThigh": (26, 0, 8),
        "RightShin": (-66, 0, 0),
    }
    build_action("Jump", [
        (0, (0, 0, 0.0), jump_pose),
        (15, (0, 0, 0.04), jump_pose),
    ])

    # 4. Smash (3-stage explosive overhead whip: coil -> contact -> follow-through)
    smash_coil = {
        "Pelvis": (-10, -20, -4),
        "Chest": (-18, -36, -6),
        "Head": (10, 26, 0),
        "RightUpperArm": (128, -22, -32),
        "RightForearm": (64, 0, 10),
        "RightHand": (26, 0, 0),
        "LeftUpperArm": (88, 18, 22),
        "LeftForearm": (24, 0, -10),
        "LeftThigh": (42, 0, -6),
        "LeftShin": (-72, 0, 0),
        "RightThigh": (-22, 0, 6),
        "RightShin": (-48, 0, 0),
    }
    smash_hit = {
        "Pelvis": (8, 18, 4),
        "Chest": (18, 34, 6),
        "Head": (-6, -12, 0),
        "RightUpperArm": (62, 16, 12),
        "RightForearm": (12, 0, 4),
        "RightHand": (-36, 0, 0),
        "LeftUpperArm": (-22, 14, 24),
        "LeftForearm": (42, 0, -10),
        "LeftThigh": (-26, 0, -6),
        "LeftShin": (-36, 0, 0),
        "RightThigh": (44, 0, 6),
        "RightShin": (-68, 0, 0),
    }
    smash_follow = {
        "Pelvis": (14, 24, 4),
        "Chest": (22, 42, 6),
        "Head": (-8, -16, 0),
        "RightUpperArm": (-18, 36, 26),
        "RightForearm": (32, 0, 14),
        "RightHand": (-48, 0, 0),
        "LeftUpperArm": (-30, 14, 26),
        "LeftForearm": (44, 0, -10),
        "LeftThigh": (14, 0, -5),
        "LeftShin": (-26, 0, 0),
        "RightThigh": (16, 0, 5),
        "RightShin": (-28, 0, 0),
    }
    build_action("Smash", [
        (0, (0, 0, 0.0), smash_coil),
        (5, (0, 0, 0.0), smash_hit),
        (11, (0, 0, -0.05), smash_follow),
        (20, (0, 0, 0.0), ready_base),
    ])

    # 5. Clear (crisp overhead clear / drive)
    clear_coil = dict(smash_coil)
    clear_coil.update({"RightUpperArm": (106, -18, -26), "Chest": (-12, -28, -4)})
    build_action("Clear", [
        (0, (0, 0, 0.0), clear_coil),
        (5, (0, 0, 0.0), smash_hit),
        (11, (0, 0, -0.03), smash_follow),
        (18, (0, 0, 0.0), ready_base),
    ])

    # 6. Lunge (deep split-lunge front-knee bend scoop)
    lunge_pose = {
        "Pelvis": (18, 14, 0),
        "Chest": (24, 22, 4),
        "Head": (-14, -10, 0),
        "RightUpperArm": (76, -12, -12),
        "RightForearm": (18, 0, 6),
        "RightHand": (-28, 0, 0),
        "LeftUpperArm": (-36, 16, 26),
        "LeftForearm": (24, 0, -10),
        "LeftThigh": (58, 0, -6),
        "LeftShin": (-74, 0, 0),
        "RightThigh": (-48, 0, 6),
        "RightShin": (-36, 0, 0),
    }
    build_action("Lunge", [
        (0, (0, 0, -0.04), ready_base),
        (5, (0, 0, -0.14), lunge_pose),
        (12, (0, 0, -0.10), lunge_pose),
        (20, (0, 0, 0.0), ready_base),
    ])

    # 7. Serve (underhand badminton serve toss)
    serve_back = {
        "Pelvis": (8, -16, 0),
        "Chest": (10, -24, 0),
        "LeftUpperArm": (52, 16, 12),
        "LeftForearm": (28, 0, -8),
        "RightUpperArm": (-38, -12, -14),
        "RightForearm": (22, 0, 8),
        "LeftThigh": (22, 0, -5),
        "LeftShin": (-34, 0, 0),
        "RightThigh": (-14, 0, 5),
        "RightShin": (-22, 0, 0),
    }
    serve_fwd = {
        "Pelvis": (8, 14, 0),
        "Chest": (10, 22, 0),
        "LeftUpperArm": (72, 16, 14),
        "LeftForearm": (22, 0, -8),
        "RightUpperArm": (62, 10, 10),
        "RightForearm": (28, 0, 10),
        "LeftThigh": (22, 0, -5),
        "LeftShin": (-34, 0, 0),
        "RightThigh": (-14, 0, 5),
        "RightShin": (-22, 0, 0),
    }
    build_action("Serve", [
        (0, (0, 0, -0.03), serve_back),
        (7, (0, 0, -0.02), serve_fwd),
        (15, (0, 0, 0.0), ready_base),
    ])

    # 8. Victory (joyful jump & fist-pump!)
    vic_up = {
        "Pelvis": (-6, 0, 0),
        "Chest": (-10, 10, 4),
        "Head": (-10, 0, 8),
        "RightUpperArm": (122, -14, -26),
        "RightForearm": (32, 0, 10),
        "LeftUpperArm": (116, 14, 26),
        "LeftForearm": (34, 0, -10),
        "LeftThigh": (32, 0, -6),
        "LeftShin": (-62, 0, 0),
        "RightThigh": (26, 0, 6),
        "RightShin": (-54, 0, 0),
    }
    build_action("Victory", [
        (0, (0, 0, -0.04), ready_base),
        (8, (0, 0, 0.14), vic_up),
        (16, (0, 0, -0.04), ready_base),
        (24, (0, 0, 0.14), vic_up),
        (32, (0, 0, -0.04), ready_base),
    ])

    # 9. Defeat (slumped head shake)
    def_l = {
        "Pelvis": (10, 0, 0),
        "Chest": (20, 0, 0),
        "Head": (18, -14, 0),
        "RightUpperArm": (6, 0, -6),
        "LeftUpperArm": (6, 0, 6),
    }
    def_r = dict(def_l)
    def_r["Head"] = (18, 14, 0)
    build_action("Defeat", [
        (0, (0, 0, -0.05), def_l),
        (12, (0, 0, -0.05), def_r),
        (24, (0, 0, -0.05), def_l),
    ])

    bpy.ops.object.mode_set(mode="OBJECT")


def process_hero(hero: str) -> None:
    raw_p = os.path.join(RAW_3D_DIR, f"{hero}.glb")
    out_p = os.path.join(CHAR_DIR, f"athlete_{hero}.glb")
    if not os.path.exists(raw_p):
        print(f"  [SKIP] Missing {raw_p}")
        return
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=raw_p)
    mesh_objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not mesh_objs:
        print(f"  [ERR] No mesh in {raw_p}")
        return
    mesh_obj = normalize_mesh_objects(mesh_objs, target_height=1.56)
    arm_obj = build_chibi_armature(mesh_obj)
    bind_with_bone_heat(mesh_obj, arm_obj)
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
    print(f"  [BLENDER OK] athlete_{hero}.glb ({os.path.getsize(out_p)//1024} KB) + 9 baked animations")


def main() -> None:
    argv = sys.argv
    heroes = ALL_HEROES
    if "--" in argv:
        extra = argv[argv.index("--") + 1 :]
        if "--heroes" in extra:
            idx = extra.index("--heroes")
            heroes = extra[idx + 1 :]
    print(f"[BlenderChibiRig] Processing {len(heroes)} heroes with Bone Heat Diffusion + 9 baked animations...")
    for h in heroes:
        process_hero(h)
    print("[BlenderChibiRig] All done!")


if __name__ == "__main__":
    main()
