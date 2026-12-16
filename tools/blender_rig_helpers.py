"""Master 17-bone HumanoidRig builder, clean skin-weight helpers, and 30-FPS action baker.

Conventions (Barnaul: Smena Okonchena - Godot 4.7.2):
  - Scale: 1 Blender unit = 1 meter (METRIC, scale_length = 1.0).
  - Axes in Blender: +X = Right, +Y = Forward (becomes -Z in Godot), +Z = Up.
  - Feet rest on Z = 0.0, total rig height = 1.78 m.
  - All exported objects have Scale & Rotation applied.
"""
import math
from typing import Dict, Iterable, List, Optional, Tuple

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

# Exact 17-bone hierarchy and coordinates: (name, parent, head_xyz, tail_xyz)
HUMANOID_BONE_DEFS: List[Tuple[str, Optional[str], Tuple[float, float, float], Tuple[float, float, float]]] = [
    ("Hips", None, (0.0, 0.0, 0.90), (0.0, 0.0, 1.03)),
    ("Spine", "Hips", (0.0, 0.0, 1.03), (0.0, 0.0, 1.21)),
    ("Chest", "Spine", (0.0, 0.0, 1.21), (0.0, 0.0, 1.44)),
    ("Neck", "Chest", (0.0, 0.0, 1.44), (0.0, 0.0, 1.53)),
    ("Head", "Neck", (0.0, 0.0, 1.53), (0.0, 0.0, 1.78)),
    ("UpperArm_L", "Chest", (-0.205, 0.0, 1.40), (-0.23, 0.0, 1.14)),
    ("Forearm_L", "UpperArm_L", (-0.23, 0.0, 1.14), (-0.24, 0.0, 0.90)),
    ("Hand_L", "Forearm_L", (-0.24, 0.0, 0.90), (-0.24, 0.0, 0.78)),
    ("UpperArm_R", "Chest", (0.205, 0.0, 1.40), (0.23, 0.0, 1.14)),
    ("Forearm_R", "UpperArm_R", (0.23, 0.0, 1.14), (0.24, 0.0, 0.90)),
    ("Hand_R", "Forearm_R", (0.24, 0.0, 0.90), (0.24, 0.0, 0.78)),
    ("Thigh_L", "Hips", (-0.098, 0.0, 0.90), (-0.10, 0.0, 0.49)),
    ("Shin_L", "Thigh_L", (-0.10, 0.0, 0.49), (-0.10, 0.0, 0.09)),
    ("Foot_L", "Shin_L", (-0.10, 0.0, 0.09), (-0.10, 0.15, 0.02)),
    ("Thigh_R", "Hips", (0.098, 0.0, 0.90), (0.10, 0.0, 0.49)),
    ("Shin_R", "Thigh_R", (0.10, 0.0, 0.49), (0.10, 0.0, 0.09)),
    ("Foot_R", "Shin_R", (0.10, 0.0, 0.09), (0.10, 0.15, 0.02)),
]


def setup_scene_units(fps: int = 30) -> None:
    """Configure metric 1m units and 30 FPS on the active scene."""
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = fps
    scene.render.fps_base = 1.0


def apply_scale_rotation(obj: bpy.types.Object) -> None:
    """Apply Rotation and Scale transforms cleanly on an object."""
    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)


def create_humanoid_rig(name: str = "HumanoidRig") -> bpy.types.Object:
    """Create the canonical 17-bone HumanoidRig armature in Blender."""
    setup_scene_units(fps=30)

    arm_data = bpy.data.armatures.new(name)
    arm_data.display_type = "OCTAHEDRAL"
    arm_obj = bpy.data.objects.new(name, arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)

    bpy.ops.object.mode_set(mode="EDIT")
    ebones = {}
    for bname, parent_name, head, tail in HUMANOID_BONE_DEFS:
        eb = arm_data.edit_bones.new(bname)
        eb.head = Vector(head)
        eb.tail = Vector(tail)
        eb.use_connect = False
        eb.use_deform = True
        if parent_name:
            eb.parent = ebones[parent_name]
        ebones[bname] = eb

    bpy.ops.object.mode_set(mode="OBJECT")
    apply_scale_rotation(arm_obj)

    arm_obj.animation_data_create()
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
        pb.scale = Vector((1.0, 1.0, 1.0))

    return arm_obj


# ---------------------------------------------------------------------------
# Clean Skin Weight Helpers (glTF / Godot 4.7.2 max-4-influences safe)
# ---------------------------------------------------------------------------

