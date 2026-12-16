"""High-detail stylized Blender 5.3 models for hats, pickups, city/park props,
Ob River bridge span, and Nagorny Park landscaped hillside terrace.

Coordinate convention: Blender +X=Right, +Y=Forward (-Z in Godot), +Z=Up (+Y in Godot).
"""
import math

import bmesh
from mathutils import Vector

from blender_common import (
    bm_add_beveled_box,
    bm_add_box,
    bm_add_cyl,
    bm_add_taper_box,
    clear_scene,
    export_glb,
    finalize_bmesh,
    make_mat,
    new_mesh_obj,
)


def _add_icosphere_clump(
    bm: bmesh.types.BMesh,
    center,
    scale_xyz,
    radius: float,
    subdivisions: int,
    mat_idx: int,
    noise_amp: float = 0.14,
    seed: float = 0.0,
) -> None:
    """Create an organic faceted foliage clump from a subdivided icosphere."""
    res = bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=radius)
    verts = res["verts"]
    vset = set(verts)
    sx, sy, sz = scale_xyz
    cx, cy, cz = center
    for v in verts:
        p = v.co
        n = (
            math.sin(p.x * 4.3 + seed)
            * math.cos(p.y * 3.7 - seed * 0.7)
            + 0.5 * math.sin((p.z + p.x) * 6.1 + seed * 1.3)
        )
        factor = 1.0 + noise_amp * n
        v.co = Vector((cx + p.x * sx * factor, cy + p.y * sy * factor, cz + p.z * sz * factor))
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx


def _add_terrace_ring(
    bm: bmesh.types.BMesh,
    z0: float,
    z1: float,
    rx0: float,
    ry0: float,
    rx1: float,
    ry1: float,
    y_shift_top: float,
    segments: int,
    mat_idx: int,
    stair_half_w: float = 5.4,
    stair_y_start: float = 15.0,
) -> None:
    """Build a sculpted multi-sided tapered hill tier, depressed cleanly under the front stair corridor."""
    bot_vs = []
    top_vs = []
    for i in range(segments):
        ang = (2.0 * math.pi * i) / segments
        ca, sa = math.cos(ang), math.sin(ang)
        wobble = 1.0 + 0.035 * math.sin(ang * 3.0 + 0.5) + 0.02 * math.cos(ang * 5.0)
        bx = ca * rx0 * wobble
        by = sa * ry0 * wobble
        tx = ca * rx1 * (1.0 + 0.015 * math.sin(ang * 3.0))
        ty = sa * ry1 * (1.0 + 0.015 * math.sin(ang * 3.0)) + y_shift_top

        bz = z0
        tz = z1
        if by > stair_y_start and abs(bx) < stair_half_w:
            bz = min(bz, 0.0)
        if ty > stair_y_start and abs(tx) < stair_half_w:
            tz = max(0.0, min(tz, (44.0 - ty) * (21.5 / 28.0) - 1.2))
            if ty > 43.0:
                tz = 0.0

        bot_vs.append(bm.verts.new((bx, by, bz)))
        top_vs.append(bm.verts.new((tx, ty, tz)))

    for i in range(segments):
        j = (i + 1) % segments
        f = bm.faces.new((bot_vs[i], bot_vs[j], top_vs[j], top_vs[i]))
        f.material_index = mat_idx

    f_top = bm.faces.new(top_vs)
    f_top.material_index = mat_idx


# ---------------------------------------------------------------------------
# 1. HATS (Origin at head attachment base Z=0.0, +Y Forward = -Z in Godot)
# ---------------------------------------------------------------------------

