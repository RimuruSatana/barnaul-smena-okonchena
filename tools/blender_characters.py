"""Six detailed, smooth-lofted PBR story characters built on the 17-bone HumanoidRig.

Exports to assets/blender/characters/:
  - char_oleg.glb      (Oleg Sokolov, 32, 1.80 m)
  - char_alya.glb      (Alina 'Alya' Gromova, 26, 1.68 m, female silhouette)
  - char_kolya.glb     (Uncle Kolya, 58, 1.74 m, removable KolyaCap)
  - char_valerchik.glb (Valerchik 'Bolt', 35, 1.76 m)
  - char_semyonych.glb (Semyonych, 61, 1.72 m)
  - char_marina.glb    (Aunt Marina, 49, 1.68 m, female silhouette)
"""
import math
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

from blender_common import (
    OUT_DIR,
    bm_add_beveled_box,
    bm_add_box,
    bm_add_cyl,
    clear_scene,
    make_mat,
    new_mesh_obj,
)
from blender_rig_helpers import (
    HUMANOID_BONE_DEFS,
    apply_scale_rotation,
    assign_normalized_weights,
    bind_mesh_to_rig,
    ensure_bone_vertex_groups,
    reset_pose_to_rest,
    setup_scene_units,
    validate_skin_weights,
)

CHARS_DIR = OUT_DIR / "characters"


# ---------------------------------------------------------------------------
# Procedural Embedded PBR Textures (pure Python -> packed into .glb)
# ---------------------------------------------------------------------------

def _make_plaid_image(name: str = "FlannelPlaidTex", size: int = 128) -> bpy.types.Image:
    """Create a tileable red/charcoal/cream flannel plaid image packed in Blender."""
    existing = bpy.data.images.get(name)
    if existing:
        bpy.data.images.remove(existing)
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        u_y = y / size
        band_y1 = abs((u_y * 4.0) % 1.0 - 0.5) < 0.14
        band_y2 = abs((u_y * 4.0 + 0.5) % 1.0 - 0.5) < 0.04
        for x in range(size):
            u_x = x / size
            band_x1 = abs((u_x * 4.0) % 1.0 - 0.5) < 0.14
            band_x2 = abs((u_x * 4.0 + 0.5) % 1.0 - 0.5) < 0.04
            weave = 0.93 + 0.07 * (((x + y) % 2) * 2 - 1)
            r, g, b = 0.30, 0.04, 0.035
            if band_x1 and band_y1:
                r, g, b = 0.03, 0.03, 0.035
            elif band_x1 or band_y1:
                r, g, b = 0.11, 0.03, 0.03
            elif band_x2 or band_y2:
                r, g, b = 0.52, 0.44, 0.30
            idx = (y * size + x) * 4
            pixels[idx] = r * weave
            pixels[idx + 1] = g * weave
            pixels[idx + 2] = b * weave
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def _make_grease_denim_image(name: str = "GreaseDenimTex", size: int = 128) -> bpy.types.Image:
    """Create a dark-blue denim workwear texture with organic smeared workshop grease."""
    existing = bpy.data.images.get(name)
    if existing:
        bpy.data.images.remove(existing)
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        v = y / size
        for x in range(size):
            u = x / size
            twill = 0.92 + 0.08 * math.sin((x + y * 2) * 0.7)
            r, g, b = 0.065 * twill, 0.105 * twill, 0.19 * twill
            # Multi-frequency organic grease smear field
            n1 = math.sin(u * 13.0 + math.cos(v * 9.0) * 1.4) * math.cos(v * 11.0 - u * 5.0)
            n2 = math.sin(u * 23.0 - v * 17.0) * 0.5
            smear = max(0.0, (n1 + n2 - 0.38) * 1.15)
            smear = min(0.78, smear)
            r = r * (1.0 - smear) + 0.018 * smear
            g = g * (1.0 - smear) + 0.017 * smear
            b = b * (1.0 - smear) + 0.015 * smear
            idx = (y * size + x) * 4
            pixels[idx] = r
            pixels[idx + 1] = g
            pixels[idx + 2] = b
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_textured_mat(name: str, image: bpy.types.Image, roughness: float = 0.85, metallic: float = 0.0) -> bpy.types.Material:
    mat = make_mat(name, (1.0, 1.0, 1.0), roughness=roughness, metallic=metallic)
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = image
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


# ---------------------------------------------------------------------------
# Organic BMesh Helpers
# ---------------------------------------------------------------------------

def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge1 == edge0:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def _bm_set_smooth(bm: bmesh.types.BMesh, verts: list, smooth: bool = True) -> None:
    vset = set(verts)
    for f in bm.faces:
        if f.is_valid and all(v in vset for v in f.verts):
            f.smooth = smooth


def _bm_add_loft(
    bm: bmesh.types.BMesh,
    rings: list,
    segs: int = 16,
    cap_bottom: bool = True,
    cap_top: bool = True,
    shape_fn=None,
    smooth: bool = True,
) -> list:
    ring_verts = []
    all_verts = []
    for r_idx, (cx, cy, cz, rx, ry, _mat_idx) in enumerate(rings):
        rv = []
        for s in range(segs):
            theta = (2.0 * math.pi * s) / segs
            if shape_fn is not None:
                dx, dy, dz = shape_fn(r_idx, theta, rx, ry)
            else:
                dx = math.cos(theta) * rx
                dy = math.sin(theta) * ry
                dz = 0.0
            v = bm.verts.new((cx + dx, cy + dy, cz + dz))
            rv.append(v)
            all_verts.append(v)
        ring_verts.append(rv)

    for r_idx in range(len(rings) - 1):
        r0, r1 = ring_verts[r_idx], ring_verts[r_idx + 1]
        mat_idx = rings[r_idx][5]
        for s in range(segs):
            sn = (s + 1) % segs
            try:
                f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                f.material_index = mat_idx
                f.smooth = smooth
            except ValueError:
                pass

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
    u_segs: int = 12,
    v_segs: int = 8,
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
    bevel: float = 0.006,
    segments: int = 2,
    smooth: bool = True,
) -> list:
    vs = bm_add_beveled_box(bm, center, size, bevel=bevel, mat_idx=mat_idx, rot_euler=rot_euler, segments=segments)
    _bm_set_smooth(bm, vs, smooth)
    return vs


def _bm_add_rod(
    bm: bmesh.types.BMesh,
    p0,
    p1,
    r0: float,
    r1: float,
    segments: int = 10,
    mat_idx: int = 0,
    smooth: bool = True,
) -> list:
    v0, v1 = Vector(p0), Vector(p1)
    delta = v1 - v0
    length = delta.length
    if length < 1e-6:
        return []
    mid = (v0 + v1) * 0.5
    rot = delta.normalized().to_track_quat("Z", "Y").to_euler("XYZ")
    vs = bm_add_cyl(bm, mid, r0, r1, length, segments=segments, mat_idx=mat_idx, rot_euler=rot)
    _bm_set_smooth(bm, vs, smooth)
    return vs


def _bm_add_torus(
    bm: bmesh.types.BMesh,
    center,
    major_r: float,
    minor_r: float,
    major_segs: int = 16,
    minor_segs: int = 6,
    mat_idx: int = 0,
    rot_euler=(0.0, 0.0, 0.0),
    smooth: bool = True,
) -> list:
    xf = Matrix.Translation(Vector(center)) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    rings = []
    all_verts = []
    for i in range(major_segs):
        phi = 2.0 * math.pi * i / major_segs
        cp, sp = math.cos(phi), math.sin(phi)
        ring = []
        for j in range(minor_segs):
            theta = 2.0 * math.pi * j / minor_segs
            r = major_r + minor_r * math.cos(theta)
            v = bm.verts.new(xf @ Vector((r * cp, r * sp, minor_r * math.sin(theta))))
            ring.append(v)
            all_verts.append(v)
        rings.append(ring)
    for i in range(major_segs):
        inext = (i + 1) % major_segs
        for j in range(minor_segs):
            jnext = (j + 1) % minor_segs
            try:
                f = bm.faces.new((rings[i][j], rings[inext][j], rings[inext][jnext], rings[i][jnext]))
                f.material_index = mat_idx
                f.smooth = smooth
            except ValueError:
                pass
    return all_verts


def _assign_triplanar_uvs(bm: bmesh.types.BMesh, scale: float = 3.5) -> None:
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            loop[uv_layer].uv = (u, v)


def _finalize_char_bmesh(obj: bpy.types.Object, bm: bmesh.types.BMesh) -> None:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _assign_triplanar_uvs(bm, scale=4.0)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


# ---------------------------------------------------------------------------
# Proportional 17-Bone Rig Builder (preserves exact 17 bone names)
# ---------------------------------------------------------------------------

