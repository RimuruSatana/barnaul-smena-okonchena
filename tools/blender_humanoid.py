"""Realistic stylized humanoid character rig, 39 smooth 30-FPS animations, and headwear/accessories.

Exports to assets/blender/:
  - humanoid_rig.glb (17-bone Armature + smooth organic CharacterMesh with 9 materials + 39 Bezier actions)
  - hat_cap.glb
  - hat_helmet.glb
  - hat_ushanka.glb
  - acc_glasses.glb
  - acc_dps_vest.glb
"""
import math

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

from blender_common import (
    bm_add_beveled_box,
    bm_add_box,
    bm_add_cyl,
    clear_scene,
    export_glb,
    finalize_bmesh,
    make_mat,
    new_mesh_obj,
)


# ---------------------------------------------------------------------------
# Organic BMesh Helpers (Lofting, UV Spheres, Smooth Surfaces)
# ---------------------------------------------------------------------------

def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge1 == edge0:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def _bm_add_loft(
    bm: bmesh.types.BMesh,
    rings: list,
    segs: int = 16,
    cap_bottom: bool = True,
    cap_top: bool = True,
    shape_fn=None,
    smooth: bool = True,
) -> list:
    """Create a smooth organic lofted mesh from a sequence of elliptical cross-section rings.

    Each ring is a tuple: (cx, cy, cz, rx, ry, mat_idx)
    Optional shape_fn(ring_idx, theta, rx, ry) -> (dx, dy, dz) overrides local ring offset.
    Returns all created BMVerts.
    """
    ring_verts = []
    all_verts = []

    for r_idx, ring in enumerate(rings):
        cx, cy, cz, rx, ry, _mat_idx = ring
        r_vs = []
        for s in range(segs):
            theta = (2.0 * math.pi * s) / segs
            if shape_fn is not None:
                dx, dy, dz = shape_fn(r_idx, theta, rx, ry)
            else:
                dx = math.cos(theta) * rx
                dy = math.sin(theta) * ry
                dz = 0.0
            v = bm.verts.new((cx + dx, cy + dy, cz + dz))
            r_vs.append(v)
            all_verts.append(v)
        ring_verts.append(r_vs)

    # Connect adjacent rings with clean quad strips
    for r_idx in range(len(rings) - 1):
        r0 = ring_verts[r_idx]
        r1 = ring_verts[r_idx + 1]
        mat_idx = rings[r_idx][5]
        for s in range(segs):
            sn = (s + 1) % segs
            try:
                f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                f.material_index = mat_idx
                f.smooth = smooth
            except ValueError:
                pass

    # Cap bottom with center pole
    if cap_bottom and ring_verts:
        cx, cy, cz, _rx, _ry, mat_idx = rings[0]
        pole = bm.verts.new((cx, cy, cz))
        all_verts.append(pole)
        r0 = ring_verts[0]
        for s in range(segs):
            sn = (s + 1) % segs
            try:
                f = bm.faces.new((pole, r0[sn], r0[s]))
                f.material_index = mat_idx
                f.smooth = smooth
            except ValueError:
                pass

    # Cap top with center pole
    if cap_top and ring_verts:
        cx, cy, cz, _rx, _ry, mat_idx = rings[-1]
        pole = bm.verts.new((cx, cy, cz))
        all_verts.append(pole)
        rn = ring_verts[-1]
        for s in range(segs):
            sn = (s + 1) % segs
            try:
                f = bm.faces.new((pole, rn[s], rn[sn]))
                f.material_index = mat_idx
                f.smooth = smooth
            except ValueError:
                pass

    return all_verts


def _bm_add_sphere(
    bm: bmesh.types.BMesh,
    center,
    scale_xyz,
    mat_idx: int = 0,
    u_segs: int = 14,
    v_segs: int = 10,
    rot_euler=(0.0, 0.0, 0.0),
    smooth: bool = True,
) -> list:
    sx, sy, sz = scale_xyz
    xf = (
        Matrix.Translation(Vector(center))
        @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
        @ Matrix.Diagonal(Vector((sx, sy, sz, 1.0)))
    )
    res = bmesh.ops.create_uvsphere(bm, u_segments=u_segs, v_segments=v_segs, radius=1.0, matrix=xf)
    verts = res["verts"]
    vset = set(verts)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx
            f.smooth = smooth
    return verts


def _bm_add_smooth_box(
    bm: bmesh.types.BMesh,
    center,
    size,
    mat_idx: int = 0,
    rot_euler=(0.0, 0.0, 0.0),
    bevel: float = 0.008,
    segments: int = 2,
    smooth: bool = True,
) -> list:
    vs = bm_add_beveled_box(bm, center, size, bevel=bevel, mat_idx=mat_idx, rot_euler=rot_euler, segments=segments)
    vset = set(vs)
    for f in bm.faces:
        if f.is_valid and all(v in vset for v in f.verts):
            f.smooth = smooth
    return vs


# ---------------------------------------------------------------------------
# Blender 5.3 Safe F-Curve Bezier Smoothing
# ---------------------------------------------------------------------------

def _iter_action_fcurves(act):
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


def _smooth_action_fcurves(act) -> None:
    for fc in _iter_action_fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = "BEZIER"
            kp.handle_left_type = "AUTO_CLAMPED"
            kp.handle_right_type = "AUTO_CLAMPED"
        fc.update()


# ---------------------------------------------------------------------------
# 1. REALISTIC STYLIZED HUMANOID RIG + 39 SMOOTH 30-FPS ANIMATIONS
# ---------------------------------------------------------------------------

