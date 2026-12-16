"""11 antagonists & city NPCs built on the canonical 17-bone HumanoidRig.

Exports to assets/blender/characters/:
  Antagonists:
    - char_silikon.glb          (Artur 'Silikon' Belov, 42, 1.81 m)
    - char_khrom.glb            (Roman 'Khrom' Khromov, 29, 1.85 m)
    - char_shchukin_uniform.glb (Major Igor Shchukin, 44, 1.79 m, MVD uniform)
    - char_shchukin_suit.glb    (Major Igor Shchukin, 44, 1.79 m, 3-piece suit + gloves)
  NPCs / Enemies:
    - npc_dps.glb               (DPS traffic inspector, 1.78 m)
    - npc_omon.glb              (OMON riot/tactical officer, 1.82 m)
    - npc_bandit.glb            (Silikon syndicate thug, 1.78 m)
    - npc_guard.glb             (Galaktika / club security guard, 1.81 m)
    - npc_cashier.glb           (Cashier / medic in white coat, 1.70 m)
    - npc_civilian_m.glb        (Summer Barnaul pedestrian male, 1.77 m)
    - npc_civilian_f.glb        (Summer Barnaul pedestrian female, 1.67 m)
"""
import math
from typing import List, Tuple

import bmesh
import bpy
from mathutils import Vector

from blender_characters import (
    TorsoSpec,
    _add_anatomical_head,
    _add_arm_and_sculpted_hand,
    _add_conforming_garment,
    _add_leg_and_shoe,
    _add_short_hair,
    _bm_add_loft,
    _bm_add_rod,
    _bm_add_smooth_box,
    _bm_add_sphere,
    _bm_add_torus,
    _build_torso_from_spec,
    _export_character_glb,
    _finalize_char_bmesh,
    assign_dynamic_character_weights,
    create_proportioned_rig,
    make_textured_mat,
)
from blender_common import bm_add_box, bm_add_cyl, clear_scene, make_mat, new_mesh_obj
from blender_rig_helpers import (
    assign_normalized_weights,
    bind_mesh_to_rig,
    ensure_bone_vertex_groups,
    setup_scene_units,
)


def _make_urban_camo_image(name: str = "OmonCamoTex", size: int = 128) -> bpy.types.Image:
    existing = bpy.data.images.get(name)
    if existing:
        bpy.data.images.remove(existing)
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        v = y / size
        for x in range(size):
            u = x / size
            f1 = math.sin(u * 12.0 + math.cos(v * 9.0) * 1.5) * math.cos(v * 10.0 - u * 6.0)
            f2 = math.sin(u * 21.0 - v * 15.0)
            if f1 > 0.25:
                r, g, b = 0.035, 0.045, 0.075  # dark tactical navy
            elif f2 > 0.20:
                r, g, b = 0.14, 0.16, 0.20     # urban slate grey
            else:
                r, g, b = 0.075, 0.095, 0.135  # tactical blue-grey
            idx = (y * size + x) * 4
            pixels[idx], pixels[idx + 1], pixels[idx + 2], pixels[idx + 3] = r, g, b, 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def _add_peaked_police_cap(
    bm: bmesh.types.BMesh,
    region_verts: dict,
    s: float,
    mat_crown: int,
    mat_band: int,
    mat_piping: int,
    mat_visor: int,
    mat_silver: int,
    mat_gold: int,
) -> None:
    """Build a crisp MVD/DPS peaked service cap fitted cleanly onto Head."""
    zc = 1.715 * s
    rv = region_verts["head_rigid"]

    # Band + red piping + flared crown
    rv.extend(bm_add_cyl(bm, (0.0, 0.0, zc + 0.018 * s), 0.104 * s, 0.102 * s, 0.036 * s, segments=20, mat_idx=mat_band))
    rv.extend(_bm_add_torus(bm, (0.0, 0.0, zc + 0.036 * s), 0.104 * s, 0.004 * s, major_segs=20, minor_segs=6, mat_idx=mat_piping))
    crown_rings = [
        (0.0, 0.002 * s, zc + 0.036 * s, 0.102 * s, 0.106 * s, mat_crown),
        (0.0, 0.006 * s, zc + 0.088 * s, 0.132 * s, 0.138 * s, mat_crown),
        (0.0, 0.008 * s, zc + 0.096 * s, 0.102 * s, 0.108 * s, mat_crown),
    ]
    rv.extend(_bm_add_loft(bm, crown_rings, segs=20, cap_bottom=True, cap_top=True, smooth=True))
    rv.extend(_bm_add_torus(bm, (0.0, 0.006 * s, zc + 0.090 * s), 0.133 * s, 0.004 * s, major_segs=20, minor_segs=6, mat_idx=mat_piping))

    # Smooth curved lacquer visor extending +Y
    u_segs = 11
    ti, to, bi, bo = [], [], [], []
    for u in range(u_segs):
        t = -1.0 + 2.0 * (u / (u_segs - 1))
        ang = t * math.radians(48.0)
        ri, ro = 0.098 * s, (0.098 + 0.056 * math.cos(t * 0.55)) * s
        zi, zo = zc + (0.002 - 0.004 * t * t) * s, zc + (-0.014 - 0.008 * t * t) * s
        th = 0.0035 * s
        ti.append(bm.verts.new((math.sin(ang) * ri, math.cos(ang) * ri, zi + th)))
        bi.append(bm.verts.new((math.sin(ang) * ri, math.cos(ang) * ri, zi - th)))
        to.append(bm.verts.new((math.sin(ang) * ro, math.cos(ang) * ro, zo + th * 0.7)))
        bo.append(bm.verts.new((math.sin(ang) * ro, math.cos(ang) * ro, zo - th * 0.7)))
        rv.extend((ti[-1], bi[-1], to[-1], bo[-1]))
    for u in range(u_segs - 1):
        for q in (
            (ti[u], ti[u + 1], to[u + 1], to[u]),
            (bo[u], bo[u + 1], bi[u + 1], bi[u]),
            (to[u], to[u + 1], bo[u + 1], bo[u]),
            (bi[u], bi[u + 1], ti[u + 1], ti[u]),
        ):
            f = bm.faces.new(q)
            f.material_index = mat_visor
            f.smooth = True
    for end_q in ((ti[0], to[0], bo[0], bi[0]), (bi[-1], bo[-1], to[-1], ti[-1])):
        f = bm.faces.new(end_q)
        f.material_index = mat_visor
        f.smooth = True

    # Silver braid cord + gold cockade
    rv.extend(_bm_add_torus(bm, (0.0, 0.018 * s, zc + 0.010 * s), 0.096 * s, 0.0045 * s, major_segs=18, minor_segs=6, mat_idx=mat_silver))
    rv.extend(bm_add_cyl(bm, (0.0, 0.118 * s, zc + 0.062 * s), 0.016 * s, 0.014 * s, 0.008 * s, segments=12, mat_idx=mat_gold, rot_euler=(math.pi * 0.5 - 0.18, 0.0, 0.0)))