def create_proportioned_rig(
    height_m: float = 1.78,
    shoulder_x: Optional[float] = None,
    hip_x: Optional[float] = None,
    spine_hunch_y: float = 0.0,
) -> bpy.types.Object:
    """Create the canonical 17-bone HumanoidRig scaled cleanly in Edit Mode to target height."""
    setup_scene_units(fps=30)
    s = height_m / 1.78

    arm_data = bpy.data.armatures.new("HumanoidRig")
    arm_data.display_type = "OCTAHEDRAL"
    arm_obj = bpy.data.objects.new("HumanoidRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)

    bpy.ops.object.mode_set(mode="EDIT")
    ebones = {}
    for bname, parent_name, head, tail in HUMANOID_BONE_DEFS:
        hx, hy, hz = head[0] * s, head[1] * s, head[2] * s
        tx, ty, tz = tail[0] * s, tail[1] * s, tail[2] * s

        if shoulder_x is not None and ("UpperArm_" in bname or "Forearm_" in bname or "Hand_" in bname):
            sign = -1.0 if "_L" in bname else 1.0
            dx_sh = shoulder_x - 0.205 * s
            hx += sign * dx_sh
            tx += sign * dx_sh

        if hip_x is not None and ("Thigh_" in bname or "Shin_" in bname or "Foot_" in bname):
            sign = -1.0 if "_L" in bname else 1.0
            dx_hp = hip_x - 0.098 * s
            hx += sign * dx_hp
            tx += sign * dx_hp

        if spine_hunch_y != 0.0:
            if bname == "Spine":
                ty += spine_hunch_y * 0.45
            elif bname == "Chest":
                hy += spine_hunch_y * 0.45
                ty += spine_hunch_y * 0.90
            elif bname in ("Neck", "Head"):
                hy += spine_hunch_y * 0.90
                ty += spine_hunch_y * 1.0
            elif "UpperArm_" in bname:
                hy += spine_hunch_y * 0.70
                ty += spine_hunch_y * 0.30

        eb = arm_data.edit_bones.new(bname)
        eb.head = Vector((hx, hy, hz))
        eb.tail = Vector((tx, ty, tz))
        eb.use_connect = False
        eb.use_deform = True
        if parent_name:
            eb.parent = ebones[parent_name]
        ebones[bname] = eb

    bpy.ops.object.mode_set(mode="OBJECT")
    apply_scale_rotation(arm_obj)
    arm_obj.animation_data_create()
    reset_pose_to_rest(arm_obj)
    return arm_obj


def assign_dynamic_character_weights(
    mesh_obj: bpy.types.Object,
    arm_obj: bpy.types.Object,
    vert_region: Dict[int, Tuple[str, Vector]],
) -> Dict[str, int]:
    """Assign smooth dual-bone weights dynamically calibrated to arm_obj's exact joint positions."""
    bones = arm_obj.data.bones
    z_hips = bones["Hips"].head_local.z
    z_spine = bones["Spine"].head_local.z
    z_chest = bones["Chest"].head_local.z
    z_neck = bones["Neck"].head_local.z
    z_head = bones["Head"].head_local.z

    x_sh = abs(bones["UpperArm_L"].head_local.x)
    z_sh = bones["UpperArm_L"].head_local.z
    z_elbow = bones["Forearm_L"].head_local.z
    z_wrist = bones["Hand_L"].head_local.z

    z_knee = bones["Shin_L"].head_local.z
    z_ankle = bones["Foot_L"].head_local.z

    s = z_head / 1.53
    vgs = ensure_bone_vertex_groups(mesh_obj, arm_obj)

    for vidx, (rname, co) in vert_region.items():
        x, _y, z = co.x, co.y, co.z

        if rname.startswith("rigid:"):
            assign_normalized_weights(vgs, vidx, {rname.split(":", 1)[1]: 1.0})

        elif rname == "head_rigid":
            if z < z_head + 0.025 * s:
                t = _smoothstep(z_head - 0.005 * s, z_head + 0.025 * s, z)
                assign_normalized_weights(vgs, vidx, {"Neck": 1.0 - t, "Head": t})
            else:
                assign_normalized_weights(vgs, vidx, {"Head": 1.0})

        elif rname == "neck":
            if z < z_neck + 0.035 * s:
                t = _smoothstep(z_neck - 0.015 * s, z_neck + 0.035 * s, z)
                assign_normalized_weights(vgs, vidx, {"Chest": 1.0 - t, "Neck": t})
            else:
                t = _smoothstep(z_head - 0.025 * s, z_head + 0.020 * s, z)
                assign_normalized_weights(vgs, vidx, {"Neck": 1.0 - t, "Head": t})

        elif rname == "torso":
            if z < z_spine + 0.045 * s:
                t = _smoothstep(z_spine - 0.045 * s, z_spine + 0.045 * s, z)
                assign_normalized_weights(vgs, vidx, {"Hips": 1.0 - t, "Spine": t})
            elif z < z_chest + 0.050 * s:
                t = _smoothstep(z_chest - 0.045 * s, z_chest + 0.050 * s, z)
                assign_normalized_weights(vgs, vidx, {"Spine": 1.0 - t, "Chest": t})
            elif z < z_neck + 0.005 * s:
                assign_normalized_weights(vgs, vidx, {"Chest": 1.0})
            else:
                t = _smoothstep(z_neck + 0.005 * s, z_neck + 0.055 * s, z)
                assign_normalized_weights(vgs, vidx, {"Chest": 1.0 - t, "Neck": t})

        elif rname in ("arm_L", "arm_R"):
            side = "L" if rname == "arm_L" else "R"
            ua, fa, hd = f"UpperArm_{side}", f"Forearm_{side}", f"Hand_{side}"
            if z > z_sh - 0.065 * s:
                t_z = _smoothstep(z_sh - 0.065 * s, z_sh + 0.030 * s, z)
                t_x = 1.0 - _smoothstep(x_sh - 0.040 * s, x_sh + 0.010 * s, abs(x))
                w_chest = max(0.0, min(0.65, 0.50 * t_z + 0.35 * t_x))
                assign_normalized_weights(vgs, vidx, {"Chest": w_chest, ua: 1.0 - w_chest})
            elif z > z_elbow - 0.045 * s:
                t = _smoothstep(z_elbow - 0.045 * s, z_elbow + 0.045 * s, z)
                assign_normalized_weights(vgs, vidx, {fa: 1.0 - t, ua: t})
            elif z > z_wrist - 0.025 * s:
                t = _smoothstep(z_wrist - 0.025 * s, z_wrist + 0.020 * s, z)
                assign_normalized_weights(vgs, vidx, {hd: 1.0 - t, fa: t})
            else:
                assign_normalized_weights(vgs, vidx, {hd: 1.0})

        elif rname in ("leg_L", "leg_R"):
            side = "L" if rname == "leg_L" else "R"
            th, sh, ft = f"Thigh_{side}", f"Shin_{side}", f"Foot_{side}"
            if z > z_hips - 0.075 * s:
                t = _smoothstep(z_hips - 0.075 * s, z_hips + 0.020 * s, z)
                assign_normalized_weights(vgs, vidx, {th: 1.0 - 0.55 * t, "Hips": 0.55 * t})
            elif z > z_knee - 0.055 * s:
                t = _smoothstep(z_knee - 0.055 * s, z_knee + 0.055 * s, z)
                assign_normalized_weights(vgs, vidx, {sh: 1.0 - t, th: t})
            elif z > z_ankle - 0.022 * s:
                t = _smoothstep(z_ankle - 0.022 * s, z_ankle + 0.025 * s, z)
                assign_normalized_weights(vgs, vidx, {ft: 1.0 - t, sh: t})
            else:
                assign_normalized_weights(vgs, vidx, {ft: 1.0})

    return validate_skin_weights(mesh_obj, arm_obj)


# ---------------------------------------------------------------------------
# Parametric Torso Surface Evaluator (eliminates all garment clipping!)
# ---------------------------------------------------------------------------

class TorsoSpec:
    """Analytical cross-section evaluator shared by inner torso and outer garments."""

    def __init__(
        self,
        s: float,
        female: bool = False,
        chest_scale: float = 1.0,
        waist_scale: float = 1.0,
        belly_y: float = 0.0,
        hunch_y: float = 0.0,
        bust_boost: float = 0.0,
    ) -> None:
        self.s = s
        self.female = female
        self.w_sh = (0.83 if female else 1.0) * chest_scale
        self.w_wst = (0.78 if female else 0.96) * waist_scale
        self.w_hip = (1.03 if female else 0.98) * max(0.92, waist_scale * 0.98)
        self.belly_y = belly_y
        self.hunch_y = hunch_y
        self.bust_boost = bust_boost

        # Key profile stations: (z_norm, cy_norm, rx_norm, ry_norm, zone_tag)
        self.stations = [
            (0.840, -0.005, 0.130 * self.w_hip, 0.088, "pelvis"),
            (0.900, -0.004, 0.166 * self.w_hip, 0.114, "hip"),
            (0.960, -0.002, 0.162 * self.w_hip, 0.110, "hip"),
            (0.992,  0.000, 0.148 * self.w_wst, 0.102, "belt"),
            (1.028,  0.002, 0.146 * self.w_wst, 0.102, "belt"),
            (1.060,  0.003 + belly_y * 0.4, 0.144 * self.w_wst, 0.103 + belly_y * 0.4, "mid"),
            (1.115,  0.003 + belly_y * 0.7, 0.143 * self.w_wst, 0.104 + belly_y * 0.7, "mid"),
            (1.190,  0.004 + belly_y * 0.5, 0.158 * self.w_sh,  0.113 + belly_y * 0.5, "rib"),
            (1.270,  0.006, 0.176 * self.w_sh,  0.121, "chest"),
            (1.345,  0.004, 0.192 * self.w_sh,  0.123, "chest"),
            (1.405,  0.000, 0.195 * self.w_sh,  0.114, "shoulder"),
            (1.445, -0.004, 0.138 * self.w_sh,  0.090, "trap"),
            (1.466, -0.004, 0.068,              0.062, "collar"),
        ]

    def sample_point(self, z_norm: float, theta: float, radial_offset: float = 0.0) -> Vector:
        """Return exact 3D world point on torso surface (plus radial_offset meters)."""
        sts = self.stations
        if z_norm <= sts[0][0]:
            _, cy, rx, ry, _ = sts[0]
        elif z_norm >= sts[-1][0]:
            _, cy, rx, ry, _ = sts[-1]
        else:
            for i in range(len(sts) - 1):
                z0, cy0, rx0, ry0, _ = sts[i]
                z1, cy1, rx1, ry1, _ = sts[i + 1]
                if z0 <= z_norm <= z1:
                    t = (z_norm - z0) / (z1 - z0)
                    cy = cy0 + (cy1 - cy0) * t
                    rx = rx0 + (rx1 - rx0) * t
                    ry = ry0 + (ry1 - ry0) * t
                    break

        hy = self.hunch_y * max(0.0, (z_norm - 1.0) / 0.44)
        c, sn = math.cos(theta), math.sin(theta)
        dx = c * (rx * self.s + radial_offset)
        dy = sn * (ry * self.s + radial_offset)

        # Anatomical glute curve (-Y around hips)
        if 0.87 <= z_norm <= 0.98 and sn < 0.0:
            glute_w = 1.0 - abs(z_norm - 0.925) / 0.06
            dy *= 1.0 + (0.16 if self.female else 0.08) * max(0.0, glute_w)

        # Smooth chest / female bust curve (+Y around Z = 1.22..1.38)
        if 1.20 <= z_norm <= 1.38 and sn > 0.0:
            chest_w = math.sin(math.pi * (z_norm - 1.20) / 0.18)
            if self.female:
                lobe = math.exp(-((abs(c) - 0.44) ** 2) / 0.11)
                dy *= 1.0 + (0.08 + (0.18 + self.bust_boost) * lobe * sn) * chest_w
            else:
                dy *= 1.0 + 0.06 * chest_w

        # Athletic shoulder squaring
        if 1.37 <= z_norm <= 1.42 and not self.female:
            dx *= 1.0 + 0.035 * (c * c)

        return Vector((dx, cy * self.s + hy + dy, z_norm * self.s))


def _build_torso_from_spec(
    bm: bmesh.types.BMesh,
    region_verts: dict,
    spec: TorsoSpec,
    mat_lower: int,
    mat_belt: int,
    mat_upper: int,
    crop_skin_mat: Optional[int] = None,
    segs: int = 24,
) -> None:
    """Build smooth continuous torso mesh directly from TorsoSpec."""
    ring_verts = []
    ring_mats = []
    for z_norm, _cy, _rx, _ry, tag in spec.stations:
        if tag in ("pelvis", "hip"):
            m = mat_lower
        elif tag == "belt":
            m = mat_belt
        elif tag == "mid" and crop_skin_mat is not None:
            m = crop_skin_mat
        else:
            m = mat_upper
        ring_mats.append(m)

        rv = []
        for s_idx in range(segs):
            th = (2.0 * math.pi * s_idx) / segs
            v = bm.verts.new(spec.sample_point(z_norm, th, 0.0))
            rv.append(v)
            region_verts["torso"].append(v)
        ring_verts.append(rv)

    for r_idx in range(len(ring_verts) - 1):
        r0, r1 = ring_verts[r_idx], ring_verts[r_idx + 1]
        m = ring_mats[r_idx]
        for s_idx in range(segs):
            sn = (s_idx + 1) % segs
            f = bm.faces.new((r0[s_idx], r0[sn], r1[sn], r1[s_idx]))
            f.material_index = m
            f.smooth = True

    # Bottom & top caps
    p_bot = bm.verts.new(Vector((0.0, -0.005 * spec.s, spec.stations[0][0] * spec.s)))
    p_top = bm.verts.new(Vector((0.0, -0.004 * spec.s + spec.hunch_y, spec.stations[-1][0] * spec.s)))
    region_verts["torso"].extend((p_bot, p_top))
    for s_idx in range(segs):
        sn = (s_idx + 1) % segs
        f_b = bm.faces.new((p_bot, ring_verts[0][sn], ring_verts[0][s_idx]))
        f_b.material_index = ring_mats[0]
        f_b.smooth = True
        f_t = bm.faces.new((p_top, ring_verts[-1][s_idx], ring_verts[-1][sn]))
        f_t.material_index = ring_mats[-1]
        f_t.smooth = True


def _add_conforming_garment(
    bm: bmesh.types.BMesh,
    region_verts: dict,
    spec: TorsoSpec,
    mat_idx: int,
    z_levels: List[float],
    deg_start: float,
    deg_end: float,
    thickness_out: float = 0.013,
    thickness_in: float = 0.002,
    segs: int = 18,
    quilt_puff: float = 0.0,
) -> None:
    """Build a watertight, zero-clipping garment shell strictly outside TorsoSpec surface."""
    closed_loop = abs((deg_end - deg_start) - 360.0) < 1e-3
    ang_start = math.radians(deg_start)
    ang_end = math.radians(deg_end)
    n_ang = segs if closed_loop else (segs + 1)

    outer_grid, inner_grid = [], []
    n_z = len(z_levels)
    for zi, zn in enumerate(z_levels):
        # Optional horizontal quilted puff (e.g., Kolya's vest) strictly on the garment surface!
        puff = 0.0
        if quilt_puff > 0.0 and 0 < zi < n_z - 1:
            puff = quilt_puff * abs(math.sin((zi / max(1, n_z - 1)) * math.pi * 4.0))
        out_r, in_r = [], []
        for i in range(n_ang):
            th = ang_start + (ang_end - ang_start) * (i / segs)
            v_out = bm.verts.new(spec.sample_point(zn, th, thickness_out + puff))
            v_in = bm.verts.new(spec.sample_point(zn, th, thickness_in))
            out_r.append(v_out)
            in_r.append(v_in)
            region_verts["torso"].extend((v_out, v_in))
        outer_grid.append(out_r)
        inner_grid.append(in_r)

    quad_count = segs if closed_loop else segs
    for r in range(n_z - 1):
        for i in range(quad_count):
            inext = (i + 1) % segs if closed_loop else (i + 1)
            for q in (
                (outer_grid[r][i], outer_grid[r][inext], outer_grid[r + 1][inext], outer_grid[r + 1][i]),
                (inner_grid[r][inext], inner_grid[r][i], inner_grid[r + 1][i], inner_grid[r + 1][inext]),
            ):
                f = bm.faces.new(q)
                f.material_index = mat_idx
                f.smooth = True

    if not closed_loop:
        for r in range(n_z - 1):
            for q in (
                (inner_grid[r][0], outer_grid[r][0], outer_grid[r + 1][0], inner_grid[r + 1][0]),
                (outer_grid[r][-1], inner_grid[r][-1], inner_grid[r + 1][-1], outer_grid[r + 1][-1]),
            ):
                f = bm.faces.new(q)
                f.material_index = mat_idx
                f.smooth = True

    for i in range(quad_count):
        inext = (i + 1) % segs if closed_loop else (i + 1)
        for q in (
            (inner_grid[0][i], inner_grid[0][inext], outer_grid[0][inext], outer_grid[0][i]),
            (outer_grid[-1][i], outer_grid[-1][inext], inner_grid[-1][inext], inner_grid[-1][i]),
        ):
            f = bm.faces.new(q)
            f.material_index = mat_idx
            f.smooth = True


# ---------------------------------------------------------------------------
# Shared Anatomical Face, Limbs & Footwear Builders
# ---------------------------------------------------------------------------

def _add_anatomical_head(
    bm: bmesh.types.BMesh,
    region_verts: dict,
    mat_skin: int,
    mat_hair: int,
    mat_eye_white: int,
    mat_eye_iris: int,
    mat_pupil: int,
    mat_lips: int,
    scale_z: float,
    y_off: float = 0.0,
    female: bool = False,
    jaw_scale: float = 1.0,
    brow_y: float = 0.0,
    cheek_scale: float = 1.0,
    brow_color_idx: Optional[int] = None,
    nose_crook_x: float = 0.0,
    mat_neck_skin: Optional[int] = None,
    mat_face_mask: Optional[int] = None,
) -> Vector:
    s = scale_z
    b_mat = brow_color_idx if brow_color_idx is not None else mat_hair
    nk_mat = mat_neck_skin if mat_neck_skin is not None else mat_skin
    hd_mat = mat_face_mask if mat_face_mask is not None else mat_skin

    # Neck smoothly blending into collar (Z=1.430 -> 1.552)
    neck_r = 0.86 if female else 1.02
    neck_rings = [
        (0.0, y_off - 0.004 * s, 1.430 * s, 0.066 * s * neck_r, 0.062 * s * neck_r, nk_mat),
        (0.0, y_off + 0.000 * s, 1.472 * s, 0.054 * s * neck_r, 0.054 * s * neck_r, nk_mat),
        (0.0, y_off + 0.004 * s, 1.510 * s, 0.051 * s * neck_r, 0.053 * s * neck_r, nk_mat),
        (0.0, y_off + 0.002 * s, 1.552 * s, 0.052 * s * neck_r, 0.056 * s * neck_r, nk_mat),
    ]
    region_verts["neck"].extend(_bm_add_loft(bm, neck_rings, segs=14, cap_bottom=True, cap_top=True, smooth=True))

    w_mod = (0.92 if female else 1.0) * jaw_scale
    head_rings = [
        (0.0, y_off + 0.032 * s, 1.542 * s, 0.028 * s * w_mod, 0.034 * s, hd_mat),
        (0.0, y_off + 0.022 * s, 1.564 * s, 0.052 * s * w_mod, 0.060 * s, hd_mat),
        (0.0, y_off + 0.014 * s, 1.592 * s, 0.069 * s * w_mod, 0.080 * s, hd_mat),
        (0.0, y_off + 0.010 * s, 1.622 * s, 0.080 * s * cheek_scale, 0.092 * s, hd_mat),
        (0.0, y_off + 0.006 * s, 1.652 * s, 0.085 * s * cheek_scale, 0.096 * s, hd_mat),
        (0.0, y_off + 0.004 * s, 1.674 * s, 0.085 * s, 0.095 * s, mat_skin),
        (0.0, y_off + 0.003 * s, 1.696 * s, 0.087 * s, 0.098 * s, hd_mat),
        (0.0, y_off + 0.000 * s, 1.724 * s, 0.085 * s, 0.099 * s, hd_mat),
        (0.0, y_off - 0.005 * s, 1.750 * s, 0.076 * s, 0.090 * s, hd_mat),
        (0.0, y_off - 0.008 * s, 1.768 * s, 0.052 * s, 0.062 * s, hd_mat),
        (0.0, y_off - 0.008 * s, 1.776 * s, 0.020 * s, 0.024 * s, hd_mat),
    ]

    def _head_shape(r_idx, theta, rx, ry):
        c, sn = math.cos(theta), math.sin(theta)
        dx, dy = c * rx, sn * ry
        if sn < 0.0 and r_idx >= 3:
            dy *= 1.07
        if r_idx == 5 and sn > 0.55:
            eye_bump = math.exp(-((abs(c) - 0.38) ** 2) / 0.045)
            dy -= 0.011 * s * eye_bump * sn
        if r_idx == 6 and sn > 0.5:
            dy += (0.003 if female else 0.0055) * s * (sn ** 2) + brow_y * s * (sn ** 2)
        if r_idx == 4 and sn > 0.2:
            dx *= 1.0 + (0.05 if female else 0.03) * math.exp(-((abs(c) - 0.65) ** 2) / 0.06)
        if r_idx in (1, 2) and sn > 0.3:
            dx *= 0.84 if female else 0.91
        return dx, dy, 0.0

    region_verts["head_rigid"].extend(
        _bm_add_loft(bm, head_rings, segs=22, cap_bottom=True, cap_top=True, shape_fn=_head_shape, smooth=True)
    )

    nw = 0.84 if female else 1.04
    nose_rings = [
        (0.0, y_off + 0.092 * s, 1.678 * s, 0.009 * s * nw, 0.009 * s, hd_mat),
        (nose_crook_x * s, y_off + 0.102 * s, 1.656 * s, 0.011 * s * nw, 0.011 * s, hd_mat),
        (nose_crook_x * 0.5 * s, y_off + 0.111 * s, 1.638 * s, 0.013 * s * nw, 0.012 * s, hd_mat),
        (0.0, y_off + 0.101 * s, 1.631 * s, 0.015 * s * nw, 0.009 * s, hd_mat),
    ]
    region_verts["head_rigid"].extend(_bm_add_loft(bm, nose_rings, segs=10, cap_bottom=True, cap_top=True, smooth=True))

    lw = 0.94 if female else 1.0
    region_verts["head_rigid"].extend(
        _bm_add_sphere(bm, (0.0, y_off + 0.091 * s, 1.601 * s), (0.022 * s * lw, 0.009 * s, 0.0065 * s), mat_idx=mat_lips, u_segs=10, v_segs=6)
    )
    region_verts["head_rigid"].extend(
        _bm_add_sphere(bm, (0.0, y_off + 0.089 * s, 1.592 * s), (0.019 * s * lw, 0.0085 * s, 0.0065 * s), mat_idx=mat_lips, u_segs=10, v_segs=6)
    )

    for sx in (-1.0, 1.0):
        region_verts["head_rigid"].extend(
            _bm_add_sphere(
                bm,
                (sx * 0.088 * s, y_off, 1.652 * s),
                (0.011 * s, 0.019 * s, 0.030 * s),
                mat_idx=mat_skin,
                u_segs=10,
                v_segs=6,
                rot_euler=(0.0, sx * 0.18, sx * -0.18),
            )
        )
        ex = sx * 0.032 * s
        eye_r = (0.0148 if female else 0.0138) * s
        region_verts["head_rigid"].extend(
            _bm_add_sphere(bm, (ex, y_off + 0.085 * s, 1.669 * s), (eye_r, eye_r * 0.92, eye_r * 0.92), mat_idx=mat_eye_white, u_segs=10, v_segs=8)
        )
        region_verts["head_rigid"].extend(
            _bm_add_sphere(bm, (ex, y_off + 0.0955 * s, 1.669 * s), (0.0076 * s, 0.0048 * s, 0.0076 * s), mat_idx=mat_eye_iris, u_segs=10, v_segs=6)
        )
        region_verts["head_rigid"].extend(
            _bm_add_sphere(bm, (ex, y_off + 0.0985 * s, 1.669 * s), (0.0040 * s, 0.0032 * s, 0.0040 * s), mat_idx=mat_pupil, u_segs=8, v_segs=6)
        )
        bh = 0.0055 if female else 0.0080
        region_verts["head_rigid"].extend(
            _bm_add_smooth_box(
                bm,
                (sx * 0.034 * s, y_off + 0.095 * s, (1.690 + (0.003 if female else 0.0)) * s),
                (0.033 * s, 0.009 * s, bh * s),
                mat_idx=b_mat,
                rot_euler=(0.0, sx * (-0.15 if female else -0.10), sx * -0.22),
                bevel=0.0025 * s,
                segments=1,
            )
        )
        if female:
            region_verts["head_rigid"].extend(
                _bm_add_smooth_box(
                    bm,
                    (ex, y_off + 0.093 * s, 1.678 * s),
                    (0.025 * s, 0.007 * s, 0.0035 * s),
                    mat_idx=mat_pupil,
                    rot_euler=(0.0, sx * -0.10, sx * -0.15),
                    bevel=0.001 * s,
                    segments=1,
                )
            )

    return Vector((0.0, y_off, 0.0))


def _add_short_hair(
    bm: bmesh.types.BMesh,
    region_verts: dict,
    mat_hair: int,
    s: float,
    y_off: float = 0.0,
    receding: bool = False,
    tuft_scale: float = 1.0,
    temple_mat: Optional[int] = None,
) -> None:
    t_mat = temple_mat if temple_mat is not None else mat_hair
    hair_rings = [
        (0.0, y_off - 0.026 * s, 1.622 * s, 0.085 * s, 0.080 * s, t_mat),
        (0.0, y_off - 0.018 * s, 1.660 * s, 0.092 * s, 0.092 * s, t_mat),
        (0.0, y_off - 0.010 * s, 1.702 * s, 0.094 * s, 0.101 * s, mat_hair),
        (0.0, y_off - 0.006 * s, 1.738 * s, 0.093 * s, 0.104 * s, mat_hair),
        (0.0, y_off - 0.006 * s, 1.766 * s, 0.078 * s, 0.092 * s, mat_hair),
        (0.0, y_off - 0.008 * s, 1.782 * s, 0.044 * s, 0.054 * s, mat_hair),
    ]

    def _hair_shape(r_idx, theta, rx, ry):
        c, sn = math.cos(theta), math.sin(theta)
        dx, dy = c * rx, sn * ry
        if r_idx == 0 and sn > -0.15:
            dy = -0.012 * ry
            dx *= 0.88
        elif r_idx == 1 and sn > 0.05:
            dy = 0.05 * ry
            dx *= 0.94
        elif r_idx == 2 and sn > (0.10 if receding else 0.35):
            dy = (0.10 if receding else 0.35 + 0.50 * (sn - 0.35)) * ry
        elif receding and r_idx >= 3 and sn > -0.10:
            dy = min(dy, -0.05 * ry + 0.02 * s * (1.0 - abs(c)))
            dx *= 0.94
        return dx, dy, 0.0

    region_verts["head_rigid"].extend(
        _bm_add_loft(bm, hair_rings, segs=20, cap_bottom=True, cap_top=True, shape_fn=_hair_shape, smooth=True)
    )
    if not receding and tuft_scale > 0.05:
        region_verts["head_rigid"].extend(
            _bm_add_sphere(
                bm,
                (0.010 * s, y_off + 0.028 * s, 1.758 * s),
                (0.068 * s * tuft_scale, 0.064 * s * tuft_scale, 0.030 * s * tuft_scale),
                mat_idx=mat_hair,
                u_segs=12,
                v_segs=8,
                rot_euler=(-0.18, 0.08, -0.12),
            )
        )
    for sx in (-1.0, 1.0):
        region_verts["head_rigid"].extend(
            _bm_add_sphere(bm, (sx * 0.085 * s, y_off + 0.012 * s, 1.678 * s), (0.011 * s, 0.020 * s, 0.034 * s), mat_idx=t_mat, u_segs=8, v_segs=6)
        )


def _add_arm_and_sculpted_hand(
    bm: bmesh.types.BMesh,
    region_verts: dict,
    side: str,
    s: float,
    sh_x: float,
    mat_sleeve: int,
    mat_skin: int,
    arm_thickness: float = 1.0,
    sleeve_end_z: float = 0.912,
    y_sh_off: float = 0.0,
    y_elbow_off: float = 0.0,
    mat_glove: Optional[int] = None,
    fingerless: bool = False,
) -> None:
    sx = -1.0 if side == "L" else 1.0
    rkey = f"arm_{side}"
    t = arm_thickness
    dx_sh = sh_x - 0.205 * s
    palm_mat = mat_glove if mat_glove is not None else mat_skin
    finger_mat = mat_skin if (mat_glove is None or fingerless) else mat_glove
    glove_r = 1.05 if mat_glove is not None else 1.0

    def _ax(base_x: float) -> float:
        return sx * (base_x * s + dx_sh)

    def _m(z_norm: float) -> int:
        return mat_sleeve if z_norm >= sleeve_end_z else mat_skin

    def _r(val: float, z_norm: float) -> float:
        return val * s * t * (0.88 if z_norm < sleeve_end_z else 1.0)

    # Rounded anatomical shoulder cap tucked cleanly inside jacket/torso trapezius
    arm_rings = [
        (_ax(0.148), y_sh_off, 1.404 * s, _r(0.030, 1.40), _r(0.034, 1.40), _m(1.40)),
        (_ax(0.184), y_sh_off, 1.400 * s, _r(0.042, 1.40), _r(0.046, 1.40), _m(1.40)),
        (_ax(0.205), y_sh_off, 1.386 * s, _r(0.055, 1.39), _r(0.059, 1.39), _m(1.39)),
        (_ax(0.218), y_sh_off * 0.7, 1.330 * s, _r(0.054, 1.33), _r(0.058, 1.33), _m(1.33)),
        (_ax(0.225), y_elbow_off * 0.5, 1.240 * s, _r(0.049, 1.24), _r(0.052, 1.24), _m(1.24)),
        (_ax(0.229), y_elbow_off - 0.002 * s, 1.170 * s, _r(0.046, 1.17), _r(0.048, 1.17), _m(1.17)),
        (_ax(0.231), y_elbow_off - 0.003 * s, 1.140 * s, _r(0.045, 1.14), _r(0.048, 1.14), _m(1.14)),
        (_ax(0.233), y_elbow_off - 0.001 * s, 1.105 * s, _r(0.047, 1.10), _r(0.049, 1.10), _m(1.10)),
        (_ax(0.237), 0.002 * s, 1.020 * s, _r(0.042, 1.02), _r(0.044, 1.02), _m(1.02)),
        (_ax(0.240), 0.004 * s, 0.940 * s, _r(0.038, 0.94), _r(0.040, 0.94), _m(0.94)),
        (_ax(0.240), 0.004 * s, 0.912 * s, _r(0.039, 0.912), _r(0.041, 0.912), _m(0.912)),
        (_ax(0.240), 0.005 * s, 0.900 * s, 0.029 * s * t, 0.032 * s * t, mat_skin),
        (_ax(0.240), 0.006 * s, 0.882 * s, 0.027 * s * t, 0.031 * s * t, mat_skin),
    ]
    region_verts[rkey].extend(_bm_add_loft(bm, arm_rings, segs=14, cap_bottom=True, cap_top=True, smooth=True))

    hx = _ax(0.240)
    palm_rings = [
        (hx, 0.007 * s, 0.886 * s, 0.022 * s * t * glove_r, 0.032 * s * t * glove_r, palm_mat),
        (hx, 0.009 * s, 0.852 * s, 0.020 * s * t * glove_r, 0.037 * s * t * glove_r, palm_mat),
        (_ax(0.238), 0.010 * s, 0.824 * s, 0.017 * s * t * glove_r, 0.034 * s * t * glove_r, palm_mat),
    ]
    region_verts[rkey].extend(_bm_add_loft(bm, palm_rings, segs=12, cap_bottom=True, cap_top=True, smooth=True))

    for fy, flen, frad in (
        (0.034, 0.052, 0.0070),
        (0.017, 0.056, 0.0073),
        (0.000, 0.052, 0.0070),
        (-0.016, 0.042, 0.0063),
    ):
        p_top = Vector((_ax(0.237), (0.010 + fy) * s, 0.826 * s))
        p_mid = Vector((_ax(0.233), (0.012 + fy) * s, (0.826 - flen * 0.55) * s))
        p_tip = Vector((_ax(0.226), (0.013 + fy) * s, (0.826 - flen) * s))
        region_verts[rkey].extend(_bm_add_rod(bm, p_top, p_mid, frad * s * t, frad * 0.92 * s * t, segments=7, mat_idx=finger_mat))
        region_verts[rkey].extend(_bm_add_rod(bm, p_mid, p_tip, frad * 0.92 * s * t, frad * 0.72 * s * t, segments=7, mat_idx=finger_mat))
        region_verts[rkey].extend(_bm_add_sphere(bm, p_tip, (frad * 0.72 * s * t,) * 3, mat_idx=finger_mat, u_segs=6, v_segs=4))

    t0 = Vector((_ax(0.234), 0.037 * s, 0.864 * s))
    t1 = Vector((_ax(0.226), 0.056 * s, 0.836 * s))
    t2 = Vector((_ax(0.220), 0.062 * s, 0.816 * s))
    region_verts[rkey].extend(_bm_add_rod(bm, t0, t1, 0.0085 * s * t, 0.0075 * s * t, segments=8, mat_idx=palm_mat))
    region_verts[rkey].extend(_bm_add_rod(bm, t1, t2, 0.0075 * s * t, 0.0060 * s * t, segments=7, mat_idx=finger_mat))


def _add_leg_and_shoe(
    bm: bmesh.types.BMesh,
    region_verts: dict,
    side: str,
    s: float,
    hip_x: float,
    mat_pants: int,
    mat_shoe: int,
    mat_sole: int,
    leg_thickness: float = 1.0,
    sneaker_style: bool = False,
    mat_skin: Optional[int] = None,
    shorts_hem_z: Optional[float] = None,
) -> None:
    sx = -1.0 if side == "L" else 1.0
    rkey = f"leg_{side}"
    t = leg_thickness
    dx_hp = hip_x - 0.098 * s

    def _lx(base_x: float) -> float:
        return sx * (base_x * s + dx_hp)

    def _lm(zn: float) -> int:
        if shorts_hem_z is not None and mat_skin is not None and zn < shorts_hem_z:
            return mat_skin
        return mat_pants

    def _lr(val: float, zn: float) -> float:
        if shorts_hem_z is not None and zn < shorts_hem_z:
            return val * s * t * 0.86
        return val * s * t

    # Taper top hip-socket ring smoothly inside pelvis so there is no horizontal thigh shelf
    leg_rings = [
        (_lx(0.088), -0.003 * s, 0.935 * s, _lr(0.068, 0.935), _lr(0.076, 0.935), _lm(0.935)),
        (_lx(0.095), -0.003 * s, 0.880 * s, _lr(0.080, 0.88), _lr(0.088, 0.88), _lm(0.88)),
        (_lx(0.098), -0.002 * s, 0.820 * s, _lr(0.082, 0.82), _lr(0.090, 0.82), _lm(0.82)),
        (_lx(0.099),  0.000 * s, 0.700 * s, _lr(0.074, 0.70), _lr(0.080, 0.70), _lm(0.70)),
        (_lx(0.100),  0.002 * s, 0.560 * s, _lr(0.065, 0.56), _lr(0.070, 0.56), _lm(0.56)),
        (_lx(0.100),  0.004 * s, 0.515 * s, _lr(0.061, 0.515), _lr(0.066, 0.515), _lm(0.515)),
        (_lx(0.100),  0.004 * s, 0.485 * s, _lr(0.060, 0.485), _lr(0.065, 0.485), _lm(0.485)),
        (_lx(0.100),  0.001 * s, 0.450 * s, _lr(0.061, 0.45), _lr(0.066, 0.45), _lm(0.45)),
        (_lx(0.100), -0.008 * s, 0.350 * s, _lr(0.061, 0.35), _lr(0.070, 0.35), _lm(0.35)),
        (_lx(0.100), -0.004 * s, 0.220 * s, _lr(0.052, 0.22), _lr(0.058, 0.22), _lm(0.22)),
        (_lx(0.100),  0.000 * s, 0.125 * s, _lr(0.050, 0.125), _lr(0.055, 0.125), _lm(0.125)),
        (_lx(0.100),  0.002 * s, 0.096 * s, _lr(0.053, 0.096), _lr(0.058, 0.096), _lm(0.096)),
    ]
    region_verts[rkey].extend(_bm_add_loft(bm, leg_rings, segs=16, cap_bottom=True, cap_top=True, smooth=True))

    fx = _lx(0.100)
    ft = 0.88 if sneaker_style else 0.96
    # Contoured shoe upper + snug matching outsole at Z=0..0.018
    shoe_upper = [
        (fx, 0.002 * s, (0.105 if sneaker_style else 0.118) * s, 0.044 * s * ft, 0.048 * s * ft, mat_shoe),
        (fx, 0.006 * s, 0.078 * s, 0.046 * s * ft, 0.056 * s * ft, mat_shoe),
        (fx, 0.025 * s, 0.046 * s, 0.047 * s * ft, 0.082 * s * ft, mat_shoe),
        (fx, 0.042 * s, 0.018 * s, 0.048 * s * ft, 0.104 * s * ft, mat_shoe),
    ]
    region_verts[rkey].extend(_bm_add_loft(bm, shoe_upper, segs=14, cap_bottom=True, cap_top=True, smooth=True))
    region_verts[rkey].extend(
        _bm_add_sphere(bm, (fx, 0.118 * s, 0.032 * s), (0.044 * s * ft, 0.050 * s * ft, 0.024 * s * ft), mat_idx=mat_shoe, u_segs=12, v_segs=8)
    )
    # Snug outsole hugging the shoe footprint cleanly (no protruding rectangle ski)
    sole_rings = [
        (fx, 0.044 * s, 0.000 * s, 0.047 * s * ft, 0.112 * s * ft, mat_sole),
        (fx, 0.044 * s, 0.016 * s, 0.049 * s * ft, 0.114 * s * ft, mat_sole),
    ]
    region_verts[rkey].extend(_bm_add_loft(bm, sole_rings, segs=14, cap_bottom=True, cap_top=True, smooth=True))


def _export_character_glb(arm_obj: bpy.types.Object, mesh_objs: List[bpy.types.Object], filename: str) -> Path:
    CHARS_DIR.mkdir(parents=True, exist_ok=True)
    filepath = CHARS_DIR / filename

    apply_scale_rotation(arm_obj)
    for mo in mesh_objs:
        apply_scale_rotation(mo)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    for mo in mesh_objs:
        mo.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=str(filepath),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_animations=False,
        export_image_format="AUTO",
    )
    tris = sum(sum(max(1, len(p.vertices) - 2) for p in mo.data.polygons) for mo in mesh_objs)
    print(f"[CHAR EXPORTED] {filepath.name:20s} | tris={tris:5d} | objs={[m.name for m in mesh_objs]}")
    return filepath