def _build_humanoid_rig() -> None:
    clear_scene()
    bpy.context.scene.render.fps = 30

    # 9 exact material slots
    m_skin = make_mat("Skin", (0.84, 0.65, 0.52), roughness=0.62)                                  # 0
    m_jacket = make_mat("Jacket", (0.18, 0.23, 0.31), roughness=0.72)                              # 1
    m_pants = make_mat("Pants", (0.13, 0.16, 0.22), roughness=0.80)                                # 2
    m_hair = make_mat("Hair", (0.15, 0.10, 0.07), roughness=0.82)                                  # 3
    m_shirt = make_mat("Shirt", (0.76, 0.78, 0.80), roughness=0.78)                                # 4
    m_shoes = make_mat("Shoes", (0.11, 0.09, 0.08), roughness=0.55)                                # 5
    m_eye_white = make_mat("EyeWhite", (0.94, 0.94, 0.92), roughness=0.25)                         # 6
    m_eye_iris = make_mat("EyeIris", (0.14, 0.11, 0.09), roughness=0.15)                           # 7
    m_metal = make_mat("MetalTrim", (0.62, 0.64, 0.68), roughness=0.35, metallic=0.75)             # 8

    # Create 17-bone Armature (exact names preserved for Godot BoneAttachment3D & _AimChestModifier)
    arm_data = bpy.data.armatures.new("Armature")
    arm_obj = bpy.data.objects.new("Armature", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.object.mode_set(mode="EDIT")

    # Facing +Y in Blender -> -Z in Godot; -X is Left, +X is Right; total height ~1.78m
    bone_defs = [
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

    ebones = {}
    for bname, parent_name, head, tail in bone_defs:
        eb = arm_data.edit_bones.new(bname)
        eb.head = Vector(head)
        eb.tail = Vector(tail)
        eb.use_connect = False
        if parent_name:
            eb.parent = ebones[parent_name]
        ebones[bname] = eb

    bpy.ops.object.mode_set(mode="OBJECT")

    # Build CharacterMesh with 9 material slots
    char_obj = new_mesh_obj(
        "CharacterMesh",
        [m_skin, m_jacket, m_pants, m_hair, m_shirt, m_shoes, m_eye_white, m_eye_iris, m_metal],
    )
    bm = bmesh.new()

    # Track region membership for clean chain-aware dual-bone weight blending
    region_verts = {
        "torso": [],
        "head_rigid": [],
        "neck": [],
        "arm_L": [],
        "arm_R": [],
        "leg_L": [],
        "leg_R": [],
    }

    # ------------------------------------------------------------------
    # A. TORSO (Continuous organic loft: pelvis -> waist -> chest -> shoulders)
    # ------------------------------------------------------------------
    # Broad shoulders (~0.42m), natural waist (~0.30m), hips (~0.33m)
    torso_rings = [
        # (cx, cy, cz, rx, ry, mat_idx)
        (0.0, -0.005, 0.855, 0.140, 0.095, 2),  # 0: pelvic floor (Pants)
        (0.0, -0.004, 0.900, 0.164, 0.114, 2),  # 1: hip joint (Pants)
        (0.0, -0.002, 0.960, 0.162, 0.112, 2),  # 2: upper pelvis (Pants)
        (0.0,  0.000, 0.992, 0.156, 0.108, 5),  # 3: belt bottom (Shoes/leather)
        (0.0,  0.002, 1.028, 0.157, 0.109, 5),  # 4: belt top
        (0.0,  0.002, 1.045, 0.162, 0.114, 1),  # 5: jacket hem flare (Jacket)
        (0.0,  0.002, 1.105, 0.154, 0.112, 1),  # 6: waist (Jacket)
        (0.0,  0.004, 1.185, 0.168, 0.120, 1),  # 7: lower ribcage
        (0.0,  0.006, 1.265, 0.184, 0.128, 1),  # 8: mid chest
        (0.0,  0.004, 1.345, 0.204, 0.130, 1),  # 9: upper pecs / lats
        (0.0,  0.000, 1.405, 0.208, 0.122, 1),  # 10: broad shoulders (~0.416m)
        (0.0, -0.004, 1.445, 0.152, 0.098, 1),  # 11: trapezius taper
        (0.0, -0.005, 1.462, 0.082, 0.072, 1),  # 12: collar opening
    ]

    def _torso_shape(r_idx, theta, rx, ry):
        c = math.cos(theta)
        s = math.sin(theta)
        # Slightly flatter chest/back, subtly fuller pectorals on +Y and glutes on -Y
        dx = c * rx
        dy = s * ry
        if r_idx in (1, 2) and s < 0.0:
            dy *= 1.10  # natural glute contour
        elif r_idx in (8, 9) and s > 0.0:
            # subtle chest definition
            dy *= 1.06
        elif r_idx == 10:
            # squared-off athletic shoulder shelf
            dx *= 1.0 + 0.04 * (c * c)
        return dx, dy, 0.0

    region_verts["torso"].extend(
        _bm_add_loft(bm, torso_rings, segs=24, cap_bottom=True, cap_top=True, shape_fn=_torso_shape, smooth=True)
    )

    # Inner Shirt V-neck / turtleneck visible at upper chest (+Y)
    shirt_rings = [
        (0.0, 0.078, 1.310, 0.036, 0.042, 4),
        (0.0, 0.072, 1.375, 0.056, 0.048, 4),
        (0.0, 0.052, 1.430, 0.068, 0.054, 4),
        (0.0, 0.018, 1.460, 0.064, 0.060, 4),
    ]
    region_verts["torso"].extend(_bm_add_loft(bm, shirt_rings, segs=16, cap_bottom=True, cap_top=True, smooth=True))

    # Jacket collar stand around neck + folded lapels flanking the V-neck
    collar_rings = [
        (0.0, -0.008, 1.440, 0.088, 0.078, 1),
        (0.0, -0.012, 1.482, 0.078, 0.072, 1),
        (0.0, -0.014, 1.494, 0.070, 0.066, 1),
    ]
    region_verts["torso"].extend(_bm_add_loft(bm, collar_rings, segs=18, cap_bottom=False, cap_top=True, smooth=True))

    for sx in (-1.0, 1.0):
        # Folded jacket lapel strips
        region_verts["torso"].extend(
            _bm_add_smooth_box(
                bm,
                (sx * 0.058, 0.122, 1.385),
                (0.042, 0.022, 0.135),
                mat_idx=1,
                rot_euler=(0.14, sx * -0.24, sx * 0.20),
                bevel=0.006,
                segments=2,
            )
        )
        # Side welt jacket pockets
        region_verts["torso"].extend(
            _bm_add_smooth_box(
                bm,
                (sx * 0.118, 0.082, 1.110),
                (0.052, 0.022, 0.085),
                mat_idx=1,
                rot_euler=(0.0, 0.0, sx * -0.45),
                bevel=0.005,
                segments=1,
            )
        )
        # Chest pocket flap button (MetalTrim)
        region_verts["torso"].extend(
            _bm_add_sphere(bm, (sx * 0.082, 0.131, 1.305), (0.007, 0.005, 0.007), mat_idx=8, u_segs=8, v_segs=6)
        )

    # Central metallic zipper strip + pull tab + waist belt buckle (MetalTrim = 8)
    region_verts["torso"].extend(
        _bm_add_smooth_box(bm, (0.0, 0.124, 1.185), (0.012, 0.014, 0.285), mat_idx=8, bevel=0.003, segments=1, smooth=False)
    )
    region_verts["torso"].extend(
        _bm_add_smooth_box(bm, (0.0, 0.115, 1.010), (0.048, 0.016, 0.036), mat_idx=8, bevel=0.004, segments=1, smooth=False)
    )

    # ------------------------------------------------------------------
    # B. NECK (Smooth anatomical taper)
    # ------------------------------------------------------------------
    neck_rings = [
        (0.0, -0.004, 1.435, 0.068, 0.064, 0),
        (0.0,  0.000, 1.475, 0.056, 0.056, 0),
        (0.0,  0.004, 1.510, 0.052, 0.055, 0),  # subtle throat/Adam's apple
        (0.0,  0.002, 1.552, 0.054, 0.058, 0),
    ]
    region_verts["neck"].extend(_bm_add_loft(bm, neck_rings, segs=16, cap_bottom=True, cap_top=True, smooth=True))

    # ------------------------------------------------------------------
    # C. SCULPTED HEAD, FACE, EYES, EARS & LAYERED HAIR
    # ------------------------------------------------------------------
    # 12-ring organic oval head loft (Z = 1.540 chin to 1.775 crown)
    head_rings = [
        (0.0,  0.032, 1.542, 0.034, 0.038, 0),  # 0: chin tip
        (0.0,  0.022, 1.564, 0.058, 0.064, 0),  # 1: jawline
        (0.0,  0.014, 1.592, 0.074, 0.084, 0),  # 2: mouth / lower jaw
        (0.0,  0.010, 1.622, 0.084, 0.094, 0),  # 3: cheeks / upper lip
        (0.0,  0.006, 1.652, 0.088, 0.098, 0),  # 4: cheekbones / nose level
        (0.0,  0.004, 1.674, 0.087, 0.097, 0),  # 5: eye socket level
        (0.0,  0.003, 1.696, 0.089, 0.100, 0),  # 6: brow ridge
        (0.0,  0.000, 1.724, 0.087, 0.101, 0),  # 7: forehead
        (0.0, -0.005, 1.750, 0.078, 0.092, 0),  # 8: upper cranium
        (0.0, -0.008, 1.768, 0.054, 0.064, 0),  # 9: crown
        (0.0, -0.008, 1.776, 0.022, 0.026, 0),  # 10: crown tip
    ]

    def _head_shape(r_idx, theta, rx, ry):
        c = math.cos(theta)
        s = math.sin(theta)
        dx = c * rx
        dy = s * ry
        # Back of skull (-Y) fuller for natural occipital shape
        if s < 0.0 and r_idx >= 3:
            dy *= 1.07
        # Recessed eye sockets at ring 5 around X=±0.035, +Y
        if r_idx == 5 and s > 0.55:
            eye_bump = math.exp(-((abs(c) - 0.38) ** 2) / 0.045)
            dy -= 0.011 * eye_bump * s
        # Subtle brow ridge prominence at ring 6 on +Y
        if r_idx == 6 and s > 0.5:
            dy += 0.005 * (s ** 2)
        # Subtle cheekbone fullness at ring 4
        if r_idx == 4 and s > 0.2:
            dx *= 1.0 + 0.035 * math.exp(-((abs(c) - 0.65) ** 2) / 0.06)
        # Slight jaw taper on front (+Y) at rings 1-2
        if r_idx in (1, 2) and s > 0.3:
            dx *= 0.90
        return dx, dy, 0.0

    region_verts["head_rigid"].extend(
        _bm_add_loft(bm, head_rings, segs=24, cap_bottom=True, cap_top=True, shape_fn=_head_shape, smooth=True)
    )

    # Sculpted nose (bridge + tip + nostrils)
    nose_rings = [
        (0.0, 0.095, 1.678, 0.011, 0.010, 0),  # bridge top
        (0.0, 0.104, 1.656, 0.013, 0.012, 0),  # mid bridge
        (0.0, 0.114, 1.638, 0.015, 0.013, 0),  # nose tip
        (0.0, 0.104, 1.631, 0.017, 0.010, 0),  # nostrils base
    ]
    region_verts["head_rigid"].extend(_bm_add_loft(bm, nose_rings, segs=10, cap_bottom=True, cap_top=True, smooth=True))

    # Subtle sculpted mouth / lips contour
    region_verts["head_rigid"].extend(
        _bm_add_sphere(bm, (0.0, 0.094, 1.601), (0.024, 0.010, 0.007), mat_idx=0, u_segs=12, v_segs=6)
    )
    region_verts["head_rigid"].extend(
        _bm_add_sphere(bm, (0.0, 0.092, 1.592), (0.020, 0.009, 0.007), mat_idx=0, u_segs=12, v_segs=6)
    )

    # Sculpted left & right ears
    for sx in (-1.0, 1.0):
        region_verts["head_rigid"].extend(
            _bm_add_sphere(
                bm,
                (sx * 0.091, 0.000, 1.652),
                (0.012, 0.020, 0.032),
                mat_idx=0,
                u_segs=10,
                v_segs=8,
                rot_euler=(0.0, sx * 0.18, sx * -0.18),
            )
        )
        # Eyeball (EyeWhite = 6) + dark Iris/Pupil (EyeIris = 7)
        ex = sx * 0.033
        region_verts["head_rigid"].extend(
            _bm_add_sphere(bm, (ex, 0.088, 1.669), (0.0145, 0.0135, 0.0135), mat_idx=6, u_segs=12, v_segs=8)
        )
        region_verts["head_rigid"].extend(
            _bm_add_sphere(bm, (ex, 0.0985, 1.669), (0.0075, 0.0055, 0.0075), mat_idx=7, u_segs=10, v_segs=6)
        )
        # Sculpted arched eyebrows (Hair = 3)
        region_verts["head_rigid"].extend(
            _bm_add_smooth_box(
                bm,
                (sx * 0.035, 0.098, 1.690),
                (0.034, 0.010, 0.008),
                mat_idx=3,
                rot_euler=(0.0, sx * -0.10, sx * -0.22),
                bevel=0.003,
                segments=1,
            )
        )

    # Layered natural short hairstyle (Hair = 3): skull-hugging volume + swept top + temples + nape
    hair_rings = [
        (0.0, -0.028, 1.622, 0.086, 0.082, 3),  # nape lower
        (0.0, -0.020, 1.660, 0.093, 0.094, 3),  # back/temples
        (0.0, -0.012, 1.702, 0.096, 0.104, 3),  # brow hairline
        (0.0, -0.006, 1.738, 0.095, 0.108, 3),  # upper volume
        (0.0, -0.005, 1.768, 0.082, 0.096, 3),  # top crown volume
        (0.0, -0.006, 1.786, 0.048, 0.058, 3),  # top sweep peak
    ]

    def _hair_shape(r_idx, theta, rx, ry):
        c = math.cos(theta)
        s = math.sin(theta)
        dx = c * rx
        dy = s * ry
        # Cut away front face opening on lower hair rings so forehead/face stay clear
        if r_idx == 0 and s > -0.15:
            dy = -0.012 * ry
            dx *= 0.88
        elif r_idx == 1 and s > 0.05:
            dy = 0.05 * ry
            dx *= 0.94
        elif r_idx == 2 and s > 0.35:
            # natural hairline dip at temples, clear forehead center
            dy = (0.35 + 0.55 * (s - 0.35)) * ry
        return dx, dy, 0.0

    region_verts["head_rigid"].extend(
        _bm_add_loft(bm, hair_rings, segs=22, cap_bottom=False, cap_top=True, shape_fn=_hair_shape, smooth=True)
    )
    # Layered top hair tuft / swept fringe for organic silhouette (not a flat cube!)
    region_verts["head_rigid"].extend(
        _bm_add_sphere(
            bm, (0.012, 0.032, 1.760), (0.072, 0.068, 0.032), mat_idx=3, u_segs=14, v_segs=8, rot_euler=(-0.18, 0.08, -0.12)
        )
    )
    for sx in (-1.0, 1.0):
        # Sideburn / temple taper
        region_verts["head_rigid"].extend(
            _bm_add_sphere(bm, (sx * 0.087, 0.014, 1.678), (0.012, 0.022, 0.036), mat_idx=3, u_segs=8, v_segs=6)
        )

    # ------------------------------------------------------------------
    # D. ARMS & HANDS (Continuous deltoid -> upper arm -> elbow -> forearm -> cuff + sculpted hand)
    # ------------------------------------------------------------------
    for side, sx in (("L", -1.0), ("R", 1.0)):
        rkey = f"arm_{side}"
        arm_rings = [
            # Shoulder deltoid cap tucking smoothly into torso
            (sx * 0.175, 0.000, 1.430, 0.048, 0.052, 1),
            (sx * 0.205, 0.000, 1.402, 0.064, 0.068, 1),  # deltoid peak
            (sx * 0.218, 0.000, 1.330, 0.058, 0.062, 1),  # bicep
            (sx * 0.225, 0.000, 1.240, 0.053, 0.056, 1),  # lower bicep
            (sx * 0.229, -0.002, 1.170, 0.050, 0.052, 1), # elbow upper
            (sx * 0.231, -0.003, 1.140, 0.049, 0.052, 1), # elbow center
            (sx * 0.233, -0.001, 1.105, 0.051, 0.053, 1), # forearm upper swell
            (sx * 0.237,  0.002, 1.020, 0.046, 0.048, 1), # mid forearm
            (sx * 0.240,  0.004, 0.940, 0.042, 0.043, 1), # jacket cuff flare
            (sx * 0.240,  0.004, 0.912, 0.044, 0.045, 1), # cuff rim
            (sx * 0.240,  0.005, 0.902, 0.032, 0.035, 0), # wrist (Skin)
            (sx * 0.240,  0.006, 0.882, 0.030, 0.034, 0), # wrist base (Skin)
        ]
        region_verts[rkey].extend(
            _bm_add_loft(bm, arm_rings, segs=16, cap_bottom=True, cap_top=True, smooth=True)
        )

        # Sculpted Hand (palm + angled thumb + grouped fingers)
        palm_rings = [
            (sx * 0.240, 0.008, 0.886, 0.026, 0.036, 0),
            (sx * 0.240, 0.010, 0.846, 0.024, 0.042, 0),
            (sx * 0.238, 0.011, 0.818, 0.021, 0.039, 0),
        ]
        region_verts[rkey].extend(
            _bm_add_loft(bm, palm_rings, segs=12, cap_bottom=True, cap_top=True, smooth=True)
        )
        # Grouped fingers slightly curled inward
        region_verts[rkey].extend(
            _bm_add_smooth_box(
                bm,
                (sx * 0.233, 0.013, 0.790),
                (0.024, 0.068, 0.058),
                mat_idx=0,
                rot_euler=(0.0, sx * 0.14, 0.0),
                bevel=0.009,
                segments=2,
            )
        )
        # Thumb (+Y front-inner side of hand)
        region_verts[rkey].extend(
            _bm_add_smooth_box(
                bm,
                (sx * 0.228, 0.052, 0.834),
                (0.020, 0.024, 0.048),
                mat_idx=0,
                rot_euler=(-0.42, sx * 0.22, 0.0),
                bevel=0.008,
                segments=2,
            )
        )

    # ------------------------------------------------------------------
    # E. LEGS & BOOTS (Anatomical thigh -> knee -> calf -> ankle cuff + realistic boot)
    # ------------------------------------------------------------------
    for side, sx in (("L", -1.0), ("R", 1.0)):
        rkey = f"leg_{side}"
        leg_rings = [
            (sx * 0.094, -0.004, 0.920, 0.088, 0.096, 2),  # hip overlap
            (sx * 0.098, -0.003, 0.840, 0.086, 0.094, 2),  # upper thigh
            (sx * 0.099,  0.000, 0.700, 0.078, 0.084, 2),  # mid thigh
            (sx * 0.100,  0.002, 0.560, 0.068, 0.073, 2),  # above knee
            (sx * 0.100,  0.004, 0.515, 0.064, 0.069, 2),  # knee upper
            (sx * 0.100,  0.004, 0.485, 0.063, 0.068, 2),  # knee center
            (sx * 0.100,  0.001, 0.450, 0.064, 0.069, 2),  # knee lower
            (sx * 0.100, -0.008, 0.350, 0.064, 0.073, 2),  # calf swell (shifted -Y)
            (sx * 0.100, -0.004, 0.220, 0.055, 0.061, 2),  # lower shin
            (sx * 0.100,  0.000, 0.125, 0.053, 0.058, 2),  # trouser cuff
            (sx * 0.100,  0.002, 0.096, 0.056, 0.062, 2),  # trouser hem lip
        ]
        region_verts[rkey].extend(
            _bm_add_loft(bm, leg_rings, segs=16, cap_bottom=True, cap_top=True, smooth=True)
        )

        # Realistic Boot / Shoe (Shoes = 5): ankle collar + sculpted vamp/toe box + sole lip + heel
        boot_collar = [
            (sx * 0.100, 0.002, 0.118, 0.048, 0.054, 5),
            (sx * 0.100, 0.006, 0.082, 0.050, 0.062, 5),
            (sx * 0.100, 0.025, 0.048, 0.052, 0.088, 5),
            (sx * 0.100, 0.045, 0.022, 0.054, 0.116, 5),
        ]
        region_verts[rkey].extend(
            _bm_add_loft(bm, boot_collar, segs=16, cap_bottom=True, cap_top=True, smooth=True)
        )
        # Rounded toe box (+Y)
        region_verts[rkey].extend(
            _bm_add_sphere(bm, (sx * 0.100, 0.132, 0.036), (0.049, 0.056, 0.028), mat_idx=5, u_segs=14, v_segs=8)
        )
        # Sole + heel block
        region_verts[rkey].extend(
            _bm_add_smooth_box(bm, (sx * 0.100, 0.058, 0.011), (0.108, 0.248, 0.022), mat_idx=5, bevel=0.006, segments=1)
        )
        region_verts[rkey].extend(
            _bm_add_smooth_box(bm, (sx * 0.100, -0.026, 0.015), (0.102, 0.074, 0.028), mat_idx=5, bevel=0.005, segments=1)
        )

    # ------------------------------------------------------------------
    # F. CAPTURE VERTEX POSITIONS & ASSIGN SMOOTH DUAL-BONE WEIGHTS
    # ------------------------------------------------------------------
    bm.verts.ensure_lookup_table()

    # Map vertex index -> (region, co)
    vert_region = {}
    for rname, vlist in region_verts.items():
        for v in vlist:
            if v.is_valid:
                vert_region[v.index] = (rname, v.co.copy())

    total_verts = len(bm.verts)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(char_obj.data)
    bm.free()
    char_obj.data.update()

    # Create vertex groups for all 17 bones
    vgs = {bname: char_obj.vertex_groups.new(name=bname) for bname, *_ in bone_defs}

    def _assign_weights(vidx: int, weights: dict) -> None:
        total = sum(w for w in weights.values() if w > 1e-4)
        if total <= 1e-6:
            return
        for bname, w in weights.items():
            if w > 1e-4:
                vgs[bname].add([vidx], w / total, "REPLACE")

    for vidx, (rname, co) in vert_region.items():
        x, y, z = co.x, co.y, co.z

        if rname == "head_rigid":
            # Keep face/eyes/hair 100% rigid to Head so features never shear
            if z < 1.555:
                t = _smoothstep(1.525, 1.555, z)
                _assign_weights(vidx, {"Neck": 1.0 - t, "Head": t})
            else:
                _assign_weights(vidx, {"Head": 1.0})

        elif rname == "neck":
            if z < 1.475:
                t = _smoothstep(1.425, 1.475, z)
                _assign_weights(vidx, {"Chest": 1.0 - t, "Neck": t})
            else:
                t = _smoothstep(1.505, 1.550, z)
                _assign_weights(vidx, {"Neck": 1.0 - t, "Head": t})

        elif rname == "torso":
            # Smooth vertical transitions: Hips <-> Spine <-> Chest <-> Neck
            if z < 1.075:
                t = _smoothstep(0.985, 1.075, z)
                _assign_weights(vidx, {"Hips": 1.0 - t, "Spine": t})
            elif z < 1.260:
                t = _smoothstep(1.165, 1.260, z)
                _assign_weights(vidx, {"Spine": 1.0 - t, "Chest": t})
            elif z < 1.445:
                _assign_weights(vidx, {"Chest": 1.0})
            else:
                t = _smoothstep(1.445, 1.495, z)
                _assign_weights(vidx, {"Chest": 1.0 - t, "Neck": t})

        elif rname in ("arm_L", "arm_R"):
            side = "L" if rname == "arm_L" else "R"
            ua = f"UpperArm_{side}"
            fa = f"Forearm_{side}"
            hd = f"Hand_{side}"
            if z > 1.335:
                # Smooth deltoid shoulder blend with Chest
                t_z = _smoothstep(1.335, 1.430, z)
                t_x = 1.0 - _smoothstep(0.165, 0.215, abs(x))
                w_chest = max(0.0, min(0.65, 0.50 * t_z + 0.35 * t_x))
                _assign_weights(vidx, {"Chest": w_chest, ua: 1.0 - w_chest})
            elif z > 1.095:
                # Smooth elbow blend around Z = 1.14
                t = _smoothstep(1.095, 1.185, z)
                _assign_weights(vidx, {fa: 1.0 - t, ua: t})
            elif z > 0.875:
                # Smooth wrist blend around Z = 0.90
                t = _smoothstep(0.875, 0.920, z)
                _assign_weights(vidx, {hd: 1.0 - t, fa: t})
            else:
                _assign_weights(vidx, {hd: 1.0})

        elif rname in ("leg_L", "leg_R"):
            side = "L" if rname == "leg_L" else "R"
            th = f"Thigh_{side}"
            sh = f"Shin_{side}"
            ft = f"Foot_{side}"
            if z > 0.825:
                # Smooth hip joint blend with Hips
                t = _smoothstep(0.825, 0.920, z)
                _assign_weights(vidx, {th: 1.0 - 0.55 * t, "Hips": 0.55 * t})
            elif z > 0.435:
                # Smooth knee blend around Z = 0.49
                t = _smoothstep(0.435, 0.545, z)
                _assign_weights(vidx, {sh: 1.0 - t, th: t})
            elif z > 0.068:
                # Smooth ankle blend around Z = 0.09
                t = _smoothstep(0.068, 0.115, z)
                _assign_weights(vidx, {ft: 1.0 - t, sh: t})
            else:
                _assign_weights(vidx, {ft: 1.0})

    char_obj.parent = arm_obj
    mod = char_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    # ------------------------------------------------------------------
    # G. 39 SMOOTH 30-FPS BEZIER ANIMATIONS WITH SECONDARY MOTION
    # ------------------------------------------------------------------
    rest_mats = {b.name: b.matrix_local.to_3x3() for b in arm_data.bones}
    bone_order = [bname for bname, *_ in bone_defs]
    parent_map = {bname: p for bname, p, *_ in bone_defs}

    arm_obj.animation_data_create()
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"

    def apply_pose_dict(pose_dict: dict, prev_quats: dict) -> None:
        world_rots = {}
        posed_arm = {}
        for bname in bone_order:
            pb = arm_obj.pose.bones[bname]
            p_name = parent_map[bname]
            B = rest_mats[bname]
            if bname in pose_dict:
                val = pose_dict[bname]
                if isinstance(val, tuple) and len(val) == 2 and isinstance(val[0], tuple):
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
            # Shortest-path quaternion continuity to prevent 360-deg Bezier spin glitches
            if bname in prev_quats and q.dot(prev_quats[bname]) < 0.0:
                q = -q
            prev_quats[bname] = q.copy()

            pb.rotation_quaternion = q
            if loc is not None:
                pb.location = B.inverted() @ Vector(loc)
            else:
                pb.location = Vector((0.0, 0.0, 0.0))

    def key_all(frame: int) -> None:
        for pb in arm_obj.pose.bones:
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
            if pb.name == "Hips":
                pb.keyframe_insert(data_path="location", frame=frame)

    def make_action(name: str, frames_poses: dict) -> None:
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        arm_obj.animation_data.action = act
        prev_quats = {}
        for frame, pose_dict in sorted(frames_poses.items()):
            apply_pose_dict(pose_dict, prev_quats)
            key_all(frame)
        _smooth_action_fcurves(act)
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, act)
        arm_obj.animation_data.action = None

    # World-Axis Rotations (Blender: +X=Right, +Y=Forward, +Z=Up):
    #   +rx: torso leans BACK, hanging limb swings FORWARD (+Y)
    #   -rx: torso leans FORWARD, hanging limb swings BACK (-Y)
    #   +ry: torso leans RIGHT (+X), hanging limb abducts LEFT (-X)
    #   -ry: torso leans LEFT (-X),  hanging limb abducts RIGHT (+X)
    #   +rz: yaw LEFT (+Y -> -X),    -rz: yaw RIGHT (+Y -> +X)

    # ==================================================================
    # EXISTING 18 ANIMATIONS (Upgraded to 30 FPS + rich secondary motion)
    # ==================================================================

    # 1. Idle (60f = 2.0s breathing + subtle weight shift)
    idle_0 = {
        "Hips": ((0, 1, 2), (0.008, 0, 0)),
        "Spine": (-1, -1, -1), "Chest": (-2, 0, -2), "Neck": (1, 0, 1), "Head": (1, 0, 2),
        "Thigh_L": (3, 3, 2), "Shin_L": (-4, 0, 0), "Foot_L": (0, 0, 4),
        "Thigh_R": (-2, -3, -2), "Shin_R": (-2, 0, 0), "Foot_R": (0, 0, -4),
        "UpperArm_L": (3, 6, 0), "Forearm_L": (14, 2, -4), "Hand_L": (10, 0, -4),
        "UpperArm_R": (5, -6, 0), "Forearm_R": (16, -2, 4), "Hand_R": (12, 0, 4),
    }
    idle_1 = {
        "Hips": ((0, -1, -2), (-0.008, 0, 0.006)),
        "Spine": (1, 1, 1), "Chest": (2, 0, 2), "Neck": (-1, 0, -1), "Head": (2, 1, -2),
        "Thigh_L": (-1, 3, 2), "Shin_L": (-2, 0, 0), "Foot_L": (0, 0, 4),
        "Thigh_R": (3, -3, -2), "Shin_R": (-4, 0, 0), "Foot_R": (0, 0, -4),
        "UpperArm_L": (6, 7, 0), "Forearm_L": (18, 2, -4), "Hand_L": (14, 0, -4),
        "UpperArm_R": (2, -7, 0), "Forearm_R": (12, -2, 4), "Hand_R": (8, 0, 4),
    }
    make_action("Idle", {0: idle_0, 30: idle_1, 60: idle_0})

    # 2. Walk (32f = 1.07s biomechanically rich 8-phase gait: contact, load, mid-stance, push-off x2)
    w_contact_l = {
        "Hips": ((-2, -3.5, 7), (-0.015, 0, 0.008)), "Spine": (-3, 1.5, -2.5), "Chest": (-4, 2.5, -9), "Neck": (1, 0, 2), "Head": (1, -0.5, 4),
        "Thigh_L": (28, 2, 0), "Shin_L": (22, 0, 0), "Foot_L": (18, 0, 0),
        "Thigh_R": (-24, -2, 0), "Shin_R": (-34, 0, 0), "Foot_R": (-28, 0, 0),
        "UpperArm_L": (-22, 5, 0), "Forearm_L": (-4, 2, -4), "Hand_L": (-8, 0, -4),
        "UpperArm_R": (24, -5, 0), "Forearm_R": (46, -2, 6), "Hand_R": (40, -1, 6),
    }
    w_down_l = {
        "Hips": ((-3.5, -5.0, 4), (-0.024, 0, -0.022)), "Spine": (-4, 2.5, -1.5), "Chest": (-5, 3, -5), "Neck": (1.5, -1, 1), "Head": (2, -1, 2),
        "Thigh_L": (18, 2, 0), "Shin_L": (-6, 0, 0), "Foot_L": (-1, 0, 0),
        "Thigh_R": (-14, -2, 0), "Shin_R": (-56, 0, 0), "Foot_R": (-18, 0, 0),
        "UpperArm_L": (-15, 5, 0), "Forearm_L": (10, 2, -4), "Hand_L": (4, 0, -4),
        "UpperArm_R": (17, -5, 0), "Forearm_R": (38, -2, 6), "Hand_R": (34, -1, 6),
    }
    w_pass_l = {
        "Hips": ((-1.5, -2.0, 0), (-0.010, 0, 0.024)), "Spine": (-2, 1, 0), "Chest": (-3, 1, 0), "Neck": (0, 0, 0), "Head": (0, 0, 0),
        "Thigh_L": (3, 1, 0), "Shin_L": (-2, 0, 0), "Foot_L": (0, 0, 0),
        "Thigh_R": (10, -1, 0), "Shin_R": (-52, 0, 0), "Foot_R": (-8, 0, 0),
        "UpperArm_L": (-1, 5, 0), "Forearm_L": (18, 2, -3), "Hand_L": (14, 0, -3),
        "UpperArm_R": (1, -5, 0), "Forearm_R": (20, -2, 3), "Hand_R": (16, 0, 3),
    }
    w_push_l = {
        "Hips": ((-2, 1.5, -4), (0.006, 0, 0.018)), "Spine": (-3, -1, 1.5), "Chest": (-4, -1.5, 5), "Neck": (0.5, 0, -1), "Head": (0.5, 0, -2),
        "Thigh_L": (-14, 1, 0), "Shin_L": (-18, 0, 0), "Foot_L": (-18, 0, 0),
        "Thigh_R": (24, -1.5, 0), "Shin_R": (-8, 0, 0), "Foot_R": (8, 0, 0),
        "UpperArm_L": (14, 5, 0), "Forearm_L": (34, 2, -5), "Hand_L": (28, 0, -5),
        "UpperArm_R": (-12, -5, 0), "Forearm_R": (8, -2, 4), "Hand_R": (4, 0, 4),
    }
    w_contact_r = {
        "Hips": ((-2, 3.5, -7), (0.015, 0, 0.008)), "Spine": (-3, -1.5, 2.5), "Chest": (-4, -2.5, 9), "Neck": (1, 0, -2), "Head": (1, 0.5, -4),
        "Thigh_R": (28, -2, 0), "Shin_R": (22, 0, 0), "Foot_R": (18, 0, 0),
        "Thigh_L": (-24, 2, 0), "Shin_L": (-34, 0, 0), "Foot_L": (-28, 0, 0),
        "UpperArm_R": (-22, -5, 0), "Forearm_R": (-4, -2, 4), "Hand_R": (-8, 0, 4),
        "UpperArm_L": (24, 5, 0), "Forearm_L": (46, 2, -6), "Hand_L": (40, 1, -6),
    }
    w_down_r = {
        "Hips": ((-3.5, 5.0, -4), (0.024, 0, -0.022)), "Spine": (-4, -2.5, 1.5), "Chest": (-5, -3, 5), "Neck": (1.5, 1, -1), "Head": (2, 1, -2),
        "Thigh_R": (18, -2, 0), "Shin_R": (-6, 0, 0), "Foot_R": (-1, 0, 0),
        "Thigh_L": (-14, 2, 0), "Shin_L": (-56, 0, 0), "Foot_L": (-18, 0, 0),
        "UpperArm_R": (-15, -5, 0), "Forearm_R": (10, -2, 4), "Hand_R": (4, 0, 4),
        "UpperArm_L": (17, 5, 0), "Forearm_L": (38, 2, -6), "Hand_L": (34, 1, -6),
    }
    w_pass_r = {
        "Hips": ((-1.5, 2.0, 0), (0.010, 0, 0.024)), "Spine": (-2, -1, 0), "Chest": (-3, -1, 0), "Neck": (0, 0, 0), "Head": (0, 0, 0),
        "Thigh_R": (3, -1, 0), "Shin_R": (-2, 0, 0), "Foot_R": (0, 0, 0),
        "Thigh_L": (10, 1, 0), "Shin_L": (-52, 0, 0), "Foot_L": (-8, 0, 0),
        "UpperArm_L": (1, 5, 0), "Forearm_L": (20, 2, -3), "Hand_L": (16, 0, -3),
        "UpperArm_R": (-1, -5, 0), "Forearm_R": (18, -2, 3), "Hand_R": (14, 0, 3),
    }
    w_push_r = {
        "Hips": ((-2, -1.5, 4), (-0.006, 0, 0.018)), "Spine": (-3, 1, -1.5), "Chest": (-4, 1.5, -5), "Neck": (0.5, 0, 1), "Head": (0.5, 0, 2),
        "Thigh_R": (-14, -1, 0), "Shin_R": (-18, 0, 0), "Foot_R": (-18, 0, 0),
        "Thigh_L": (24, 1.5, 0), "Shin_L": (-8, 0, 0), "Foot_L": (8, 0, 0),
        "UpperArm_R": (14, -5, 0), "Forearm_R": (34, -2, 5), "Hand_R": (28, 0, 5),
        "UpperArm_L": (-12, 5, 0), "Forearm_L": (8, 2, -4), "Hand_L": (4, 0, -4),
    }
    make_action("Walk", {
        0: w_contact_l, 4: w_down_l, 8: w_pass_l, 12: w_push_l,
        16: w_contact_r, 20: w_down_r, 24: w_pass_r, 28: w_push_r,
        32: w_contact_l,
    })

    # 3. Run (24f = 0.80s 8-phase athletic GTA run with flight, loading, push-off, arm drive)
    r_a = {
        "Hips": ((-10, -4.5, 11), (-0.016, 0, 0.048)), "Spine": (-11, 2, -3.5), "Chest": (-12, 3.5, -14), "Neck": (3, -1, 3), "Head": (4, -1, 5),
        "Thigh_L": (56, 2, 0), "Shin_L": (18, 0, 0), "Foot_L": (14, 0, 0),
        "Thigh_R": (-44, -2, 0), "Shin_R": (-92, 0, 0), "Foot_R": (-34, 0, 0),
        "UpperArm_L": (-46, 8, 0), "Forearm_L": (48, 4, -8), "Hand_L": (44, 2, -8),
        "UpperArm_R": (50, -8, 0), "Forearm_R": (110, -4, 12), "Hand_R": (106, -2, 12),
    }
    r_load_l = {
        "Hips": ((-11.5, -5.5, 5), (-0.022, 0, -0.036)), "Spine": (-12, 2.5, -2), "Chest": (-13, 3, -7), "Neck": (4, -1, 1), "Head": (5, -1, 2),
        "Thigh_L": (26, 2, 0), "Shin_L": (-20, 0, 0), "Foot_L": (-2, 0, 0),
        "Thigh_R": (-16, -2, 0), "Shin_R": (-96, 0, 0), "Foot_R": (-24, 0, 0),
        "UpperArm_L": (-26, 7, 0), "Forearm_L": (64, 3, -7), "Hand_L": (60, 2, -7),
        "UpperArm_R": (26, -7, 0), "Forearm_R": (96, -3, 9), "Hand_R": (92, -2, 9),
    }
    r_m1 = {
        "Hips": ((-10, -1.5, 0), (-0.006, 0, -0.010)), "Spine": (-10, 0.5, 0), "Chest": (-11, 0.5, 0), "Neck": (3, 0, 0), "Head": (4, 0, 0),
        "Thigh_L": (4, 1, 0), "Shin_L": (-14, 0, 0), "Foot_L": (-4, 0, 0),
        "Thigh_R": (20, -1, 0), "Shin_R": (-78, 0, 0), "Foot_R": (-16, 0, 0),
        "UpperArm_L": (-4, 7, 0), "Forearm_L": (78, 3, -6), "Hand_L": (74, 2, -6),
        "UpperArm_R": (-4, -7, 0), "Forearm_R": (78, -3, 6), "Hand_R": (74, -2, 6),
    }
    r_push_l = {
        "Hips": ((-9, 2.5, -6), (0.010, 0, 0.038)), "Spine": (-10, -1, 2), "Chest": (-11, -2, 8), "Neck": (3, 0, -2), "Head": (3, 0, -3),
        "Thigh_L": (-28, 1.5, 0), "Shin_L": (-54, 0, 0), "Foot_L": (-36, 0, 0),
        "Thigh_R": (46, -1.5, 0), "Shin_R": (-28, 0, 0), "Foot_R": (2, 0, 0),
        "UpperArm_L": (30, 8, 0), "Forearm_L": (98, 4, -10), "Hand_L": (94, 2, -10),
        "UpperArm_R": (-30, -8, 0), "Forearm_R": (56, -4, 7), "Hand_R": (52, -2, 7),
    }
    r_b = {
        "Hips": ((-10, 4.5, -11), (0.016, 0, 0.048)), "Spine": (-11, -2, 3.5), "Chest": (-12, -3.5, 14), "Neck": (3, 1, -3), "Head": (4, 1, -5),
        "Thigh_R": (56, -2, 0), "Shin_R": (18, 0, 0), "Foot_R": (14, 0, 0),
        "Thigh_L": (-44, 2, 0), "Shin_L": (-92, 0, 0), "Foot_L": (-34, 0, 0),
        "UpperArm_R": (-46, -8, 0), "Forearm_R": (48, -4, 8), "Hand_R": (44, -2, 8),
        "UpperArm_L": (50, 8, 0), "Forearm_L": (110, 4, -12), "Hand_L": (106, 2, -12),
    }
    r_load_r = {
        "Hips": ((-11.5, 5.5, -5), (0.022, 0, -0.036)), "Spine": (-12, -2.5, 2), "Chest": (-13, -3, 7), "Neck": (4, 1, -1), "Head": (5, 1, -2),
        "Thigh_R": (26, -2, 0), "Shin_R": (-20, 0, 0), "Foot_R": (-2, 0, 0),
        "Thigh_L": (-16, 2, 0), "Shin_L": (-96, 0, 0), "Foot_L": (-24, 0, 0),
        "UpperArm_R": (-26, -7, 0), "Forearm_R": (64, -3, 7), "Hand_R": (60, -2, 7),
        "UpperArm_L": (26, 7, 0), "Forearm_L": (96, 3, -9), "Hand_L": (92, 2, -9),
    }
    r_m2 = {
        "Hips": ((-10, 1.5, 0), (0.006, 0, -0.010)), "Spine": (-10, -0.5, 0), "Chest": (-11, -0.5, 0), "Neck": (3, 0, 0), "Head": (4, 0, 0),
        "Thigh_R": (4, -1, 0), "Shin_R": (-14, 0, 0), "Foot_R": (-4, 0, 0),
        "Thigh_L": (20, 1, 0), "Shin_L": (-78, 0, 0), "Foot_L": (-16, 0, 0),
        "UpperArm_L": (-4, 7, 0), "Forearm_L": (78, 3, -6), "Hand_L": (74, 2, -6),
        "UpperArm_R": (-4, -7, 0), "Forearm_R": (78, -3, 6), "Hand_R": (74, -2, 6),
    }
    r_push_r = {
        "Hips": ((-9, -2.5, 6), (-0.010, 0, 0.038)), "Spine": (-10, 1, -2), "Chest": (-11, 2, -8), "Neck": (3, 0, 2), "Head": (3, 0, 3),
        "Thigh_R": (-28, -1.5, 0), "Shin_R": (-54, 0, 0), "Foot_R": (-36, 0, 0),
        "Thigh_L": (46, 1.5, 0), "Shin_L": (-28, 0, 0), "Foot_L": (2, 0, 0),
        "UpperArm_R": (30, -8, 0), "Forearm_R": (98, -4, 10), "Hand_R": (94, -2, 10),
        "UpperArm_L": (-30, 8, 0), "Forearm_L": (56, 4, -7), "Hand_L": (52, 2, -7),
    }
    make_action("Run", {
        0: r_a, 3: r_load_l, 6: r_m1, 9: r_push_l,
        12: r_b, 15: r_load_r, 18: r_m2, 21: r_push_r,
        24: r_a,
    })

    # 4. Jump (20f = 0.67s crouch anticipation -> launch -> tuck)
    make_action("Jump", {
        0:  {"Hips": ((-6, 0, 0), (0, -0.02, -0.14)), "Spine": (-12, 0, 0), "Chest": (-16, 0, 0), "Head": (4, 0, 0),
             "Thigh_L": (34, 3, 0), "Shin_L": (-28, 0, 0), "Foot_L": (4, 0, 0),
             "Thigh_R": (34, -3, 0), "Shin_R": (-28, 0, 0), "Foot_R": (4, 0, 0),
             "UpperArm_L": (-32, 12, 0), "Forearm_L": (8, 0, 0), "UpperArm_R": (-32, -12, 0), "Forearm_R": (8, 0, 0)},
        6:  {"Hips": ((4, 0, 0), (0, 0.02, 0.08)), "Spine": (2, 0, 0), "Chest": (0, 0, 0), "Head": (6, 0, 0),
             "Thigh_L": (48, 2, 0), "Shin_L": (-18, 0, 0), "Foot_L": (-18, 0, 0),
             "Thigh_R": (-14, -2, 0), "Shin_R": (-28, 0, 0), "Foot_R": (-25, 0, 0),
             "UpperArm_L": (88, 22, 0), "Forearm_L": (112, 18, 0), "UpperArm_R": (96, -20, 0), "Forearm_R": (116, -16, 0)},
        13: {"Hips": ((-4, 0, 0), (0, 0, 0.12)), "Spine": (-6, 0, 0), "Chest": (-8, 0, 0), "Head": (-2, 0, 0),
             "Thigh_L": (64, 4, 0), "Shin_L": (-36, 0, 0), "Foot_L": (-12, 0, 0),
             "Thigh_R": (38, -4, 0), "Shin_R": (-30, 0, 0), "Foot_R": (-16, 0, 0),
             "UpperArm_L": (66, 28, 0), "Forearm_L": (92, 22, 0), "UpperArm_R": (72, -26, 0), "Forearm_R": (96, -20, 0)},
        20: {"Hips": ((-2, 0, 0), (0, 0, 0.0)), "Spine": (-4, 0, 0), "Chest": (-4, 0, 0),
             "Thigh_L": (24, 3, 0), "Shin_L": (-12, 0, 0), "Thigh_R": (18, -3, 0), "Shin_R": (-12, 0, 0),
             "UpperArm_L": (28, 18, 0), "Forearm_L": (52, 12, 0), "UpperArm_R": (28, -18, 0), "Forearm_R": (52, -12, 0)},
    })

    # 5. Aim_Pistol (30f subtle breathing two-hand weaver stance)
    aim_p = {
        "Hips": ((-2, 0, -6), (0, 0, -0.02)), "Spine": (-3, 0, 4), "Chest": (-4, 0, 10), "Head": (0, 0, 0),
        "UpperArm_R": (88, -2, 5), "Forearm_R": (90, 0, 5), "Hand_R": (88, 0, 0),
        "UpperArm_L": (68, -28, -20), "Forearm_L": (86, -12, -26), "Hand_L": (88, 0, -18),
        "Thigh_L": (12, 4, 4), "Shin_L": (-6, 0, 0), "Thigh_R": (-10, -4, -4), "Shin_R": (-18, 0, 0),
    }
    aim_p2 = dict(aim_p)
    aim_p2.update({"Chest": (-2.5, 0, 10), "UpperArm_R": (89.5, -2, 5), "Forearm_R": (91.5, 0, 5)})
    make_action("Aim_Pistol", {0: aim_p, 15: aim_p2, 30: aim_p})

    # 6. Shoot_Pistol (8f crisp recoil + recovery)
    kick_p = dict(aim_p)
    kick_p.update({"Chest": (4, 0, 10), "Head": (3, 0, 0), "UpperArm_R": (106, -2, 5), "Forearm_R": (112, 0, 5), "Hand_R": (116, 0, 0),
                   "UpperArm_L": (80, -26, -20), "Forearm_L": (100, -12, -26)})
    rec_p = dict(aim_p)
    rec_p.update({"Chest": (-5, 0, 10), "UpperArm_R": (86, -2, 5), "Forearm_R": (88, 0, 5)})
    make_action("Shoot_Pistol", {0: aim_p, 2: kick_p, 5: rec_p, 8: aim_p})

    # 7. Aim_Rifle (30f two-hand shouldered stance)
    aim_r = {
        "Hips": ((-3, 0, -10), (0, 0, -0.025)), "Spine": (-4, 0, 8), "Chest": (-6, 0, 18), "Head": (-2, -4, 0),
        "UpperArm_R": (56, -18, 12), "Forearm_R": (96, 0, 22), "Hand_R": (90, 0, 10),
        "UpperArm_L": (62, -26, -15), "Forearm_L": (86, -18, -28), "Hand_L": (86, 0, -18),
        "Thigh_L": (14, 6, 6), "Shin_L": (-6, 0, 0), "Thigh_R": (-12, -6, -6), "Shin_R": (-20, 0, 0),
    }
    aim_r2 = dict(aim_r)
    aim_r2.update({"Chest": (-4.5, 0, 18), "UpperArm_R": (57.5, -18, 12)})
    make_action("Aim_Rifle", {0: aim_r, 15: aim_r2, 30: aim_r})

    # 8. Shoot_Rifle (6f crisp kick + recovery)
    kick_r = dict(aim_r)
    kick_r.update({"Chest": (2, 0, 18), "Head": (2, -4, 0), "UpperArm_R": (68, -18, 12), "Forearm_R": (108, 0, 22), "UpperArm_L": (70, -24, -15)})
    make_action("Shoot_Rifle", {0: aim_r, 2: kick_r, 6: aim_r})

    # 9. Reload (36f = 1.2s drop mag -> reach pouch -> insert -> rack slide)
    rel_drop = dict(aim_r)
    rel_drop.update({"Chest": (-10, 2, 16), "Head": (-14, 0, 6), "UpperArm_L": (42, -16, -14), "Forearm_L": (76, -8, -18)})
    rel_pouch = dict(aim_r)
    rel_pouch.update({"Chest": (-12, 4, 12), "Head": (-18, 0, 8), "UpperArm_L": (8, 10, 4), "Forearm_L": (34, 6, -6), "Hand_L": (24, 0, 0)})
    rel_insert = dict(aim_r)
    rel_insert.update({"Chest": (-8, 0, 16), "Head": (-12, 0, 2), "UpperArm_L": (56, -24, -14), "Forearm_L": (96, -14, -22)})
    rel_rack = dict(aim_r)
    rel_rack.update({"Chest": (-4, -2, 20), "Head": (-4, -4, 0), "UpperArm_L": (48, -12, -4), "Forearm_L": (108, -8, -12)})
    make_action("Reload", {0: aim_r, 8: rel_drop, 16: rel_pouch, 24: rel_insert, 30: rel_rack, 36: aim_r})

    # 10. Melee_Swing (16f = 0.53s full torso-twisted right hook)
    make_action("Melee_Swing", {
        0:  {"Hips": ((0, 0, -6), (0, 0, -0.02)), "Chest": (-4, 0, -8), "UpperArm_R": (22, -12, 0), "Forearm_R": (64, 0, 0), "UpperArm_L": (32, 14, -8), "Forearm_L": (78, 0, -16)},
        5:  {"Hips": ((-2, 4, -24), (0, -0.03, -0.04)), "Spine": (2, 4, -28), "Chest": (6, 4, -36), "Head": (0, 0, 10),
             "UpperArm_R": (-24, -38, -28), "Forearm_R": (54, -10, -20), "UpperArm_L": (42, 22, -10), "Forearm_L": (86, 6, -18)},
        9:  {"Hips": ((-6, -4, 24), (0, 0.06, -0.03)), "Spine": (-10, -4, 28), "Chest": (-14, -4, 38), "Head": (-2, 0, -8),
             "UpperArm_R": (94, -18, 36), "Forearm_R": (98, 0, 48), "Hand_R": (94, 0, 48),
             "UpperArm_L": (-14, 18, 12), "Forearm_L": (58, 0, 6)},
        16: {"Hips": ((0, 0, 0), (0, 0, 0)), "Chest": (-3, 0, 0), "UpperArm_R": (14, -8, 0), "Forearm_R": (32, 0, 0), "UpperArm_L": (12, 8, 0), "Forearm_L": (28, 0, 0)},
    })

    # 11. Hit_React (10f = 0.33s stagger back + recovery)
    make_action("Hit_React", {
        0:  {"Chest": (0, 0, 0)},
        3:  {"Hips": ((8, -2, -4), (0, -0.07, -0.02)), "Spine": (14, -2, -6), "Chest": (22, -3, -10), "Neck": (26, 0, 6), "Head": (30, 4, 10),
             "Thigh_L": (12, 4, 0), "Shin_L": (-14, 0, 0), "Thigh_R": (-8, -4, 0), "Shin_R": (-12, 0, 0),
             "UpperArm_L": (34, 28, 0), "Forearm_L": (64, 14, 0), "UpperArm_R": (32, -28, 0), "Forearm_R": (60, -14, 0)},
        7:  {"Hips": ((3, 0, -1), (0, -0.02, -0.01)), "Spine": (4, 0, -2), "Chest": (6, 0, -3), "Head": (8, 0, 2),
             "UpperArm_L": (14, 12, 0), "Forearm_L": (32, 4, 0), "UpperArm_R": (14, -12, 0), "Forearm_R": (32, -4, 0)},
        10: {"Chest": (0, 0, 0)},
    })

    # 12. Death (28f = 0.93s knees buckle -> collapse smoothly to ground)
    make_action("Death", {
        0:  {"Hips": ((0, 0, 0), (0, 0, 0))},
        8:  {"Hips": ((-18, 3, -6), (0, 0.04, -0.22)), "Spine": (-22, 4, -4), "Chest": (-26, 4, 8), "Head": (-14, 6, 12),
             "Thigh_L": (32, 4, 0), "Shin_L": (-42, 0, 0), "Thigh_R": (24, -4, 0), "Shin_R": (-38, 0, 0),
             "UpperArm_L": (38, 28, 0), "Forearm_L": (68, 12, 0), "UpperArm_R": (28, -32, 0), "Forearm_R": (58, -14, 0)},
        18: {"Hips": ((-62, 6, -4), (0, 0.16, -0.56)), "Spine": (-66, 5, 0), "Chest": (-68, 4, 6), "Head": (-58, 8, 14),
             "Thigh_L": (-42, 8, 0), "Shin_L": (-74, 0, 0), "Thigh_R": (-48, -10, 0), "Shin_R": (-78, 0, 0),
             "UpperArm_L": (-36, 40, 0), "Forearm_L": (-16, 44, 0), "UpperArm_R": (-42, -38, 0), "Forearm_R": (-22, -40, 0)},
        28: {"Hips": ((-86, 4, 0), (0, 0.25, -0.78)), "Spine": (-85, 3, 0), "Chest": (-86, 2, 6), "Head": (-76, 6, 16),
             "Thigh_L": (-82, 9, 0), "Shin_L": (-88, 0, 0), "Thigh_R": (-85, -11, 0), "Shin_R": (-88, 0, 0),
             "UpperArm_L": (-62, 44, 0), "Forearm_L": (-42, 46, 0), "UpperArm_R": (-66, -40, 0), "Forearm_R": (-46, -42, 0)},
    })

    # 13. Drive_Idle (36f natural seated driving posture holding steering wheel)
    drv_a = {
        "Hips": ((8, 0, 0), (0, -0.05, -0.36)), "Spine": (6, 0, 0), "Chest": (4, 0, 0), "Head": (0, 0, 2),
        "Thigh_L": (86, 6, 0), "Shin_L": (8, 0, 0), "Foot_L": (-8, 0, 0),
        "Thigh_R": (86, -6, 0), "Shin_R": (8, 0, 0), "Foot_R": (-8, 0, 0),
        "UpperArm_L": (56, 8, -10), "Forearm_L": (82, 0, -14), "Hand_L": (84, 0, -10),
        "UpperArm_R": (56, -8, 10), "Forearm_R": (82, 0, 14), "Hand_R": (84, 0, 10),
    }
    drv_b = dict(drv_a)
    drv_b.update({"Chest": (4, 1, -2), "Head": (1, 0, -3), "UpperArm_L": (60, 8, -5), "Forearm_L": (85, 0, -10), "UpperArm_R": (52, -8, 15), "Forearm_R": (79, 0, 18)})
    make_action("Drive_Idle", {0: drv_a, 18: drv_b, 36: drv_a})

    # 14. Robbery_Crack (30f crouched working on register/safe with both hands)
    rc_a = {
        "Hips": ((-14, 0, 0), (0, 0, -0.08)), "Spine": (-20, 0, -3), "Chest": (-26, 0, -4), "Head": (-16, 0, 2),
        "Thigh_L": (22, 4, 0), "Shin_L": (-22, 0, 0), "Thigh_R": (20, -4, 0), "Shin_R": (-20, 0, 0),
        "UpperArm_L": (42, 10, -14), "Forearm_L": (86, 0, -24),
        "UpperArm_R": (46, -10, 14), "Forearm_R": (88, 0, 24),
    }
    rc_b = dict(rc_a)
    rc_b.update({"Chest": (-24, 2, 6), "Head": (-14, 0, -4), "Forearm_L": (98, 4, -14), "Forearm_R": (74, -4, 16)})
    rc_c = dict(rc_a)
    rc_c.update({"Chest": (-27, -2, -6), "Head": (-18, 0, 4), "Forearm_L": (78, -2, -22), "Forearm_R": (98, 2, 22)})
    make_action("Robbery_Crack", {0: rc_a, 10: rc_b, 20: rc_c, 30: rc_a})

    # 15. Hands_Up (30f nervous surrender sway)
    hu_a = {
        "Hips": ((0, 1, 2), (0.008, 0, 0)), "Chest": (4, 1, 2), "Head": (2, 0, -4),
        "UpperArm_L": (146, 22, 0), "Forearm_L": (166, 8, 0), "Hand_L": (170, 0, 0),
        "UpperArm_R": (144, -22, 0), "Forearm_R": (164, -8, 0), "Hand_R": (170, 0, 0),
    }
    hu_b = {
        "Hips": ((0, -1, -2), (-0.008, 0, 0)), "Chest": (6, -1, -3), "Head": (0, 0, 6),
        "UpperArm_L": (152, 20, 0), "Forearm_L": (168, 6, 0), "Hand_L": (172, 0, 0),
        "UpperArm_R": (140, -24, 0), "Forearm_R": (160, -10, 0), "Hand_R": (168, 0, 0),
    }
    make_action("Hands_Up", {0: hu_a, 15: hu_b, 30: hu_a})

    # 16. Eat_Drink (30f raising right hand to mouth)
    make_action("Eat_Drink", {
        0:  {"Chest": (-2, 0, 0), "UpperArm_R": (14, -8, 0), "Forearm_R": (36, 0, 0), "UpperArm_L": (4, 6, 0), "Forearm_L": (14, 0, 0)},
        10: {"Chest": (0, 0, 2), "Head": (-6, 0, -2), "UpperArm_R": (72, -14, 18), "Forearm_R": (132, -16, 26), "Hand_R": (136, 0, 18)},
        20: {"Chest": (2, 0, 2), "Head": (6, 0, -2), "UpperArm_R": (78, -14, 18), "Forearm_R": (140, -16, 26), "Hand_R": (144, 0, 18)},
        30: {"Chest": (-2, 0, 0), "UpperArm_R": (14, -8, 0), "Forearm_R": (36, 0, 0), "UpperArm_L": (4, 6, 0), "Forearm_L": (14, 0, 0)},
    })

    # 17. Panic_Flee (18f frantic sprint with arms up)
    pf_a = dict(r_a)
    pf_a.update({"UpperArm_L": (118, 36, 0), "Forearm_L": (146, 18, 0), "UpperArm_R": (128, -32, 0), "Forearm_R": (132, -20, 0), "Head": (10, 4, -12)})
    pf_b = dict(r_b)
    pf_b.update({"UpperArm_L": (128, 32, 0), "Forearm_L": (132, 20, 0), "UpperArm_R": (118, -36, 0), "Forearm_R": (146, -18, 0), "Head": (10, -4, 12)})
    make_action("Panic_Flee", {0: pf_a, 9: pf_b, 18: pf_a})

    # 18. Talk_Gesture (48f expressive conversation hand gestures & head nods)
    tg_a = {"Hips": ((0, 1, 2), (0.006, 0, 0)), "Chest": (-2, 0, 0), "Head": (0, 2, 6),
            "UpperArm_L": (26, 12, -6), "Forearm_L": (72, 0, -15), "UpperArm_R": (32, -14, 8), "Forearm_R": (78, 0, 14)}
    tg_b = {"Hips": ((0, -1, -2), (-0.006, 0, 0)), "Chest": (-4, -2, -6), "Head": (4, -2, -8),
            "UpperArm_L": (44, 18, -12), "Forearm_L": (94, 8, -8), "UpperArm_R": (18, -10, 4), "Forearm_R": (56, 0, 10)}
    tg_c = {"Hips": ((0, 1, 2), (0.006, 0, 0)), "Chest": (0, 2, 6), "Head": (-4, 2, 4),
            "UpperArm_L": (20, 10, -4), "Forearm_L": (58, 0, -12), "UpperArm_R": (48, -18, 12), "Forearm_R": (98, -8, 12)}
    make_action("Talk_Gesture", {0: tg_a, 16: tg_b, 32: tg_c, 48: tg_a})

    # ==================================================================
    # 21 NEW RICH ANIMATIONS FOR OLEG & NPCs (30 FPS)
    # ==================================================================

    # 19. Idle_LookAround (90f = 3.0s checks left, then right, shifts weight)
    la_0 = dict(idle_0)
    la_l = dict(idle_0)
    la_l.update({"Hips": ((0, 2, 4), (0.014, 0, 0)), "Chest": (-1, 1, 10), "Neck": (0, 0, 16), "Head": (2, 2, 34)})
    la_c = dict(idle_1)
    la_r = dict(idle_1)
    la_r.update({"Hips": ((0, -2, -4), (-0.014, 0, 0)), "Chest": (-1, -1, -10), "Neck": (0, 0, -16), "Head": (2, -2, -34)})
    make_action("Idle_LookAround", {0: la_0, 22: la_l, 45: la_c, 68: la_r, 90: la_0})

    # 20. Idle_HandsInPockets (60f relaxed Russian street stance, hands tucked near hips/pockets)
    hip_a = {
        "Hips": ((2, 2, 4), (0.010, 0, -0.01)), "Spine": (-2, -1, -2), "Chest": (-4, -1, -3), "Head": (2, 1, 4),
        "Thigh_L": (5, 4, 4), "Shin_L": (-6, 0, 0), "Thigh_R": (-2, -4, -4), "Shin_R": (-2, 0, 0),
        "UpperArm_L": (-8, 14, 4), "Forearm_L": (24, -14, -22), "Hand_L": (18, -10, -16),
        "UpperArm_R": (-8, -14, -4), "Forearm_R": (24, 14, 22), "Hand_R": (18, 10, 16),
    }
    hip_b = dict(hip_a)
    hip_b.update({"Hips": ((1, -2, -3), (-0.010, 0, -0.005)), "Chest": (-2, 1, 2), "Head": (0, -1, -3)})
    make_action("Idle_HandsInPockets", {0: hip_a, 30: hip_b, 60: hip_a})

    # 21. Idle_CombatReady (30f boxer guard, fists up, rhythmic weight bounce)
    cb_a = {
        "Hips": ((-6, 0, -16), (0, 0, -0.05)), "Spine": (-8, 0, -12), "Chest": (-10, 0, -10), "Head": (-4, 0, 4),
        "Thigh_L": (22, 6, 8), "Shin_L": (-16, 0, 0), "Thigh_R": (-14, -6, -10), "Shin_R": (-24, 0, 0),
        "UpperArm_L": (46, 16, -12), "Forearm_L": (124, 6, -24), "Hand_L": (126, 0, -20),
        "UpperArm_R": (36, -18, 14), "Forearm_R": (128, -8, 28), "Hand_R": (130, 0, 24),
    }
    cb_b = dict(cb_a)
    cb_b.update({"Hips": ((-8, 0, -16), (0, 0, -0.085)), "Chest": (-12, 0, -8), "Thigh_L": (28, 6, 8), "Shin_L": (-24, 0, 0), "Thigh_R": (-10, -6, -10), "Shin_R": (-32, 0, 0),
                 "UpperArm_L": (50, 16, -12), "UpperArm_R": (40, -18, 14)})
    make_action("Idle_CombatReady", {0: cb_a, 15: cb_b, 30: cb_a})

    # 22. Walk_Start (12f = 0.4s lean forward from idle into first step)
    ws_mid = {
        "Hips": ((-5, -2, 3), (-0.008, 0.02, -0.01)), "Spine": (-6, 1, -2), "Chest": (-8, 1, -5), "Head": (2, 0, 0),
        "Thigh_L": (20, 2, 0), "Shin_L": (-16, 0, 0), "Thigh_R": (-10, -2, 0), "Shin_R": (-20, 0, 0),
        "UpperArm_L": (-10, 5, 0), "Forearm_L": (14, 0, 0), "UpperArm_R": (14, -5, 0), "Forearm_R": (28, 0, 0),
    }
    make_action("Walk_Start", {0: idle_0, 6: ws_mid, 12: w_contact_l})

    # 23. Walk_Stop (14f = 0.47s plant foot and settle back to idle)
    wst_plant = {
        "Hips": ((2, 1, 2), (0.004, 0.01, -0.022)), "Spine": (1, 0, -1), "Chest": (2, 0, -2), "Head": (0, 0, 0),
        "Thigh_L": (14, 3, 2), "Shin_L": (-10, 0, 0), "Thigh_R": (-4, -3, -2), "Shin_R": (-10, 0, 0),
        "UpperArm_L": (-6, 6, 0), "Forearm_L": (16, 0, 0), "UpperArm_R": (10, -6, 0), "Forearm_R": (22, 0, 0),
    }
    make_action("Walk_Stop", {0: w_contact_l, 7: wst_plant, 14: idle_0})

    # 24. Jog (24f = 0.8s medium natural jog)
    j_a = {
        "Hips": ((-6, -3, 7), (-0.012, 0, 0.030)), "Spine": (-7, 1, -2), "Chest": (-8, 2, -9), "Head": (2, 0, 0),
        "Thigh_L": (38, 2, 0), "Shin_L": (14, 0, 0), "Foot_L": (10, 0, 0),
        "Thigh_R": (-30, -2, 0), "Shin_R": (-66, 0, 0), "Foot_R": (-22, 0, 0),
        "UpperArm_L": (-30, 6, 0), "Forearm_L": (46, 3, -6),
        "UpperArm_R": (34, -6, 0), "Forearm_R": (88, -3, 8),
    }
    j_m = {
        "Hips": ((-7, 0, 0), (0, 0, -0.024)), "Spine": (-7, 0, 0), "Chest": (-8, 0, 0), "Head": (2, 0, 0),
        "Thigh_L": (10, 1, 0), "Shin_L": (-10, 0, 0), "Thigh_R": (4, -1, 0), "Shin_R": (-58, 0, 0),
        "UpperArm_L": (-2, 6, 0), "Forearm_L": (64, 2, -5), "UpperArm_R": (-2, -6, 0), "Forearm_R": (64, -2, 5),
    }
    j_b = {
        "Hips": ((-6, 3, -7), (0.012, 0, 0.030)), "Spine": (-7, -1, 2), "Chest": (-8, -2, 9), "Head": (2, 0, 0),
        "Thigh_R": (38, -2, 0), "Shin_R": (14, 0, 0), "Foot_R": (10, 0, 0),
        "Thigh_L": (-30, 2, 0), "Shin_L": (-66, 0, 0), "Foot_L": (-22, 0, 0),
        "UpperArm_R": (-30, -6, 0), "Forearm_R": (46, -3, 6),
        "UpperArm_L": (34, 6, 0), "Forearm_L": (88, 3, -8),
    }
    make_action("Jog", {0: j_a, 6: j_m, 12: j_b, 18: j_m, 24: j_a})

    # 25. Sprint (20f = 0.67s explosive 8-phase GTA sprint: drive, absorption, mid-stance, explosive toe-off)
    sp_a = {
        "Hips": ((-16, -5.5, 15), (-0.020, 0, 0.062)), "Spine": (-17, 2.5, -5), "Chest": (-19, 4.5, -18), "Neck": (6, -1.5, 4), "Head": (7, -1, 7),
        "Thigh_L": (72, 2, 0), "Shin_L": (14, 0, 0), "Foot_L": (16, 0, 0),
        "Thigh_R": (-54, -2, 0), "Shin_R": (-108, 0, 0), "Foot_R": (-40, 0, 0),
        "UpperArm_L": (-60, 10, 0), "Forearm_L": (38, 5, -12), "Hand_L": (34, 2, -10),
        "UpperArm_R": (66, -10, 0), "Forearm_R": (128, -5, 16), "Hand_R": (124, -2, 16),
    }
    sp_load_l = {
        "Hips": ((-17.5, -6.5, 7), (-0.024, 0, -0.044)), "Spine": (-18, 3, -3), "Chest": (-20, 3.5, -9), "Neck": (7, -1, 2), "Head": (8, -1, 3),
        "Thigh_L": (32, 2, 0), "Shin_L": (-26, 0, 0), "Foot_L": (-2, 0, 0),
        "Thigh_R": (-18, -2, 0), "Shin_R": (-112, 0, 0), "Foot_R": (-28, 0, 0),
        "UpperArm_L": (-30, 9, 0), "Forearm_L": (70, 4, -9), "Hand_L": (66, 2, -8),
        "UpperArm_R": (32, -9, 0), "Forearm_R": (108, -4, 12), "Hand_R": (104, -2, 12),
    }
    sp_m1 = {
        "Hips": ((-16, -2, 0), (-0.008, 0, -0.012)), "Spine": (-16, 0.5, 0), "Chest": (-18, 0.5, 0), "Neck": (6, 0, 0), "Head": (6, 0, 0),
        "Thigh_L": (6, 1, 0), "Shin_L": (-16, 0, 0), "Foot_L": (-4, 0, 0),
        "Thigh_R": (26, -1, 0), "Shin_R": (-92, 0, 0), "Foot_R": (-18, 0, 0),
        "UpperArm_L": (-6, 9, 0), "Forearm_L": (86, 4, -8), "Hand_L": (82, 2, -8),
        "UpperArm_R": (-6, -9, 0), "Forearm_R": (86, -4, 8), "Hand_R": (82, -2, 8),
    }
    sp_push_l = {
        "Hips": ((-15, 3, -8), (0.012, 0, 0.048)), "Spine": (-16, -1.5, 3), "Chest": (-18, -2.5, 11), "Neck": (5, 0.5, -2), "Head": (6, 0.5, -4),
        "Thigh_L": (-36, 1.5, 0), "Shin_L": (-68, 0, 0), "Foot_L": (-42, 0, 0),
        "Thigh_R": (58, -1.5, 0), "Shin_R": (-34, 0, 0), "Foot_R": (4, 0, 0),
        "UpperArm_L": (40, 10, 0), "Forearm_L": (112, 5, -14), "Hand_L": (108, 2, -14),
        "UpperArm_R": (-38, -10, 0), "Forearm_R": (54, -4, 10), "Hand_R": (50, -2, 10),
    }
    sp_b = {
        "Hips": ((-16, 5.5, -15), (0.020, 0, 0.062)), "Spine": (-17, -2.5, 5), "Chest": (-19, -4.5, 18), "Neck": (6, 1.5, -4), "Head": (7, 1, -7),
        "Thigh_R": (72, -2, 0), "Shin_R": (14, 0, 0), "Foot_R": (16, 0, 0),
        "Thigh_L": (-54, 2, 0), "Shin_L": (-108, 0, 0), "Foot_L": (-40, 0, 0),
        "UpperArm_R": (-60, -10, 0), "Forearm_R": (38, -5, 12), "Hand_R": (34, -2, 10),
        "UpperArm_L": (66, 10, 0), "Forearm_L": (128, 5, -16), "Hand_L": (124, 2, -16),
    }
    sp_load_r = {
        "Hips": ((-17.5, 6.5, -7), (0.024, 0, -0.044)), "Spine": (-18, -3, 3), "Chest": (-20, -3.5, 9), "Neck": (7, 1, -2), "Head": (8, 1, -3),
        "Thigh_R": (32, -2, 0), "Shin_R": (-26, 0, 0), "Foot_R": (-2, 0, 0),
        "Thigh_L": (-18, 2, 0), "Shin_L": (-112, 0, 0), "Foot_L": (-28, 0, 0),
        "UpperArm_R": (-30, -9, 0), "Forearm_R": (70, -4, 9), "Hand_R": (66, -2, 8),
        "UpperArm_L": (32, 9, 0), "Forearm_L": (108, 4, -12), "Hand_L": (104, 2, -12),
    }
    sp_m2 = {
        "Hips": ((-16, 2, 0), (0.008, 0, -0.012)), "Spine": (-16, -0.5, 0), "Chest": (-18, -0.5, 0), "Neck": (6, 0, 0), "Head": (6, 0, 0),
        "Thigh_R": (6, -1, 0), "Shin_R": (-16, 0, 0), "Foot_R": (-4, 0, 0),
        "Thigh_L": (26, 1, 0), "Shin_L": (-92, 0, 0), "Foot_L": (-18, 0, 0),
        "UpperArm_L": (-6, 9, 0), "Forearm_L": (86, 4, -8), "Hand_L": (82, 2, -8),
        "UpperArm_R": (-6, -9, 0), "Forearm_R": (86, -4, 8), "Hand_R": (82, -2, 8),
    }
    sp_push_r = {
        "Hips": ((-15, -3, 8), (-0.012, 0, 0.048)), "Spine": (-16, 1.5, -3), "Chest": (-18, 2.5, -11), "Neck": (5, -0.5, 2), "Head": (6, -0.5, 4),
        "Thigh_R": (-36, -1.5, 0), "Shin_R": (-68, 0, 0), "Foot_R": (-42, 0, 0),
        "Thigh_L": (58, 1.5, 0), "Shin_L": (-34, 0, 0), "Foot_L": (4, 0, 0),
        "UpperArm_R": (40, -10, 0), "Forearm_R": (112, -5, 14), "Hand_R": (108, -2, 14),
        "UpperArm_L": (-38, 10, 0), "Forearm_L": (54, 4, -10), "Hand_L": (50, 2, -10),
    }
    make_action("Sprint", {
        0: sp_a, 2: sp_load_l, 5: sp_m1, 8: sp_push_l,
        10: sp_b, 12: sp_load_r, 15: sp_m2, 18: sp_push_r,
        20: sp_a,
    })

    # 26. Sprint_Stop_Skid (18f = 0.6s leaning back braking slide with arms out for balance)
    make_action("Sprint_Stop_Skid", {
        0:  sp_a,
        6:  {"Hips": ((14, 4, -14), (0, -0.04, -0.14)), "Spine": (12, 3, -10), "Chest": (10, 2, -6), "Head": (-4, 0, 6),
             "Thigh_L": (46, 8, 8), "Shin_L": (26, 0, 0), "Foot_L": (22, 0, 0),
             "Thigh_R": (-12, -8, -8), "Shin_R": (-42, 0, 0), "Foot_R": (-8, 0, 0),
             "UpperArm_L": (24, 44, -12), "Forearm_L": (46, 36, -10), "UpperArm_R": (-18, -42, 12), "Forearm_R": (18, -32, 10)},
        12: {"Hips": ((6, 2, -6), (0, -0.02, -0.06)), "Spine": (4, 1, -4), "Chest": (2, 0, -2),
             "Thigh_L": (22, 4, 4), "Shin_L": (-8, 0, 0), "Thigh_R": (-6, -4, -4), "Shin_R": (-16, 0, 0),
             "UpperArm_L": (12, 24, 0), "Forearm_L": (28, 14, 0), "UpperArm_R": (4, -22, 0), "Forearm_R": (22, -12, 0)},
        18: idle_0,
    })

    # 27. Turn_Left_90 (14f smooth 90-deg left pivot step)
    make_action("Turn_Left_90", {
        0:  idle_0,
        5:  {"Hips": ((-2, 2, 18), (-0.01, 0, -0.02)), "Spine": (-2, 1, 24), "Chest": (-2, 0, 32), "Head": (0, 0, 42),
             "Thigh_L": (18, 6, 22), "Shin_L": (-24, 0, 18), "Thigh_R": (-6, -4, 8), "Shin_R": (-10, 0, 8),
             "UpperArm_L": (-10, 12, 24), "Forearm_L": (18, 8, 22), "UpperArm_R": (18, -10, 30), "Forearm_R": (36, -6, 32)},
        10: {"Hips": ((-1, 0, 8), (0, 0, -0.01)), "Chest": (-2, 0, 10), "Head": (0, 0, 8),
             "Thigh_L": (6, 3, 6), "Shin_L": (-6, 0, 4), "Thigh_R": (8, -3, 4), "Shin_R": (-14, 0, 4),
             "UpperArm_L": (4, 8, 8), "Forearm_L": (16, 4, 8), "UpperArm_R": (6, -8, 10), "Forearm_R": (18, -4, 10)},
        14: idle_0,
    })

    # 28. Turn_Right_90 (14f smooth 90-deg right pivot step)
    make_action("Turn_Right_90", {
        0:  idle_0,
        5:  {"Hips": ((-2, -2, -18), (0.01, 0, -0.02)), "Spine": (-2, -1, -24), "Chest": (-2, 0, -32), "Head": (0, 0, -42),
             "Thigh_R": (18, -6, -22), "Shin_R": (-24, 0, -18), "Thigh_L": (-6, 4, -8), "Shin_L": (-10, 0, -8),
             "UpperArm_R": (-10, -12, -24), "Forearm_R": (18, -8, -22), "UpperArm_L": (18, 10, -30), "Forearm_L": (36, 6, -32)},
        10: {"Hips": ((-1, 0, -8), (0, 0, -0.01)), "Chest": (-2, 0, -10), "Head": (0, 0, -8),
             "Thigh_R": (6, -3, -6), "Shin_R": (-6, 0, -4), "Thigh_L": (8, 3, -4), "Shin_L": (-14, 0, -4),
             "UpperArm_R": (4, -8, -8), "Forearm_R": (16, -4, -8), "UpperArm_L": (6, 8, -10), "Forearm_L": (18, 4, -10)},
        14: idle_0,
    })

    # 29. Turn_180_Pivot (18f athletic 180-deg turnaround with torso twist)
    make_action("Turn_180_Pivot", {
        0:  idle_0,
        6:  {"Hips": ((-4, -3, -34), (0.01, 0, -0.04)), "Spine": (-4, -2, -46), "Chest": (-4, 0, -60), "Head": (0, 0, -76),
             "Thigh_R": (24, -8, -32), "Shin_R": (-34, 0, -28), "Thigh_L": (-10, 4, -14), "Shin_L": (-18, 0, -14),
             "UpperArm_R": (-16, -20, -48), "Forearm_R": (36, -12, -48), "UpperArm_L": (26, 16, -54), "Forearm_L": (64, 8, -56)},
        12: {"Hips": ((-2, 2, -16), (0, 0, -0.02)), "Chest": (-2, 0, -18), "Head": (0, 0, -12),
             "Thigh_L": (16, 4, -12), "Shin_L": (-22, 0, -10), "Thigh_R": (4, -4, -8), "Shin_R": (-8, 0, -6),
             "UpperArm_L": (10, 12, -14), "Forearm_L": (28, 6, -14), "UpperArm_R": (6, -12, -14), "Forearm_R": (24, -6, -14)},
        18: idle_0,
    })

    # 30. Fall_Loop (18f mid-air falling pose with waving balance arms)
    fl_a = {
        "Hips": ((-6, 2, 4), (0, 0, 0.04)), "Spine": (-8, 2, 2), "Chest": (-10, 2, 4), "Head": (-8, 0, 0),
        "Thigh_L": (42, 8, 4), "Shin_L": (-36, 0, 0), "Foot_L": (-18, 0, 0),
        "Thigh_R": (24, -8, -4), "Shin_R": (-24, 0, 0), "Foot_R": (-16, 0, 0),
        "UpperArm_L": (118, 48, 0), "Forearm_L": (136, 36, 0),
        "UpperArm_R": (96, -42, 0), "Forearm_R": (118, -32, 0),
    }
    fl_b = {
        "Hips": ((-6, -2, -4), (0, 0, 0.02)), "Spine": (-8, -2, -2), "Chest": (-10, -2, -4), "Head": (-6, 0, 0),
        "Thigh_L": (26, 8, 4), "Shin_L": (-24, 0, 0), "Foot_L": (-16, 0, 0),
        "Thigh_R": (44, -8, -4), "Shin_R": (-38, 0, 0), "Foot_R": (-18, 0, 0),
        "UpperArm_L": (96, 42, 0), "Forearm_L": (118, 32, 0),
        "UpperArm_R": (118, -48, 0), "Forearm_R": (136, -36, 0),
    }
    make_action("Fall_Loop", {0: fl_a, 9: fl_b, 18: fl_a})

    # 31. Land_Soft (12f light knee bend landing recovery)
    make_action("Land_Soft", {
        0:  {"Hips": ((-4, 0, 0), (0, 0, 0.02)), "Chest": (-6, 0, 0), "Thigh_L": (18, 4, 0), "Shin_L": (-10, 0, 0), "Thigh_R": (14, -4, 0), "Shin_R": (-10, 0, 0),
             "UpperArm_L": (24, 22, 0), "Forearm_L": (46, 14, 0), "UpperArm_R": (24, -22, 0), "Forearm_R": (46, -14, 0)},
        4:  {"Hips": ((-10, 0, 0), (0, -0.02, -0.15)), "Spine": (-12, 0, 0), "Chest": (-14, 0, 0), "Head": (4, 0, 0),
             "Thigh_L": (42, 6, 0), "Shin_L": (-36, 0, 0), "Foot_L": (4, 0, 0), "Thigh_R": (38, -6, 0), "Shin_R": (-34, 0, 0), "Foot_R": (4, 0, 0),
             "UpperArm_L": (8, 24, 0), "Forearm_L": (34, 14, 0), "UpperArm_R": (8, -24, 0), "Forearm_R": (34, -14, 0)},
        12: idle_0,
    })

    # 32. Land_Heavy (18f deep crouch absorbing hard landing)
    make_action("Land_Heavy", {
        0:  {"Hips": ((-6, 0, 0), (0, 0, 0.02)), "Chest": (-10, 0, 0), "Thigh_L": (24, 5, 0), "Shin_L": (-14, 0, 0), "Thigh_R": (20, -5, 0), "Shin_R": (-14, 0, 0),
             "UpperArm_L": (32, 28, 0), "Forearm_L": (56, 18, 0), "UpperArm_R": (32, -28, 0), "Forearm_R": (56, -18, 0)},
        5:  {"Hips": ((-18, 0, 0), (0, -0.04, -0.34)), "Spine": (-24, 0, 0), "Chest": (-32, 0, 0), "Head": (-8, 0, 0),
             "Thigh_L": (72, 10, 0), "Shin_L": (-64, 0, 0), "Foot_L": (8, 0, 0), "Thigh_R": (66, -10, 0), "Shin_R": (-60, 0, 0), "Foot_R": (8, 0, 0),
             "UpperArm_L": (36, 26, -14), "Forearm_L": (58, 12, -16), "UpperArm_R": (42, -22, 10), "Forearm_R": (64, -10, 12)},
        11: {"Hips": ((-10, 0, 0), (0, -0.02, -0.16)), "Spine": (-12, 0, 0), "Chest": (-16, 0, 0),
             "Thigh_L": (42, 6, 0), "Shin_L": (-36, 0, 0), "Thigh_R": (38, -6, 0), "Shin_R": (-34, 0, 0),
             "UpperArm_L": (16, 14, 0), "Forearm_L": (36, 6, 0), "UpperArm_R": (16, -14, 0), "Forearm_R": (36, -6, 0)},
        18: idle_0,
    })

    # 33. Punch_Combo_1 (14f fast left jab + shoulder snap)
    make_action("Punch_Combo_1", {
        0:  cb_a,
        4:  {"Hips": ((-6, 0, -24), (0, 0.04, -0.05)), "Spine": (-8, 0, -26), "Chest": (-10, 0, -32), "Head": (-2, 0, 8),
             "Thigh_L": (26, 6, 8), "Shin_L": (-18, 0, 0), "Thigh_R": (-18, -6, -10), "Shin_R": (-26, 0, 0),
             "UpperArm_L": (92, -6, -18), "Forearm_L": (94, 0, -20), "Hand_L": (92, 0, -18),
             "UpperArm_R": (34, -18, 12), "Forearm_R": (132, -8, 28), "Hand_R": (134, 0, 24)},
        8:  {"Hips": ((-6, 0, -18), (0, 0.02, -0.05)), "Chest": (-10, 0, -16), "UpperArm_L": (64, 10, -14), "Forearm_L": (110, 4, -20),
             "UpperArm_R": (36, -18, 14), "Forearm_R": (128, -8, 28)},
        14: cb_a,
    })

    # 34. Punch_Combo_2 (16f strong right cross + hip rotation)
    make_action("Punch_Combo_2", {
        0:  cb_a,
        4:  {"Hips": ((-6, 2, -26), (0, -0.02, -0.06)), "Spine": (-6, 2, -24), "Chest": (-4, 2, -26),
             "UpperArm_R": (18, -22, 6), "Forearm_R": (116, -10, 18), "UpperArm_L": (46, 16, -10), "Forearm_L": (120, 6, -22)},
        8:  {"Hips": ((-8, -4, 26), (0, 0.08, -0.05)), "Spine": (-10, -4, 30), "Chest": (-12, -4, 38), "Head": (-2, 0, -10),
             "Thigh_L": (28, 6, 6), "Shin_L": (-20, 0, 0), "Thigh_R": (-22, -6, 14), "Shin_R": (-28, 0, 10),
             "UpperArm_R": (94, 4, 20), "Forearm_R": (96, 0, 22), "Hand_R": (94, 0, 20),
             "UpperArm_L": (26, 22, 6), "Forearm_L": (118, 8, -14)},
        16: cb_a,
    })

    # 35. Punch_Combo_3 (20f heavy right haymaker hook + follow-through)
    make_action("Punch_Combo_3", {
        0:  cb_a,
        6:  {"Hips": ((-4, 5, -36), (0, -0.04, -0.07)), "Spine": (2, 5, -38), "Chest": (6, 5, -46), "Head": (0, 0, 12),
             "Thigh_L": (24, 6, 4), "Shin_L": (-20, 0, 0), "Thigh_R": (-16, -6, -14), "Shin_R": (-30, 0, 0),
             "UpperArm_R": (-18, -44, -36), "Forearm_R": (72, -20, -24), "UpperArm_L": (48, 22, -10), "Forearm_L": (116, 8, -20)},
        11: {"Hips": ((-10, -6, 36), (0, 0.10, -0.06)), "Spine": (-14, -6, 42), "Chest": (-18, -6, 52), "Head": (-2, 0, -14),
             "Thigh_L": (30, 8, 12), "Shin_L": (-22, 0, 0), "Thigh_R": (-24, -8, 18), "Shin_R": (-32, 0, 14),
             "UpperArm_R": (92, -16, 48), "Forearm_R": (96, 0, 74), "Hand_R": (92, 0, 74),
             "UpperArm_L": (-16, 24, 16), "Forearm_L": (72, 4, 8)},
        20: cb_a,
    })

    # 36. Block_Guard (24f tight defensive guard covering face)
    bg_a = {
        "Hips": ((-8, 0, -12), (0, -0.02, -0.07)), "Spine": (-12, 0, -8), "Chest": (-16, 0, -6), "Head": (-10, 0, 4),
        "Thigh_L": (26, 6, 6), "Shin_L": (-22, 0, 0), "Thigh_R": (-14, -6, -8), "Shin_R": (-28, 0, 0),
        "UpperArm_L": (64, -10, -14), "Forearm_L": (146, -14, -22), "Hand_L": (148, 0, -16),
        "UpperArm_R": (64, 10, 14), "Forearm_R": (146, 14, 22), "Hand_R": (148, 0, 16),
    }
    bg_b = dict(bg_a)
    bg_b.update({"Chest": (-18, 0, -4), "UpperArm_L": (68, -10, -14), "UpperArm_R": (68, 10, 14)})
    make_action("Block_Guard", {0: bg_a, 12: bg_b, 24: bg_a})

    # 37. Sit_Tram_Window (90f = 3.0s seated calmly in tram, left arm near window sill, looking out with tram sway)
    st_a = {
        "Hips": ((6, 0, 0), (0, -0.04, -0.38)), "Spine": (4, -1, 2), "Chest": (2, -2, 6), "Neck": (0, 0, 12), "Head": (-2, -2, 28),
        "Thigh_L": (88, 6, 4), "Shin_L": (2, 0, 0), "Foot_L": (-2, 0, 0),
        "Thigh_R": (88, -6, -4), "Shin_R": (4, 0, 0), "Foot_R": (-2, 0, 0),
        "UpperArm_L": (34, 24, -6), "Forearm_L": (78, 12, -20), "Hand_L": (72, 0, -14),
        "UpperArm_R": (24, -8, 10), "Forearm_R": (62, -4, 22), "Hand_R": (56, 0, 18),
    }
    st_b = dict(st_a)
    st_b.update({"Spine": (5, 1, 3), "Chest": (3, 1, 8), "Head": (0, 1, 34), "UpperArm_L": (36, 24, -6)})
    st_c = dict(st_a)
    st_c.update({"Spine": (3, -2, 1), "Chest": (1, -3, 4), "Head": (-3, -3, 22)})
    make_action("Sit_Tram_Window", {0: st_a, 30: st_b, 60: st_c, 90: st_a})

    # 38. Phone_Call (60f = 2.0s right hand holding phone to ear, left hand gesturing naturally)
    ph_a = {
        "Hips": ((0, 1, 2), (0.006, 0, 0)), "Spine": (-1, 0, 0), "Chest": (-2, -2, 2), "Head": (2, -6, -4),
        "Thigh_L": (4, 3, 2), "Shin_L": (-4, 0, 0), "Thigh_R": (-2, -3, -2), "Shin_R": (-2, 0, 0),
        "UpperArm_R": (64, -22, 16), "Forearm_R": (152, -16, 28), "Hand_R": (156, -8, 22),
        "UpperArm_L": (22, 10, -4), "Forearm_L": (64, 2, -14), "Hand_L": (60, 0, -10),
    }
    ph_b = dict(ph_a)
    ph_b.update({"Hips": ((0, -1, -2), (-0.006, 0, 0)), "Chest": (-3, -1, -4), "Head": (-2, -7, 4),
                 "UpperArm_L": (36, 16, -10), "Forearm_L": (86, 6, -8), "Hand_L": (82, 4, -6)})
    make_action("Phone_Call", {0: ph_a, 24: ph_b, 44: ph_a, 60: ph_a})

    # 39. Interact_Grab (16f reaching out with right hand to open/grab)
    make_action("Interact_Grab", {
        0:  idle_0,
        7:  {"Hips": ((-4, 0, 6), (0, 0.03, -0.02)), "Spine": (-6, 0, 8), "Chest": (-8, 0, 12), "Head": (-4, 0, -4),
             "UpperArm_R": (74, -8, 8), "Forearm_R": (84, 0, 10), "Hand_R": (80, 0, 6),
             "UpperArm_L": (-4, 8, 0), "Forearm_L": (16, 0, 0)},
        11: {"Hips": ((-3, 0, 4), (0, 0.02, -0.01)), "Spine": (-4, 0, 6), "Chest": (-6, 0, 8), "Head": (-2, 0, -2),
             "UpperArm_R": (66, -10, 6), "Forearm_R": (96, 0, 10), "Hand_R": (92, 0, 6)},
        16: idle_0,
    })

    # ==================================================================
    # GTA LOCOMOTION EXPANSION: 8-WAY STRAFE, COVER, EQUIP, CAR ENTER/EXIT
    # ==================================================================

    # 40. Walk_Bwd (30f = 1.0s tactical backward step while aiming/facing forward)
    wb_l = {
        "Hips": ((3, -3, -5), (-0.012, 0, -0.014)), "Spine": (-4, 1, 2), "Chest": (-6, 2, 5), "Head": (2, 0, 0),
        "Thigh_L": (-24, 3, 0), "Shin_L": (-34, 0, 0), "Foot_L": (-18, 0, 0),
        "Thigh_R": (18, -3, 0), "Shin_R": (-6, 0, 0), "Foot_R": (10, 0, 0),
        "UpperArm_L": (12, 8, -4), "Forearm_L": (28, 4, -6),
        "UpperArm_R": (-8, -8, 4), "Forearm_R": (16, -4, 6),
    }
    wb_m = {
        "Hips": ((2, 0, 0), (0, 0, 0.012)), "Spine": (-3, 0, 0), "Chest": (-5, 0, 0), "Head": (1, 0, 0),
        "Thigh_L": (-4, 2, 0), "Shin_L": (-28, 0, 0), "Foot_L": (-6, 0, 0),
        "Thigh_R": (4, -2, 0), "Shin_R": (-16, 0, 0), "Foot_R": (0, 0, 0),
        "UpperArm_L": (4, 8, -2), "Forearm_L": (22, 3, -5),
        "UpperArm_R": (4, -8, 2), "Forearm_R": (22, -3, 5),
    }
    wb_r = {
        "Hips": ((3, 3, 5), (0.012, 0, -0.014)), "Spine": (-4, -1, -2), "Chest": (-6, -2, -5), "Head": (2, 0, 0),
        "Thigh_R": (-24, -3, 0), "Shin_R": (-34, 0, 0), "Foot_R": (-18, 0, 0),
        "Thigh_L": (18, 3, 0), "Shin_L": (-6, 0, 0), "Foot_L": (10, 0, 0),
        "UpperArm_R": (12, -8, 4), "Forearm_R": (28, -4, 6),
        "UpperArm_L": (-8, 8, -4), "Forearm_L": (16, 4, -6),
    }
    make_action("Walk_Bwd", {0: wb_l, 7: wb_m, 15: wb_r, 22: wb_m, 30: wb_l})

    # 41. Strafe_L (24f = 0.8s lateral combat sidestep left)
    sl_1 = {
        "Hips": ((-3, -6, 6), (-0.030, 0, -0.020)), "Spine": (-4, 3, -4), "Chest": (-5, 4, -8), "Head": (1, -2, 4),
        "Thigh_L": (12, 24, 10), "Shin_L": (-14, 0, 0), "Foot_L": (4, 12, 6),
        "Thigh_R": (4, -8, -4), "Shin_R": (-22, 0, 0), "Foot_R": (-8, -6, -4),
        "UpperArm_L": (14, 12, -4), "Forearm_L": (34, 4, -8),
        "UpperArm_R": (8, -10, 4), "Forearm_R": (32, -4, 8),
    }
    sl_2 = {
        "Hips": ((-2, -2, 2), (0.0, 0, 0.018)), "Spine": (-3, 1, -2), "Chest": (-4, 2, -4), "Head": (0, 0, 2),
        "Thigh_L": (8, 4, 2), "Shin_L": (-12, 0, 0), "Foot_L": (0, 0, 0),
        "Thigh_R": (14, 8, 6), "Shin_R": (-32, 0, 0), "Foot_R": (-6, 4, 0),
        "UpperArm_L": (10, 10, -4), "Forearm_L": (30, 3, -6),
        "UpperArm_R": (12, -10, 4), "Forearm_R": (34, -3, 6),
    }
    sl_3 = {
        "Hips": ((-3, 3, -3), (0.016, 0, -0.016)), "Spine": (-4, -1, 2), "Chest": (-5, -1, 4), "Head": (1, 1, -2),
        "Thigh_L": (6, -6, -4), "Shin_L": (-20, 0, 0), "Foot_L": (-6, -4, 0),
        "Thigh_R": (10, 14, 10), "Shin_R": (-16, 0, 0), "Foot_R": (2, 6, 4),
        "UpperArm_L": (12, 10, -4), "Forearm_L": (32, 3, -6),
        "UpperArm_R": (10, -10, 4), "Forearm_R": (30, -3, 6),
    }
    make_action("Strafe_L", {0: sl_1, 6: sl_2, 12: sl_3, 18: sl_2, 24: sl_1})

    # 42. Strafe_R (24f = 0.8s lateral combat sidestep right)
    sr_1 = {
        "Hips": ((-3, 6, -6), (0.030, 0, -0.020)), "Spine": (-4, -3, 4), "Chest": (-5, -4, 8), "Head": (1, 2, -4),
        "Thigh_R": (12, -24, -10), "Shin_R": (-14, 0, 0), "Foot_R": (4, -12, -6),
        "Thigh_L": (4, 8, 4), "Shin_L": (-22, 0, 0), "Foot_L": (-8, 6, 4),
        "UpperArm_R": (14, -12, 4), "Forearm_R": (34, -4, 8),
        "UpperArm_L": (8, 10, -4), "Forearm_L": (32, 4, -8),
    }
    sr_2 = {
        "Hips": ((-2, 2, -2), (0.0, 0, 0.018)), "Spine": (-3, -1, 2), "Chest": (-4, -2, 4), "Head": (0, 0, -2),
        "Thigh_R": (8, -4, -2), "Shin_R": (-12, 0, 0), "Foot_R": (0, 0, 0),
        "Thigh_L": (14, -8, -6), "Shin_L": (-32, 0, 0), "Foot_L": (-6, -4, 0),
        "UpperArm_R": (10, -10, 4), "Forearm_R": (30, -3, 6),
        "UpperArm_L": (12, 10, -4), "Forearm_L": (34, 3, -6),
    }
    sr_3 = {
        "Hips": ((-3, -3, 3), (-0.016, 0, -0.016)), "Spine": (-4, 1, -2), "Chest": (-5, 1, -4), "Head": (1, -1, 2),
        "Thigh_R": (6, 6, 4), "Shin_R": (-20, 0, 0), "Foot_R": (-6, 4, 0),
        "Thigh_L": (10, -14, -10), "Shin_L": (-16, 0, 0), "Foot_L": (2, -6, -4),
        "UpperArm_R": (12, -10, 4), "Forearm_R": (32, -3, 6),
        "UpperArm_L": (10, 10, -4), "Forearm_L": (30, 3, -6),
    }
    make_action("Strafe_R", {0: sr_1, 6: sr_2, 12: sr_3, 18: sr_2, 24: sr_1})

    # 43. Run_Bwd (20f fast tactical retreat)
    rb_l = dict(wb_l)
    rb_l.update({"Hips": ((5, -4, -8), (-0.016, 0, -0.024)), "Thigh_L": (-34, 3, 0), "Shin_L": (-54, 0, 0), "Thigh_R": (26, -3, 0), "Shin_R": (-12, 0, 0)})
    rb_r = dict(wb_r)
    rb_r.update({"Hips": ((5, 4, 8), (0.016, 0, -0.024)), "Thigh_R": (-34, -3, 0), "Shin_R": (-54, 0, 0), "Thigh_L": (26, 3, 0), "Shin_L": (-12, 0, 0)})
    make_action("Run_Bwd", {0: rb_l, 5: wb_m, 10: rb_r, 15: wb_m, 20: rb_l})

    # 44-45. Run_Strafe_L / Run_Strafe_R (18f brisk combat strafe)
    make_action("Run_Strafe_L", {0: sl_1, 4: sl_2, 9: sl_3, 13: sl_2, 18: sl_1})
    make_action("Run_Strafe_R", {0: sr_1, 4: sr_2, 9: sr_3, 13: sr_2, 18: sr_1})

    # 46-48. Equip_Pistol / Equip_Rifle / Holster_Weapon (12f crisp draw & holster)
    eq_hip = {
        "Hips": ((-2, 1, -4), (0, 0, -0.01)), "Spine": (-3, 1, -6), "Chest": (-4, 2, -10), "Head": (0, 0, 6),
        "UpperArm_R": (-18, -14, -10), "Forearm_R": (36, -12, 14), "Hand_R": (22, 0, 12),
        "UpperArm_L": (16, 12, -8), "Forearm_L": (46, 6, -12),
    }
    eq_mid = {
        "Hips": ((-3, 0, -2), (0, 0, 0.0)), "Spine": (-4, 0, -3), "Chest": (-5, 0, -4), "Head": (0, 0, 2),
        "UpperArm_R": (32, -8, 6), "Forearm_R": (84, -4, 10), "Hand_R": (72, 0, 6),
        "UpperArm_L": (34, 14, -10), "Forearm_L": (78, 8, -14),
    }
    make_action("Equip_Pistol", {0: eq_hip, 5: eq_mid, 12: idle_0})
    eq_back = {
        "Hips": ((-3, 2, -8), (0, 0, -0.01)), "Spine": (-4, 2, -10), "Chest": (-6, 4, -14), "Head": (2, 0, 8),
        "UpperArm_R": (118, -24, 14), "Forearm_R": (152, -14, 22), "Hand_R": (140, 0, 16),
        "UpperArm_L": (26, 14, -10), "Forearm_L": (64, 8, -14),
    }
    make_action("Equip_Rifle", {0: eq_back, 6: eq_mid, 14: idle_0})
    make_action("Holster_Weapon", {0: eq_mid, 6: eq_hip, 12: idle_0})

    # 49-52. Cover_Idle_L / Cover_Idle_R / Cover_Move_L / Cover_Move_R (crouched against wall)
    cov_l = {
        "Hips": ((-6, 4, 12), (0, 0.02, -0.22)), "Spine": (-8, 2, 6), "Chest": (-10, 2, 10), "Head": (6, 0, -14),
        "Thigh_L": (48, 8, 8), "Shin_L": (-46, 0, 0), "Foot_L": (2, 0, 6),
        "Thigh_R": (36, -8, -8), "Shin_R": (-54, 0, 0), "Foot_R": (-10, 0, -6),
        "UpperArm_L": (26, 12, -8), "Forearm_L": (78, 6, -14),
        "UpperArm_R": (32, -12, 8), "Forearm_R": (84, -6, 14),
    }
    cov_l2 = dict(cov_l)
    cov_l2.update({"Hips": ((-6, 3, 12), (0, 0.02, -0.235)), "Chest": (-11, 2, 12), "Head": (8, 0, -18)})
    make_action("Cover_Idle_L", {0: cov_l, 24: cov_l2, 48: cov_l})

    cov_r = {
        "Hips": ((-6, -4, -12), (0, 0.02, -0.22)), "Spine": (-8, -2, -6), "Chest": (-10, -2, -10), "Head": (6, 0, 14),
        "Thigh_R": (48, -8, -8), "Shin_R": (-46, 0, 0), "Foot_R": (2, 0, -6),
        "Thigh_L": (36, 8, 8), "Shin_L": (-54, 0, 0), "Foot_L": (-10, 0, 6),
        "UpperArm_L": (32, 12, -8), "Forearm_L": (84, 6, -14),
        "UpperArm_R": (26, -12, 8), "Forearm_R": (78, -6, 14),
    }
    cov_r2 = dict(cov_r)
    cov_r2.update({"Hips": ((-6, -3, -12), (0, 0.02, -0.235)), "Chest": (-11, -2, -12), "Head": (8, 0, 18)})
    make_action("Cover_Idle_R", {0: cov_r, 24: cov_r2, 48: cov_r})

    cm_l1 = dict(cov_l)
    cm_l1.update({"Hips": ((-7, 6, 14), (-0.025, 0.02, -0.23)), "Thigh_L": (54, 18, 12), "Shin_L": (-42, 0, 0), "Thigh_R": (32, -4, -4), "Shin_R": (-56, 0, 0)})
    cm_l2 = dict(cov_l)
    cm_l2.update({"Hips": ((-7, 1, 10), (0.015, 0.02, -0.20)), "Thigh_L": (42, 4, 4), "Shin_L": (-50, 0, 0), "Thigh_R": (46, -16, -10), "Shin_R": (-44, 0, 0)})
    make_action("Cover_Move_L", {0: cm_l1, 10: cm_l2, 20: cm_l1})

    cm_r1 = dict(cov_r)
    cm_r1.update({"Hips": ((-7, -6, -14), (0.025, 0.02, -0.23)), "Thigh_R": (54, -18, -12), "Shin_R": (-42, 0, 0), "Thigh_L": (32, 4, 4), "Shin_L": (-56, 0, 0)})
    cm_r2 = dict(cov_r)
    cm_r2.update({"Hips": ((-7, -1, -10), (-0.015, 0.02, -0.20)), "Thigh_R": (42, -4, -4), "Shin_R": (-50, 0, 0), "Thigh_L": (46, 16, 10), "Shin_L": (-44, 0, 0)})
    make_action("Cover_Move_R", {0: cm_r1, 10: cm_r2, 20: cm_r1})

    # 53. Car_Enter_L (24f = 0.80s open door, duck head, step right leg in, sit down into Drive_Idle)
    ce_grab = {
        "Hips": ((-4, -2, -16), (0, 0.02, -0.02)), "Spine": (-6, -2, -12), "Chest": (-8, -2, -16), "Head": (-2, 0, 10),
        "Thigh_L": (10, 4, 4), "Shin_L": (-12, 0, 0), "Thigh_R": (-4, -4, -4), "Shin_R": (-10, 0, 0),
        "UpperArm_L": (68, 18, -12), "Forearm_L": (86, 10, -10), "Hand_L": (80, 0, -6),
        "UpperArm_R": (14, -8, 6), "Forearm_R": (36, -4, 6),
    }
    ce_duck = {
        "Hips": ((-18, -6, -8), (0.04, 0.04, -0.18)), "Spine": (-22, -4, -6), "Chest": (-26, -4, -6), "Head": (-14, -4, 6),
        "Thigh_R": (72, -18, -12), "Shin_R": (-28, 0, 0), "Foot_R": (-10, 0, 0),
        "Thigh_L": (24, 6, 4), "Shin_L": (-32, 0, 0), "Foot_L": (6, 0, 0),
        "UpperArm_L": (54, 24, -14), "Forearm_L": (76, 12, -12),
        "UpperArm_R": (44, -14, 10), "Forearm_R": (78, -6, 12),
    }
    ce_sit = dict(drv_a)
    ce_sit.update({"Hips": ((4, 0, 0), (0, 0, -0.32)), "UpperArm_L": (58, 18, -8), "Forearm_L": (84, 6, -12)})
    make_action("Car_Enter_L", {0: idle_0, 6: ce_grab, 14: ce_duck, 24: ce_sit})

    # 54. Car_Exit_L (22f = 0.73s swing left leg out, stand up, close door)
    make_action("Car_Exit_L", {0: ce_sit, 8: ce_duck, 16: ce_grab, 22: idle_0})

    print(f"[HUMANOID] CharacterMesh verts={total_verts}, bones={len(bone_defs)}, actions={len(bpy.data.actions)}")
    export_glb("humanoid_rig.glb", with_animations=True)


# ---------------------------------------------------------------------------
# 2. REALISTIC HEADWEAR & ACCESSORIES (centered at attachment origin)
# ---------------------------------------------------------------------------

def _build_hat_cap() -> None:
    clear_scene()
    m_fabric = make_mat("CapFabric", (0.14, 0.17, 0.22), roughness=0.80)
    m_band = make_mat("CapBand", (0.09, 0.11, 0.15), roughness=0.72)
    m_button = make_mat("CapButton", (0.24, 0.27, 0.32), roughness=0.55)

    obj = new_mesh_obj("HatCap", [m_fabric, m_band, m_button])
    bm = bmesh.new()

    # Curved multi-ring crown dome (base Z=0.0, top Z=0.10)
    crown_rings = [
        (0.0, -0.005, 0.000, 0.106, 0.116, 1),  # band bottom
        (0.0, -0.005, 0.018, 0.108, 0.118, 0),  # band top
        (0.0, -0.005, 0.048, 0.104, 0.114, 0),  # mid crown
        (0.0, -0.006, 0.078, 0.088, 0.096, 0),  # upper dome
        (0.0, -0.006, 0.096, 0.052, 0.058, 0),  # crown top
        (0.0, -0.006, 0.102, 0.014, 0.016, 0),  # peak
    ]
    _bm_add_loft(bm, crown_rings, segs=24, cap_bottom=False, cap_top=True, smooth=True)
    # Top fabric button
    _bm_add_sphere(bm, (0.0, -0.006, 0.104), (0.012, 0.012, 0.006), mat_idx=2, u_segs=10, v_segs=6)

    # Curved bent visor protruding along +Y
    visor_segs = 12
    visor_rows = 4
    vgrid = []
    for r in range(visor_rows):
        t = r / (visor_rows - 1)  # 0 at brow, 1 at visor tip
        y_off = 0.098 + t * 0.082
        z_off = 0.008 - t * 0.022 - (t * t) * 0.006
        half_w = 0.096 * (1.0 - 0.16 * (t * t))
        row_top = []
        row_bot = []
        for s in range(visor_segs):
            u = (s / (visor_segs - 1)) * 2.0 - 1.0  # -1..+1
            x = u * half_w
            arch_z = -0.018 * (u * u) * (0.4 + 0.6 * t)
            curve_y = -0.028 * (u * u)
            row_top.append(bm.verts.new((x, y_off + curve_y, z_off + arch_z + 0.005)))
            row_bot.append(bm.verts.new((x, y_off + curve_y, z_off + arch_z - 0.004)))
        vgrid.append((row_top, row_bot))

    for r in range(visor_rows - 1):
        rt0, rb0 = vgrid[r]
        rt1, rb1 = vgrid[r + 1]
        for s in range(visor_segs - 1):
            for quad in (
                (rt0[s], rt0[s + 1], rt1[s + 1], rt1[s]),
                (rb0[s + 1], rb0[s], rb1[s], rb1[s + 1]),
            ):
                f = bm.faces.new(quad)
                f.material_index = 1
                f.smooth = True
    # Stitch outer rim of visor
    rt_last, rb_last = vgrid[-1]
    for s in range(visor_segs - 1):
        f = bm.faces.new((rt_last[s], rb_last[s], rb_last[s + 1], rt_last[s + 1]))
        f.material_index = 1
        f.smooth = True

    finalize_bmesh(obj, bm, smooth=True)
    export_glb("hat_cap.glb")


def _build_hat_helmet() -> None:
    clear_scene()
    m_shell = make_mat("HelmetShell", (0.10, 0.12, 0.14), roughness=0.38, metallic=0.15)
    m_visor = make_mat("HelmetVisor", (0.04, 0.06, 0.09), roughness=0.08, metallic=0.25, alpha=0.82)
    m_trim = make_mat("HelmetTrim", (0.06, 0.07, 0.08), roughness=0.65)
    m_metal = make_mat("HelmetBolt", (0.48, 0.50, 0.54), roughness=0.35, metallic=0.80)

    obj = new_mesh_obj("HatHelmet", [m_shell, m_visor, m_trim, m_metal])
    bm = bmesh.new()

    # Tactical OMON dome shell with ear & nape protection
    dome_rings = [
        (0.0, -0.012, -0.025, 0.122, 0.130, 2),
        (0.0, -0.010,  0.005, 0.126, 0.136, 0),
        (0.0, -0.008,  0.045, 0.124, 0.134, 0),
        (0.0, -0.008,  0.082, 0.110, 0.120, 0),
        (0.0, -0.008,  0.110, 0.076, 0.084, 0),
        (0.0, -0.008,  0.124, 0.030, 0.034, 0),
    ]

    def _helmet_shape(r_idx, theta, rx, ry):
        c = math.cos(theta)
        s = math.sin(theta)
        dx = c * rx
        dy = s * ry
        dz = 0.0
        # Raise front brow cutout on bottom ring so face/visor sits cleanly
        if r_idx == 0 and s > 0.25:
            dz += 0.042 * (s - 0.25)
        # Flared ear guards on ±X at lower rings
        if r_idx in (0, 1) and abs(c) > 0.72:
            dx *= 1.06
        return dx, dy, dz

    _bm_add_loft(bm, dome_rings, segs=24, cap_bottom=False, cap_top=True, shape_fn=_helmet_shape, smooth=True)

    # Dark tinted curved polycarbonate visor (+Y)
    v_segs = 14
    v_rows = 4
    v_top_grid = []
    for r in range(v_rows):
        t = r / (v_rows - 1)
        z = 0.036 - t * 0.088
        rad_x = 0.128 + t * 0.004
        rad_y = 0.138 + t * 0.005
        row_out = []
        row_in = []
        for s in range(v_segs):
            ang = math.radians(22.0 + (136.0 * s) / (v_segs - 1))  # front arc around +Y (90 deg)
            ca, sa = math.cos(ang), math.sin(ang)
            row_out.append(bm.verts.new((ca * rad_x, sa * rad_y - 0.006, z)))
            row_in.append(bm.verts.new((ca * (rad_x - 0.008), sa * (rad_y - 0.008) - 0.006, z)))
        v_top_grid.append((row_out, row_in))

    for r in range(v_rows - 1):
        ro0, ri0 = v_top_grid[r]
        ro1, ri1 = v_top_grid[r + 1]
        for s in range(v_segs - 1):
            f1 = bm.faces.new((ro0[s], ro0[s + 1], ro1[s + 1], ro1[s]))
            f1.material_index = 1
            f1.smooth = True
            f2 = bm.faces.new((ri0[s + 1], ri0[s], ri1[s], ri1[s + 1]))
            f2.material_index = 1
            f2.smooth = True

    # Side visor pivot bolts
    for sx in (-1.0, 1.0):
        bm_add_cyl(bm, (sx * 0.128, 0.012, 0.025), 0.014, 0.014, 0.014, segments=12, mat_idx=3, rot_euler=(0.0, math.pi * 0.5, 0.0))

    finalize_bmesh(obj, bm, smooth=True)
    export_glb("hat_helmet.glb")


def _build_hat_ushanka() -> None:
    clear_scene()
    m_fur = make_mat("UshankaFur", (0.22, 0.19, 0.17), roughness=0.92)
    m_crown = make_mat("UshankaCrown", (0.16, 0.15, 0.14), roughness=0.86)
    m_cord = make_mat("UshankaCord", (0.09, 0.08, 0.08), roughness=0.85)

    obj = new_mesh_obj("HatUshanka", [m_fur, m_crown, m_cord])
    bm = bmesh.new()

    # Rounded wool/quilted crown
    crown_rings = [
        (0.0, -0.006, 0.000, 0.114, 0.120, 1),
        (0.0, -0.006, 0.048, 0.118, 0.124, 1),
        (0.0, -0.006, 0.092, 0.104, 0.110, 1),
        (0.0, -0.006, 0.114, 0.068, 0.072, 1),
        (0.0, -0.006, 0.120, 0.020, 0.022, 1),
    ]
    _bm_add_loft(bm, crown_rings, segs=22, cap_bottom=False, cap_top=True, smooth=True)

    # Thick plush front fur lapel (+Y)
    _bm_add_smooth_box(bm, (0.0, 0.114, 0.056), (0.186, 0.048, 0.104), mat_idx=0, rot_euler=(-0.08, 0.0, 0.0), bevel=0.018, segments=2)
    # Thick back fur cuff (-Y)
    _bm_add_smooth_box(bm, (0.0, -0.118, 0.036), (0.192, 0.046, 0.098), mat_idx=0, rot_euler=(0.06, 0.0, 0.0), bevel=0.018, segments=2)

    # Plush side ear flaps hanging down (±X) + tie cords
    for sx in (-1.0, 1.0):
        _bm_add_smooth_box(
            bm, (sx * 0.122, -0.006, -0.008), (0.042, 0.118, 0.156), mat_idx=0, rot_euler=(0.0, sx * 0.08, 0.0), bevel=0.016, segments=2
        )
        bm_add_cyl(bm, (sx * 0.126, 0.004, -0.095), 0.005, 0.004, 0.042, segments=8, mat_idx=2)

    finalize_bmesh(obj, bm, smooth=True)
    export_glb("hat_ushanka.glb")


def _build_acc_glasses() -> None:
    clear_scene()
    m_frame = make_mat("GlassesFrame", (0.06, 0.06, 0.07), roughness=0.28, metallic=0.35)
    m_lens = make_mat("GlassesLens", (0.04, 0.05, 0.07), roughness=0.08, metallic=0.20, alpha=0.84)

    obj = new_mesh_obj("AccGlasses", [m_frame, m_lens])
    bm = bmesh.new()

    # Centered at nose bridge (0, 0, 0), facing +Y, temples extending back along -Y
    # Nose bridge
    _bm_add_smooth_box(bm, (0.0, 0.002, 0.005), (0.022, 0.006, 0.006), mat_idx=0, bevel=0.002, segments=1)
    # Top brow bar
    _bm_add_smooth_box(bm, (0.0, 0.002, 0.014), (0.128, 0.006, 0.005), mat_idx=0, bevel=0.002, segments=1)

    for sx in (-1.0, 1.0):
        # Sleek lens frame rim + dark tinted lens
        lx = sx * 0.036
        _bm_add_smooth_box(bm, (lx, 0.000, 0.000), (0.052, 0.008, 0.034), mat_idx=0, rot_euler=(0.0, 0.0, sx * -0.06), bevel=0.004, segments=2)
        _bm_add_smooth_box(bm, (lx, 0.002, 0.000), (0.044, 0.005, 0.026), mat_idx=1, rot_euler=(0.0, 0.0, sx * -0.06), bevel=0.003, segments=1)
        # Temple arm extending back to ear (-Y)
        _bm_add_smooth_box(bm, (sx * 0.068, -0.058, 0.007), (0.006, 0.118, 0.007), mat_idx=0, rot_euler=(0.0, 0.0, sx * 0.04), bevel=0.002, segments=1)
        # Ear hook bend
        _bm_add_smooth_box(bm, (sx * 0.070, -0.118, -0.006), (0.006, 0.018, 0.026), mat_idx=0, rot_euler=(0.45, 0.0, 0.0), bevel=0.002, segments=1)

    finalize_bmesh(obj, bm, smooth=True)
    export_glb("acc_glasses.glb")


def _build_acc_dps_vest() -> None:
    clear_scene()
    m_neon = make_mat(
        "DPSNeonYellow",
        (0.76, 0.96, 0.08),
        roughness=0.58,
        emission=(0.76, 0.96, 0.08),
        emission_strength=0.14,
    )
    m_reflect = make_mat(
        "DPSReflective",
        (0.88, 0.92, 0.96),
        roughness=0.22,
        metallic=0.55,
        emission=(0.88, 0.92, 0.96),
        emission_strength=0.24,
    )
    m_trim = make_mat("DPSTrim", (0.08, 0.09, 0.11), roughness=0.72)

    obj = new_mesh_obj("AccDPSVest", [m_neon, m_reflect, m_trim])
    bm = bmesh.new()

    # Fitted around Chest bone origin (Z = -0.16..+0.21, matching torso rx=0.16..0.215, ry=0.12..0.14)
    vest_rings = [
        (0.0, 0.002, -0.165, 0.172, 0.124, 2),  # bottom dark trim
        (0.0, 0.002, -0.150, 0.174, 0.125, 0),  # lower neon hem
        (0.0, 0.003, -0.095, 0.178, 0.128, 1),  # reflective stripe 1 bottom
        (0.0, 0.004, -0.055, 0.184, 0.132, 0),  # neon mid-band
        (0.0, 0.005,  0.005, 0.194, 0.136, 1),  # reflective stripe 2
        (0.0, 0.005,  0.045, 0.202, 0.138, 0),  # upper chest neon
        (0.0, 0.003,  0.125, 0.212, 0.136, 0),  # chest/underarm
        (0.0, 0.000,  0.185, 0.186, 0.120, 0),  # shoulder straps
        (0.0, -0.004, 0.215, 0.130, 0.096, 2),  # collar trim
    ]
    _bm_add_loft(bm, vest_rings, segs=24, cap_bottom=False, cap_top=False, smooth=True)

    # Vertical front & back reflective suspender stripes + central zipper
    for sx in (-1.0, 1.0):
        # Front vertical reflective stripe (+Y)
        _bm_add_smooth_box(bm, (sx * 0.082, 0.136, 0.095), (0.036, 0.016, 0.195), mat_idx=1, rot_euler=(-0.12, 0.0, sx * -0.15), bevel=0.003, segments=1)
        # Back vertical reflective stripe (-Y)
        _bm_add_smooth_box(bm, (sx * 0.082, -0.132, 0.095), (0.036, 0.016, 0.195), mat_idx=1, rot_euler=(0.12, 0.0, sx * 0.15), bevel=0.003, segments=1)

    # Central dark zipper trim
    _bm_add_smooth_box(bm, (0.0, 0.137, 0.005), (0.018, 0.014, 0.335), mat_idx=2, bevel=0.003, segments=1)

    finalize_bmesh(obj, bm, smooth=True)
    export_glb("acc_dps_vest.glb")


# ---------------------------------------------------------------------------
# Public Entry Point
# ---------------------------------------------------------------------------

def build_humanoid() -> None:
    _build_humanoid_rig()
    _build_hat_cap()
    _build_hat_helmet()
    _build_hat_ushanka()
    _build_acc_glasses()
    _build_acc_dps_vest()