def build_hats() -> None:
    # 1) hat_cap.glb: Police peaked uniform cap
    clear_scene()
    m_navy = make_mat("CapNavy", (0.08, 0.14, 0.30), roughness=0.76)
    m_band = make_mat("CapBand", (0.06, 0.08, 0.15), roughness=0.68)
    m_red = make_mat("CapPiping", (0.76, 0.14, 0.14), roughness=0.55)
    m_visor = make_mat("CapVisor", (0.03, 0.03, 0.04), roughness=0.08, metallic=0.18)
    m_silver = make_mat("CapCord", (0.78, 0.80, 0.85), roughness=0.22, metallic=0.88)
    m_gold = make_mat("CapBadge", (0.94, 0.74, 0.16), roughness=0.20, metallic=0.90)
    obj = new_mesh_obj("HatCap", [m_navy, m_band, m_red, m_visor, m_silver, m_gold])
    bm = bmesh.new()

    bm_add_cyl(bm, (0.0, 0.0, 0.022), 0.116, 0.114, 0.048, segments=20, mat_idx=1)
    bm_add_cyl(bm, (0.0, 0.0, 0.047), 0.117, 0.117, 0.008, segments=20, mat_idx=2)
    bm_add_cyl(bm, (0.0, 0.008, 0.114), 0.148, 0.144, 0.010, segments=20, mat_idx=2)
    bm_add_cyl(bm, (0.0, 0.006, 0.082), 0.114, 0.146, 0.068, segments=20, mat_idx=0, rot_euler=(-0.06, 0.0, 0.0))
    bm_add_cyl(bm, (0.0, 0.008, 0.120), 0.144, 0.115, 0.014, segments=20, mat_idx=0, rot_euler=(-0.06, 0.0, 0.0))

    # Lacquer visor peak extending +Y (curved multi-segment arch)
    for ang_deg in (-38.0, -19.0, 0.0, 19.0, 38.0):
        a = math.radians(ang_deg)
        vx = math.sin(a) * 0.125
        vy = math.cos(a) * 0.132 + 0.012
        bm_add_beveled_box(
            bm,
            (vx, vy, -0.006),
            (0.056, 0.072, 0.011),
            bevel=0.003,
            mat_idx=3,
            rot_euler=(0.24, 0.0, -a),
        )
    bm_add_beveled_box(bm, (0.0, 0.156, -0.012), (0.132, 0.052, 0.010), bevel=0.004, mat_idx=3, rot_euler=(0.26, 0.0, 0.0))

    # Silver braided cord across front + side buttons
    for ang_deg in (-42.0, -21.0, 0.0, 21.0, 42.0):
        a = math.radians(ang_deg)
        bm_add_cyl(
            bm,
            (math.sin(a) * 0.117, math.cos(a) * 0.118, 0.016),
            0.007,
            0.007,
            0.048,
            segments=8,
            mat_idx=4,
            rot_euler=(0.0, math.pi * 0.5, -a),
        )
    for sx in (-0.116, 0.116):
        bm_add_cyl(bm, (sx, 0.025, 0.018), 0.011, 0.011, 0.008, segments=10, mat_idx=5, rot_euler=(0.0, math.pi * 0.5, 0.0))

    # Gold cockade badge + red center emblem on front crown
    bm_add_cyl(bm, (0.0, 0.129, 0.074), 0.022, 0.018, 0.012, segments=14, mat_idx=5, rot_euler=(math.pi * 0.5 - 0.12, 0.0, 0.0))
    bm_add_cyl(bm, (0.0, 0.135, 0.074), 0.010, 0.009, 0.008, segments=10, mat_idx=2, rot_euler=(math.pi * 0.5 - 0.12, 0.0, 0.0))

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("hat_cap.glb")

    # 2) hat_ushanka.glb: Classic Russian fur ushanka
    clear_scene()
    m_crown = make_mat("UshankaCloth", (0.16, 0.15, 0.14), roughness=0.84)
    m_fur = make_mat("UshankaFur", (0.34, 0.29, 0.24), roughness=0.95)
    m_fur_dark = make_mat("UshankaFurShadow", (0.24, 0.20, 0.16), roughness=0.96)
    m_cord = make_mat("UshankaTie", (0.12, 0.11, 0.10), roughness=0.85)
    obj = new_mesh_obj("HatUshanka", [m_crown, m_fur, m_fur_dark, m_cord])
    bm = bmesh.new()

    bm_add_beveled_box(bm, (0.0, 0.0, 0.062), (0.226, 0.236, 0.115), bevel=0.036, mat_idx=0, segments=2)
    bm_add_beveled_box(bm, (0.0, 0.0, 0.112), (0.175, 0.185, 0.028), bevel=0.010, mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 0.125), (0.014, 0.18, 0.008), mat_idx=3)
    bm_add_box(bm, (0.0, 0.0, 0.125), (0.17, 0.014, 0.008), mat_idx=3)

    # Thick plush front fur visor (+Y)
    bm_add_beveled_box(bm, (0.0, 0.116, 0.048), (0.236, 0.064, 0.104), bevel=0.024, mat_idx=1, rot_euler=(-0.10, 0.0, 0.0), segments=2)
    bm_add_beveled_box(bm, (0.0, 0.132, 0.046), (0.195, 0.036, 0.082), bevel=0.015, mat_idx=2, rot_euler=(-0.10, 0.0, 0.0))

    # Back fur neck cuff (-Y)
    bm_add_beveled_box(bm, (0.0, -0.116, 0.034), (0.232, 0.056, 0.098), bevel=0.020, mat_idx=1, rot_euler=(0.12, 0.0, 0.0), segments=2)

    # Plush ear flaps hanging cleanly along sides (x = +-0.125, down to z = -0.088)
    for sx in (-1.0, 1.0):
        bm_add_beveled_box(bm, (sx * 0.125, -0.004, 0.012), (0.046, 0.136, 0.118), bevel=0.018, mat_idx=1, rot_euler=(0.0, sx * 0.08, 0.0), segments=2)
        bm_add_beveled_box(bm, (sx * 0.128, -0.006, -0.054), (0.038, 0.096, 0.072), bevel=0.014, mat_idx=2, rot_euler=(0.0, sx * 0.12, 0.0))
        bm_add_cyl(bm, (sx * 0.126, 0.008, -0.095), 0.006, 0.004, 0.034, segments=6, mat_idx=3)

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("hat_ushanka.glb")

    # 3) hat_helmet.glb: OMON ballistic tactical helmet with polycarbonate face visor
    clear_scene()
    m_shell = make_mat("KevlarShell", (0.11, 0.13, 0.12), roughness=0.42, metallic=0.14)
    m_trim = make_mat("HelmetTrim", (0.05, 0.05, 0.06), roughness=0.62, metallic=0.22)
    m_visor = make_mat("PolyVisor", (0.28, 0.44, 0.58), roughness=0.08, metallic=0.15, alpha=0.46)
    m_metal = make_mat("HelmetMetal", (0.24, 0.25, 0.27), roughness=0.35, metallic=0.82)
    obj = new_mesh_obj("HatHelmet", [m_shell, m_trim, m_visor, m_metal])
    bm = bmesh.new()

    bm_add_beveled_box(bm, (0.0, -0.004, 0.058), (0.242, 0.264, 0.128), bevel=0.048, mat_idx=0, segments=2)
    bm_add_beveled_box(bm, (0.0, -0.004, 0.106), (0.190, 0.210, 0.048), bevel=0.022, mat_idx=0, segments=2)
    bm_add_beveled_box(bm, (0.0, -0.108, -0.012), (0.228, 0.068, 0.096), bevel=0.018, mat_idx=0, rot_euler=(0.14, 0.0, 0.0))
    for sx in (-1.0, 1.0):
        bm_add_beveled_box(bm, (sx * 0.122, -0.025, -0.010), (0.036, 0.132, 0.086), bevel=0.012, mat_idx=0)
        bm_add_beveled_box(bm, (sx * 0.134, 0.018, 0.020), (0.022, 0.052, 0.040), bevel=0.004, mat_idx=3)
        bm_add_box(bm, (sx * 0.114, 0.012, -0.065), (0.014, 0.026, 0.072), mat_idx=1, rot_euler=(0.0, sx * -0.16, 0.0))

    bm_add_beveled_box(bm, (0.0, 0.124, 0.024), (0.228, 0.028, 0.024), bevel=0.006, mat_idx=1)
    bm_add_beveled_box(bm, (0.0, 0.132, 0.016), (0.180, 0.020, 0.018), bevel=0.004, mat_idx=3)

    # Curved transparent polycarbonate face visor (+Y)
    for ang_deg, w_seg in ((-32.0, 0.068), (0.0, 0.116), (32.0, 0.068)):
        a = math.radians(ang_deg)
        vx = math.sin(a) * 0.132
        vy = math.cos(a) * 0.136 + 0.008
        bm_add_beveled_box(
            bm,
            (vx, vy, -0.042),
            (w_seg, 0.010, 0.118),
            bevel=0.002,
            mat_idx=2,
            rot_euler=(-0.06, 0.0, -a),
        )
    bm_add_beveled_box(bm, (0.0, 0.142, -0.098), (0.145, 0.014, 0.012), bevel=0.003, mat_idx=1)

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("hat_helmet.glb")


# ---------------------------------------------------------------------------
# 2. PICKUPS & TACTICAL / SHOP PROPS
# ---------------------------------------------------------------------------