# ---------------------------------------------------------------------------
# 6 Story Characters (Linear PBR Skin/Clothing + Conforming Garments)
# ---------------------------------------------------------------------------

def build_char_oleg(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """1. char_oleg.glb — Oleg Sokolov (32, 1.80 m): open navy jacket over grey hoodie, brow scar, stubble."""
    s = 1.80 / 1.78
    sh_x, hip_x = 0.210 * s, 0.100 * s
    arm_obj = create_proportioned_rig(height_m=1.80, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("OlegSkin", (0.52, 0.33, 0.23), roughness=0.60)
    m_stubble = make_mat("OlegStubble", (0.34, 0.22, 0.17), roughness=0.78)
    m_scar = make_mat("OlegScar", (0.64, 0.30, 0.26), roughness=0.45)
    m_hair = make_mat("OlegHair", (0.08, 0.05, 0.035), roughness=0.82)
    m_jacket = make_mat("OlegJacketNavy", (0.045, 0.075, 0.145), roughness=0.70)
    m_hoodie = make_mat("OlegHoodieGrey", (0.22, 0.24, 0.27), roughness=0.84)
    m_jeans = make_mat("OlegJeansDark", (0.045, 0.055, 0.085), roughness=0.82)
    m_boots = make_mat("OlegBoots", (0.045, 0.038, 0.032), roughness=0.52)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("OlegIris", (0.12, 0.22, 0.32), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("OlegLips", (0.42, 0.23, 0.18), roughness=0.58)
    m_metal = make_mat("OlegMetal", (0.52, 0.54, 0.58), roughness=0.28, metallic=0.85)

    mats = [m_skin, m_stubble, m_scar, m_hair, m_jacket, m_hoodie, m_jeans, m_boots, m_eye_w, m_iris, m_pupil, m_lips, m_metal]
    mesh_obj = new_mesh_obj("OlegMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False, chest_scale=1.03)
    _build_torso_from_spec(bm, rv, spec, mat_lower=6, mat_belt=7, mat_upper=5)
    # Conforming open navy jacket (zero chest clipping!)
    _add_conforming_garment(
        bm, rv, spec, mat_idx=4,
        z_levels=[1.01, 1.09, 1.19, 1.27, 1.345, 1.405, 1.445],
        deg_start=112.0, deg_end=428.0, thickness_out=0.015 * s, segs=18,
    )
    # Hoodie collar ring, drawstrings, folded hood, belt buckle
    rv["torso"].extend(_bm_add_torus(bm, (0.0, 0.0, 1.448 * s), 0.068 * s, 0.013 * s, major_segs=18, minor_segs=6, mat_idx=5))
    rv["torso"].extend(_bm_add_torus(bm, (0.0, -0.042 * s, 1.440 * s), 0.092 * s, 0.024 * s, major_segs=18, minor_segs=7, mat_idx=5, rot_euler=(-0.36, 0.0, 0.0)))
    rv["torso"].extend(_bm_add_smooth_box(bm, (0.0, 0.105 * s, 1.010 * s), (0.046 * s, 0.015 * s, 0.032 * s), mat_idx=12, bevel=0.003 * s, smooth=False))
    for sx in (-1.0, 1.0):
        p0 = spec.sample_point(1.42, math.radians(90.0 - sx * 12.0), 0.004 * s)
        p1 = spec.sample_point(1.30, math.radians(90.0 - sx * 13.0), 0.006 * s)
        rv["torso"].extend(_bm_add_rod(bm, p0, p1, 0.0032 * s, 0.0032 * s, segments=6, mat_idx=5))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=3, mat_eye_white=8, mat_eye_iris=9, mat_pupil=10, mat_lips=11, scale_z=s)
    _add_short_hair(bm, rv, mat_hair=3, s=s, tuft_scale=1.05)

    # Flush jaw stubble + subtle brow scar over right eyebrow
    rv["head_rigid"].extend(_bm_add_sphere(bm, (0.0, 0.024 * s, 1.568 * s), (0.054 * s, 0.060 * s, 0.026 * s), mat_idx=1, u_segs=12, v_segs=6))
    rv["head_rigid"].extend(_bm_add_rod(bm, (0.030 * s, 0.094 * s, 1.682 * s), (0.043 * s, 0.090 * s, 1.708 * s), 0.0018 * s, 0.0015 * s, segments=6, mat_idx=2))

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=4, mat_skin=0, arm_thickness=1.02)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=6, mat_shoe=7, mat_sole=7, leg_thickness=1.01)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[Oleg weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "char_oleg.glb")
    return arm_obj, [mesh_obj]


def build_char_alya(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """2. char_alya.glb — Alina 'Alya' Gromova (26, 1.68 m): female silhouette, ponytail, hoop earrings, cropped burgundy bomber."""
    s = 1.68 / 1.78
    sh_x, hip_x = 0.172 * s, 0.088 * s
    arm_obj = create_proportioned_rig(height_m=1.68, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("AlyaSkin", (0.58, 0.38, 0.28), roughness=0.56)
    m_hair = make_mat("AlyaHair", (0.11, 0.045, 0.03), roughness=0.72)
    m_bomber = make_mat("AlyaBomberBurgundy", (0.28, 0.022, 0.095), roughness=0.45, metallic=0.12)
    m_magenta = make_mat("AlyaNeonTrim", (0.72, 0.06, 0.34), roughness=0.42)
    m_crop = make_mat("AlyaCropWhite", (0.86, 0.86, 0.88), roughness=0.76)
    m_cargo = make_mat("AlyaCargoDark", (0.055, 0.060, 0.072), roughness=0.80)
    m_sneaker = make_mat("AlyaSneaker", (0.84, 0.84, 0.86), roughness=0.52)
    m_sole = make_mat("AlyaSneakerSole", (0.10, 0.09, 0.10), roughness=0.72)
    m_eye_w = make_mat("EyeWhite", (0.88, 0.88, 0.86), roughness=0.20)
    m_iris = make_mat("AlyaIris", (0.18, 0.26, 0.10), roughness=0.12)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("AlyaLips", (0.52, 0.16, 0.18), roughness=0.42)
    m_gold = make_mat("AlyaEarringGold", (0.86, 0.64, 0.18), roughness=0.18, metallic=0.92)
    m_tie = make_mat("AlyaHairTie", (0.72, 0.08, 0.36), roughness=0.60)

    mats = [m_skin, m_hair, m_bomber, m_magenta, m_crop, m_cargo, m_sneaker, m_sole, m_eye_w, m_iris, m_pupil, m_lips, m_gold, m_tie]
    mesh_obj = new_mesh_obj("AlyaMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=True, chest_scale=0.96, waist_scale=0.90)
    _build_torso_from_spec(bm, rv, spec, mat_lower=5, mat_belt=10, mat_upper=4, crop_skin_mat=0)
    # Conforming cropped burgundy bomber jacket (zero bust clipping!) + neon-magenta hem rib
    _add_conforming_garment(
        bm, rv, spec, mat_idx=2,
        z_levels=[1.15, 1.21, 1.27, 1.345, 1.405, 1.445],
        deg_start=114.0, deg_end=426.0, thickness_out=0.014 * s, segs=18,
    )
    _add_conforming_garment(
        bm, rv, spec, mat_idx=3,
        z_levels=[1.14, 1.165],
        deg_start=114.0, deg_end=426.0, thickness_out=0.0155 * s, segs=18,
    )
    rv["torso"].extend(_bm_add_torus(bm, (0.0, -0.002 * s, 1.445 * s), 0.064 * s, 0.011 * s, major_segs=18, minor_segs=6, mat_idx=3))
    rv["torso"].extend(_bm_add_smooth_box(bm, (0.0, 0.104 * s, 1.010 * s), (0.040 * s, 0.014 * s, 0.028 * s), mat_idx=12, bevel=0.003 * s, smooth=False))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=8, mat_eye_iris=9, mat_pupil=10, mat_lips=11, scale_z=s, female=True)
    _add_short_hair(bm, rv, mat_hair=1, s=s, tuft_scale=0.45)

    pt_base = Vector((0.0, -0.095 * s, 1.725 * s))
    rv["head_rigid"].extend(_bm_add_torus(bm, pt_base, 0.022 * s, 0.007 * s, major_segs=14, minor_segs=6, mat_idx=13, rot_euler=(1.1, 0.0, 0.0)))
    ponytail_rings = [
        (0.0, -0.102 * s, 1.722 * s, 0.024 * s, 0.024 * s, 1),
        (0.0, -0.138 * s, 1.695 * s, 0.036 * s, 0.032 * s, 1),
        (0.0, -0.155 * s, 1.635 * s, 0.032 * s, 0.028 * s, 1),
        (0.0, -0.148 * s, 1.565 * s, 0.020 * s, 0.018 * s, 1),
        (0.0, -0.135 * s, 1.515 * s, 0.008 * s, 0.008 * s, 1),
    ]
    rv["head_rigid"].extend(_bm_add_loft(bm, ponytail_rings, segs=12, cap_bottom=True, cap_top=True, smooth=True))

    for sx in (-1.0, 1.0):
        rv["head_rigid"].extend(_bm_add_rod(bm, (sx * 0.056 * s, 0.068 * s, 1.728 * s), (sx * 0.072 * s, 0.062 * s, 1.605 * s), 0.0095 * s, 0.0045 * s, segments=7, mat_idx=1))
        rv["head_rigid"].extend(_bm_add_torus(bm, (sx * 0.091 * s, 0.004 * s, 1.616 * s), 0.016 * s, 0.0022 * s, major_segs=16, minor_segs=6, mat_idx=12, rot_euler=(0.0, math.pi * 0.5, 0.0)))

    for side, sx in (("L", -1.0), ("R", 1.0)):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=0.80, sleeve_end_z=0.925)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=5, mat_shoe=6, mat_sole=7, leg_thickness=0.88, sneaker_style=True)
        px = sx * (0.098 * s + (hip_x - 0.098 * s) + 0.065 * s)
        rv[f"leg_{side}"].extend(_bm_add_smooth_box(bm, (px, 0.004 * s, 0.680 * s), (0.024 * s, 0.088 * s, 0.114 * s), mat_idx=5, rot_euler=(0.0, sx * -0.05, 0.0), bevel=0.006 * s, segments=1))
        rv[f"leg_{side}"].extend(bm_add_box(bm, (sx * hip_x, 0.042 * s, 0.040 * s), (0.080 * s, 0.022 * s, 0.012 * s), mat_idx=3))

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[Alya weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "char_alya.glb")
    return arm_obj, [mesh_obj]


def build_char_kolya(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """3. char_kolya.glb — Uncle Kolya (58, 1.74 m): hunched sturdy, mustache, quilted vest over plaid flannel, removable KolyaCap."""
    s = 1.74 / 1.78
    sh_x, hip_x, hunch = 0.210 * s, 0.102 * s, 0.028 * s
    arm_obj = create_proportioned_rig(height_m=1.74, shoulder_x=sh_x, hip_x=hip_x, spine_hunch_y=hunch)

    plaid_img = _make_plaid_image()
    m_skin = make_mat("KolyaSkin", (0.50, 0.32, 0.23), roughness=0.66)
    m_hair_dark = make_mat("KolyaHairDark", (0.11, 0.095, 0.085), roughness=0.86)
    m_hair_grey = make_mat("KolyaHairGrey", (0.52, 0.52, 0.54), roughness=0.88)
    m_flannel = make_textured_mat("KolyaFlannelPlaid", plaid_img, roughness=0.86)
    m_vest = make_mat("KolyaQuiltedVest", (0.11, 0.145, 0.09), roughness=0.72)
    m_pants = make_mat("KolyaPantsOld", (0.09, 0.085, 0.072), roughness=0.86)
    m_boots = make_mat("KolyaBoots", (0.065, 0.045, 0.032), roughness=0.58)
    m_eye_w = make_mat("EyeWhite", (0.85, 0.85, 0.82), roughness=0.25)
    m_iris = make_mat("KolyaIris", (0.18, 0.20, 0.22), roughness=0.16)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("KolyaLips", (0.40, 0.22, 0.19), roughness=0.62)

    mats = [m_skin, m_hair_dark, m_hair_grey, m_flannel, m_vest, m_pants, m_boots, m_eye_w, m_iris, m_pupil, m_lips]
    mesh_obj = new_mesh_obj("KolyaMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False, chest_scale=1.06, waist_scale=1.08, belly_y=0.014, hunch_y=hunch)
    _build_torso_from_spec(bm, rv, spec, mat_lower=5, mat_belt=6, mat_upper=3)
    # Conforming quilted vest with built-in horizontal quilted puffs (zero front bars!)
    _add_conforming_garment(
        bm, rv, spec, mat_idx=4,
        z_levels=[1.01, 1.05, 1.09, 1.13, 1.17, 1.21, 1.25, 1.29, 1.33, 1.37, 1.41, 1.445],
        deg_start=110.0, deg_end=430.0, thickness_out=0.013 * s, segs=18, quilt_puff=0.008 * s,
    )
    rv["torso"].extend(_bm_add_torus(bm, (0.0, hunch * 0.95, 1.452 * s), 0.068 * s, 0.012 * s, major_segs=18, minor_segs=6, mat_idx=3))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=2, mat_eye_white=7, mat_eye_iris=8, mat_pupil=9, mat_lips=10, scale_z=s, y_off=hunch, jaw_scale=1.04)
    _add_short_hair(bm, rv, mat_hair=1, s=s, y_off=hunch, temple_mat=2, tuft_scale=0.80)

    rv["head_rigid"].extend(_bm_add_sphere(bm, (0.0, hunch + 0.098 * s, 1.618 * s), (0.036 * s, 0.016 * s, 0.012 * s), mat_idx=2, u_segs=12, v_segs=6, rot_euler=(0.20, 0.0, 0.0)))
    for sx in (-1.0, 1.0):
        rv["head_rigid"].extend(_bm_add_sphere(bm, (sx * 0.024 * s, hunch + 0.091 * s, 1.610 * s), (0.018 * s, 0.012 * s, 0.011 * s), mat_idx=2, u_segs=8, v_segs=6))

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=3, mat_skin=0, arm_thickness=1.04, y_sh_off=hunch * 0.70, y_elbow_off=hunch * 0.30)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=5, mat_shoe=6, mat_sole=6, leg_thickness=1.04)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)

    from blender_cutscene_props import build_prop_hat_cap_kolya
    cap_obj = build_prop_hat_cap_kolya()
    cap_obj.name = "KolyaCap"
    cap_obj.data.name = "KolyaCap_Mesh"
    for v in cap_obj.data.vertices:
        v.co = Vector((v.co.x * s * 0.96, v.co.y * s * 0.96 + hunch + 0.002 * s, v.co.z * s * 0.96 + 1.696 * s))
    cap_obj.data.update()
    cap_vgs = ensure_bone_vertex_groups(cap_obj, arm_obj)
    for v in cap_obj.data.vertices:
        assign_normalized_weights(cap_vgs, v.index, {"Head": 1.0})
    bind_mesh_to_rig(cap_obj, arm_obj)

    print("[Kolya weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj, cap_obj], "char_kolya.glb")
    return arm_obj, [mesh_obj, cap_obj]


def build_char_valerchik(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """4. char_valerchik.glb — Valerchik 'Bolt' (35, 1.76 m): wiry mechanic, grease overalls + straps, rolled sleeve, backwards cap, red rag."""
    s = 1.76 / 1.78
    sh_x, hip_x = 0.194 * s, 0.095 * s
    arm_obj = create_proportioned_rig(height_m=1.76, shoulder_x=sh_x, hip_x=hip_x)

    grease_img = _make_grease_denim_image()
    m_skin = make_mat("ValSkin", (0.50, 0.32, 0.22), roughness=0.60)
    m_hair = make_mat("ValHair", (0.09, 0.065, 0.045), roughness=0.84)
    m_tshirt = make_mat("ValTshirtWhite", (0.78, 0.77, 0.74), roughness=0.82)
    m_overalls = make_textured_mat("ValOverallsGrease", grease_img, roughness=0.84)
    m_cap = make_mat("ValCapDark", (0.08, 0.11, 0.15), roughness=0.78)
    m_rag = make_mat("ValRedRag", (0.50, 0.04, 0.04), roughness=0.88)
    m_boots = make_mat("ValBoots", (0.055, 0.048, 0.042), roughness=0.58)
    m_brass = make_mat("ValBrassBuckle", (0.76, 0.58, 0.18), roughness=0.25, metallic=0.88)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("ValIris", (0.16, 0.10, 0.06), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("ValLips", (0.42, 0.23, 0.18), roughness=0.58)

    mats = [m_skin, m_hair, m_tshirt, m_overalls, m_cap, m_rag, m_boots, m_brass, m_eye_w, m_iris, m_pupil, m_lips]
    mesh_obj = new_mesh_obj("ValerchikMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False, chest_scale=0.95, waist_scale=0.90)
    _build_torso_from_spec(bm, rv, spec, mat_lower=3, mat_belt=3, mat_upper=2)
    # T-shirt collar ring
    rv["torso"].extend(_bm_add_torus(bm, (0.0, 0.0, 1.452 * s), 0.066 * s, 0.011 * s, major_segs=18, minor_segs=6, mat_idx=2))
    # Conforming overalls waist + front chest bib + back bib (zero chest clipping!)
    _add_conforming_garment(bm, rv, spec, mat_idx=3, z_levels=[0.96, 1.03, 1.08], deg_start=0.0, deg_end=360.0, thickness_out=0.008 * s, segs=20)
    _add_conforming_garment(bm, rv, spec, mat_idx=3, z_levels=[1.07, 1.15, 1.23, 1.30], deg_start=44.0, deg_end=136.0, thickness_out=0.012 * s, segs=12)
    _add_conforming_garment(bm, rv, spec, mat_idx=3, z_levels=[1.07, 1.16, 1.24], deg_start=225.0, deg_end=315.0, thickness_out=0.011 * s, segs=10)
    # Conforming shoulder straps hugging strictly outside Chest + brass clasps
    for sx in (-1.0, 1.0):
        ang_f = 90.0 - sx * 26.0
        ang_b = 270.0 + sx * 26.0
        p0 = spec.sample_point(1.29, math.radians(ang_f), 0.014 * s)
        p1 = spec.sample_point(1.37, math.radians(ang_f), 0.014 * s)
        p2 = Vector((sx * 0.088 * s, 0.045 * s, 1.425 * s))
        p3 = Vector((sx * 0.088 * s, -0.050 * s, 1.418 * s))
        p4 = spec.sample_point(1.34, math.radians(ang_b), 0.014 * s)
        p5 = spec.sample_point(1.23, math.radians(ang_b), 0.014 * s)
        for a, b in ((p0, p1), (p1, p2), (p2, p3), (p3, p4), (p4, p5)):
            rv["torso"].extend(_bm_add_rod(bm, a, b, 0.015 * s, 0.015 * s, segments=8, mat_idx=3))
        rv["torso"].extend(_bm_add_smooth_box(bm, p0 + Vector((0.0, 0.004 * s, 0.0)), (0.028 * s, 0.012 * s, 0.020 * s), mat_idx=7, bevel=0.002 * s, segments=1, smooth=False))

    # Red mechanic rag draped naturally down right hip/thigh
    rag_rings = [
        (0.156 * s, 0.014 * s, 0.990 * s, 0.012 * s, 0.022 * s, 5),
        (0.174 * s, 0.018 * s, 0.945 * s, 0.014 * s, 0.032 * s, 5),
        (0.180 * s, 0.016 * s, 0.880 * s, 0.012 * s, 0.036 * s, 5),
        (0.184 * s, 0.012 * s, 0.815 * s, 0.008 * s, 0.024 * s, 5),
    ]
    rv["leg_R"].extend(_bm_add_loft(bm, rag_rings, segs=10, cap_bottom=True, cap_top=True, smooth=True))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=8, mat_eye_iris=9, mat_pupil=10, mat_lips=11, scale_z=s)
    _add_short_hair(bm, rv, mat_hair=1, s=s, tuft_scale=0.65)

    cap_rings = [
        (0.0, -0.002 * s, 1.702 * s, 0.094 * s, 0.104 * s, 4),
        (0.0, -0.004 * s, 1.738 * s, 0.096 * s, 0.106 * s, 4),
        (0.0, -0.004 * s, 1.772 * s, 0.080 * s, 0.090 * s, 4),
        (0.0, -0.004 * s, 1.792 * s, 0.035 * s, 0.042 * s, 4),
    ]
    rv["head_rigid"].extend(_bm_add_loft(bm, cap_rings, segs=20, cap_bottom=True, cap_top=True, smooth=True))
    rv["head_rigid"].extend(_bm_add_smooth_box(bm, (0.0, -0.132 * s, 1.702 * s), (0.128 * s, 0.088 * s, 0.010 * s), mat_idx=4, rot_euler=(0.14, 0.0, 0.0), bevel=0.004 * s, segments=2))

    _add_arm_and_sculpted_hand(bm, rv, "L", s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=0.92, sleeve_end_z=1.24)
    _add_arm_and_sculpted_hand(bm, rv, "R", s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=0.92, sleeve_end_z=1.32)
    for side in ("L", "R"):
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=3, mat_shoe=6, mat_sole=6, leg_thickness=0.94)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[Valerchik weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "char_valerchik.glb")
    return arm_obj, [mesh_obj]


def build_char_semyonych(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """5. char_semyonych.glb — Semyonych (61, 1.72 m): receding silver hairline, wire-frame glasses, faded grey ITR jacket."""
    s = 1.72 / 1.78
    sh_x, hip_x = 0.198 * s, 0.097 * s
    arm_obj = create_proportioned_rig(height_m=1.72, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("SemSkin", (0.54, 0.36, 0.26), roughness=0.64)
    m_hair = make_mat("SemHairSilver", (0.58, 0.58, 0.60), roughness=0.86)
    m_jacket = make_mat("SemJacketITR", (0.22, 0.24, 0.26), roughness=0.78)
    m_shirt = make_mat("SemShirtLight", (0.64, 0.69, 0.74), roughness=0.76)
    m_pants = make_mat("SemPantsDark", (0.055, 0.060, 0.075), roughness=0.80)
    m_shoes = make_mat("SemShoes", (0.045, 0.040, 0.038), roughness=0.45)
    m_wire = make_mat("SemGlassesWire", (0.66, 0.68, 0.72), roughness=0.20, metallic=0.92)
    m_lens = make_mat("SemGlassesLens", (0.72, 0.82, 0.90), roughness=0.06, metallic=0.05, alpha=0.30)
    m_eye_w = make_mat("EyeWhite", (0.85, 0.85, 0.83), roughness=0.24)
    m_iris = make_mat("SemIris", (0.20, 0.26, 0.32), roughness=0.15)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("SemLips", (0.42, 0.24, 0.20), roughness=0.60)
    m_pen = make_mat("SemPenBlue", (0.08, 0.20, 0.56), roughness=0.35)

    mats = [m_skin, m_hair, m_jacket, m_shirt, m_pants, m_shoes, m_wire, m_lens, m_eye_w, m_iris, m_pupil, m_lips, m_pen]
    mesh_obj = new_mesh_obj("SemyonychMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False, chest_scale=0.98, waist_scale=1.02, belly_y=0.010)
    _build_torso_from_spec(bm, rv, spec, mat_lower=4, mat_belt=5, mat_upper=3)
    # Conforming faded grey ITR jacket (zero chest clipping!)
    _add_conforming_garment(
        bm, rv, spec, mat_idx=2,
        z_levels=[0.99, 1.07, 1.19, 1.27, 1.345, 1.405, 1.445],
        deg_start=110.0, deg_end=430.0, thickness_out=0.014 * s, segs=18,
    )
    rv["torso"].extend(_bm_add_torus(bm, (0.0, 0.0, 1.452 * s), 0.066 * s, 0.012 * s, major_segs=18, minor_segs=6, mat_idx=3))
    # Breast pocket + pen clip strictly outside left jacket chest
    p_poc = spec.sample_point(1.30, math.radians(122.0), 0.018 * s)
    rv["torso"].extend(_bm_add_smooth_box(bm, p_poc, (0.048 * s, 0.012 * s, 0.058 * s), mat_idx=2, rot_euler=(0.0, 0.0, 0.45), bevel=0.002 * s, segments=1))
    rv["torso"].extend(_bm_add_rod(bm, p_poc + Vector((0.005 * s, 0.008 * s, 0.010 * s)), p_poc + Vector((0.005 * s, 0.008 * s, 0.044 * s)), 0.0028 * s, 0.0028 * s, segments=6, mat_idx=12))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=8, mat_eye_iris=9, mat_pupil=10, mat_lips=11, scale_z=s)
    _add_short_hair(bm, rv, mat_hair=1, s=s, receding=True)

    for sx in (-1.0, 1.0):
        gx = sx * 0.032 * s
        rv["head_rigid"].extend(_bm_add_torus(bm, (gx, 0.108 * s, 1.668 * s), 0.019 * s, 0.0018 * s, major_segs=16, minor_segs=6, mat_idx=6, rot_euler=(math.pi * 0.5, 0.0, 0.0)))
        rv["head_rigid"].extend(bm_add_cyl(bm, (gx, 0.107 * s, 1.668 * s), 0.018 * s, 0.018 * s, 0.0016 * s, segments=14, mat_idx=7, rot_euler=(math.pi * 0.5, 0.0, 0.0)))
        rv["head_rigid"].extend(_bm_add_rod(bm, (sx * 0.051 * s, 0.108 * s, 1.670 * s), (sx * 0.088 * s, 0.012 * s, 1.672 * s), 0.0015 * s, 0.0015 * s, segments=6, mat_idx=6))
    rv["head_rigid"].extend(_bm_add_rod(bm, (-0.013 * s, 0.109 * s, 1.670 * s), (0.013 * s, 0.109 * s, 1.670 * s), 0.0015 * s, 0.0015 * s, segments=6, mat_idx=6))

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=0.96)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=4, mat_shoe=5, mat_sole=5, leg_thickness=0.96)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[Semyonych weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "char_semyonych.glb")
    return arm_obj, [mesh_obj]


def build_char_marina(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """6. char_marina.glb — Aunt Marina (49, 1.68 m): female owner of Grilnitsa, voluminous hair, bright blouse, dense apron with pockets, earrings."""
    s = 1.68 / 1.78
    sh_x, hip_x = 0.178 * s, 0.094 * s
    arm_obj = create_proportioned_rig(height_m=1.68, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("MarinaSkin", (0.56, 0.36, 0.26), roughness=0.58)
    m_hair = make_mat("MarinaHairAuburn", (0.20, 0.075, 0.045), roughness=0.76)
    m_blouse = make_mat("MarinaBlouseTeal", (0.045, 0.38, 0.40), roughness=0.72)
    m_apron = make_mat("MarinaApronBurgundy", (0.24, 0.04, 0.07), roughness=0.82)
    m_apron_pocket = make_mat("MarinaApronPocket", (0.18, 0.03, 0.05), roughness=0.84)
    m_pants = make_mat("MarinaPantsDark", (0.055, 0.055, 0.068), roughness=0.80)
    m_shoes = make_mat("MarinaShoes", (0.10, 0.05, 0.045), roughness=0.50)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("MarinaIris", (0.18, 0.11, 0.06), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("MarinaLips", (0.48, 0.12, 0.15), roughness=0.45)
    m_earring = make_mat("MarinaEarringPearl", (0.88, 0.84, 0.76), roughness=0.20, metallic=0.25)

    mats = [m_skin, m_hair, m_blouse, m_apron, m_apron_pocket, m_pants, m_shoes, m_eye_w, m_iris, m_pupil, m_lips, m_earring]
    mesh_obj = new_mesh_obj("MarinaMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=True, chest_scale=1.04, waist_scale=1.06, belly_y=0.008, bust_boost=0.05)
    _build_torso_from_spec(bm, rv, spec, mat_lower=5, mat_belt=3, mat_upper=2)
    # Blouse collar
    rv["torso"].extend(_bm_add_torus(bm, (0.0, 0.0, 1.450 * s), 0.064 * s, 0.010 * s, major_segs=18, minor_segs=6, mat_idx=2))

    # Conforming Grilnitsa apron bib & waist wrap (hits exact TorsoSpec stations -> ZERO clipping!)
    _add_conforming_garment(
        bm, rv, spec, mat_idx=3,
        z_levels=[0.85, 0.90, 0.96, 1.00, 1.06, 1.12, 1.19, 1.27, 1.335],
        deg_start=32.0, deg_end=148.0, thickness_out=0.013 * s, segs=14,
    )
    _add_conforming_garment(
        bm, rv, spec, mat_idx=3,
        z_levels=[0.99, 1.032],
        deg_start=0.0, deg_end=360.0, thickness_out=0.018 * s, segs=20,
    )
    # Two conforming front apron pockets cleanly outside apron & below waist band
    for p_deg0, p_deg1 in ((46.0, 82.0), (98.0, 134.0)):
        _add_conforming_garment(
            bm, rv, spec, mat_idx=4,
            z_levels=[0.87, 0.915, 0.955],
            deg_start=p_deg0, deg_end=p_deg1, thickness_out=0.024 * s, thickness_in=0.014 * s, segs=6,
        )
    # Halter strap around neck
    rv["torso"].extend(_bm_add_torus(bm, (0.0, 0.016 * s, 1.410 * s), 0.086 * s, 0.009 * s, major_segs=18, minor_segs=6, mat_idx=3, rot_euler=(0.50, 0.0, 0.0)))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=7, mat_eye_iris=8, mat_pupil=9, mat_lips=10, scale_z=s, female=True, cheek_scale=1.04)
    _add_short_hair(bm, rv, mat_hair=1, s=s, tuft_scale=1.35)
    rv["head_rigid"].extend(_bm_add_sphere(bm, (0.0, -0.025 * s, 1.745 * s), (0.106 * s, 0.114 * s, 0.072 * s), mat_idx=1, u_segs=14, v_segs=10))
    rv["head_rigid"].extend(_bm_add_sphere(bm, (0.0, -0.092 * s, 1.665 * s), (0.072 * s, 0.056 * s, 0.068 * s), mat_idx=1, u_segs=12, v_segs=8))
    for sx in (-1.0, 1.0):
        rv["head_rigid"].extend(_bm_add_sphere(bm, (sx * 0.082 * s, 0.018 * s, 1.712 * s), (0.036 * s, 0.058 * s, 0.056 * s), mat_idx=1, u_segs=10, v_segs=8))
        rv["head_rigid"].extend(_bm_add_sphere(bm, (sx * 0.092 * s, 0.002 * s, 1.616 * s), (0.0075 * s, 0.0075 * s, 0.011 * s), mat_idx=11, u_segs=10, v_segs=8))

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=0.88, sleeve_end_z=1.05)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=5, mat_shoe=6, mat_sole=6, leg_thickness=0.94, sneaker_style=True)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[Marina weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "char_marina.glb")
    return arm_obj, [mesh_obj]


CHARACTER_BUILDERS = [
    ("char_oleg.glb", build_char_oleg, -1.65),
    ("char_alya.glb", build_char_alya, -0.99),
    ("char_kolya.glb", build_char_kolya, -0.33),
    ("char_valerchik.glb", build_char_valerchik, 0.33),
    ("char_semyonych.glb", build_char_semyonych, 0.99),
    ("char_marina.glb", build_char_marina, 1.65),
]


def build_all_characters(arrange_lineup: bool = True) -> None:
    """Build and export all 6 story characters as GLBs, then arrange a lineup for verification."""
    for _fname, builder, _x in CHARACTER_BUILDERS:
        clear_scene()
        setup_scene_units(fps=30)
        builder(export=True)

    if arrange_lineup:
        clear_scene()
        setup_scene_units(fps=30)
        for _fname, builder, x_pos in CHARACTER_BUILDERS:
            arm_obj, _meshes = builder(export=False)
            arm_obj.name = f"Rig_{_fname[:-4]}"
            arm_obj.location = Vector((x_pos, 0.0, 0.0))
        print("[LINEUP] All 6 characters arranged side-by-side.")