def smoothstep(edge0: float, edge1: float, x: float) -> float:
    """Hermite smoothstep interpolation in [0, 1]."""
    if edge1 == edge0:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def ensure_bone_vertex_groups(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object) -> Dict[str, bpy.types.VertexGroup]:
    """Create or fetch vertex groups for every deform bone in arm_obj."""
    vgs: Dict[str, bpy.types.VertexGroup] = {}
    for bone in arm_obj.data.bones:
        if not bone.use_deform:
            continue
        vg = mesh_obj.vertex_groups.get(bone.name)
        if vg is None:
            vg = mesh_obj.vertex_groups.new(name=bone.name)
        vgs[bone.name] = vg
    return vgs


def assign_normalized_weights(
    vgs: Dict[str, bpy.types.VertexGroup],
    vidx: int,
    weights: Dict[str, float],
    max_influences: int = 4,
    min_weight: float = 1e-4,
) -> None:
    """Prune tiny weights, cap influences at 4 (glTF requirement), normalize to 1.0, and assign."""
    filtered = [(bname, float(w)) for bname, w in weights.items() if w > min_weight and bname in vgs]
    if not filtered:
        return
    filtered.sort(key=lambda item: item[1], reverse=True)
    filtered = filtered[:max_influences]
    total = sum(w for _, w in filtered)
    if total <= 1e-6:
        return
    for bname, w in filtered:
        vgs[bname].add([vidx], w / total, "REPLACE")


def assign_region_weights(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object,
    vert_region: Dict[int, Tuple[str, Vector]],
    max_influences: int = 4,
) -> Dict[str, int]:
    """Assign smooth dual-bone joint-blended weights across canonical humanoid regions.

    Supported regions:
      - 'head_rigid', 'neck', 'torso', 'arm_L', 'arm_R', 'leg_L', 'leg_R'
      - 'rigid:<BoneName>' for 100% rigid attachment to a single bone.
    """
    vgs = ensure_bone_vertex_groups(mesh_obj, arm_obj)

    for vidx, (rname, co) in vert_region.items():
        x, _y, z = co.x, co.y, co.z

        if rname.startswith("rigid:"):
            target_bone = rname.split(":", 1)[1]
            assign_normalized_weights(vgs, vidx, {target_bone: 1.0}, max_influences=max_influences)

        elif rname == "head_rigid":
            if z < 1.555:
                t = smoothstep(1.525, 1.555, z)
                assign_normalized_weights(vgs, vidx, {"Neck": 1.0 - t, "Head": t}, max_influences)
            else:
                assign_normalized_weights(vgs, vidx, {"Head": 1.0}, max_influences)

        elif rname == "neck":
            if z < 1.475:
                t = smoothstep(1.425, 1.475, z)
                assign_normalized_weights(vgs, vidx, {"Chest": 1.0 - t, "Neck": t}, max_influences)
            else:
                t = smoothstep(1.505, 1.550, z)
                assign_normalized_weights(vgs, vidx, {"Neck": 1.0 - t, "Head": t}, max_influences)

        elif rname == "torso":
            if z < 1.075:
                t = smoothstep(0.985, 1.075, z)
                assign_normalized_weights(vgs, vidx, {"Hips": 1.0 - t, "Spine": t}, max_influences)
            elif z < 1.260:
                t = smoothstep(1.165, 1.260, z)
                assign_normalized_weights(vgs, vidx, {"Spine": 1.0 - t, "Chest": t}, max_influences)
            elif z < 1.445:
                assign_normalized_weights(vgs, vidx, {"Chest": 1.0}, max_influences)
            else:
                t = smoothstep(1.445, 1.495, z)
                assign_normalized_weights(vgs, vidx, {"Chest": 1.0 - t, "Neck": t}, max_influences)

        elif rname in ("arm_L", "arm_R"):
            side = "L" if rname == "arm_L" else "R"
            ua, fa, hd = f"UpperArm_{side}", f"Forearm_{side}", f"Hand_{side}"
            if z > 1.335:
                t_z = smoothstep(1.335, 1.430, z)
                t_x = 1.0 - smoothstep(0.165, 0.215, abs(x))
                w_chest = max(0.0, min(0.65, 0.50 * t_z + 0.35 * t_x))
                assign_normalized_weights(vgs, vidx, {"Chest": w_chest, ua: 1.0 - w_chest}, max_influences)
            elif z > 1.095:
                t = smoothstep(1.095, 1.185, z)
                assign_normalized_weights(vgs, vidx, {fa: 1.0 - t, ua: t}, max_influences)
            elif z > 0.875:
                t = smoothstep(0.875, 0.920, z)
                assign_normalized_weights(vgs, vidx, {hd: 1.0 - t, fa: t}, max_influences)
            else:
                assign_normalized_weights(vgs, vidx, {hd: 1.0}, max_influences)

        elif rname in ("leg_L", "leg_R"):
            side = "L" if rname == "leg_L" else "R"
            th, sh, ft = f"Thigh_{side}", f"Shin_{side}", f"Foot_{side}"
            if z > 0.825:
                t = smoothstep(0.825, 0.920, z)
                assign_normalized_weights(vgs, vidx, {th: 1.0 - 0.55 * t, "Hips": 0.55 * t}, max_influences)
            elif z > 0.435:
                t = smoothstep(0.435, 0.545, z)
                assign_normalized_weights(vgs, vidx, {sh: 1.0 - t, th: t}, max_influences)
            elif z > 0.068:
                t = smoothstep(0.068, 0.115, z)
                assign_normalized_weights(vgs, vidx, {ft: 1.0 - t, sh: t}, max_influences)
            else:
                assign_normalized_weights(vgs, vidx, {ft: 1.0}, max_influences)

    return validate_skin_weights(mesh_obj, arm_obj)