def build_pickups_and_shop_props() -> None:
    # 4) prop_cash_bundle.glb (0.38 x 0.22 x 0.14)
    clear_scene()
    m_bill = make_mat(
        "CashBill",
        (0.16, 0.56, 0.22),
        roughness=0.58,
        emission=(0.14, 0.72, 0.24),
        emission_strength=0.22,
    )
    m_bill_edge = make_mat("CashEdge", (0.76, 0.84, 0.72), roughness=0.68)
    m_strap = make_mat("CashStrap", (0.94, 0.88, 0.68), roughness=0.50)
    m_ink = make_mat("CashPrint", (0.10, 0.30, 0.14), roughness=0.55)
    m_gold = make_mat(
        "CashGlint",
        (0.95, 0.80, 0.22),
        roughness=0.22,
        metallic=0.65,
        emission=(0.95, 0.82, 0.25),
        emission_strength=0.45,
    )
    obj = new_mesh_obj("PropCashBundle", [m_bill, m_bill_edge, m_strap, m_ink, m_gold])
    bm = bmesh.new()

    for idx, (ox, oy, oz, yaw) in enumerate((
        (0.0, 0.0, 0.022, 0.02),
        (-0.008, 0.005, 0.068, -0.05),
        (0.006, -0.004, 0.114, 0.04),
    )):
        bm_add_beveled_box(bm, (ox, oy, oz), (0.36, 0.20, 0.036), bevel=0.005, mat_idx=1, rot_euler=(0.0, 0.0, yaw))
        bm_add_beveled_box(bm, (ox, oy, oz + 0.017), (0.364, 0.204, 0.008), bevel=0.002, mat_idx=0, rot_euler=(0.0, 0.0, yaw))
        bm_add_beveled_box(bm, (ox, oy, oz - 0.017), (0.364, 0.204, 0.008), bevel=0.002, mat_idx=0, rot_euler=(0.0, 0.0, yaw))
        bm_add_box(bm, (ox - 0.08, oy, oz + 0.0215), (0.10, 0.13, 0.003), mat_idx=3, rot_euler=(0.0, 0.0, yaw))
        bm_add_beveled_box(bm, (ox, oy, oz), (0.068, 0.212, 0.044), bevel=0.003, mat_idx=2, rot_euler=(0.0, 0.0, yaw))
        if idx == 2:
            bm_add_box(bm, (ox, oy, oz + 0.023), (0.042, 0.15, 0.003), mat_idx=4, rot_euler=(0.0, 0.0, yaw))

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_cash_bundle.glb")

    # 5) prop_briefcase.glb (0.64 x 0.42 x 0.22)
    clear_scene()
    m_case = make_mat("CaseShell", (0.10, 0.11, 0.13), roughness=0.38, metallic=0.32)
    m_rib = make_mat("CaseTrim", (0.17, 0.18, 0.20), roughness=0.45, metallic=0.45)
    m_metal = make_mat("CaseMetal", (0.74, 0.76, 0.80), roughness=0.24, metallic=0.88)
    m_grip = make_mat("CaseGrip", (0.05, 0.05, 0.06), roughness=0.72)
    m_led = make_mat("CaseLED", (0.18, 0.92, 0.36), roughness=0.20, emission=(0.20, 0.95, 0.38), emission_strength=2.2)
    obj = new_mesh_obj("PropBriefcase", [m_case, m_rib, m_metal, m_grip, m_led])
    bm = bmesh.new()

    bm_add_beveled_box(bm, (0.0, 0.0, 0.054), (0.63, 0.41, 0.102), bevel=0.016, mat_idx=0, segments=2)
    bm_add_beveled_box(bm, (0.0, 0.0, 0.162), (0.63, 0.41, 0.102), bevel=0.016, mat_idx=0, segments=2)
    bm_add_box(bm, (0.0, 0.0, 0.108), (0.642, 0.422, 0.018), mat_idx=1)
    for rx in (-0.18, 0.0, 0.18):
        bm_add_beveled_box(bm, (rx, 0.0, 0.214), (0.055, 0.33, 0.014), bevel=0.004, mat_idx=1)

    for sx in (-0.305, 0.305):
        for sy in (-0.195, 0.195):
            for sz in (0.022, 0.194):
                bm_add_beveled_box(bm, (sx, sy, sz), (0.048, 0.048, 0.044), bevel=0.008, mat_idx=2)

    for lx in (-0.17, 0.17):
        bm_add_beveled_box(bm, (lx, 0.214, 0.112), (0.058, 0.024, 0.048), bevel=0.004, mat_idx=2)
        bm_add_box(bm, (lx, 0.226, 0.118), (0.036, 0.008, 0.014), mat_idx=1)
    bm_add_beveled_box(bm, (0.0, 0.212, 0.112), (0.072, 0.020, 0.042), bevel=0.003, mat_idx=2)
    bm_add_box(bm, (0.020, 0.223, 0.122), (0.010, 0.006, 0.010), mat_idx=4)

    for hx in (-0.18, 0.18):
        bm_add_cyl(bm, (hx, -0.212, 0.108), 0.012, 0.012, 0.055, segments=8, mat_idx=2, rot_euler=(0.0, math.pi * 0.5, 0.0))

    for hx in (-0.085, 0.085):
        bm_add_beveled_box(bm, (hx, 0.236, 0.108), (0.020, 0.058, 0.026), bevel=0.004, mat_idx=2)
    bm_add_beveled_box(bm, (0.0, 0.268, 0.108), (0.185, 0.028, 0.032), bevel=0.008, mat_idx=3)

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_briefcase.glb")

    # 6) prop_ammo_crate.glb (1.50 x 0.85 x 0.75)
    clear_scene()
    m_olive = make_mat("CrateOlive", (0.24, 0.29, 0.17), roughness=0.82)
    m_olive_dk = make_mat("CrateOliveDark", (0.18, 0.22, 0.13), roughness=0.86)
    m_iron = make_mat("CrateIron", (0.14, 0.15, 0.14), roughness=0.44, metallic=0.75)
    m_stencil = make_mat("CrateStencil", (0.86, 0.76, 0.34), roughness=0.65)
    obj = new_mesh_obj("PropAmmoCrate", [m_olive, m_olive_dk, m_iron, m_stencil])
    bm = bmesh.new()

    for sx in (-0.54, 0.0, 0.54):
        bm_add_beveled_box(bm, (sx, 0.0, 0.03), (0.12, 0.82, 0.06), bevel=0.008, mat_idx=1)

    bm_add_box(bm, (0.0, 0.0, 0.365), (1.40, 0.74, 0.59), mat_idx=1)
    for pz in (0.15, 0.31, 0.47, 0.61):
        bm_add_beveled_box(bm, (0.0, 0.385, pz), (1.44, 0.04, 0.135), bevel=0.006, mat_idx=0)
        bm_add_beveled_box(bm, (0.0, -0.385, pz), (1.44, 0.04, 0.135), bevel=0.006, mat_idx=0)
        bm_add_beveled_box(bm, (-0.715, 0.0, pz), (0.04, 0.78, 0.135), bevel=0.006, mat_idx=0)
        bm_add_beveled_box(bm, (0.715, 0.0, pz), (0.04, 0.78, 0.135), bevel=0.006, mat_idx=0)

    for bx in (-0.69, 0.0, 0.69):
        bm_add_beveled_box(bm, (bx, 0.405, 0.37), (0.08, 0.03, 0.60), bevel=0.005, mat_idx=0)
        bm_add_beveled_box(bm, (bx, -0.405, 0.37), (0.08, 0.03, 0.60), bevel=0.005, mat_idx=0)

    bm_add_beveled_box(bm, (0.0, 0.0, 0.705), (1.50, 0.85, 0.075), bevel=0.010, mat_idx=0)
    for ly in (-0.28, 0.0, 0.28):
        bm_add_beveled_box(bm, (0.0, ly, 0.742), (1.46, 0.24, 0.016), bevel=0.004, mat_idx=0)
    for lx in (-0.64, 0.64):
        bm_add_beveled_box(bm, (lx, 0.0, 0.745), (0.09, 0.83, 0.022), bevel=0.004, mat_idx=1)

    for sx in (-0.71, 0.71):
        for sy in (-0.39, 0.39):
            bm_add_box(bm, (sx, sy, 0.11), (0.08, 0.08, 0.10), mat_idx=2)
            bm_add_box(bm, (sx, sy, 0.63), (0.08, 0.08, 0.10), mat_idx=2)

    for lx in (-0.42, 0.42):
        bm_add_beveled_box(bm, (lx, 0.425, 0.64), (0.06, 0.035, 0.13), bevel=0.005, mat_idx=2)
        bm_add_box(bm, (lx, 0.442, 0.60), (0.04, 0.018, 0.05), mat_idx=2)
    bm_add_beveled_box(bm, (0.0, 0.428, 0.65), (0.075, 0.030, 0.12), bevel=0.004, mat_idx=2)
    bm_add_beveled_box(bm, (0.0, 0.445, 0.56), (0.052, 0.026, 0.062), bevel=0.006, mat_idx=2)

    for sx in (-0.755, 0.755):
        bm_add_cyl(bm, (sx, 0.0, 0.42), 0.016, 0.016, 0.22, segments=8, mat_idx=2, rot_euler=(math.pi * 0.5, 0.0, 0.0))
        for hy in (-0.11, 0.11):
            bm_add_box(bm, (sx - (0.015 if sx > 0 else -0.015), hy, 0.42), (0.04, 0.025, 0.04), mat_idx=2)

    bm_add_box(bm, (-0.28, 0.412, 0.36), (0.28, 0.006, 0.06), mat_idx=3)
    bm_add_box(bm, (0.28, 0.412, 0.36), (0.22, 0.006, 0.04), mat_idx=3)
    bm_add_box(bm, (0.0, 0.0, 0.751), (0.45, 0.12, 0.004), mat_idx=3)

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_ammo_crate.glb")

    # 7) prop_barrier.glb (2.60 x 0.65 x 1.00)
    clear_scene()
    m_conc = make_mat("BarrierConcrete", (0.58, 0.58, 0.56), roughness=0.88)
    m_red = make_mat("BarrierRed", (0.84, 0.12, 0.10), roughness=0.45)
    m_white = make_mat("BarrierWhite", (0.93, 0.93, 0.90), roughness=0.48)
    m_refl = make_mat("BarrierReflector", (1.0, 0.62, 0.08), roughness=0.20, emission=(1.0, 0.55, 0.05), emission_strength=1.4)
    obj = new_mesh_obj("PropBarrier", [m_conc, m_red, m_white, m_refl])
    bm = bmesh.new()

    seg_w = 0.50
    for i in range(5):
        sx = -1.0 + i * 0.50
        mat_i = 1 if i % 2 == 0 else 2
        bm_add_beveled_box(bm, (sx, 0.0, 0.09), (seg_w, 0.65, 0.18), bevel=0.015, mat_idx=0 if i in (0, 4) else mat_i)
        bm_add_taper_box(bm, (sx, 0.0, 0.28), (seg_w, 0.62), (seg_w, 0.34), 0.20, mat_idx=mat_i)
        bm_add_taper_box(bm, (sx, 0.0, 0.69), (seg_w, 0.34), (seg_w, 0.22), 0.62, mat_idx=mat_i)

    bm_add_box(bm, (-1.28, 0.0, 0.45), (0.08, 0.16, 0.72), mat_idx=0)
    bm_add_box(bm, (1.28, 0.0, 0.45), (0.08, 0.16, 0.72), mat_idx=0)
    for fx in (-0.65, 0.65):
        bm_add_box(bm, (fx, 0.0, 0.05), (0.24, 0.67, 0.10), mat_idx=0)
    for rx in (-1.05, 0.0, 1.05):
        bm_add_beveled_box(bm, (rx, 0.0, 1.01), (0.14, 0.08, 0.04), bevel=0.008, mat_idx=3)

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_barrier.glb")