# ---------------------------------------------------------------------------
# A. MAIN ANTAGONISTS
# ---------------------------------------------------------------------------

def build_char_silikon(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """1. char_silikon.glb — Artur 'Silikon' Belov (42, 1.81 m): slick dark hair, goatee, sunglasses, cream-white coat over black designer tracksuit, gold watch."""
    s = 1.81 / 1.78
    sh_x, hip_x = 0.208 * s, 0.098 * s
    arm_obj = create_proportioned_rig(height_m=1.81, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("SilSkin", (0.55, 0.36, 0.25), roughness=0.52)
    m_hair = make_mat("SilHairSlick", (0.04, 0.035, 0.03), roughness=0.34, metallic=0.08)
    m_coat = make_mat("SilWhiteCoat", (0.86, 0.84, 0.79), roughness=0.58)
    m_track = make_mat("SilTrackBlack", (0.04, 0.04, 0.048), roughness=0.52)
    m_gold = make_mat("SilGold", (0.90, 0.68, 0.18), roughness=0.18, metallic=0.94)
    m_glass = make_mat("SilSunglasses", (0.02, 0.02, 0.03), roughness=0.06, metallic=0.35)
    m_shoes = make_mat("SilLoafers", (0.06, 0.04, 0.035), roughness=0.32)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("SilIris", (0.14, 0.10, 0.06), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("SilLips", (0.44, 0.24, 0.20), roughness=0.54)

    mats = [m_skin, m_hair, m_coat, m_track, m_gold, m_glass, m_shoes, m_eye_w, m_iris, m_pupil, m_lips]
    mesh_obj = new_mesh_obj("SilikonMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False, chest_scale=1.02)
    _build_torso_from_spec(bm, rv, spec, mat_lower=3, mat_belt=4, mat_upper=3)
    # Tailored cream-white blazer/coat open over black designer tracksuit
    _add_conforming_garment(
        bm, rv, spec, mat_idx=2,
        z_levels=[0.89, 0.96, 1.03, 1.11, 1.19, 1.27, 1.345, 1.405, 1.445],
        deg_start=112.0, deg_end=428.0, thickness_out=0.015 * s, segs=18,
    )
    # Tracksuit zip collar + gold chest stripe
    rv["torso"].extend(_bm_add_torus(bm, (0.0, 0.0, 1.452 * s), 0.066 * s, 0.013 * s, major_segs=18, minor_segs=6, mat_idx=3))
    rv["torso"].extend(_bm_add_rod(bm, (0.0, 0.123 * s, 1.24 * s), (0.0, 0.120 * s, 1.43 * s), 0.004 * s, 0.004 * s, segments=6, mat_idx=4))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=7, mat_eye_iris=8, mat_pupil=9, mat_lips=10, scale_z=s)
    # Slicked-back glossy dark hair (flat crown, clean temples)
    _add_short_hair(bm, rv, mat_hair=1, s=s, tuft_scale=0.35)
    # Neat goatee beard on chin
    rv["head_rigid"].extend(_bm_add_sphere(bm, (0.0, 0.072 * s, 1.560 * s), (0.026 * s, 0.022 * s, 0.022 * s), mat_idx=1, u_segs=10, v_segs=6))
    # Dark designer sunglasses + gold bridge
    for sx in (-1.0, 1.0):
        rv["head_rigid"].extend(_bm_add_smooth_box(bm, (sx * 0.034 * s, 0.104 * s, 1.668 * s), (0.044 * s, 0.008 * s, 0.026 * s), mat_idx=5, bevel=0.003 * s, segments=1))
        rv["head_rigid"].extend(_bm_add_rod(bm, (sx * 0.056 * s, 0.102 * s, 1.672 * s), (sx * 0.088 * s, 0.012 * s, 1.672 * s), 0.0018 * s, 0.0018 * s, segments=6, mat_idx=4))
    rv["head_rigid"].extend(_bm_add_rod(bm, (-0.012 * s, 0.106 * s, 1.672 * s), (0.012 * s, 0.106 * s, 1.672 * s), 0.002 * s, 0.002 * s, segments=6, mat_idx=4))

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=0.98)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=3, mat_shoe=6, mat_sole=6, leg_thickness=0.98)
        # Gold tracksuit side piping hugging leg contour from hip to ankle
        sx = -1.0 if side == "L" else 1.0
        lx_hip, lx_knee, lx_ank = sx * (hip_x + 0.080 * s), sx * (hip_x + 0.061 * s), sx * (hip_x + 0.051 * s)
        rv[f"leg_{side}"].extend(_bm_add_rod(bm, (lx_ank, 0.0, 0.12 * s), (lx_knee, 0.0, 0.50 * s), 0.0038 * s, 0.0038 * s, segments=6, mat_idx=4))
        rv[f"leg_{side}"].extend(_bm_add_rod(bm, (lx_knee, 0.0, 0.50 * s), (lx_hip, 0.0, 0.84 * s), 0.0038 * s, 0.0038 * s, segments=6, mat_idx=4))

    # Gold luxury watch on LEFT wrist
    rv["arm_L"].extend(_bm_add_torus(bm, (-0.240 * s, 0.005 * s, 0.902 * s), 0.036 * s, 0.0055 * s, major_segs=16, minor_segs=6, mat_idx=4))
    rv["arm_L"].extend(_bm_add_smooth_box(bm, (-0.275 * s, 0.005 * s, 0.902 * s), (0.008 * s, 0.022 * s, 0.022 * s), mat_idx=4, bevel=0.002 * s, segments=1))

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[Silikon weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "char_silikon.glb")
    return arm_obj, [mesh_obj]


def build_char_khrom(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """2. char_khrom.glb — Roman 'Khrom' Khromov (29, 1.85 m): massive wide fighter, bald, broken nose, black bomber, turtleneck, combat boots, fingerless gloves."""
    s = 1.85 / 1.78
    sh_x, hip_x = 0.232 * s, 0.106 * s
    arm_obj = create_proportioned_rig(height_m=1.85, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("KhromSkin", (0.51, 0.33, 0.24), roughness=0.58)
    m_brow = make_mat("KhromBrow", (0.09, 0.07, 0.055), roughness=0.84)
    m_bomber = make_mat("KhromBomberBlack", (0.045, 0.048, 0.055), roughness=0.46, metallic=0.14)
    m_turtle = make_mat("KhromTurtleneck", (0.03, 0.03, 0.035), roughness=0.82)
    m_pants = make_mat("KhromPants", (0.055, 0.058, 0.064), roughness=0.78)
    m_boots = make_mat("KhromCombatBoots", (0.035, 0.035, 0.038), roughness=0.45)
    m_glove = make_mat("KhromGlove", (0.04, 0.04, 0.045), roughness=0.68)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("KhromIris", (0.14, 0.14, 0.16), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("KhromLips", (0.40, 0.22, 0.19), roughness=0.58)
    m_zip = make_mat("KhromMetal", (0.48, 0.50, 0.54), roughness=0.28, metallic=0.88)

    mats = [m_skin, m_brow, m_bomber, m_turtle, m_pants, m_boots, m_glove, m_eye_w, m_iris, m_pupil, m_lips, m_zip]
    mesh_obj = new_mesh_obj("KhromMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False, chest_scale=1.16, waist_scale=1.08)
    _build_torso_from_spec(bm, rv, spec, mat_lower=4, mat_belt=5, mat_upper=3)
    # Heavy open tactical bomber + metallic zipper teeth + turtleneck collar up neck
    _add_conforming_garment(
        bm, rv, spec, mat_idx=2,
        z_levels=[1.02, 1.11, 1.19, 1.27, 1.345, 1.405, 1.445],
        deg_start=106.0, deg_end=434.0, thickness_out=0.018 * s, segs=18,
    )
    rv["neck"].extend(bm_add_cyl(bm, (0.0, 0.0, 1.472 * s), 0.068 * s, 0.060 * s, 0.056 * s, segments=16, mat_idx=3))
    rv["torso"].extend(_bm_add_smooth_box(bm, (0.0, 0.115 * s, 1.010 * s), (0.052 * s, 0.016 * s, 0.036 * s), mat_idx=11, bevel=0.003 * s, smooth=False))

    # Bald skull, thick jaw, crooked broken nose!
    _add_anatomical_head(
        bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=7, mat_eye_iris=8, mat_pupil=9, mat_lips=10,
        scale_z=s, jaw_scale=1.10, brow_y=0.004, nose_crook_x=0.0045,
    )

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=1.14, mat_glove=6, fingerless=True)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=4, mat_shoe=5, mat_sole=5, leg_thickness=1.08)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[Khrom weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "char_khrom.glb")
    return arm_obj, [mesh_obj]


def _build_shchukin_common(uniform: bool, export: bool) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """Shared upright stern Major Igor Shchukin (1.79 m) for uniform & suit variants."""
    s = 1.79 / 1.78
    sh_x, hip_x = 0.205 * s, 0.098 * s
    arm_obj = create_proportioned_rig(height_m=1.79, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("ShchSkin", (0.53, 0.34, 0.24), roughness=0.58)
    m_hair = make_mat("ShchHairDark", (0.08, 0.075, 0.075), roughness=0.72)
    m_grey = make_mat("ShchTemplesGrey", (0.48, 0.48, 0.50), roughness=0.76)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("ShchIris", (0.16, 0.22, 0.28), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("ShchLips", (0.42, 0.23, 0.19), roughness=0.58)

    if uniform:
        m_outer = make_mat("MvdNavy", (0.035, 0.055, 0.135), roughness=0.66)
        m_shirt = make_mat("MvdShirt", (0.48, 0.54, 0.62), roughness=0.74)
        m_tie = make_mat("MvdTie", (0.03, 0.04, 0.09), roughness=0.55)
        m_pants = make_mat("MvdPants", (0.035, 0.052, 0.125), roughness=0.72)
        m_red = make_mat("MvdRedPiping", (0.58, 0.045, 0.045), roughness=0.55)
        m_gold = make_mat("MvdGold", (0.88, 0.68, 0.18), roughness=0.20, metallic=0.92)
        m_boots = make_mat("MvdBoots", (0.03, 0.03, 0.035), roughness=0.32)
        m_visor = make_mat("MvdVisor", (0.02, 0.02, 0.025), roughness=0.08, metallic=0.18)
        m_silver = make_mat("MvdSilver", (0.72, 0.74, 0.78), roughness=0.22, metallic=0.88)
        mats = [m_skin, m_hair, m_grey, m_outer, m_shirt, m_tie, m_pants, m_red, m_gold, m_boots, m_visor, m_silver, m_eye_w, m_iris, m_pupil, m_lips]
        mesh_obj = new_mesh_obj("ShchukinUniformMesh", mats)
        bm = bmesh.new()
        rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

        spec = TorsoSpec(s, female=False, chest_scale=1.02)
        _build_torso_from_spec(bm, rv, spec, mat_lower=6, mat_belt=9, mat_upper=4)
        # MVD Service Jacket (closed lower front + V-neck collar showing shirt & tie)
        _add_conforming_garment(bm, rv, spec, mat_idx=3, z_levels=[1.00, 1.09, 1.19, 1.27, 1.345], deg_start=0.0, deg_end=360.0, thickness_out=0.013 * s, segs=20)
        _add_conforming_garment(bm, rv, spec, mat_idx=3, z_levels=[1.345, 1.405, 1.445], deg_start=114.0, deg_end=426.0, thickness_out=0.014 * s, segs=18)
        # Tie & brass buttons
        rv["torso"].extend(_bm_add_rod(bm, (0.0, 0.130 * s, 1.438 * s), (0.0, 0.136 * s, 1.320 * s), 0.013 * s, 0.017 * s, segments=6, mat_idx=5))
        for bz in (1.08, 1.16, 1.24, 1.32):
            rv["torso"].extend(_bm_add_sphere(bm, (0.0, 0.136 * s, bz * s), (0.008 * s, 0.006 * s, 0.008 * s), mat_idx=8, u_segs=8, v_segs=6))
        # Major shoulder boards (pogon) with gold star on each shoulder
        for sx in (-1.0, 1.0):
            rv["torso"].extend(_bm_add_smooth_box(bm, (sx * 0.145 * s, 0.0, 1.448 * s), (0.095 * s, 0.044 * s, 0.010 * s), mat_idx=3, rot_euler=(0.0, sx * 0.25, 0.0), bevel=0.002 * s, segments=1))
            rv["torso"].extend(_bm_add_sphere(bm, (sx * 0.145 * s, 0.0, 1.455 * s), (0.010 * s, 0.010 * s, 0.005 * s), mat_idx=8, u_segs=8, v_segs=6))
            leg_k = f"leg_{'L' if sx < 0 else 'R'}"
            lx_hip, lx_knee, lx_ank = sx * (hip_x + 0.080 * s), sx * (hip_x + 0.062 * s), sx * (hip_x + 0.051 * s)
            rv[leg_k].extend(_bm_add_rod(bm, (lx_ank, 0.0, 0.12 * s), (lx_knee, 0.0, 0.50 * s), 0.0038 * s, 0.0038 * s, segments=6, mat_idx=7))
            rv[leg_k].extend(_bm_add_rod(bm, (lx_knee, 0.0, 0.50 * s), (lx_hip, 0.0, 0.84 * s), 0.0038 * s, 0.0038 * s, segments=6, mat_idx=7))

        _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=12, mat_eye_iris=13, mat_pupil=14, mat_lips=15, scale_z=s)
        _add_short_hair(bm, rv, mat_hair=1, s=s, temple_mat=2, tuft_scale=0.55)
        _add_peaked_police_cap(bm, rv, s, mat_crown=3, mat_band=5, mat_piping=7, mat_visor=10, mat_silver=11, mat_gold=8)

        for side in ("L", "R"):
            _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=3, mat_skin=0, arm_thickness=0.99)
            _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=6, mat_shoe=9, mat_sole=9, leg_thickness=0.99)
        fname = "char_shchukin_uniform.glb"
    else:
        m_suit = make_mat("ShchSuitCharcoal", (0.11, 0.12, 0.135), roughness=0.66)
        m_vest = make_mat("ShchWaistcoat", (0.08, 0.09, 0.105), roughness=0.70)
        m_shirt = make_mat("ShchShirtWhite", (0.86, 0.86, 0.88), roughness=0.74)
        m_tie = make_mat("ShchTieSilk", (0.06, 0.02, 0.03), roughness=0.40)
        m_glove = make_mat("ShchLeatherGlove", (0.035, 0.035, 0.04), roughness=0.35)
        m_shoes = make_mat("ShchDressShoes", (0.03, 0.03, 0.035), roughness=0.28)
        mats = [m_skin, m_hair, m_grey, m_suit, m_vest, m_shirt, m_tie, m_glove, m_shoes, m_eye_w, m_iris, m_pupil, m_lips]
        mesh_obj = new_mesh_obj("ShchukinSuitMesh", mats)
        bm = bmesh.new()
        rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

        spec = TorsoSpec(s, female=False, chest_scale=1.02)
        _build_torso_from_spec(bm, rv, spec, mat_lower=3, mat_belt=8, mat_upper=5)
        # Inner waistcoat (3-piece vest) + dark tie + tailored open charcoal suit jacket
        _add_conforming_garment(bm, rv, spec, mat_idx=4, z_levels=[1.01, 1.11, 1.19, 1.27, 1.345], deg_start=30.0, deg_end=150.0, thickness_out=0.007 * s, segs=10)
        _add_conforming_garment(bm, rv, spec, mat_idx=3, z_levels=[0.99, 1.09, 1.19, 1.27, 1.345, 1.405, 1.445], deg_start=114.0, deg_end=426.0, thickness_out=0.015 * s, segs=18)
        rv["torso"].extend(_bm_add_rod(bm, (0.0, 0.130 * s, 1.438 * s), (0.0, 0.136 * s, 1.280 * s), 0.013 * s, 0.016 * s, segments=6, mat_idx=6))

        _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=9, mat_eye_iris=10, mat_pupil=11, mat_lips=12, scale_z=s)
        _add_short_hair(bm, rv, mat_hair=1, s=s, temple_mat=2, tuft_scale=0.55)

        for side in ("L", "R"):
            _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=3, mat_skin=0, arm_thickness=0.99, mat_glove=7, fingerless=False)
            _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=3, mat_shoe=8, mat_sole=8, leg_thickness=0.99)
        fname = "char_shchukin_suit.glb"

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print(f"[{fname} weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], fname)
    return arm_obj, [mesh_obj]


def build_char_shchukin_uniform(export: bool = True):
    return _build_shchukin_common(uniform=True, export=export)


def build_char_shchukin_suit(export: bool = True):
    return _build_shchukin_common(uniform=False, export=export)


# ---------------------------------------------------------------------------
# B. CROWD & ENEMY ARCHETYPES
# ---------------------------------------------------------------------------

def build_npc_dps(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """4. npc_dps.glb — DPS Traffic Inspector (1.78 m): navy uniform, neon-lime reflective vest, peaked cap."""
    s = 1.0
    sh_x, hip_x = 0.205, 0.098
    arm_obj = create_proportioned_rig(height_m=1.78, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("DpsSkin", (0.52, 0.34, 0.24), roughness=0.60)
    m_hair = make_mat("DpsHair", (0.12, 0.09, 0.06), roughness=0.82)
    m_navy = make_mat("DpsNavy", (0.04, 0.065, 0.16), roughness=0.70)
    m_lime = make_mat("DpsVestLime", (0.36, 0.86, 0.06), roughness=0.45, emission=(0.12, 0.30, 0.02), emission_strength=0.18)
    m_refl = make_mat("DpsReflective", (0.82, 0.86, 0.90), roughness=0.18, metallic=0.65)
    m_red = make_mat("DpsRedPiping", (0.62, 0.05, 0.05), roughness=0.55)
    m_visor = make_mat("DpsVisor", (0.02, 0.02, 0.025), roughness=0.08, metallic=0.18)
    m_gold = make_mat("DpsGold", (0.88, 0.68, 0.18), roughness=0.20, metallic=0.90)
    m_boots = make_mat("DpsBoots", (0.04, 0.04, 0.045), roughness=0.42)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("DpsIris", (0.18, 0.14, 0.10), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("DpsLips", (0.42, 0.23, 0.19), roughness=0.58)

    mats = [m_skin, m_hair, m_navy, m_lime, m_refl, m_red, m_visor, m_gold, m_boots, m_eye_w, m_iris, m_pupil, m_lips]
    mesh_obj = new_mesh_obj("NpcDpsMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False)
    _build_torso_from_spec(bm, rv, spec, mat_lower=2, mat_belt=8, mat_upper=2)
    # High-vis lime vest + horizontal silver retroreflective strips
    _add_conforming_garment(bm, rv, spec, mat_idx=3, z_levels=[1.01, 1.11, 1.19, 1.27, 1.345, 1.405, 1.435], deg_start=0.0, deg_end=360.0, thickness_out=0.014, segs=20)
    _add_conforming_garment(bm, rv, spec, mat_idx=4, z_levels=[1.06, 1.10], deg_start=0.0, deg_end=360.0, thickness_out=0.017, thickness_in=0.013, segs=20)
    _add_conforming_garment(bm, rv, spec, mat_idx=4, z_levels=[1.22, 1.26], deg_start=0.0, deg_end=360.0, thickness_out=0.017, thickness_in=0.013, segs=20)

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=9, mat_eye_iris=10, mat_pupil=11, mat_lips=12, scale_z=s)
    _add_short_hair(bm, rv, mat_hair=1, s=s, tuft_scale=0.45)
    _add_peaked_police_cap(bm, rv, s, mat_crown=2, mat_band=8, mat_piping=5, mat_visor=6, mat_silver=4, mat_gold=7)

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=2, mat_shoe=8, mat_sole=8)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[NpcDps weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "npc_dps.glb")
    return arm_obj, [mesh_obj]


def build_npc_omon(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """5. npc_omon.glb — OMON tactical officer (1.82 m): urban camo, plate carrier + pouches, balaclava, visor helmet, knee pads."""
    s = 1.82 / 1.78
    sh_x, hip_x = 0.220 * s, 0.102 * s
    arm_obj = create_proportioned_rig(height_m=1.82, shoulder_x=sh_x, hip_x=hip_x)

    camo_img = _make_urban_camo_image()
    m_skin = make_mat("OmonSkin", (0.50, 0.32, 0.22), roughness=0.58)
    m_camo = make_textured_mat("OmonCamo", camo_img, roughness=0.80)
    m_armor = make_mat("OmonPlateCarrier", (0.04, 0.045, 0.055), roughness=0.68)
    m_balaclava = make_mat("OmonBalaclava", (0.03, 0.032, 0.038), roughness=0.86)
    m_helmet = make_mat("OmonHelmet", (0.055, 0.065, 0.06), roughness=0.40, metallic=0.14)
    m_visor = make_mat("OmonPolyVisor", (0.24, 0.40, 0.54), roughness=0.08, metallic=0.15, alpha=0.46)
    m_boots = make_mat("OmonBoots", (0.035, 0.035, 0.04), roughness=0.48)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("OmonIris", (0.16, 0.20, 0.24), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)

    mats = [m_skin, m_camo, m_armor, m_balaclava, m_helmet, m_visor, m_boots, m_eye_w, m_iris, m_pupil]
    mesh_obj = new_mesh_obj("NpcOmonMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False, chest_scale=1.08)
    _build_torso_from_spec(bm, rv, spec, mat_lower=1, mat_belt=2, mat_upper=1)
    # Heavy tactical plate carrier vest + front magazine pouches
    _add_conforming_garment(bm, rv, spec, mat_idx=2, z_levels=[1.02, 1.11, 1.19, 1.27, 1.345, 1.405], deg_start=0.0, deg_end=360.0, thickness_out=0.022 * s, segs=20)
    for px in (-0.075, 0.0, 0.075):
        rv["torso"].extend(_bm_add_smooth_box(bm, (px * s, 0.145 * s, 1.145 * s), (0.056 * s, 0.034 * s, 0.112 * s), mat_idx=2, bevel=0.005 * s, segments=1))
    rv["torso"].extend(_bm_add_smooth_box(bm, (0.0, 0.146 * s, 1.285 * s), (0.140 * s, 0.026 * s, 0.070 * s), mat_idx=2, bevel=0.005 * s, segments=1))

    # Balaclava covering head & neck except eye opening
    _add_anatomical_head(
        bm, rv, mat_skin=0, mat_hair=3, mat_eye_white=7, mat_eye_iris=8, mat_pupil=9, mat_lips=3,
        scale_z=s, mat_neck_skin=3, mat_face_mask=3,
    )
    # Ballistic helmet shell hugging skull + single smooth curved polycarbonate face visor
    helm_rings = [
        (0.0, -0.008 * s, 1.682 * s, 0.104 * s, 0.114 * s, 4),
        (0.0, -0.006 * s, 1.720 * s, 0.112 * s, 0.124 * s, 4),
        (0.0, -0.006 * s, 1.758 * s, 0.102 * s, 0.112 * s, 4),
        (0.0, -0.006 * s, 1.790 * s, 0.068 * s, 0.076 * s, 4),
        (0.0, -0.006 * s, 1.802 * s, 0.025 * s, 0.028 * s, 4),
    ]
    rv["head_rigid"].extend(_bm_add_loft(bm, helm_rings, segs=20, cap_bottom=True, cap_top=True, smooth=True))
    rv["head_rigid"].extend(_bm_add_smooth_box(bm, (0.0, -0.088 * s, 1.652 * s), (0.194 * s, 0.056 * s, 0.078 * s), mat_idx=4, bevel=0.014 * s, rot_euler=(0.14, 0.0, 0.0)))
    # Smooth curved polycarbonate face visor shield (+Y)
    v_u = 11
    vt0, vt1, vb0, vb1 = [], [], [], []
    for u in range(v_u):
        t = -1.0 + 2.0 * (u / (v_u - 1))
        ang = t * math.radians(46.0)
        ro, ri = 0.118 * s, 0.112 * s
        xo, yo = math.sin(ang) * ro, math.cos(ang) * ro
        xi, yi = math.sin(ang) * ri, math.cos(ang) * ri
        vt0.append(bm.verts.new((xo, yo, 1.712 * s)))
        vt1.append(bm.verts.new((xi, yi, 1.712 * s)))
        vb0.append(bm.verts.new((xo * 1.03, yo * 1.03, 1.615 * s)))
        vb1.append(bm.verts.new((xi * 1.03, yi * 1.03, 1.615 * s)))
        rv["head_rigid"].extend((vt0[-1], vt1[-1], vb0[-1], vb1[-1]))
    for u in range(v_u - 1):
        for q in (
            (vb0[u], vb0[u + 1], vt0[u + 1], vt0[u]),
            (vt1[u], vt1[u + 1], vb1[u + 1], vb1[u]),
            (vt0[u], vt0[u + 1], vt1[u + 1], vt1[u]),
            (vb1[u], vb1[u + 1], vb0[u + 1], vb0[u]),
        ):
            f = bm.faces.new(q)
            f.material_index = 5
            f.smooth = True
    for eq in ((vt0[0], vt1[0], vb1[0], vb0[0]), (vb0[-1], vb1[-1], vt1[-1], vt0[-1])):
        f = bm.faces.new(eq)
        f.material_index = 5
        f.smooth = True

    for side, sx in (("L", -1.0), ("R", 1.0)):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=1, mat_skin=0, arm_thickness=1.06, mat_glove=2, fingerless=False)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=1, mat_shoe=6, mat_sole=6, leg_thickness=1.05)
        # Tactical knee pads at Z = 0.49 * s
        rv[f"leg_{side}"].extend(_bm_add_smooth_box(bm, (sx * hip_x, 0.066 * s, 0.490 * s), (0.098 * s, 0.036 * s, 0.110 * s), mat_idx=2, bevel=0.010 * s, segments=2))

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[NpcOmon weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "npc_omon.glb")
    return arm_obj, [mesh_obj]


def build_npc_bandit(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """6. npc_bandit.glb — Silikon syndicate fighter (1.78 m): black leather jacket over dark hoodie, face buff gaiter, dark track pants."""
    s = 1.0
    sh_x, hip_x = 0.205, 0.098
    arm_obj = create_proportioned_rig(height_m=1.78, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("BanSkin", (0.52, 0.34, 0.24), roughness=0.60)
    m_hair = make_mat("BanHair", (0.06, 0.05, 0.04), roughness=0.82)
    m_leather = make_mat("BanLeather", (0.035, 0.035, 0.042), roughness=0.34, metallic=0.12)
    m_hoodie = make_mat("BanHoodie", (0.08, 0.085, 0.095), roughness=0.84)
    m_buff = make_mat("BanFaceBuff", (0.04, 0.04, 0.048), roughness=0.88)
    m_stripe = make_mat("BanStripe", (0.72, 0.72, 0.75), roughness=0.65)
    m_shoes = make_mat("BanSneakers", (0.05, 0.05, 0.055), roughness=0.52)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("BanIris", (0.14, 0.10, 0.07), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("BanLips", (0.42, 0.23, 0.19), roughness=0.58)

    mats = [m_skin, m_hair, m_leather, m_hoodie, m_buff, m_stripe, m_shoes, m_eye_w, m_iris, m_pupil, m_lips]
    mesh_obj = new_mesh_obj("NpcBanditMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False, chest_scale=1.02)
    _build_torso_from_spec(bm, rv, spec, mat_lower=3, mat_belt=4, mat_upper=3)
    _add_conforming_garment(bm, rv, spec, mat_idx=2, z_levels=[1.01, 1.09, 1.19, 1.27, 1.345, 1.405, 1.445], deg_start=112.0, deg_end=428.0, thickness_out=0.015, segs=18)

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=7, mat_eye_iris=8, mat_pupil=9, mat_lips=10, scale_z=s, mat_neck_skin=4)
    _add_short_hair(bm, rv, mat_hair=1, s=s, tuft_scale=0.6)
    # Face gaiter buff covering lower face up to nose bridge + pulled-up hood shell
    buff_rings = [
        (0.0, 0.008, 1.540, 0.068, 0.072, 4),
        (0.0, 0.012, 1.592, 0.078, 0.088, 4),
        (0.0, 0.012, 1.644, 0.089, 0.104, 4),
    ]
    rv["head_rigid"].extend(_bm_add_loft(bm, buff_rings, segs=18, cap_bottom=True, cap_top=True, smooth=True))
    # Hood framing skull/back
    hood_rings = [
        (0.0, -0.025, 1.455, 0.108, 0.102, 3),
        (0.0, -0.022, 1.600, 0.110, 0.114, 3),
        (0.0, -0.018, 1.715, 0.114, 0.122, 3),
        (0.0, -0.014, 1.792, 0.095, 0.106, 3),
        (0.0, -0.012, 1.812, 0.048, 0.056, 3),
    ]
    def _hood_open(r_idx, theta, rx, ry):
        c, sn = math.cos(theta), math.sin(theta)
        dx, dy = c * rx, sn * ry
        if r_idx >= 1 and sn > 0.15:
            dy = 0.15 * ry
            dx *= 0.96
        return dx, dy, 0.0
    rv["head_rigid"].extend(_bm_add_loft(bm, hood_rings, segs=18, cap_bottom=True, cap_top=True, shape_fn=_hood_open, smooth=True))

    for side, sx in (("L", -1.0), ("R", 1.0)):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=3, mat_shoe=6, mat_sole=5, sneaker_style=True)
        lx_hip, lx_knee, lx_ank = sx * (hip_x + 0.078), sx * (hip_x + 0.060), sx * (hip_x + 0.050)
        rv[f"leg_{side}"].extend(_bm_add_rod(bm, (lx_ank, 0.0, 0.12), (lx_knee, 0.0, 0.50), 0.0038, 0.0038, segments=6, mat_idx=5))
        rv[f"leg_{side}"].extend(_bm_add_rod(bm, (lx_knee, 0.0, 0.50), (lx_hip, 0.0, 0.84), 0.0038, 0.0038, segments=6, mat_idx=5))

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[NpcBandit weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "npc_bandit.glb")
    return arm_obj, [mesh_obj]


def build_npc_guard(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """7. npc_guard.glb — Galaktika/club security guard (1.81 m): sharp black suit, dark shirt, coiled security earpiece."""
    s = 1.81 / 1.78
    sh_x, hip_x = 0.214 * s, 0.100 * s
    arm_obj = create_proportioned_rig(height_m=1.81, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("GuardSkin", (0.53, 0.34, 0.24), roughness=0.58)
    m_hair = make_mat("GuardHair", (0.05, 0.045, 0.04), roughness=0.80)
    m_suit = make_mat("GuardSuitBlack", (0.03, 0.032, 0.038), roughness=0.62)
    m_shirt = make_mat("GuardShirt", (0.14, 0.15, 0.18), roughness=0.76)
    m_earpiece = make_mat("GuardEarpiece", (0.78, 0.80, 0.84), roughness=0.20, metallic=0.50)
    m_badge = make_mat("GuardBadge", (0.76, 0.78, 0.82), roughness=0.22, metallic=0.90)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("GuardIris", (0.15, 0.12, 0.08), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("GuardLips", (0.42, 0.23, 0.19), roughness=0.58)

    mats = [m_skin, m_hair, m_suit, m_shirt, m_earpiece, m_badge, m_eye_w, m_iris, m_pupil, m_lips]
    mesh_obj = new_mesh_obj("NpcGuardMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False, chest_scale=1.06)
    _build_torso_from_spec(bm, rv, spec, mat_lower=2, mat_belt=2, mat_upper=3)
    _add_conforming_garment(bm, rv, spec, mat_idx=2, z_levels=[1.00, 1.09, 1.19, 1.27, 1.345, 1.405, 1.445], deg_start=114.0, deg_end=426.0, thickness_out=0.015 * s, segs=18)
    rv["torso"].extend(_bm_add_smooth_box(bm, (-0.085 * s, 0.130 * s, 1.310 * s), (0.036 * s, 0.008 * s, 0.020 * s), mat_idx=5, bevel=0.002 * s, segments=1))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=6, mat_eye_iris=7, mat_pupil=8, mat_lips=9, scale_z=s)
    _add_short_hair(bm, rv, mat_hair=1, s=s, tuft_scale=0.30)
    # Coiled security earpiece in right ear + wire running down to collar
    rv["head_rigid"].extend(_bm_add_sphere(bm, (0.095 * s, 0.002 * s, 1.652 * s), (0.008 * s, 0.008 * s, 0.012 * s), mat_idx=4, u_segs=8, v_segs=6))
    rv["neck"].extend(_bm_add_rod(bm, (0.090 * s, -0.004 * s, 1.640 * s), (0.068 * s, -0.016 * s, 1.460 * s), 0.0022 * s, 0.0022 * s, segments=6, mat_idx=4))

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=1.05)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=2, mat_shoe=2, mat_sole=2, leg_thickness=1.02)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[NpcGuard weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "npc_guard.glb")
    return arm_obj, [mesh_obj]


def build_npc_cashier(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """8. npc_cashier.glb — Cashier / medic (1.70 m): crisp white medical/shop coat over teal scrubs + name badge."""
    s = 1.70 / 1.78
    sh_x, hip_x = 0.184 * s, 0.092 * s
    arm_obj = create_proportioned_rig(height_m=1.70, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("CashSkin", (0.56, 0.37, 0.27), roughness=0.58)
    m_hair = make_mat("CashHair", (0.16, 0.09, 0.05), roughness=0.78)
    m_coat = make_mat("CashWhiteCoat", (0.88, 0.89, 0.91), roughness=0.72)
    m_scrub = make_mat("CashTealScrub", (0.06, 0.36, 0.42), roughness=0.78)
    m_pants = make_mat("CashPants", (0.06, 0.12, 0.18), roughness=0.80)
    m_shoes = make_mat("CashShoes", (0.80, 0.80, 0.82), roughness=0.55)
    m_badge = make_mat("CashBadge", (0.12, 0.48, 0.85), roughness=0.35)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("CashIris", (0.16, 0.12, 0.08), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("CashLips", (0.48, 0.20, 0.22), roughness=0.50)

    mats = [m_skin, m_hair, m_coat, m_scrub, m_pants, m_shoes, m_badge, m_eye_w, m_iris, m_pupil, m_lips]
    mesh_obj = new_mesh_obj("NpcCashierMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=True, chest_scale=0.98, waist_scale=0.96)
    _build_torso_from_spec(bm, rv, spec, mat_lower=4, mat_belt=4, mat_upper=3)
    _add_conforming_garment(bm, rv, spec, mat_idx=2, z_levels=[0.88, 0.96, 1.03, 1.11, 1.19, 1.27, 1.345, 1.405, 1.445], deg_start=114.0, deg_end=426.0, thickness_out=0.015 * s, segs=18)
    rv["torso"].extend(_bm_add_smooth_box(bm, (-0.086 * s, 0.132 * s, 1.290 * s), (0.044 * s, 0.008 * s, 0.026 * s), mat_idx=6, bevel=0.002 * s, segments=1))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=7, mat_eye_iris=8, mat_pupil=9, mat_lips=10, scale_z=s, female=True)
    _add_short_hair(bm, rv, mat_hair=1, s=s, tuft_scale=0.80)
    rv["head_rigid"].extend(_bm_add_sphere(bm, (0.0, -0.095 * s, 1.665 * s), (0.048 * s, 0.045 * s, 0.048 * s), mat_idx=1, u_segs=10, v_segs=8))

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=0.86)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=4, mat_shoe=5, mat_sole=5, leg_thickness=0.90, sneaker_style=True)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[NpcCashier weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "npc_cashier.glb")
    return arm_obj, [mesh_obj]


def build_npc_civilian_m(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """9. npc_civilian_m.glb — Summer Barnaul pedestrian male (1.77 m): olive polo tee, khaki shorts, sneakers."""
    s = 1.77 / 1.78
    sh_x, hip_x = 0.200 * s, 0.097 * s
    arm_obj = create_proportioned_rig(height_m=1.77, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("CivMSkin", (0.53, 0.34, 0.23), roughness=0.58)
    m_hair = make_mat("CivMHair", (0.14, 0.09, 0.05), roughness=0.82)
    m_tee = make_mat("CivMTeeOlive", (0.16, 0.28, 0.16), roughness=0.78)
    m_shorts = make_mat("CivMKakhiShorts", (0.42, 0.34, 0.22), roughness=0.82)
    m_sneak = make_mat("CivMSneakers", (0.14, 0.16, 0.24), roughness=0.56)
    m_sole = make_mat("CivMSole", (0.84, 0.84, 0.84), roughness=0.68)
    m_eye_w = make_mat("EyeWhite", (0.86, 0.86, 0.84), roughness=0.22)
    m_iris = make_mat("CivMIris", (0.16, 0.22, 0.14), roughness=0.14)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("CivMLips", (0.42, 0.23, 0.19), roughness=0.58)

    mats = [m_skin, m_hair, m_tee, m_shorts, m_sneak, m_sole, m_eye_w, m_iris, m_pupil, m_lips]
    mesh_obj = new_mesh_obj("NpcCivilianMMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=False, chest_scale=0.98)
    _build_torso_from_spec(bm, rv, spec, mat_lower=3, mat_belt=3, mat_upper=2)
    rv["torso"].extend(_bm_add_torus(bm, (0.0, 0.0, 1.452 * s), 0.066 * s, 0.011 * s, major_segs=18, minor_segs=6, mat_idx=2))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=6, mat_eye_iris=7, mat_pupil=8, mat_lips=9, scale_z=s)
    _add_short_hair(bm, rv, mat_hair=1, s=s, tuft_scale=0.85)

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=0.96, sleeve_end_z=1.24)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=3, mat_shoe=4, mat_sole=5, leg_thickness=0.96, sneaker_style=True, mat_skin=0, shorts_hem_z=0.56)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[NpcCivM weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "npc_civilian_m.glb")
    return arm_obj, [mesh_obj]


def build_npc_civilian_f(export: bool = True) -> Tuple[bpy.types.Object, List[bpy.types.Object]]:
    """10. npc_civilian_f.glb — Summer Barnaul pedestrian female (1.67 m): female silhouette, coral summer top, blue jeans, white sneakers, bob hair."""
    s = 1.67 / 1.78
    sh_x, hip_x = 0.172 * s, 0.089 * s
    arm_obj = create_proportioned_rig(height_m=1.67, shoulder_x=sh_x, hip_x=hip_x)

    m_skin = make_mat("CivFSkin", (0.58, 0.38, 0.28), roughness=0.56)
    m_hair = make_mat("CivFHairBlonde", (0.48, 0.34, 0.14), roughness=0.72)
    m_top = make_mat("CivFTopCoral", (0.76, 0.18, 0.16), roughness=0.74)
    m_jeans = make_mat("CivFJeans", (0.10, 0.18, 0.34), roughness=0.80)
    m_sneak = make_mat("CivFSneakers", (0.88, 0.88, 0.90), roughness=0.52)
    m_sole = make_mat("CivFSole", (0.78, 0.78, 0.80), roughness=0.68)
    m_eye_w = make_mat("EyeWhite", (0.88, 0.88, 0.86), roughness=0.20)
    m_iris = make_mat("CivFIris", (0.16, 0.28, 0.42), roughness=0.12)
    m_pupil = make_mat("EyePupil", (0.02, 0.02, 0.025), roughness=0.10)
    m_lips = make_mat("CivFLips", (0.56, 0.18, 0.20), roughness=0.44)

    mats = [m_skin, m_hair, m_top, m_jeans, m_sneak, m_sole, m_eye_w, m_iris, m_pupil, m_lips]
    mesh_obj = new_mesh_obj("NpcCivilianFMesh", mats)
    bm = bmesh.new()
    rv = {"torso": [], "head_rigid": [], "neck": [], "arm_L": [], "arm_R": [], "leg_L": [], "leg_R": []}

    spec = TorsoSpec(s, female=True, chest_scale=0.96, waist_scale=0.92)
    _build_torso_from_spec(bm, rv, spec, mat_lower=3, mat_belt=3, mat_upper=2)
    rv["torso"].extend(_bm_add_torus(bm, (0.0, 0.0, 1.448 * s), 0.062 * s, 0.009 * s, major_segs=18, minor_segs=6, mat_idx=2))

    _add_anatomical_head(bm, rv, mat_skin=0, mat_hair=1, mat_eye_white=6, mat_eye_iris=7, mat_pupil=8, mat_lips=9, scale_z=s, female=True)
    _add_short_hair(bm, rv, mat_hair=1, s=s, tuft_scale=0.70)
    # Shoulder-length wavy bob locks around sides & back
    for sx in (-1.0, 1.0):
        rv["head_rigid"].extend(_bm_add_rod(bm, (sx * 0.072 * s, 0.015 * s, 1.725 * s), (sx * 0.088 * s, 0.008 * s, 1.545 * s), 0.024 * s, 0.020 * s, segments=8, mat_idx=1))
    rv["head_rigid"].extend(_bm_add_sphere(bm, (0.0, -0.076 * s, 1.630 * s), (0.088 * s, 0.048 * s, 0.092 * s), mat_idx=1, u_segs=12, v_segs=8))

    for side in ("L", "R"):
        _add_arm_and_sculpted_hand(bm, rv, side, s, sh_x, mat_sleeve=2, mat_skin=0, arm_thickness=0.80, sleeve_end_z=1.26)
        _add_leg_and_shoe(bm, rv, side, s, hip_x, mat_pants=3, mat_shoe=4, mat_sole=5, leg_thickness=0.88, sneaker_style=True)

    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vert_region = {v.index: (rn, v.co.copy()) for rn, vl in rv.items() for v in vl if v.is_valid}
    _finalize_char_bmesh(mesh_obj, bm)
    stats = assign_dynamic_character_weights(mesh_obj, arm_obj, vert_region)
    bind_mesh_to_rig(mesh_obj, arm_obj)
    print("[NpcCivF weights]", stats)
    if export:
        _export_character_glb(arm_obj, [mesh_obj], "npc_civilian_f.glb")
    return arm_obj, [mesh_obj]


CAST_BUILDERS = [
    ("char_silikon.glb", build_char_silikon, -3.00),
    ("char_khrom.glb", build_char_khrom, -2.38),
    ("char_shchukin_uniform.glb", build_char_shchukin_uniform, -1.78),
    ("char_shchukin_suit.glb", build_char_shchukin_suit, -1.18),
    ("npc_dps.glb", build_npc_dps, -0.58),
    ("npc_omon.glb", build_npc_omon, 0.02),
    ("npc_bandit.glb", build_npc_bandit, 0.62),
    ("npc_guard.glb", build_npc_guard, 1.22),
    ("npc_cashier.glb", build_npc_cashier, 1.82),
    ("npc_civilian_m.glb", build_npc_civilian_m, 2.42),
    ("npc_civilian_f.glb", build_npc_civilian_f, 3.00),
]


def build_all_cast(arrange_lineup: bool = True) -> None:
    """Build and export all 11 antagonist & NPC GLBs, then arrange a lineup."""
    for _fname, builder, _x in CAST_BUILDERS:
        clear_scene()
        setup_scene_units(fps=30)
        builder(export=True)

    if arrange_lineup:
        clear_scene()
        setup_scene_units(fps=30)
        for fname, builder, x_pos in CAST_BUILDERS:
            arm_obj, _meshes = builder(export=False)
            arm_obj.name = f"Rig_{fname[:-4]}"
            arm_obj.location = Vector((x_pos, 0.0, 0.0))
        print("[CAST LINEUP] All 11 Step-3 characters arranged side-by-side.")