def validate_skin_weights(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object) -> Dict[str, int]:
    """Verify every vertex has normalized weights on deform bones (1..4 influences)."""
    deform_names = {b.name for b in arm_obj.data.bones if b.use_deform}
    vg_names = {vg.index: vg.name for vg in mesh_obj.vertex_groups}

    unweighted = 0
    over_limit = 0
    unnormalized = 0
    for v in mesh_obj.data.vertices:
        active = [g for g in v.groups if vg_names.get(g.group) in deform_names and g.weight > 1e-4]
        if not active:
            unweighted += 1
            continue
        if len(active) > 4:
            over_limit += 1
        total = sum(g.weight for g in active)
        if abs(total - 1.0) > 1e-2:
            unnormalized += 1

    return {
        "total_verts": len(mesh_obj.data.vertices),
        "unweighted": unweighted,
        "over_4_influences": over_limit,
        "unnormalized": unnormalized,
    }


def bind_mesh_to_rig(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object) -> None:
    """Parent a skinned mesh to HumanoidRig and attach an Armature modifier."""
    apply_scale_rotation(mesh_obj)
    mesh_obj.parent = arm_obj
    for mod in list(mesh_obj.modifiers):
        if mod.type == "ARMATURE":
            mesh_obj.modifiers.remove(mod)
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True


# ---------------------------------------------------------------------------
# Universal 30-FPS Animation Action Builder
# ---------------------------------------------------------------------------

def iter_action_fcurves(act: bpy.types.Action) -> Iterable[bpy.types.FCurve]:
    """Yield F-curves across both legacy Action.fcurves and Blender 5.x Action layers."""
    seen = set()
    if hasattr(act, "fcurves") and act.fcurves:
        for fc in act.fcurves:
            if id(fc) not in seen:
                seen.add(id(fc))
                yield fc
    if hasattr(act, "layers"):
        for layer in act.layers:
            for strip in getattr(layer, "strips", ()):
                for bag in getattr(strip, "channelbags", ()):
                    for fc in getattr(bag, "fcurves", ()):
                        if id(fc) not in seen:
                            seen.add(id(fc))
                            yield fc


def smooth_action_fcurves(act: bpy.types.Action) -> None:
    """Set BEZIER + AUTO_CLAMPED handles on all keyframes of an action."""
    for fc in iter_action_fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = "BEZIER"
            kp.handle_left_type = "AUTO_CLAMPED"
            kp.handle_right_type = "AUTO_CLAMPED"
        fc.update()


def reset_pose_to_rest(arm_obj: bpy.types.Object) -> None:
    """Reset all pose bones to identity quaternion and zero location."""
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.scale = Vector((1.0, 1.0, 1.0))