# ---------------------------------------------------------------------------
# 3. RICH CITY, PARK & WATER PROPS
# ---------------------------------------------------------------------------

def build_city_park_water_props() -> None:
    # 8) prop_bush.glb (~2.2m wide, 1.3m tall)
    clear_scene()
    m_twig = make_mat("BushTwig", (0.28, 0.19, 0.12), roughness=0.90)
    m_leaf_a = make_mat("BushLeafMain", (0.17, 0.42, 0.15), roughness=0.78)
    m_leaf_b = make_mat("BushLeafBright", (0.24, 0.52, 0.19), roughness=0.75)
    m_leaf_c = make_mat("BushLeafDeep", (0.12, 0.32, 0.12), roughness=0.84)
    obj = new_mesh_obj("PropBush", [m_twig, m_leaf_a, m_leaf_b, m_leaf_c])
    bm = bmesh.new()

    for ang, tilt, h in ((0.2, 0.32, 0.65), (1.7, 0.36, 0.60), (3.1, 0.28, 0.70), (4.7, 0.34, 0.58), (0.9, 0.14, 0.75)):
        bm_add_cyl(
            bm,
            (math.cos(ang) * 0.16, math.sin(ang) * 0.16, h * 0.42),
            0.055,
            0.022,
            h,
            segments=7,
            mat_idx=0,
            rot_euler=(math.sin(ang) * tilt, -math.cos(ang) * tilt, 0.0),
        )

    clumps = (
        ((0.0, 0.0, 0.72), (0.88, 0.84, 0.62), 0.74, 1, 1.1),
        ((-0.54, 0.26, 0.54), (0.72, 0.68, 0.54), 0.64, 3, 2.4),
        ((0.56, 0.20, 0.56), (0.70, 0.72, 0.52), 0.64, 2, 3.7),
        ((0.12, -0.48, 0.52), (0.76, 0.66, 0.52), 0.62, 1, 5.0),
        ((-0.24, -0.18, 0.92), (0.64, 0.62, 0.46), 0.54, 2, 6.2),
    )
    for center, sc, rad, mat_i, seed in clumps:
        _add_icosphere_clump(bm, center, sc, rad, subdivisions=2, mat_idx=mat_i, noise_amp=0.16, seed=seed)

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_bush.glb")

    # 9) prop_fountain.glb (~6.5m diameter)
    clear_scene()
    m_granite = make_mat("FountainGranite", (0.74, 0.72, 0.68), roughness=0.78)
    m_stone_lt = make_mat("FountainStoneLight", (0.86, 0.84, 0.79), roughness=0.68)
    m_water = make_mat("FountainWater", (0.14, 0.50, 0.72), roughness=0.06, metallic=0.18, alpha=0.80)
    m_bronze = make_mat("FountainBronze", (0.56, 0.42, 0.20), roughness=0.34, metallic=0.84)
    obj = new_mesh_obj("PropFountain", [m_granite, m_stone_lt, m_water, m_bronze])
    bm = bmesh.new()

    bm_add_cyl(bm, (0.0, 0.0, 0.11), 3.45, 3.35, 0.22, segments=8, mat_idx=0)
    bm_add_cyl(bm, (0.0, 0.0, 0.24), 3.15, 3.15, 0.08, segments=8, mat_idx=0)

    r_mid = 2.98
    for i in range(8):
        a = i * math.pi / 4.0
        a_mid = a + math.pi / 8.0
        px, py = math.cos(a) * 3.10, math.sin(a) * 3.10
        bm_add_beveled_box(bm, (px, py, 0.56), (0.52, 0.52, 0.68), bevel=0.03, mat_idx=1, rot_euler=(0.0, 0.0, a))
        wx, wy = math.cos(a_mid) * r_mid, math.sin(a_mid) * r_mid
        bm_add_box(bm, (wx, wy, 0.52), (0.44, 2.38, 0.56), mat_idx=0, rot_euler=(0.0, 0.0, a_mid))
        bm_add_beveled_box(bm, (wx, wy, 0.83), (0.56, 2.42, 0.12), bevel=0.02, mat_idx=1, rot_euler=(0.0, 0.0, a_mid))

    bm_add_cyl(bm, (0.0, 0.0, 0.64), 2.86, 2.86, 0.06, segments=16, mat_idx=2)

    bm_add_cyl(bm, (0.0, 0.0, 0.48), 0.78, 0.66, 0.48, segments=12, mat_idx=0)
    bm_add_cyl(bm, (0.0, 0.0, 1.24), 0.52, 0.42, 1.06, segments=14, mat_idx=1)
    bm_add_cyl(bm, (0.0, 0.0, 1.92), 0.48, 1.38, 0.34, segments=16, mat_idx=1)
    bm_add_cyl(bm, (0.0, 0.0, 2.10), 1.42, 1.34, 0.08, segments=16, mat_idx=1)
    bm_add_cyl(bm, (0.0, 0.0, 2.13), 1.24, 1.24, 0.04, segments=16, mat_idx=2)
    bm_add_cyl(bm, (0.0, 0.0, 2.48), 0.32, 0.26, 0.68, segments=12, mat_idx=1)
    bm_add_cyl(bm, (0.0, 0.0, 2.90), 0.28, 0.72, 0.24, segments=14, mat_idx=1)
    bm_add_cyl(bm, (0.0, 0.0, 3.02), 0.64, 0.64, 0.04, segments=14, mat_idx=2)
    bm_add_cyl(bm, (0.0, 0.0, 3.28), 0.14, 0.05, 0.52, segments=12, mat_idx=3)
    bm_add_cyl(bm, (0.0, 0.0, 3.58), 0.03, 0.01, 0.20, segments=8, mat_idx=3)

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_fountain.glb")

    # 10) prop_billboard.glb (7.5m tall, 6.4x3.2m lighted frame)
    clear_scene()
    m_steel = make_mat("BillSteel", (0.20, 0.22, 0.25), roughness=0.48, metallic=0.76)
    m_conc = make_mat("BillConcrete", (0.58, 0.58, 0.56), roughness=0.88)
    m_canvas = make_mat("BillCanvas", (0.94, 0.92, 0.86), roughness=0.45, emission=(0.95, 0.94, 0.88), emission_strength=0.14)
    m_accent_b = make_mat("BillBlue", (0.14, 0.36, 0.68), roughness=0.42, emission=(0.14, 0.36, 0.68), emission_strength=0.12)
    m_accent_r = make_mat("BillRed", (0.80, 0.18, 0.14), roughness=0.42, emission=(0.80, 0.18, 0.14), emission_strength=0.12)
    m_lamp = make_mat("BillLamp", (1.0, 0.95, 0.82), roughness=0.15, emission=(1.0, 0.94, 0.78), emission_strength=3.6)
    obj = new_mesh_obj("PropBillboard", [m_steel, m_conc, m_canvas, m_accent_b, m_accent_r, m_lamp])
    bm = bmesh.new()

    bm_add_beveled_box(bm, (0.0, 0.0, 0.20), (1.50, 1.50, 0.40), bevel=0.04, mat_idx=1)
    bm_add_cyl(bm, (0.0, 0.0, 0.50), 0.36, 0.32, 0.22, segments=12, mat_idx=0)
    bm_add_cyl(bm, (0.0, 0.0, 3.05), 0.26, 0.22, 4.95, segments=14, mat_idx=0)

    bm_add_box(bm, (0.0, 0.0, 5.55), (5.20, 0.34, 0.30), mat_idx=0)
    for gx in (-1.4, 1.4):
        bm_add_box(bm, (gx, 0.0, 4.95), (0.20, 0.20, 1.55), mat_idx=0, rot_euler=(0.0, -0.58 if gx > 0 else 0.58, 0.0))

    bm_add_box(bm, (0.0, 0.0, 5.80), (6.56, 0.44, 3.36), mat_idx=0)
    for side in (1.0, -1.0):
        fy = side * 0.23
        bm_add_box(bm, (0.0, fy, 5.80), (6.32, 0.02, 3.12), mat_idx=2)
        bm_add_box(bm, (-1.85, fy + side * 0.015, 5.80), (2.40, 0.02, 2.96), mat_idx=3)
        bm_add_box(bm, (1.20, fy + side * 0.015, 6.55), (3.40, 0.02, 0.55), mat_idx=4)
        bm_add_box(bm, (1.20, fy + side * 0.015, 5.55), (3.10, 0.02, 0.24), mat_idx=3)
        bm_add_box(bm, (1.20, fy + side * 0.015, 5.05), (2.50, 0.02, 0.20), mat_idx=0)

        cy = side * 0.68
        bm_add_box(bm, (0.0, cy, 4.02), (6.30, 0.65, 0.07), mat_idx=0)
        for bx in (-2.9, -1.45, 0.0, 1.45, 2.9):
            bm_add_box(bm, (bx, side * 0.42, 4.02), (0.08, 0.55, 0.08), mat_idx=0)
            bm_add_box(bm, (bx, side * 0.98, 4.50), (0.05, 0.05, 0.95), mat_idx=0)
        bm_add_box(bm, (0.0, side * 0.98, 4.96), (6.30, 0.05, 0.05), mat_idx=0)

        for lx in (-2.1, 0.0, 2.1):
            bm_add_box(bm, (lx, side * 0.56, 7.45), (0.06, 0.85, 0.06), mat_idx=0, rot_euler=(side * 0.14, 0.0, 0.0))
            bm_add_beveled_box(bm, (lx, side * 0.95, 7.36), (0.34, 0.22, 0.12), bevel=0.02, mat_idx=0, rot_euler=(side * 0.55, 0.0, 0.0))
            bm_add_box(bm, (lx, side * 0.92, 7.29), (0.28, 0.16, 0.03), mat_idx=5, rot_euler=(side * 0.55, 0.0, 0.0))

    for lz in range(1, 8):
        bm_add_box(bm, (-0.30, 0.0, lz * 0.52 + 0.45), (0.14, 0.28, 0.03), mat_idx=0)

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_billboard.glb")

    # 11) prop_yard_arch.glb (5.6m clear width, 4.2m clearance height)
    clear_scene()
    m_brick = make_mat("ArchBrick", (0.58, 0.24, 0.18), roughness=0.84)
    m_stone = make_mat("ArchStone", (0.88, 0.85, 0.78), roughness=0.72)
    m_iron = make_mat("ArchIron", (0.12, 0.13, 0.14), roughness=0.45, metallic=0.78)
    m_gold = make_mat("ArchGold", (0.88, 0.70, 0.20), roughness=0.28, metallic=0.86)
    m_lamp = make_mat("ArchLamp", (1.0, 0.90, 0.65), roughness=0.20, emission=(1.0, 0.88, 0.62), emission_strength=2.6)
    obj = new_mesh_obj("PropYardArch", [m_brick, m_stone, m_iron, m_gold, m_lamp])
    bm = bmesh.new()

    for sx in (-3.20, 3.20):
        bm_add_beveled_box(bm, (sx, 0.0, 0.35), (0.94, 0.94, 0.70), bevel=0.03, mat_idx=1)
        bm_add_box(bm, (sx, 0.0, 2.45), (0.80, 0.80, 3.60), mat_idx=0)
        bm_add_beveled_box(bm, (sx, 0.0, 4.35), (0.98, 0.98, 0.26), bevel=0.03, mat_idx=1)
        bm_add_beveled_box(bm, (sx, 0.0, 4.62), (0.68, 0.68, 0.24), bevel=0.03, mat_idx=1)
        bm_add_cyl(bm, (sx, 0.0, 4.92), 0.22, 0.08, 0.36, segments=12, mat_idx=1)
        in_x = sx + (-0.52 if sx > 0 else 0.52)
        bm_add_box(bm, (in_x, 0.0, 3.15), (0.28, 0.08, 0.08), mat_idx=2)
        bm_add_cyl(bm, (in_x, 0.0, 2.95), 0.14, 0.10, 0.26, segments=8, mat_idx=4)
        bm_add_cyl(bm, (in_x, 0.0, 3.12), 0.17, 0.03, 0.12, segments=8, mat_idx=2)

    bm_add_box(bm, (0.0, 0.0, 4.30), (5.75, 0.12, 0.12), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 4.95), (5.75, 0.10, 0.10), mat_idx=2)
    for i in range(9):
        t0 = -1.0 + i * 0.25
        t1 = t0 + 0.25
        x0, x1 = t0 * 2.8, t1 * 2.8
        z0 = 4.65 + (1.0 - t0 * t0) * 1.15
        z1 = 4.65 + (1.0 - t1 * t1) * 1.15
        cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
        ang = math.atan2(z1 - z0, x1 - x0)
        seg_l = math.hypot(x1 - x0, z1 - z0) + 0.05
        bm_add_box(bm, (cx, 0.0, cz), (seg_l, 0.14, 0.12), mat_idx=2, rot_euler=(0.0, -ang, 0.0))

    for px in (-2.2, -1.6, -1.0, 1.0, 1.6, 2.2):
        t = px / 2.8
        z_top = 4.65 + (1.0 - t * t) * 1.15
        h = max(0.25, z_top - 4.30)
        bm_add_box(bm, (px, 0.0, 4.30 + h * 0.5), (0.05, 0.05, h), mat_idx=2)
    bm_add_cyl(bm, (0.0, 0.0, 5.10), 0.58, 0.58, 0.10, segments=16, mat_idx=2, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    bm_add_cyl(bm, (0.0, 0.0, 5.10), 0.44, 0.44, 0.13, segments=16, mat_idx=3, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    bm_add_box(bm, (0.0, 0.0, 5.10), (0.36, 0.16, 0.36), mat_idx=2, rot_euler=(0.0, math.pi * 0.25, 0.0))

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_yard_arch.glb")

    # 12) prop_dock_pier.glb (10m x 6m wooden/concrete pier deck)
    clear_scene()
    m_wood_a = make_mat("PierWoodA", (0.48, 0.34, 0.22), roughness=0.84)
    m_wood_b = make_mat("PierWoodB", (0.40, 0.28, 0.18), roughness=0.86)
    m_conc = make_mat("PierConcrete", (0.58, 0.58, 0.56), roughness=0.88)
    m_iron = make_mat("PierIron", (0.16, 0.17, 0.19), roughness=0.48, metallic=0.72)
    m_buoy = make_mat("PierBuoy", (0.86, 0.26, 0.12), roughness=0.42)
    obj = new_mesh_obj("PropDockPier", [m_wood_a, m_wood_b, m_conc, m_iron, m_buoy])
    bm = bmesh.new()

    bm_add_beveled_box(bm, (0.0, -2.75, -0.35), (10.2, 0.65, 0.72), bevel=0.03, mat_idx=2)
    for bx in (-4.4, -2.2, 0.0, 2.2, 4.4):
        bm_add_box(bm, (bx, 0.0, -0.22), (0.24, 5.8, 0.28), mat_idx=1)

    plank_count = 20
    plank_step = 5.95 / plank_count
    for i in range(plank_count):
        py = -2.82 + (i + 0.5) * plank_step
        bm_add_beveled_box(bm, (0.0, py, -0.045), (9.96, plank_step - 0.025, 0.09), bevel=0.008, mat_idx=i % 2)
    for sx in (-4.90, 4.90):
        bm_add_beveled_box(bm, (sx, 0.0, 0.05), (0.22, 6.0, 0.12), bevel=0.015, mat_idx=1)

    for px in (-4.6, -1.55, 1.55, 4.6):
        for py in (-1.2, 2.85):
            bm_add_cyl(bm, (px, py, -2.25), 0.20, 0.18, 6.5, segments=10, mat_idx=1)
            bm_add_cyl(bm, (px, py, 1.02), 0.21, 0.19, 0.08, segments=10, mat_idx=3)

    for bx, by in ((-3.4, 2.65), (0.0, 2.65), (3.4, 2.65), (-4.55, 0.8)):
        bm_add_box(bm, (bx, by, 0.03), (0.34, 0.34, 0.06), mat_idx=3)
        bm_add_cyl(bm, (bx, by, 0.22), 0.09, 0.10, 0.34, segments=10, mat_idx=3)
        bm_add_cyl(bm, (bx, by, 0.40), 0.14, 0.12, 0.07, segments=10, mat_idx=3)

    for sx in (-4.85, 4.85):
        for py in (-2.6, -0.8, 1.0, 2.6):
            bm_add_cyl(bm, (sx, py, 0.56), 0.035, 0.035, 1.02, segments=8, mat_idx=3)
        bm_add_box(bm, (sx, 0.0, 1.05), (0.06, 5.25, 0.05), mat_idx=3)
        bm_add_box(bm, (sx, 0.0, 0.58), (0.04, 5.25, 0.04), mat_idx=3)

    bm_add_cyl(bm, (4.76, 1.8, 0.72), 0.28, 0.28, 0.08, segments=14, mat_idx=4, rot_euler=(0.0, math.pi * 0.5, 0.0))

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_dock_pier.glb")


# ---------------------------------------------------------------------------
# 4. MAJOR INFRASTRUCTURE REPLACEMENTS (BRIDGE SPAN & NAGORNY TERRACE)
# ---------------------------------------------------------------------------

def build_infrastructure_models() -> None:
    # 13) bld_new_bridge_span.glb
    clear_scene()
    m_asphalt = make_mat("BridgeAsphalt", (0.16, 0.17, 0.19), roughness=0.90)
    m_lane = make_mat("BridgeLane", (0.92, 0.90, 0.84), roughness=0.65)
    m_conc = make_mat("BridgeConcrete", (0.62, 0.61, 0.58), roughness=0.86)
    m_walk = make_mat("BridgeWalkway", (0.48, 0.48, 0.46), roughness=0.84)
    m_steel = make_mat("BridgeSteel", (0.24, 0.28, 0.34), roughness=0.46, metallic=0.72)
    m_lamp = make_mat("BridgeLamp", (1.0, 0.92, 0.70), roughness=0.15, emission=(1.0, 0.90, 0.66), emission_strength=3.6)
    obj = new_mesh_obj("NewBridgeSpan", [m_asphalt, m_lane, m_conc, m_walk, m_steel, m_lamp])
    bm = bmesh.new()

    bm_add_box(bm, (0.0, 0.0, -0.25), (12.4, 32.0, 0.50), mat_idx=0)
    for dy in (-12.0, -4.0, 4.0, 12.0):
        bm_add_box(bm, (0.0, dy, 0.008), (0.24, 4.4, 0.016), mat_idx=1)
    for ex in (-5.92, 5.92):
        bm_add_box(bm, (ex, 0.0, 0.008), (0.16, 31.9, 0.016), mat_idx=1)

    bm_add_box(bm, (0.0, 0.0, -0.95), (11.6, 32.0, 0.90), mat_idx=2)
    for ry in range(-14, 15, 4):
        bm_add_box(bm, (0.0, float(ry), -0.68), (15.8, 0.36, 0.54), mat_idx=2)

    for sx in (-1.0, 1.0):
        wx = sx * 7.10
        bm_add_box(bm, (wx, 0.0, -0.05), (1.80, 32.0, 0.54), mat_idx=3)
        bm_add_beveled_box(bm, (sx * 6.26, 0.0, 0.14), (0.18, 32.0, 0.28), bevel=0.02, mat_idx=2)
        bm_add_box(bm, (sx * 6.24, 0.0, 0.62), (0.14, 32.0, 0.18), mat_idx=4)
        for py in range(-15, 16, 2):
            bm_add_box(bm, (sx * 6.24, float(py), 0.44), (0.10, 0.10, 0.44), mat_idx=4)

        ox = sx * 7.86
        bm_add_beveled_box(bm, (ox, 0.0, 0.34), (0.26, 32.0, 0.24), bevel=0.02, mat_idx=2)
        bm_add_box(bm, (ox, 0.0, 1.32), (0.12, 32.0, 0.08), mat_idx=4)
        bm_add_box(bm, (ox, 0.0, 0.88), (0.08, 32.0, 0.05), mat_idx=4)
        for py in range(-15, 16, 4):
            bm_add_box(bm, (ox, float(py), 0.88), (0.14, 0.14, 0.92), mat_idx=4)
        for by in range(-15, 16):
            bm_add_box(bm, (ox, float(by) + 0.5, 0.88), (0.04, 0.04, 0.84), mat_idx=4)

        for ly in (-8.0, 8.0):
            bm_add_cyl(bm, (sx * 7.62, ly, 0.48), 0.18, 0.14, 0.52, segments=10, mat_idx=2)
            bm_add_cyl(bm, (sx * 7.62, ly, 3.85), 0.10, 0.07, 6.4, segments=10, mat_idx=4)
            bm_add_box(bm, (sx * 6.65, ly, 7.22), (2.10, 0.10, 0.10), mat_idx=4, rot_euler=(0.0, sx * -0.20, 0.0))
            bm_add_beveled_box(bm, (sx * 5.65, ly, 7.42), (0.58, 0.32, 0.14), bevel=0.03, mat_idx=4)
            bm_add_box(bm, (sx * 5.65, ly, 7.34), (0.46, 0.24, 0.06), mat_idx=5)

    for py in (-8.0, 8.0):
        bm_add_taper_box(bm, (0.0, py, -2.05), (9.8, 2.8), (12.6, 3.4), 1.35, mat_idx=2)
        bm_add_taper_box(bm, (0.0, py, -8.45), (10.8, 3.2), (9.2, 2.5), 11.5, mat_idx=2)
        for sx in (-1.0, 1.0):
            bm_add_taper_box(
                bm,
                (sx * 5.3, py, -8.45),
                (1.6, 1.6),
                (1.0, 1.1),
                11.5,
                mat_idx=2,
                rot_euler=(0.0, 0.0, math.pi * 0.25),
            )
        bm_add_box(bm, (0.0, py, -12.6), (11.8, 4.0, 3.2), mat_idx=2)

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("bld_new_bridge_span.glb")

    # 14) bld_nagorny_terrace.glb
    clear_scene()
    m_grass = make_mat("NagornyGrass", (0.20, 0.42, 0.16), roughness=0.92)
    m_grass_dk = make_mat("NagornyGrassSlope", (0.16, 0.34, 0.13), roughness=0.94)
    m_stone = make_mat("NagornyStone", (0.76, 0.74, 0.69), roughness=0.82)
    m_pave = make_mat("NagornyPlazaPave", (0.68, 0.66, 0.62), roughness=0.80)
    m_white = make_mat("NagornyBalustrade", (0.92, 0.90, 0.85), roughness=0.68)
    m_metal = make_mat("NagornyIron", (0.16, 0.17, 0.19), roughness=0.45, metallic=0.72)
    m_lamp = make_mat("NagornyLamp", (1.0, 0.90, 0.66), roughness=0.18, emission=(1.0, 0.88, 0.62), emission_strength=3.0)
    obj = new_mesh_obj("NagornyTerrace", [m_grass, m_grass_dk, m_stone, m_pave, m_white, m_metal, m_lamp])
    bm = bmesh.new()

    _add_terrace_ring(bm, 0.0, 7.4, 48.0, 44.0, 40.0, 35.0, -1.5, 16, mat_idx=1, stair_half_w=6.0, stair_y_start=14.0)
    _add_terrace_ring(bm, 7.3, 14.8, 39.0, 34.0, 32.5, 27.5, -3.0, 16, mat_idx=0, stair_half_w=6.0, stair_y_start=14.0)
    _add_terrace_ring(bm, 14.7, 21.86, 31.8, 26.8, 27.2, 22.4, -4.0, 16, mat_idx=1, stair_half_w=6.0, stair_y_start=14.0)

    # Terraced stone retaining curb rings at z=7.4 and z=14.8 following exact ellipse chord tangents
    for tz, rx, ry, y_off in ((7.4, 39.6, 34.6, -1.5), (14.8, 32.3, 27.3, -3.0)):
        for i in range(16):
            a0 = (2.0 * math.pi * i) / 16.0
            a1 = (2.0 * math.pi * (i + 1)) / 16.0
            p0x, p0y = math.cos(a0) * rx, math.sin(a0) * ry + y_off
            p1x, p1y = math.cos(a1) * rx, math.sin(a1) * ry + y_off
            px, py = (p0x + p1x) * 0.5, (p0y + p1y) * 0.5
            if py > 13.0 and abs(px) < 7.2:
                continue
            dx, dy = p1x - p0x, p1y - p0y
            seg_len = math.hypot(dx, dy) + 0.45
            ang = math.atan2(dy, dx)
            bm_add_box(bm, (px, py, tz - 0.16), (seg_len, 1.05, 0.58), mat_idx=2, rot_euler=(0.0, 0.0, ang))

    # Flat upper stone plaza slab: EXACT top at Z = 22.00
    bm_add_box(bm, (0.0, -4.0, 21.84), (54.0, 44.0, 0.32), mat_idx=3)
    for by in (-25.0, 17.0):
        bm_add_box(bm, (0.0, by, 21.995), (53.4, 1.4, 0.014), mat_idx=2)
    for bx in (-26.0, 26.0):
        bm_add_box(bm, (bx, -4.0, 21.995), (1.4, 42.0, 0.014), mat_idx=2)

    def _add_balustrade_run(p0, p1, step: float = 0.72) -> None:
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        length = math.hypot(dx, dy)
        if length < 0.4:
            return
        ang = math.atan2(dy, dx)
        mx, my = (p0[0] + p1[0]) * 0.5, (p0[1] + p1[1]) * 0.5
        bm_add_box(bm, (mx, my, 22.12), (length, 0.34, 0.24), mat_idx=4, rot_euler=(0.0, 0.0, ang))
        bm_add_box(bm, (mx, my, 23.06), (length + 0.06, 0.38, 0.14), mat_idx=4, rot_euler=(0.0, 0.0, ang))
        n_bal = max(1, int(length / step))
        for k in range(n_bal):
            t = (k + 0.5) / n_bal
            bx, by = p0[0] + dx * t, p0[1] + dy * t
            bm_add_cyl(bm, (bx, by, 22.62), 0.09, 0.065, 0.78, segments=8, mat_idx=4)
        for ep in (p0, p1):
            bm_add_beveled_box(bm, (ep[0], ep[1], 22.60), (0.56, 0.56, 1.20), bevel=0.03, mat_idx=4)
            bm_add_cyl(bm, (ep[0], ep[1], 23.32), 0.18, 0.06, 0.24, segments=10, mat_idx=4)

    _add_balustrade_run((-26.5, -25.5), (26.5, -25.5))
    _add_balustrade_run((-26.5, -25.5), (-26.5, 17.5))
    _add_balustrade_run((26.5, -25.5), (26.5, 17.5))
    _add_balustrade_run((-26.5, 17.5), (-5.2, 17.5))
    _add_balustrade_run((5.2, 17.5), (26.5, 17.5))

    flights = (
        (16.5, 22.0, 23.8, 14.7, 16),
        (27.0, 14.7, 34.3, 7.35, 16),
        (37.5, 7.35, 44.8, 0.0, 16),
    )
    for y_top, z_top, y_bot, z_bot, n_steps in flights:
        dy = (y_bot - y_top) / n_steps
        dz = (z_top - z_bot) / n_steps
        for s in range(n_steps):
            sy = y_top + (s + 0.5) * dy
            step_top_z = z_top - s * dz
            step_h = max(0.8, dz + 0.65)
            bm_add_box(bm, (0.0, sy, step_top_z - step_h * 0.5), (10.0, dy + 0.08, step_h), mat_idx=3)
        mid_y = (y_top + y_bot) * 0.5
        mid_z = (z_top + z_bot) * 0.5
        slope_len = math.hypot(y_bot - y_top, z_top - z_bot)
        slope_ang = math.atan2(z_top - z_bot, y_bot - y_top)
        bm_add_box(
            bm,
            (0.0, mid_y, mid_z * 0.5),
            (10.8, y_bot - y_top + 0.6, max(1.0, mid_z)),
            mat_idx=2,
        )
        for sx in (-5.35, 5.35):
            bm_add_box(
                bm,
                (sx, mid_y, mid_z + 0.55),
                (0.55, slope_len + 0.4, 1.05),
                mat_idx=4,
                rot_euler=(-slope_ang, 0.0, 0.0),
            )
            bm_add_box(
                bm,
                (sx, mid_y, mid_z * 0.5),
                (0.65, y_bot - y_top + 0.6, max(1.0, mid_z)),
                mat_idx=2,
            )

    landings = (
        (25.4, 3.3, 14.7, True),
        (35.9, 3.3, 7.35, True),
        (45.6, 2.2, 0.08, True),
    )
    for ly, l_len, lz, add_lamps in landings:
        bm_add_box(bm, (0.0, ly, lz * 0.5), (11.4, l_len, max(0.16, lz)), mat_idx=2)
        bm_add_box(bm, (0.0, ly, lz - 0.08), (11.4, l_len, 0.16), mat_idx=3)
        if add_lamps:
            for sx in (-5.35, 5.35):
                bm_add_beveled_box(bm, (sx, ly, lz + 0.62), (0.68, 0.68, 1.24), bevel=0.03, mat_idx=4)
                bm_add_cyl(bm, (sx, ly, lz + 1.85), 0.06, 0.05, 1.25, segments=8, mat_idx=5)
                bm_add_cyl(bm, (sx, ly, lz + 2.58), 0.18, 0.14, 0.28, segments=10, mat_idx=6)

    finalize_bmesh(obj, bm, smooth=False)
    export_glb("bld_nagorny_terrace.glb")


def build_phase3_props() -> None:
    """Barnaul 2.0 road guardrails, crosswalk signs, and Silicon's villa perimeter fence."""
    # 1) prop_road_fence.glb (3.0m x 1.05m classic Russian city road/tramway guardrail section)
    clear_scene()
    m_steel = make_mat("RoadFenceSteel", (0.48, 0.50, 0.53), roughness=0.45, metallic=0.68)
    m_base = make_mat("RoadFenceDark", (0.20, 0.22, 0.24), roughness=0.55, metallic=0.62)
    obj = new_mesh_obj("RoadFence", [m_steel, m_base])
    bm = bmesh.new()
    for px in (-1.45, 0.0, 1.45):
        bm_add_box(bm, (px, 0.0, 0.52), (0.07, 0.07, 1.04), mat_idx=1)
        bm_add_box(bm, (px, 0.0, 0.03), (0.14, 0.14, 0.06), mat_idx=1)
    # Top & bottom horizontal rails
    bm_add_box(bm, (0.0, 0.0, 0.96), (2.96, 0.055, 0.055), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 0.24), (2.96, 0.05, 0.05), mat_idx=0)
    # Classic Russian X-cross mesh panels inside left & right halves
    for cx in (-0.725, 0.725):
        bm_add_box(bm, (cx, 0.0, 0.60), (1.50, 0.03, 0.035), mat_idx=0, rot_euler=(0.0, 0.46, 0.0))
        bm_add_box(bm, (cx, 0.0, 0.60), (1.50, 0.03, 0.035), mat_idx=0, rot_euler=(0.0, -0.46, 0.0))
    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_road_fence.glb")

    # 2) prop_crosswalk_sign.glb (3.4m galvanized pole with high-vis yellow-bordered pedestrian crossing sign)
    clear_scene()
    m_pole = make_mat("SignPole", (0.58, 0.60, 0.64), roughness=0.42, metallic=0.78)
    m_yel = make_mat("SignHighVisYellow", (0.94, 0.88, 0.10), roughness=0.32, emission=(0.90, 0.84, 0.08), emission_strength=0.22)
    m_blue = make_mat("SignBlue", (0.08, 0.30, 0.76), roughness=0.35)
    m_white = make_mat("SignWhite", (0.95, 0.96, 0.98), roughness=0.35)
    m_dark = make_mat("SignBlack", (0.10, 0.10, 0.12), roughness=0.55)
    obj = new_mesh_obj("CrosswalkSign", [m_pole, m_yel, m_blue, m_white, m_dark])
    bm = bmesh.new()
    bm_add_cyl(bm, (0.0, 0.0, 1.70), 0.045, 0.042, 3.40, segments=10, mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 0.05), (0.24, 0.24, 0.10), mat_idx=0)
    # Double-sided yellow reflective backing + blue sign plate + white triangle
    bm_add_beveled_box(bm, (0.0, 0.0, 2.95), (0.82, 0.04, 0.82), bevel=0.01, mat_idx=1)
    for sy in (-0.025, 0.025):
        bm_add_box(bm, (0.0, sy, 2.95), (0.64, 0.015, 0.64), mat_idx=2)
        bm_add_box(bm, (0.0, sy + (0.01 if sy > 0 else -0.01), 2.92), (0.44, 0.01, 0.42), mat_idx=3)
        bm_add_box(bm, (0.0, sy + (0.016 if sy > 0 else -0.016), 2.95), (0.10, 0.008, 0.26), mat_idx=4)
    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_crosswalk_sign.glb")

    # 3) prop_villa_fence.glb (4.0m x 2.8m elite brick-pillar & wrought-iron fence for Silicon's villa — Ch.7)
    clear_scene()
    m_brick = make_mat("VillaFenceBrick", (0.68, 0.56, 0.44), roughness=0.82)
    m_stone = make_mat("VillaFenceStone", (0.42, 0.42, 0.40), roughness=0.88)
    m_iron = make_mat("VillaFenceIron", (0.10, 0.11, 0.12), roughness=0.40, metallic=0.82)
    m_gold = make_mat("VillaFenceGold", (0.86, 0.70, 0.22), roughness=0.28, metallic=0.88)
    obj = new_mesh_obj("VillaFence", [m_brick, m_stone, m_iron, m_gold])
    bm = bmesh.new()
    # Stone base curb & lower brick wall (z: 0..1.55)
    bm_add_box(bm, (0.0, 0.0, 0.22), (4.0, 0.44, 0.44), mat_idx=1)
    bm_add_box(bm, (0.0, 0.0, 1.00), (3.6, 0.32, 1.12), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 1.60), (3.7, 0.40, 0.10), mat_idx=1)
    # Massive corner brick pillars (z: 0..2.85) with stone caps
    for px in (-1.95, 1.95):
        bm_add_box(bm, (px, 0.0, 1.38), (0.54, 0.54, 2.76), mat_idx=0)
        bm_add_beveled_box(bm, (px, 0.0, 2.82), (0.66, 0.66, 0.16), bevel=0.02, mat_idx=1)
    # Upper wrought-iron spear pickets (z: 1.65..2.70)
    bm_add_box(bm, (0.0, 0.0, 1.80), (3.4, 0.04, 0.04), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 2.52), (3.4, 0.04, 0.04), mat_idx=2)
    for ix in range(-15, 16, 2):
        fx = ix * 0.105
        bm_add_box(bm, (fx, 0.0, 2.15), (0.028, 0.028, 1.00), mat_idx=2)
        bm_add_cyl(bm, (fx, 0.0, 2.70), 0.026, 0.004, 0.12, segments=6, mat_idx=3)
    finalize_bmesh(obj, bm, smooth=False)
    export_glb("prop_villa_fence.glb")


def build_props_extra() -> None:
    build_hats()
    build_pickups_and_shop_props()
    build_city_park_water_props()
    build_infrastructure_models()
    build_phase3_props()
