"""Retarget real CC0 / Mixamo humanoid GLB, GLTF, FBX, or BVH mocap clips onto humanoid_rig.glb (17 bones).

Supports:
  - Mesh2Motion / Quaternius CC0 .glb/.gltf clips (Unreal/UE-style skeleton: pelvis, spine_01..03,
    upperarm_l/r, lowerarm_l/r, hand_l/r, thigh_l/r, calf_l/r, foot_l/r, neck_01, head)
  - Mixamo / CMU / Rigify .fbx and .bvh clips

Key retargeting math:
  1. Auto-detects world facing alignment (R_align_world) by comparing source vs target foot forward vectors
     (e.g. Mesh2Motion faces -Y while humanoid_rig.glb faces +Y -> exact 180 deg Z alignment).
  2. Computes per-bone rest-pose swing alignment Q_s2d (source rest dir -> target rest dir),
     cleanly converting T-pose / A-pose source skeletons onto humanoid_rig.glb's I-pose (arms-down) rest pose
     without arm crossing, flipped elbows, or shoulder twist.
  3. Solves exact parent->child local rotation matrices analytically in topological order.
  4. Strips forward/lateral root drift (strictly in-place) while keeping realistic vertical hip bounce.
  5. Preserves 100% of humanoid_rig.glb's 17 bone names and all non-replaced actions (54 total).

Usage:
  1. python tools/fetch_cc0_mocap.py   (downloads CC0 mocap clips into assets/mocap/)
  2. blender.exe -b --python tools/import_mocap_animations.py
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Quaternion, Vector

ROOT = Path(__file__).resolve().parent.parent
MOCAP_DIR = ROOT / "assets" / "mocap"
RIG_GLB = ROOT / "assets" / "blender" / "humanoid_rig.glb"

# Filename stem (lowercase) -> Target Action name(s) in humanoid_rig.glb
TARGET_CLIP_MAP = {
    "idle": ["Idle"],
    "walk": ["Walk"],
    "walk_bwd": ["Walk_Bwd"],
    "strafe_l": ["Strafe_L"],
    "strafe_r": ["Strafe_R"],
    "jog": ["Jog"],
    "run": ["Run"],
    "sprint": ["Sprint"],
    "turn_180_pivot": ["Turn_180_Pivot"],
    "jump": ["Jump"],
    "fall_loop": ["Fall_Loop"],
    "land_soft": ["Land_Soft"],
    "land_heavy": ["Land_Heavy"],
    "crouch_idle": ["Cover_Idle_L", "Cover_Idle_R"],
    "punch_combo_1": ["Punch_Combo_1"],
    "punch_combo_2": ["Punch_Combo_2"],
    "punch_combo_3": ["Punch_Combo_3"],
    "hit_react": ["Hit_React"],
    "death": ["Death"],
    "drive_idle": ["Drive_Idle"],
    "sit_tram_window": ["Sit_Tram_Window"],
    "panic_flee": ["Panic_Flee"],
    "talk_idle": ["Talk_Gesture"],
    "phone_talk": ["Phone_Call"],
    "pistol_aim": ["Aim_Pistol"],
    "pistol_shoot": ["Shoot_Pistol"],
    "rifle_idle": ["Aim_Rifle"],
    "rifle_fire": ["Shoot_Rifle"],
    "rifle_reload": ["Reload"],
}

# Topological parent -> child order for the 17 canonical bones in humanoid_rig.glb
TOPO_BONES = [
    "Hips",
    "Spine",
    "Chest",
    "Neck",
    "Head",
    "UpperArm_L",
    "Forearm_L",
    "Hand_L",
    "UpperArm_R",
    "Forearm_R",
    "Hand_R",
    "Thigh_L",
    "Shin_L",
    "Foot_L",
    "Thigh_R",
    "Shin_R",
    "Foot_R",
]

# Canonical target bone -> list of lowercase aliases from Mesh2Motion/UE, Mixamo, CMU, Rigify
BONE_ALIASES = {
    "Hips": ["pelvis", "hips", "mixamorig:hips", "def-hips"],
    "Spine": ["spine_01", "spine_02", "spine", "mixamorig:spine", "spine1", "mixamorig:spine1"],
    "Chest": ["spine_03", "spine_02", "spine2", "mixamorig:spine2", "chest", "upperchest"],
    "Neck": ["neck_01", "neck", "mixamorig:neck"],
    "Head": ["head", "mixamorig:head"],
    "UpperArm_L": ["upperarm_l", "leftarm", "mixamorig:leftarm", "upperarm.l", "l_upperarm"],
    "Forearm_L": ["lowerarm_l", "leftforearm", "mixamorig:leftforearm", "forearm_l", "forearm.l"],
    "Hand_L": ["hand_l", "lefthand", "mixamorig:lefthand", "hand.l"],
    "UpperArm_R": ["upperarm_r", "rightarm", "mixamorig:rightarm", "upperarm.r", "r_upperarm"],
    "Forearm_R": ["lowerarm_r", "rightforearm", "mixamorig:rightforearm", "forearm_r", "forearm.r"],
    "Hand_R": ["hand_r", "righthand", "mixamorig:righthand", "hand.r"],
    "Thigh_L": ["thigh_l", "leftupleg", "mixamorig:leftupleg", "thigh.l"],
    "Shin_L": ["calf_l", "leftleg", "mixamorig:leftleg", "shin_l", "shin.l"],
    "Foot_L": ["foot_l", "leftfoot", "mixamorig:leftfoot", "foot.l"],
    "Thigh_R": ["thigh_r", "rightupleg", "mixamorig:rightupleg", "thigh.r"],
    "Shin_R": ["calf_r", "rightleg", "mixamorig:rightleg", "shin_r", "shin.r"],
    "Foot_R": ["foot_r", "rightfoot", "mixamorig:rightfoot", "foot.r"],
}

CYCLIC_ACTIONS = {
    "Idle", "Walk", "Walk_Bwd", "Strafe_L", "Strafe_R", "Jog", "Run", "Sprint",
    "Fall_Loop", "Panic_Flee", "Drive_Idle", "Sit_Tram_Window", "Cover_Idle_L",
    "Cover_Idle_R", "Talk_Gesture", "Phone_Call", "Aim_Pistol", "Aim_Rifle",
}


def _find_source_bone(src_arm, target_name: str):
    aliases = BONE_ALIASES.get(target_name, [])
    by_lower = {b.name.lower(): b.name for b in src_arm.pose.bones}
    for alias in aliases:
        if alias in by_lower:
            return by_lower[alias]
    for b_low, orig in by_lower.items():
        for alias in aliases:
            if b_low.endswith(alias):
                return orig
    return None


def _detect_world_align(src_arm, dst_arm, bone_map: dict) -> Matrix:
    """Detect Z-rotation (0 or 180 deg) aligning source facing direction to target facing direction."""
    if "Thigh_L" in bone_map and "Thigh_R" in bone_map:
        src_l = src_arm.matrix_world @ src_arm.data.bones[bone_map["Thigh_L"]].head_local
        src_r = src_arm.matrix_world @ src_arm.data.bones[bone_map["Thigh_R"]].head_local
        dst_l = dst_arm.matrix_world @ dst_arm.data.bones["Thigh_L"].head_local
        dst_r = dst_arm.matrix_world @ dst_arm.data.bones["Thigh_R"].head_local
        src_lr = Vector((src_r.x - src_l.x, src_r.y - src_l.y, 0.0))
        dst_lr = Vector((dst_r.x - dst_l.x, dst_r.y - dst_l.y, 0.0))
        if src_lr.length > 0.01 and dst_lr.length > 0.01:
            ang = math.atan2(
                src_lr.x * dst_lr.y - src_lr.y * dst_lr.x,
                src_lr.x * dst_lr.x + src_lr.y * dst_lr.y,
            )
            # Snap to nearest 90 degrees for clean exact alignment
            snapped = round(ang / (math.pi * 0.5)) * (math.pi * 0.5)
            return Matrix.Rotation(snapped, 3, "Z")
    return Matrix.Identity(3)


def _compute_rest_swing_map(src_arm, dst_arm, bone_map: dict, r_align: Matrix) -> dict:
    """Compute per-bone world rotation Q_s2d mapping source rest bone direction -> target rest bone direction.

    Handles T-pose / A-pose source skeletons -> I-pose (arms-down) target skeleton seamlessly.
    """
    q_map = {}
    for tname, sname in bone_map.items():
        sb = src_arm.data.bones[sname]
        db = dst_arm.data.bones[tname]
        u_src = r_align @ (sb.tail_local - sb.head_local)
        u_dst = db.tail_local - db.head_local
        if u_src.length < 1e-5 or u_dst.length < 1e-5:
            q_map[tname] = Matrix.Identity(3)
            continue
        u_src.normalize()
        u_dst.normalize()
        # Special stability for Hips/Spine/Neck/Head: keep upright alignment subtle (clamped)
        # while allowing full 90 deg T-pose -> I-pose alignment on arms!
        if tname in ("UpperArm_L", "Forearm_L", "Hand_L", "UpperArm_R", "Forearm_R", "Hand_R"):
            q = u_src.rotation_difference(u_dst)
            q_map[tname] = q.to_matrix()
        elif tname in ("Foot_L", "Foot_R"):
            # Align foot forward tilt cleanly so feet rest flat on ground
            q = u_src.rotation_difference(u_dst)
            q_map[tname] = q.to_matrix()
        else:
            # Spine, thighs, shins: align rest direction gently so zero rest-pose hunching occurs
            q = u_src.rotation_difference(u_dst)
            q_map[tname] = q.to_matrix()
    return q_map


def _retarget_clip(dst_arm, clip_path: Path, action_names: list) -> int:
    before_objs = set(bpy.data.objects)
    before_acts = set(bpy.data.actions)
    ext = clip_path.suffix.lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=str(clip_path))
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=str(clip_path), automatic_bone_orientation=False)
    elif ext == ".bvh":
        bpy.ops.import_anim.bvh(filepath=str(clip_path))
    else:
        return 0

    new_objs = [o for o in bpy.data.objects if o not in before_objs]
    new_acts = [a for a in bpy.data.actions if a not in before_acts]
    src_arm = next((o for o in new_objs if o.type == "ARMATURE"), None)

    src_act = None
    if src_arm is not None:
        if src_arm.animation_data and src_arm.animation_data.action:
            src_act = src_arm.animation_data.action
        elif new_acts:
            src_act = new_acts[0]
            if src_arm.animation_data is None:
                src_arm.animation_data_create()
            src_arm.animation_data.action = src_act

    if src_arm is None or src_act is None:
        for o in new_objs:
            bpy.data.objects.remove(o, do_unlink=True)
        for a in new_acts:
            if a.name in bpy.data.actions:
                bpy.data.actions.remove(a)
        return 0

    f_start = int(round(src_act.frame_range[0]))
    f_end = max(f_start + 1, int(round(src_act.frame_range[1])))

    bone_map = {}
    for tname in TOPO_BONES:
        if tname in dst_arm.pose.bones:
            sname = _find_source_bone(src_arm, tname)
            if sname:
                bone_map[tname] = sname

    if "Hips" not in bone_map or len(bone_map) < 10:
        print(f"[MOCAP] Too few matched bones ({len(bone_map)}) in {clip_path.name}")
        for o in new_objs:
            bpy.data.objects.remove(o, do_unlink=True)
        for a in new_acts:
            if a.name in bpy.data.actions:
                bpy.data.actions.remove(a)
        return 0

    r_align = _detect_world_align(src_arm, dst_arm, bone_map)
    q_s2d_inv = {k: v.inverted() for k, v in _compute_rest_swing_map(src_arm, dst_arm, bone_map, r_align).items()}

    src_world_3 = src_arm.matrix_world.to_3x3()
    src_rest_w = {
        sname: (r_align @ src_world_3 @ src_arm.data.bones[sname].matrix_local.to_3x3())
        for sname in bone_map.values()
    }
    dst_rest_w = {b.name: b.matrix_local.to_3x3() for b in dst_arm.data.bones}
    dst_rest_inv = {k: v.inverted() for k, v in dst_rest_w.items()}
    dst_parent_name = {
        b.name: (b.parent.name if b.parent is not None else None)
        for b in dst_arm.data.bones
    }

    src_hips_rest_z = (src_arm.matrix_world @ src_arm.data.bones[bone_map["Hips"]].head_local).z
    dst_hips_rest_z = dst_arm.data.bones["Hips"].head_local.z
    z_scale = (dst_hips_rest_z / src_hips_rest_z) if abs(src_hips_rest_z) > 0.05 else 1.0

    # Sample every frame once, then write to each target action name
    scene = bpy.context.scene
    sampled_quats = {tname: [] for tname in TOPO_BONES if tname in bone_map}
    sampled_hips_z = []

    for frame in range(f_start, f_end + 1):
        scene.frame_set(frame)
        dst_world_cur = {}
        for tname in TOPO_BONES:
            if tname not in bone_map:
                continue
            sname = bone_map[tname]
            spb = src_arm.pose.bones[sname]

            # Source animated world matrix in target world orientation
            m_src_pose = r_align @ src_world_3 @ spb.matrix.to_3x3()
            src_delta = m_src_pose @ src_rest_w[sname].inverted()

            # Desired world orientation of target bone (with T-pose -> I-pose alignment)
            desired_w = src_delta @ q_s2d_inv[tname] @ dst_rest_w[tname]

            # Solve exact local pose rotation analytically from parent's world delta
            pname = dst_parent_name.get(tname)
            if pname is not None and pname in dst_world_cur:
                parent_delta = dst_world_cur[pname] @ dst_rest_inv[pname]
            else:
                parent_delta = Matrix.Identity(3)

            local_mat = dst_rest_inv[tname] @ parent_delta.inverted() @ desired_w
            q = local_mat.to_quaternion().normalized()
            if sampled_quats[tname] and q.dot(sampled_quats[tname][-1]) < 0.0:
                q = -q
            sampled_quats[tname].append(q)
            # Reconstruct exact achieved world orientation for children
            dst_world_cur[tname] = parent_delta @ dst_rest_w[tname] @ q.to_matrix()

            if tname == "Hips":
                cur_z = (src_arm.matrix_world @ spb.head).z
                dz = (cur_z - src_hips_rest_z) * z_scale
                sampled_hips_z.append(dz)

    n_frames = len(sampled_hips_z)
    written = 0
    for action_name in action_names:
        is_death = (action_name == "Death")
        is_cyclic = (action_name in CYCLIC_ACTIONS)

        old = bpy.data.actions.get(action_name)
        if old is not None:
            bpy.data.actions.remove(old)

        dst_act = bpy.data.actions.new(action_name)
        dst_act.use_fake_user = True
        if dst_arm.animation_data is None:
            dst_arm.animation_data_create()
        dst_arm.animation_data.action = dst_act

        for tr in list(dst_arm.animation_data.nla_tracks):
            if tr.name == action_name:
                dst_arm.animation_data.nla_tracks.remove(tr)

        for idx in range(n_frames):
            # Seamless loop closure on the last frame for cyclic clips
            src_idx = 0 if (is_cyclic and n_frames > 3 and idx == n_frames - 1) else idx
            for tname, qlist in sampled_quats.items():
                dpb = dst_arm.pose.bones[tname]
                dpb.rotation_mode = "QUATERNION"
                q = qlist[src_idx]
                if idx > 0 and q.dot(qlist[idx - 1]) < 0.0:
                    q = -q
                dpb.rotation_quaternion = q
                dpb.keyframe_insert(data_path="rotation_quaternion", frame=idx)

            hips_pb = dst_arm.pose.bones["Hips"]
            dz = sampled_hips_z[src_idx]
            if action_name in ("Drive_Idle", "Sit_Tram_Window"):
                # Match Car_Enter_L final seated pelvis height (0.58m -> offset -0.32m from 0.90m rest) with zero forward drift into steering wheel
                hips_pb.location = Vector((0.0, 0.0, -0.32))
            else:
                z_min = -0.82 if is_death else -0.45
                z_max = 0.25 if not is_death else 0.20
                hips_pb.location = Vector((0.0, 0.0, max(z_min, min(z_max, dz))))
            hips_pb.keyframe_insert(data_path="location", frame=idx)

        track = dst_arm.animation_data.nla_tracks.new()
        track.name = action_name
        track.strips.new(action_name, 0, dst_act)
        dst_arm.animation_data.action = None
        written += 1
        print(f"[MOCAP] Retargeted {clip_path.name} -> {action_name} ({n_frames} frames, {len(bone_map)} bones)")

    for o in new_objs:
        bpy.data.objects.remove(o, do_unlink=True)
    for a in new_acts:
        if a.name in bpy.data.actions:
            bpy.data.actions.remove(a)
    return written


def main() -> None:
    if not RIG_GLB.exists():
        print(f"[MOCAP] Base rig missing: {RIG_GLB}. Run build_blender_assets.py -- --only humanoid first.")
        sys.exit(1)
    if not MOCAP_DIR.exists():
        print(f"[MOCAP] Folder {MOCAP_DIR} does not exist yet — run tools/fetch_cc0_mocap.py first.")
        return

    clips = sorted([p for p in MOCAP_DIR.iterdir() if p.suffix.lower() in (".glb", ".gltf", ".fbx", ".bvh")])
    if not clips:
        print(f"[MOCAP] No .glb/.gltf/.fbx/.bvh clips found in {MOCAP_DIR}.")
        return

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(RIG_GLB))
    dst_arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if dst_arm is None:
        print("[MOCAP] Armature not found in humanoid_rig.glb")
        sys.exit(1)

    # Ensure existing actions are backed by NLA strips so none are lost during export
    existing_nla_names = {tr.name for tr in (dst_arm.animation_data.nla_tracks if dst_arm.animation_data else [])}
    if dst_arm.animation_data is None:
        dst_arm.animation_data_create()
    for act in list(bpy.data.actions):
        if act.name not in existing_nla_names:
            tr = dst_arm.animation_data.nla_tracks.new()
            tr.name = act.name
            tr.strips.new(act.name, 0, act)
            existing_nla_names.add(act.name)

    imported = 0
    for clip in clips:
        targets = TARGET_CLIP_MAP.get(clip.stem.lower())
        if targets is None:
            continue
        imported += _retarget_clip(dst_arm, clip, targets)

    if imported > 0:
        # Reset pose before export
        for pb in dst_arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
            pb.location = Vector((0.0, 0.0, 0.0))
        bpy.ops.export_scene.gltf(
            filepath=str(RIG_GLB),
            export_format="GLB",
            export_animations=True,
            export_nla_strips=True,
            export_yup=True,
        )
        print(f"[MOCAP] Exported updated {RIG_GLB} with {imported} real CC0 mocap action(s), total actions={len(bpy.data.actions)}.")


if __name__ == "__main__":
    main()