def _topological_bone_order(arm_obj: bpy.types.Object) -> Tuple[List[str], Dict[str, Optional[str]]]:
    """Return bones in parent-before-child order along with parent map."""
    bones = list(arm_obj.data.bones)
    parent_map = {b.name: (b.parent.name if b.parent else None) for b in bones}
    order: List[str] = []
    remaining = [b.name for b in bones]
    placed = set()
    while remaining:
        progressed = False
        next_rem = []
        for bname in remaining:
            p = parent_map[bname]
            if p is None or p in placed:
                order.append(bname)
                placed.add(bname)
                progressed = True
            else:
                next_rem.append(bname)
        if not progressed:
            order.extend(next_rem)
            break
        remaining = next_rem
    return order, parent_map


def make_action(
    arm_obj: bpy.types.Object,
    name: str,
    frames_poses: Dict[int, Dict[str, Tuple]],
    fps: int = 30,
    add_nla: bool = True,
) -> bpy.types.Action:
    """Bake a 30-FPS Action from world-space Euler degree poses onto arm_obj.

    Args:
      arm_obj: Target Armature object (e.g. HumanoidRig).
      name: Action and NLA track name.
      frames_poses: Mapping {frame_int: {bone_name: (rx, ry, rz) or ((rx, ry, rz), (lx, ly, lz))}}.
        World-Axis Rotations (Blender: +X=Right, +Y=Forward, +Z=Up):
          +rx: torso leans BACK, hanging limb swings FORWARD (+Y)
          -rx: torso leans FORWARD, hanging limb swings BACK (-Y)
          +ry: torso leans RIGHT (+X), hanging limb abducts LEFT (-X)
          -ry: torso leans LEFT (-X),  hanging limb abducts RIGHT (+X)
          +rz: yaw LEFT (+Y -> -X),    -rz: yaw RIGHT (+Y -> +X)
      fps: Scene FPS (default 30).
      add_nla: Push action onto an NLA track so glTF exports all clips cleanly.
    """
    setup_scene_units(fps=fps)
    arm_obj.animation_data_create()
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"

    rest_mats = {b.name: b.matrix_local.to_3x3() for b in arm_obj.data.bones}
    bone_order, parent_map = _topological_bone_order(arm_obj)

    existing = bpy.data.actions.get(name)
    if existing is not None:
        bpy.data.actions.remove(existing, do_unlink=True)

    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm_obj.animation_data.action = act

    prev_quats: Dict[str, Quaternion] = {}
    sorted_frames = sorted(frames_poses.items(), key=lambda kv: kv[0])

    for frame, pose_dict in sorted_frames:
        world_rots: Dict[str, Matrix] = {}
        posed_arm: Dict[str, Matrix] = {}

        for bname in bone_order:
            pb = arm_obj.pose.bones[bname]
            p_name = parent_map[bname]
            B = rest_mats[bname]

            if bname in pose_dict:
                val = pose_dict[bname]
                if isinstance(val, (tuple, list)) and len(val) == 2 and isinstance(val[0], (tuple, list)):
                    deg_xyz, loc = val
                else:
                    deg_xyz, loc = val, None
                rx, ry, rz = (math.radians(a) for a in deg_xyz)
                wrot = Euler((rx, ry, rz), "XYZ").to_matrix()
            else:
                wrot = world_rots[p_name] if p_name else Matrix.Identity(3)
                loc = None

            world_rots[bname] = wrot
            A_target = wrot @ B
            if p_name:
                A_parent = posed_arm[p_name]
                L_rest = rest_mats[p_name].inverted() @ B
                R_local = (A_parent @ L_rest).inverted() @ A_target
            else:
                R_local = B.inverted() @ A_target
            posed_arm[bname] = A_target

            q = R_local.to_quaternion()
            # Shortest-path quaternion continuity (invert when dot < 0 to prevent 360-deg twist)
            if bname in prev_quats and q.dot(prev_quats[bname]) < 0.0:
                q = -q
            prev_quats[bname] = q.copy()

            pb.rotation_quaternion = q
            if loc is not None:
                pb.location = B.inverted() @ Vector(loc)
            else:
                pb.location = Vector((0.0, 0.0, 0.0))

            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
            if bname == "Hips":
                pb.keyframe_insert(data_path="location", frame=frame)

    smooth_action_fcurves(act)

    if add_nla:
        old_track = arm_obj.animation_data.nla_tracks.get(name)
        if old_track is not None:
            arm_obj.animation_data.nla_tracks.remove(old_track)
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = name
        start_frame = int(sorted_frames[0][0]) if sorted_frames else 0
        track.strips.new(name, start_frame, act)

    arm_obj.animation_data.action = None
    reset_pose_to_rest(arm_obj)
    return act
