"""Upgraded Barnaul buildings, walk-in 4-layer shop interiors, and city/yard props for Blender 5.3."""
import math
import os

import bmesh
import bpy
from blender_common import (
    FONT_BOLD,
    add_signboard,
    bm_add_balcony,
    bm_add_beveled_box,
    bm_add_box,
    bm_add_counter_desk,
    bm_add_cyl,
    bm_add_detailed_window,
    bm_add_entrance_porch,
    bm_add_fridge_cooler,
    bm_add_hollow_shop_shell,
    bm_add_roof_parapet_and_vents,
    bm_add_shop_shelf,
    bm_add_taper_box,
    bm_add_uv_quad,
    bm_add_window_facade,
    clear_scene,
    export_glb,
    finalize_bmesh,
    make_mat,
    make_tex_mat,
    new_mesh_obj,
)


def _std_mats(wall_col, roof_col=(0.24, 0.25, 0.28), trim_col=(0.78, 0.76, 0.72), tex_name=None):
    mats = [
        make_mat("Wall", wall_col, roughness=0.82),                                                        # 0
        make_mat("Roof", roof_col, roughness=0.78),                                                        # 1
        make_mat("Trim", trim_col, roughness=0.65),                                                        # 2
        make_mat("Window", (0.14, 0.22, 0.30), roughness=0.14, emission=(0.95, 0.85, 0.55), emission_strength=0.25), # 3
        make_mat("DarkMetal", (0.15, 0.16, 0.18), roughness=0.52, metallic=0.50),                          # 4
        make_mat("Plinth", (0.34, 0.34, 0.35), roughness=0.90),                                            # 5
        make_mat("GlassStore", (0.28, 0.44, 0.56), roughness=0.10, metallic=0.10, alpha=0.45),             # 6
        make_mat("FloorTile", (0.76, 0.74, 0.70), roughness=0.55),                                         # 7
        make_mat("LampWarm", (1.0, 0.92, 0.72), roughness=0.20, emission=(1.0, 0.90, 0.68), emission_strength=3.2),  # 8
        make_mat("GoodsRed", (0.78, 0.18, 0.16), roughness=0.55),                                          # 9
        make_mat("GoodsGreen", (0.18, 0.62, 0.26), roughness=0.55),                                        # 10
        make_mat("GoodsYellow", (0.90, 0.74, 0.18), roughness=0.55),                                       # 11
        make_mat("GoodsBlue", (0.18, 0.42, 0.78), roughness=0.55),                                         # 12
    ]
    if tex_name:
        mats.append(make_tex_mat("SignTex", tex_name))  # 13
    return mats


def _add_drainpipe(bm: bmesh.types.BMesh, x: float, y: float, z0: float, z1: float, facing: str, metal_mat: int) -> None:
    """Vertical rainwater drainpipe with wall brackets, collector hopper, and bottom runoff spout."""
    sx = 0.0
    sy = 0.0
    if facing == "+Y":
        sy = 0.12
    elif facing == "-Y":
        sy = -0.12
    elif facing == "+X":
        sx = 0.12
    else:
        sx = -0.12
    h = z1 - z0
    bm_add_cyl(bm, (x + sx, y + sy, z0 + h * 0.5), 0.068, 0.068, h, segments=8, mat_idx=metal_mat)
    # Top funnel hopper under cornice & bottom runoff kickout
    bm_add_cyl(bm, (x + sx, y + sy, z1 - 0.10), 0.14, 0.075, 0.22, segments=8, mat_idx=metal_mat)
    bm_add_box(bm, (x + sx * 1.4, y + sy * 1.4, z0 + 0.18), (0.14, 0.14, 0.18), mat_idx=metal_mat, rot_euler=(0.35 if sy != 0 else 0.0, -0.35 if sx != 0 else 0.0, 0.0))
    # Wall mounting collars every 2.8m
    z = z0 + 1.2
    while z < z1 - 0.8:
        bm_add_cyl(bm, (x + sx, y + sy, z), 0.088, 0.088, 0.07, segments=8, mat_idx=metal_mat)
        bm_add_box(bm, (x + sx * 0.5, y + sy * 0.5, z), (0.05 if sx == 0 else abs(sx), 0.05 if sy == 0 else abs(sy), 0.06), mat_idx=metal_mat)
        z += 2.8


def _add_ac_unit(bm: bmesh.types.BMesh, x: float, y: float, z: float, facing: str, trim_mat: int, metal_mat: int) -> None:
    """Exterior split-system AC condenser box with fan grille and mounting brackets."""
    s = 1.0 if facing in ("+Y", "+X") else -1.0
    if facing in ("+Y", "-Y"):
        bm_add_beveled_box(bm, (x, y + s * 0.18, z), (0.78, 0.30, 0.54), bevel=0.02, mat_idx=trim_mat)
        bm_add_cyl(bm, (x - 0.12, y + s * 0.34, z), 0.18, 0.18, 0.03, segments=12, mat_idx=metal_mat, rot_euler=(math.pi * 0.5, 0.0, 0.0))
        for bx in (-0.26, 0.26):
            bm_add_box(bm, (x + bx, y + s * 0.14, z - 0.30), (0.05, 0.28, 0.05), mat_idx=metal_mat)
    else:
        bm_add_beveled_box(bm, (x + s * 0.18, y, z), (0.30, 0.78, 0.54), bevel=0.02, mat_idx=trim_mat)
        bm_add_cyl(bm, (x + s * 0.34, y - 0.12, z), 0.18, 0.18, 0.03, segments=12, mat_idx=metal_mat, rot_euler=(0.0, math.pi * 0.5, 0.0))
        for by in (-0.26, 0.26):
            bm_add_box(bm, (x + s * 0.14, y + by, z - 0.30), (0.28, 0.05, 0.05), mat_idx=metal_mat)


def _add_chimney(bm: bmesh.types.BMesh, x: float, y: float, z0: float, h: float, w: float, d: float, wall_mat: int, trim_mat: int, metal_mat: int) -> None:
    bm_add_box(bm, (x, y, z0 + h * 0.5), (w, d, h), mat_idx=wall_mat)
    bm_add_box(bm, (x, y, z0 + h + 0.06), (w + 0.14, d + 0.14, 0.12), mat_idx=trim_mat)
    bm_add_taper_box(bm, (x, y, z0 + h + 0.34), (w + 0.20, d + 0.20), (0.12, 0.12), 0.26, mat_idx=metal_mat)
    for px in (-w * 0.38, w * 0.38):
        bm_add_box(bm, (x + px, y, z0 + h + 0.18), (0.05, 0.05, 0.16), mat_idx=metal_mat)


def _add_roof_dormer(bm: bmesh.types.BMesh, x: float, y: float, z: float, w: float, facing: str, wall_mat: int, roof_mat: int, glass_mat: int, frame_mat: int) -> None:
    s = 1.0 if facing == "+Y" else -1.0
    bm_add_box(bm, (x, y, z + 0.52), (w, 1.4, 1.05), mat_idx=wall_mat)
    bm_add_taper_box(bm, (x, y, z + 1.24), (w + 0.24, 1.65), (0.15, 1.65), 0.42, mat_idx=roof_mat)
    bm_add_detailed_window(bm, (x, y + s * 0.70, z + 0.52), w * 0.68, 0.68, facing, glass_mat, frame_mat, frame_mat, mullions=True)


def _add_roof_antenna(bm: bmesh.types.BMesh, x: float, y: float, z: float, metal_mat: int) -> None:
    bm_add_cyl(bm, (x, y, z + 1.65), 0.045, 0.024, 3.3, segments=6, mat_idx=metal_mat)
    bm_add_box(bm, (x, y, z + 3.05), (1.15, 0.05, 0.05), mat_idx=metal_mat)
    for ax in (-0.42, 0.0, 0.42):
        bm_add_box(bm, (x + ax, y, z + 3.05), (0.04, 0.85, 0.04), mat_idx=metal_mat)


# ---------------------------------------------------------------------------
# 1. BUILDINGS & LANDMARKS (Origin at ground center Z=0; Front = +Y in Blender = -Z in Godot)
# ---------------------------------------------------------------------------

def build_buildings() -> None:
    # 1) bld_barnaulmash.glb (32x18x10m + stepped sawtooth trusses + guard booth w/ barrier + tall stacks)
    clear_scene()
    mats = _std_mats((0.54, 0.48, 0.42), roof_col=(0.28, 0.28, 0.30), trim_col=(0.68, 0.22, 0.18), tex_name="sign_barnaulmash.png")
    obj = new_mesh_obj("Barnaulmash", mats)
    bm = bmesh.new()
    # Concrete plinth & main factory hall
    bm_add_box(bm, (0.0, 0.0, 0.45), (32.4, 18.4, 0.9), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 4.7), (32.0, 18.0, 8.8), mat_idx=0)
    # Industrial structural wall pilasters
    for px in range(-15, 16, 5):
        bm_add_box(bm, (float(px), 9.08, 4.5), (0.55, 0.22, 9.0), mat_idx=5)
        bm_add_box(bm, (float(px), -9.08, 4.5), (0.55, 0.22, 9.0), mat_idx=5)
    # Sawtooth skylights
    for bx in (-10.5, -3.5, 3.5, 10.5):
        bm_add_box(bm, (bx, 0.0, 9.7), (6.4, 17.8, 1.4), mat_idx=1, rot_euler=(0.0, 0.22, 0.0))
        bm_add_box(bm, (bx - 2.9, 0.0, 9.8), (0.14, 17.2, 1.15), mat_idx=3)
    # Detailed factory windows + large recessed industrial gate bay
    bm_add_window_facade(bm, 9.0, 29.0, 2, 3.5, 1.5, 7, "+Y", 3, 4, 5, win_w=2.4, win_h=2.0, skip_ground_indices=(3,))
    bm_add_window_facade(bm, -9.0, 29.0, 2, 3.5, 1.5, 7, "-Y", 3, 4, 5, win_w=2.4, win_h=2.0)
    bm_add_box(bm, (0.0, 9.05, 2.1), (4.8, 0.16, 4.2), mat_idx=4)
    bm_add_box(bm, (0.0, 9.10, 4.25), (5.2, 0.30, 0.25), mat_idx=2)
    # Tall brick smokestacks with steel rings
    for sx in (-12.0, -7.5):
        bm_add_cyl(bm, (sx, -11.5, 11.5), 1.42, 0.88, 23.0, segments=14, mat_idx=2)
        for rz in (6.0, 12.0, 18.0, 21.2):
            bm_add_cyl(bm, (sx, -11.5, rz), 1.18 - rz * 0.012, 1.18 - rz * 0.012, 0.35, segments=14, mat_idx=4)
        bm_add_cyl(bm, (sx, -11.5, 22.0), 1.00, 1.00, 1.2, segments=14, mat_idx=0)
    # Guard booth + boom barrier
    bm_add_box(bm, (12.5, 11.2, 1.6), (4.2, 3.2, 3.2), mat_idx=0)
    bm_add_box(bm, (12.5, 11.2, 3.35), (4.7, 3.7, 0.32), mat_idx=2)
    bm_add_detailed_window(bm, (12.5, 12.8, 1.85), 2.2, 1.2, "+Y", 3, 4, 5)
    bm_add_box(bm, (9.8, 11.5, 0.55), (0.35, 0.35, 1.1), mat_idx=2)
    bm_add_box(bm, (6.5, 11.5, 0.98), (6.4, 0.08, 0.12), mat_idx=2)
    add_signboard(bm, (0.0, 9.25, 7.6), 11.0, 2.75, "+Y", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_barnaulmash.glb")

    # 2) bld_khrushchyovka.glb (26x12x15m, warm ochre brick, plinth, framed windows, balconies, AC units, drainpipes, antennas)
    clear_scene()
    mats = _std_mats((0.78, 0.56, 0.42), roof_col=(0.24, 0.24, 0.26), trim_col=(0.86, 0.83, 0.77))
    obj = new_mesh_obj("Khrushchyovka", mats)
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 0.35), (26.3, 12.3, 0.7), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 7.5), (26.0, 12.0, 14.6), mat_idx=0)
    # Brick relief belt band + upper cornice
    bm_add_box(bm, (0.0, 0.0, 13.85), (26.25, 12.25, 0.24), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 14.9), (26.6, 12.6, 0.38), mat_idx=2)
    bm_add_roof_parapet_and_vents(bm, 26.0, 12.0, 15.08, 0, 1, 4)
    _add_roof_antenna(bm, 5.5, -1.8, 15.08, 4)
    _add_roof_antenna(bm, -6.5, 2.0, 15.08, 4)
    bm_add_window_facade(bm, 6.0, 24.0, 5, 2.85, 0.65, 8, "+Y", 3, 2, 5, skip_ground_indices=(2, 5))
    bm_add_window_facade(bm, -6.0, 24.0, 5, 2.85, 0.65, 8, "-Y", 3, 2, 5)
    bm_add_window_facade(bm, -13.0, 9.0, 5, 2.85, 0.65, 2, "-X", 3, 2, 5)
    bm_add_window_facade(bm, 13.0, 9.0, 5, 2.85, 0.65, 2, "+X", 3, 2, 5)
    for f in range(1, 5):
        zc = 0.65 + f * 2.85 + 0.05
        for idx, bx in enumerate((-7.4, 0.0, 7.4)):
            scr = 12 if (idx + f) % 3 == 0 else 2
            bm_add_balcony(bm, (bx, 6.0, zc), 2.9, 1.15, 0.98, "+Y", 5, 4, scr)
    for ex in (-5.5, 5.5):
        bm_add_entrance_porch(bm, (ex, 0.0), 6.0, "+Y", 5, 4, 4, 8)
    # Exterior drainpipes & varied split AC units
    for dx in (-12.5, 0.0, 12.5):
        _add_drainpipe(bm, dx, 6.0, 0.35, 14.8, "+Y", 4)
        _add_drainpipe(bm, dx, -6.0, 0.35, 14.8, "-Y", 4)
    for ax, az in ((-10.2, 4.4), (-3.8, 7.2), (3.8, 10.1), (10.2, 7.2), (-3.8, 12.9)):
        _add_ac_unit(bm, ax, 6.0, az, "+Y", 2, 4)
    for ax, az in ((-7.2, 4.4), (3.8, 7.2), (9.5, 10.1)):
        _add_ac_unit(bm, ax, -6.0, az, "-Y", 2, 4)
    finalize_bmesh(obj, bm)
    export_glb("bld_khrushchyovka.glb")

    # 3) bld_panel9.glb (28x13x27m, 9-story Soviet panel block w/ floor seams, AC units, drainpipes & antennas)
    clear_scene()
    mats = _std_mats((0.80, 0.79, 0.75), roof_col=(0.24, 0.25, 0.27), trim_col=(0.22, 0.48, 0.68))
    obj = new_mesh_obj("Panel9", mats)
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 0.40), (28.3, 13.3, 0.8), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 13.5), (28.0, 13.0, 26.6), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 26.9), (28.6, 13.6, 0.40), mat_idx=5)
    bm_add_roof_parapet_and_vents(bm, 28.0, 13.0, 27.08, 0, 1, 4, with_elevator_boxes=True)
    _add_roof_antenna(bm, 0.0, -2.5, 27.08, 4)
    _add_roof_antenna(bm, 8.2, 2.2, 27.08, 4)
    # Vertical & horizontal panel seam ribs
    for px in range(-12, 13, 6):
        bm_add_box(bm, (float(px), 6.53, 13.5), (0.14, 0.08, 26.0), mat_idx=5)
        bm_add_box(bm, (float(px), -6.53, 13.5), (0.14, 0.08, 26.0), mat_idx=5)
    for f in range(1, 9):
        fz = 0.7 + f * 2.88
        bm_add_box(bm, (0.0, 6.52, fz), (27.8, 0.06, 0.10), mat_idx=5)
        bm_add_box(bm, (0.0, -6.52, fz), (27.8, 0.06, 0.10), mat_idx=5)
    bm_add_window_facade(bm, 6.5, 25.5, 9, 2.88, 0.7, 9, "+Y", 3, 2, 5, skip_ground_indices=(2, 6))
    bm_add_window_facade(bm, -6.5, 25.5, 9, 2.88, 0.7, 9, "-Y", 3, 2, 5)
    bm_add_window_facade(bm, -14.0, 10.0, 9, 2.88, 0.7, 2, "-X", 3, 2, 5)
    bm_add_window_facade(bm, 14.0, 10.0, 9, 2.88, 0.7, 2, "+X", 3, 2, 5)
    for f in range(1, 9):
        zc = 0.7 + f * 2.88 + 0.05
        for idx, bx in enumerate((-9.4, -3.1, 3.1, 9.4)):
            scr_mat = 2 if (idx + f) % 2 == 0 else 0
            bm_add_balcony(bm, (bx, 6.5, zc), 2.95, 1.15, 1.0, "+Y", 5, 4, scr_mat)
    for ex in (-6.0, 6.0):
        bm_add_entrance_porch(bm, (ex, 0.0), 6.5, "+Y", 5, 4, 4, 8)
    for dx in (-13.4, 0.0, 13.4):
        _add_drainpipe(bm, dx, 6.5, 0.4, 26.8, "+Y", 4)
        _add_drainpipe(bm, dx, -6.5, 0.4, 26.8, "-Y", 4)
    for ax, az in ((-11.2, 7.6), (-5.2, 13.4), (5.2, 10.5), (11.2, 16.2), (0.0, 19.1), (-5.2, 22.0)):
        _add_ac_unit(bm, ax, 6.5, az, "+Y", 2, 4)
    for ax, az in ((-8.2, 10.5), (2.2, 13.4), (8.2, 19.1)):
        _add_ac_unit(bm, ax, -6.5, az, "-Y", 2, 4)
    finalize_bmesh(obj, bm)
    export_glb("bld_panel9.glb")

    # 4) bld_old_brick.glb (18x12x9.5m 19th-century merchant red brick w/ pilasters, dormers, chimneys & drainpipes)
    clear_scene()
    mats = _std_mats((0.60, 0.21, 0.16), roof_col=(0.18, 0.35, 0.22), trim_col=(0.92, 0.87, 0.78))
    obj = new_mesh_obj("OldBrick", mats)
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 0.35), (18.4, 12.4, 0.7), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 4.1), (18.0, 12.0, 7.8), mat_idx=0)
    # Stone floor belt & stepped dentil cornice
    bm_add_box(bm, (0.0, 0.0, 4.15), (18.3, 12.3, 0.22), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 8.15), (18.6, 12.6, 0.42), mat_idx=2)
    bm_add_taper_box(bm, (0.0, 0.0, 9.05), (18.2, 12.2), (14.2, 8.2), 1.4, mat_idx=1)
    # Dormers & brick chimneys on tin roof
    for dx in (-4.4, 4.4):
        _add_roof_dormer(bm, dx, 4.2, 8.35, 1.9, "+Y", 0, 1, 3, 2)
    _add_chimney(bm, -6.2, -2.2, 8.8, 1.9, 0.85, 0.85, 0, 2, 4)
    _add_chimney(bm, 6.2, -2.2, 8.8, 1.9, 0.85, 0.85, 0, 2, 4)
    for px in (-8.8, -4.4, 0.0, 4.4, 8.8):
        bm_add_box(bm, (px, 6.05, 4.1), (0.45, 0.18, 7.8), mat_idx=2)
        bm_add_box(bm, (px, -6.05, 4.1), (0.45, 0.18, 7.8), mat_idx=2)
    for py in (-5.8, 5.8):
        bm_add_box(bm, (-9.05, py, 4.1), (0.18, 0.45, 7.8), mat_idx=2)
        bm_add_box(bm, (9.05, py, 4.1), (0.18, 0.45, 7.8), mat_idx=2)
    bm_add_window_facade(bm, 6.0, 15.6, 2, 3.5, 0.9, 5, "+Y", 3, 2, 2, win_w=1.35, win_h=1.9, skip_ground_indices=(2,))
    bm_add_window_facade(bm, -6.0, 15.6, 2, 3.5, 0.9, 5, "-Y", 3, 2, 2, win_w=1.35, win_h=1.9)
    bm_add_window_facade(bm, -9.0, 9.2, 2, 3.5, 0.9, 3, "-X", 3, 2, 2, win_w=1.35, win_h=1.9)
    bm_add_window_facade(bm, 9.0, 9.2, 2, 3.5, 0.9, 3, "+X", 3, 2, 2, win_w=1.35, win_h=1.9)
    bm_add_entrance_porch(bm, (0.0, 0.0), 6.0, "+Y", 5, 2, 4, 8, door_w=1.8)
    for dx in (-8.2, 8.2):
        _add_drainpipe(bm, dx, 6.0, 0.35, 8.0, "+Y", 4)
        _add_drainpipe(bm, dx, -6.0, 0.35, 8.0, "-Y", 4)
    finalize_bmesh(obj, bm)
    export_glb("bld_old_brick.glb")

    # 4b) bld_stalinka.glb (24x14x17m warm golden ochre 4-story Stalinka w/ dormers, chimneys, AC & drainpipes)
    clear_scene()
    mats = _std_mats((0.88, 0.72, 0.48), roof_col=(0.22, 0.32, 0.24), trim_col=(0.95, 0.91, 0.82))
    obj = new_mesh_obj("Stalinka", mats)
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 2.0), (24.4, 14.4, 4.0), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 4.12), (24.8, 14.8, 0.28), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 10.2), (24.0, 14.0, 12.0), mat_idx=0)
    # Classical vertical pilasters + top cornice + pitched roof w/ dormers & chimneys
    for px in (-11.7, -4.5, 4.5, 11.7):
        bm_add_box(bm, (px, 7.05, 10.2), (0.55, 0.18, 11.8), mat_idx=2)
        bm_add_box(bm, (px, -7.05, 10.2), (0.55, 0.18, 11.8), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 16.4), (24.9, 14.9, 0.52), mat_idx=2)
    bm_add_taper_box(bm, (0.0, 0.0, 17.4), (24.2, 14.2), (19.0, 9.0), 1.6, mat_idx=1)
    for dx in (-6.5, 0.0, 6.5):
        _add_roof_dormer(bm, dx, 5.2, 16.6, 2.0, "+Y", 0, 1, 3, 2)
    _add_chimney(bm, -8.0, -2.5, 17.2, 2.1, 0.95, 0.95, 0, 2, 4)
    _add_chimney(bm, 8.0, -2.5, 17.2, 2.1, 0.95, 0.95, 0, 2, 4)
    bm_add_window_facade(bm, 7.0, 21.5, 4, 3.7, 0.8, 7, "+Y", 3, 2, 2, win_w=1.5, win_h=2.0, skip_ground_indices=(3,))
    bm_add_window_facade(bm, -7.0, 21.5, 4, 3.7, 0.8, 7, "-Y", 3, 2, 2, win_w=1.5, win_h=2.0)
    bm_add_window_facade(bm, -12.0, 11.0, 4, 3.7, 0.8, 3, "-X", 3, 2, 2, win_w=1.5, win_h=2.0)
    bm_add_window_facade(bm, 12.0, 11.0, 4, 3.7, 0.8, 3, "+X", 3, 2, 2, win_w=1.5, win_h=2.0)
    for f in range(1, 4):
        zc = 0.8 + f * 3.7
        for bx in (-6.5, 6.5):
            bm_add_balcony(bm, (bx, 7.0, zc), 3.0, 1.1, 1.0, "+Y", 2, 4, 2)
    bm_add_entrance_porch(bm, (0.0, 0.0), 7.0, "+Y", 5, 4, 4, 8, door_w=2.0)
    for dx in (-11.0, 11.0):
        _add_drainpipe(bm, dx, 7.0, 0.35, 16.2, "+Y", 4)
        _add_drainpipe(bm, dx, -7.0, 0.35, 16.2, "-Y", 4)
    for ax, az in ((-9.2, 9.0), (-2.6, 12.7), (2.6, 9.0), (9.2, 12.7)):
        _add_ac_unit(bm, ax, 7.0, az, "+Y", 2, 4)
    finalize_bmesh(obj, bm)
    export_glb("bld_stalinka.glb")

    # 4c) bld_house_wood.glb (14x10x7.5m historic Barnaul timber & brick 2-story house w/ chimney, dormer & drainpipes)
    clear_scene()
    mats = _std_mats((0.62, 0.39, 0.19), roof_col=(0.20, 0.34, 0.24), trim_col=(0.94, 0.90, 0.80))
    obj = new_mesh_obj("WoodHouse", mats)
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 1.7), (14.2, 10.2, 3.4), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 3.45), (14.5, 10.5, 0.22), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 5.1), (14.0, 10.0, 3.4), mat_idx=0)
    # Corner timber trim boards
    for cx in (-6.95, 6.95):
        for cy in (-4.95, 4.95):
            bm_add_box(bm, (cx, cy, 5.1), (0.28, 0.28, 3.45), mat_idx=2)
    bm_add_taper_box(bm, (0.0, 0.0, 7.65), (14.8, 10.8), (11.0, 0.8), 1.85, mat_idx=1)
    _add_roof_dormer(bm, 0.0, 3.3, 6.8, 1.8, "+Y", 0, 1, 3, 2)
    _add_chimney(bm, -3.5, -1.2, 7.5, 1.6, 0.72, 0.72, 5, 2, 4)
    bm_add_window_facade(bm, 5.0, 11.8, 2, 3.2, 0.6, 4, "+Y", 3, 2, 2, win_w=1.2, win_h=1.5, skip_ground_indices=(0,))
    bm_add_window_facade(bm, -5.0, 11.8, 2, 3.2, 0.6, 4, "-Y", 3, 2, 2, win_w=1.2, win_h=1.5)
    bm_add_window_facade(bm, -7.0, 7.5, 2, 3.2, 0.6, 2, "-X", 3, 2, 2, win_w=1.15, win_h=1.5)
    bm_add_window_facade(bm, 7.0, 7.5, 2, 3.2, 0.6, 2, "+X", 3, 2, 2, win_w=1.15, win_h=1.5)
    bm_add_entrance_porch(bm, (-4.0, 0.0), 5.0, "+Y", 5, 0, 4, 8, door_w=1.3)
    for dx in (-6.6, 6.6):
        _add_drainpipe(bm, dx, 5.0, 0.30, 6.75, "+Y", 4)
    finalize_bmesh(obj, bm)
    export_glb("bld_house_wood.glb")

    # 5) bld_dom_shpil.glb (26x26x22m + 36.1m spire tower + clock_face + detailed columns & balustrades)
    clear_scene()
    mats = _std_mats((0.88, 0.80, 0.64), roof_col=(0.24, 0.34, 0.26), trim_col=(0.95, 0.92, 0.85), tex_name="clock_face.png")
    obj = new_mesh_obj("DomPodShpilem", mats)
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 2.2), (26.4, 26.4, 4.4), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 4.55), (27.0, 27.0, 0.35), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 12.6), (26.0, 26.0, 16.4), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 21.1), (27.2, 27.2, 0.72), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 22.0), (25.6, 25.6, 1.1), mat_idx=1)
    for f_str, wc in (("+Y", 13.0), ("-Y", -13.0), ("+X", 13.0), ("-X", -13.0)):
        bm_add_window_facade(bm, wc, 23.0, 5, 3.6, 2.2, 7, f_str, 3, 2, 2, win_w=1.55, win_h=2.0)
    for cx in (-9.5, -5.5, 5.5, 9.5):
        bm_add_cyl(bm, (cx, 13.42, 11.0), 0.45, 0.38, 20.0, segments=12, mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 24.5), (8.4, 8.4, 5.0), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 28.4), (6.2, 6.2, 3.2), mat_idx=2)
    bm_add_cyl(bm, (0.0, 0.0, 31.2), 2.4, 0.35, 3.4, segments=14, mat_idx=1)
    bm_add_cyl(bm, (0.0, 0.0, 34.4), 0.20, 0.04, 3.4, segments=10, mat_idx=2)
    bm_add_uv_quad(bm, (0.0, 4.26, 24.8), 2.9, 2.9, "+Y", mat_idx=13)
    bm_add_uv_quad(bm, (4.26, 0.0, 24.8), 2.9, 2.9, "+X", mat_idx=13)
    bm_add_uv_quad(bm, (-4.26, 0.0, 24.8), 2.9, 2.9, "-X", mat_idx=13)
    finalize_bmesh(obj, bm)
    export_glb("bld_dom_shpil.glb")

    # 6) bld_tsum.glb (32x22x16m Soviet modernist + curtain wall mullions + canopy + "ЦУМ")
    clear_scene()
    mats = _std_mats((0.84, 0.84, 0.82), roof_col=(0.24, 0.25, 0.28), trim_col=(0.18, 0.32, 0.38), tex_name="sign_tsum.png")
    obj = new_mesh_obj("TSUM", mats)
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 0.4), (32.4, 22.4, 0.8), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 8.2), (32.0, 22.0, 15.6), mat_idx=0)
    bm_add_box(bm, (0.0, 11.02, 8.6), (29.2, 0.35, 11.8), mat_idx=3)
    for fx in range(-14, 15, 4):
        bm_add_box(bm, (float(fx), 11.20, 8.6), (0.35, 0.50, 12.6), mat_idx=2)
    for fz in (5.0, 8.6, 12.2):
        bm_add_box(bm, (0.0, 11.20, fz), (29.6, 0.42, 0.30), mat_idx=2)
    bm_add_box(bm, (0.0, 12.3, 3.8), (13.0, 2.8, 0.45), mat_idx=2)
    for px in (-5.5, 5.5):
        bm_add_cyl(bm, (px, 13.4, 1.9), 0.20, 0.20, 3.8, segments=10, mat_idx=4)
    bm_add_box(bm, (0.0, 11.08, 1.5), (4.6, 0.14, 3.0), mat_idx=6)
    bm_add_roof_parapet_and_vents(bm, 32.0, 22.0, 16.0, 0, 1, 4)
    add_signboard(bm, (0.0, 11.25, 14.8), 9.0, 2.25, "+Y", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_tsum.glb")

    # 7) bld_rechnoy.glb (30x16x12m river station)
    clear_scene()
    mats = _std_mats((0.88, 0.90, 0.92), roof_col=(0.18, 0.32, 0.48), trim_col=(0.16, 0.45, 0.72), tex_name="sign_rechnoy.png")
    obj = new_mesh_obj("Rechnoy", mats)
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 0.35), (31.0, 17.0, 0.7), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 4.6), (30.0, 16.0, 8.8), mat_idx=0)
    bm_add_box(bm, (0.0, 8.0, 4.5), (26.4, 0.35, 6.8), mat_idx=3)
    for fx in range(-12, 13, 4):
        bm_add_box(bm, (float(fx), 8.20, 4.5), (0.32, 0.40, 7.2), mat_idx=2)
    bm_add_box(bm, (0.0, 9.1, 9.2), (31.8, 4.8, 0.55), mat_idx=2)
    for px in (-12.0, -4.0, 4.0, 12.0):
        bm_add_cyl(bm, (px, 11.0, 4.6), 0.24, 0.24, 9.0, segments=10, mat_idx=2)
    bm_add_box(bm, (8.5, -2.0, 10.6), (6.5, 6.5, 3.0), mat_idx=0)
    bm_add_box(bm, (8.5, -2.0, 12.3), (7.4, 7.4, 0.45), mat_idx=1)
    bm_add_detailed_window(bm, (8.5, 1.25, 10.8), 4.6, 1.6, "+Y", 3, 2, 5)
    add_signboard(bm, (0.0, 11.45, 9.6), 12.0, 2.8, "+Y", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_rechnoy.glb")

    # 8) bld_nagorny_letters.glb (~45m wide, 9m tall white 3D "БАРНАУЛ" on steel truss)
    clear_scene()
    m_white = make_mat("LetterWhite", (0.95, 0.95, 0.96), roughness=0.35, emission=(0.92, 0.94, 0.98), emission_strength=0.35)
    m_steel = make_mat("TrussSteel", (0.22, 0.24, 0.27), roughness=0.55, metallic=0.75)
    truss = new_mesh_obj("Truss", [m_steel])
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 0.6), (45.0, 1.4, 1.2), mat_idx=0)
    for x in range(-21, 22, 6):
        bm_add_box(bm, (float(x), -0.6, 3.6), (0.35, 0.35, 6.6), mat_idx=0)
        bm_add_box(bm, (float(x), -1.3, 2.2), (0.28, 2.2, 0.28), mat_idx=0, rot_euler=(-0.78, 0.0, 0.0))
    bm_add_box(bm, (0.0, -0.6, 5.2), (44.0, 0.35, 0.35), mat_idx=0)
    finalize_bmesh(truss, bm)

    bpy.ops.object.text_add(location=(0.0, 0.2, 1.25))
    txt_obj = bpy.context.active_object
    txt_obj.name = "BarnaulLetters"
    txt_data = txt_obj.data
    txt_data.body = "БАРНАУЛ"
    txt_data.align_x = "CENTER"
    txt_data.size = 9.2
    txt_data.extrude = 0.55
    txt_data.bevel_depth = 0.04
    txt_data.space_character = 1.05
    if os.path.exists(FONT_BOLD):
        txt_data.font = bpy.data.fonts.load(FONT_BOLD)
    txt_obj.rotation_euler = (math.pi * 0.5, 0.0, math.pi)
    bpy.context.view_layer.objects.active = txt_obj
    txt_obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    txt_obj.data.materials.append(m_white)
    bpy.context.view_layer.update()
    dims = txt_obj.dimensions
    if dims.x > 0.1 and dims.z > 0.1:
        txt_obj.scale = (44.0 / dims.x, 1.0, 7.8 / dims.z)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    export_glb("bld_nagorny_letters.glb")

    # -----------------------------------------------------------------------
    # 2. WALK-IN ENTERABLE SHOPS, GARAGE & STO WITH 4-LAYER INTERIORS
    # -----------------------------------------------------------------------

    # 9) bld_sto.glb (16x14x5.6m open bay + service pit, tire stacks, tool chests, compressor, ceiling lamps)
    clear_scene()
    mats = _std_mats((0.46, 0.48, 0.50), roof_col=(0.22, 0.24, 0.26), trim_col=(0.90, 0.68, 0.12), tex_name="sign_sto.png")
    obj = new_mesh_obj("STO", mats)
    bm = bmesh.new()
    # Left, right, back walls + roof
    bm_add_box(bm, (-5.75, 0.0, 2.75), (4.5, 14.0, 5.5), mat_idx=0)
    bm_add_box(bm, (5.75, 0.0, 2.75), (4.5, 14.0, 5.5), mat_idx=0)
    bm_add_box(bm, (0.0, -5.5, 2.75), (7.0, 3.0, 5.5), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 5.30), (16.4, 14.4, 0.6), mat_idx=1)
    bm_add_box(bm, (0.0, 6.8, 4.35), (7.2, 0.5, 0.8), mat_idx=2)
    # Interior bay floor + service pit curbs + ceiling lamps
    bm_add_box(bm, (0.0, 0.5, 0.03), (7.0, 12.2, 0.06), mat_idx=4)
    for kx in (-1.05, 1.05):
        bm_add_box(bm, (kx, 0.0, 0.09), (0.18, 6.2, 0.10), mat_idx=2)
    for ly in (-2.0, 2.5):
        bm_add_box(bm, (0.0, ly, 4.95), (2.4, 0.45, 0.12), mat_idx=8)
    # Workbench, red tool chest, stacked tires, oil drums inside bay edges
    bm_add_box(bm, (-2.85, -3.5, 0.48), (1.1, 2.6, 0.96), mat_idx=4)
    bm_add_box(bm, (-2.85, -3.5, 0.99), (1.16, 2.7, 0.07), mat_idx=2)
    bm_add_box(bm, (2.95, -3.2, 0.60), (0.9, 1.4, 1.20), mat_idx=9)
    for tz in (0.18, 0.44, 0.70):
        bm_add_cyl(bm, (2.95, -1.2, tz), 0.36, 0.36, 0.24, segments=14, mat_idx=4)
    bm_add_cyl(bm, (2.95, 0.2, 0.46), 0.30, 0.30, 0.92, segments=12, mat_idx=12)
    bm_add_cyl(bm, (2.95, 1.0, 0.46), 0.30, 0.30, 0.92, segments=12, mat_idx=9)
    add_signboard(bm, (0.0, 7.25, 4.8), 8.2, 2.05, "+Y", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_sto.glb")

    # 10) bld_garage.glb (16x7x3.3m; Bays 1-3 closed, Bay 4 at x=+5.7 OPEN walk-in Garage #14!)
    clear_scene()
    mats = _std_mats((0.62, 0.58, 0.52), roof_col=(0.26, 0.26, 0.28), trim_col=(0.24, 0.34, 0.44), tex_name="sign_garage_14.png")
    obj = new_mesh_obj("GarageRow", mats)
    bm = bmesh.new()
    # Solid bays 1-3 (x: -8.0 .. +3.8)
    bm_add_box(bm, (-2.1, 0.0, 1.60), (11.8, 7.0, 3.2), mat_idx=0)
    # Hollow Bay 4 (x: +3.8 .. +8.0) open on +Y
    bm_add_box(bm, (5.9, 0.0, 0.03), (4.2, 7.0, 0.06), mat_idx=5)
    bm_add_box(bm, (7.85, 0.0, 1.60), (0.30, 7.0, 3.2), mat_idx=0)
    bm_add_box(bm, (5.9, -3.35, 1.60), (4.2, 0.30, 3.2), mat_idx=0)
    bm_add_box(bm, (5.9, 3.35, 2.90), (4.2, 0.30, 0.60), mat_idx=0)  # header above open bay
    bm_add_box(bm, (0.0, 0.0, 3.28), (16.4, 7.4, 0.24), mat_idx=1)
    # Closed doors for Bays 1-3
    for gx in (-5.7, -1.9, 1.9):
        bm_add_box(bm, (gx, 3.52, 1.25), (3.1, 0.10, 2.4), mat_idx=2)
        bm_add_box(bm, (gx, 3.58, 1.25), (0.06, 0.05, 2.35), mat_idx=4)
    # Rolled-up door lip & interior ammo crates + weapon rack + work lamp in Bay 4
    bm_add_box(bm, (5.8, 3.35, 2.52), (3.3, 0.35, 0.22), mat_idx=2)
    bm_add_box(bm, (5.8, 0.0, 3.05), (1.4, 0.35, 0.10), mat_idx=8)
    bm_add_box(bm, (5.9, -2.85, 0.90), (2.6, 0.55, 1.80), mat_idx=4)  # back rack
    bm_add_box(bm, (4.45, -1.5, 0.35), (0.85, 1.2, 0.70), mat_idx=10)  # ammo crate
    bm_add_box(bm, (4.45, -1.5, 0.90), (0.65, 0.9, 0.45), mat_idx=10)
    bm_add_box(bm, (7.15, -1.8, 0.45), (0.8, 1.6, 0.90), mat_idx=4)
    add_signboard(bm, (5.8, 3.58, 2.92), 2.3, 0.85, "+Y", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_garage.glb")

    # 11) bld_shop_maria.glb (12x10x4.4m hollow walk-in convenience store!)
    clear_scene()
    mats = _std_mats((0.86, 0.84, 0.80), roof_col=(0.72, 0.14, 0.16), trim_col=(0.14, 0.52, 0.24), tex_name="sign_maria.png")
    obj = new_mesh_obj("ShopMaria", mats)
    bm = bmesh.new()
    bm_add_hollow_shop_shell(bm, 12.0, 10.0, 4.3, 0.30, 0.0, 2.6, 2.6, 0, 7, 2, 6, 1)
    # Interior lights
    for lx in (-2.8, 2.8):
        bm_add_box(bm, (lx, 0.0, 3.95), (1.4, 0.35, 0.08), mat_idx=8)
    # 2 grocery shelving aisles + left wall cooler + checkout counter at (0, -2.5)
    bm_add_shop_shelf(bm, (-3.4, 0.8, 0.06), 4.2, 1.8, 0.8, True, 4, (9, 10, 11, 12))
    bm_add_shop_shelf(bm, (3.4, 0.8, 0.06), 4.2, 1.8, 0.8, True, 4, (11, 9, 12, 10))
    bm_add_fridge_cooler(bm, (-5.2, -1.8, 0.06), 2.4, "+X", 0, 6, 8)
    bm_add_counter_desk(bm, (0.0, -2.5, 0.06), 3.0, 0.85, 2, 5, 4)
    add_signboard(bm, (0.0, 5.15, 3.65), 6.8, 1.7, "+Y", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_shop_maria.glb")

    # 12) bld_shop_seven.glb (22x16x5.8m hollow walk-in supermarket + backroom w/ safe for Ch.6!)
    build_bld_shop_seven()

    # 13) bld_shop_lenta.glb (42x28x8.6m hollow walk-in hypermarket + checkout lanes + vault office + emergency exit!)
    build_bld_shop_lenta()

    # 14) bld_shop_yarche.glb (10x8x3.9m hollow walk-in mini-market!)
    clear_scene()
    mats = _std_mats((0.20, 0.62, 0.24), roof_col=(0.94, 0.80, 0.14), trim_col=(0.94, 0.80, 0.14), tex_name="sign_yarche.png")
    obj = new_mesh_obj("ShopYarche", mats)
    bm = bmesh.new()
    bm_add_hollow_shop_shell(bm, 10.0, 8.0, 3.8, 0.26, 0.0, 2.4, 2.5, 0, 7, 2, 6, 1)
    bm_add_box(bm, (0.0, 0.0, 3.45), (2.2, 0.4, 0.08), mat_idx=8)
    bm_add_shop_shelf(bm, (-3.2, 0.4, 0.06), 3.4, 1.75, 0.75, True, 4, (11, 10, 9, 12))
    bm_add_fridge_cooler(bm, (4.1, 0.4, 0.06), 2.4, "-X", 0, 6, 8)
    bm_add_counter_desk(bm, (0.0, -1.8, 0.06), 2.8, 0.80, 2, 5, 4)
    add_signboard(bm, (0.0, 4.15, 3.2), 6.4, 1.6, "+Y", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_shop_yarche.glb")

    # 15) bld_shop_grilnitsa.glb (10x8x4.0m hollow walk-in shawarma bistro + Arbat outdoor canopy!)
    build_bld_shop_grilnitsa()


def build_bld_shop_seven() -> None:
    """22x16x5.8m walk-in supermarket 'Семёрочка' with rear backroom ('подсобка') and steel safe (Chapter 6)."""
    clear_scene()
    mats = _std_mats((0.88, 0.88, 0.86), roof_col=(0.16, 0.48, 0.24), trim_col=(0.78, 0.18, 0.18), tex_name="sign_seven.png")
    m_safe = make_mat("SafeSteel", (0.20, 0.23, 0.26), roughness=0.38, metallic=0.78)
    m_dial = make_mat("SafeDialChrome", (0.82, 0.84, 0.88), roughness=0.22, metallic=0.90)
    m_led = make_mat("SafeStatusLED", (0.16, 0.94, 0.34), roughness=0.20, emission=(0.16, 0.96, 0.36), emission_strength=3.0)
    mats.extend([m_safe, m_dial, m_led])  # 14=SafeSteel, 15=SafeDialChrome, 16=SafeStatusLED
    obj = new_mesh_obj("ShopSeven", mats)
    bm = bmesh.new()
    bm_add_hollow_shop_shell(bm, 22.0, 16.0, 5.7, 0.35, 0.0, 3.2, 2.8, 0, 7, 2, 6, 1)
    # Open front vestibule frame
    bm_add_box(bm, (-2.0, 8.85, 1.75), (0.35, 1.7, 3.5), mat_idx=2)
    bm_add_box(bm, (2.0, 8.85, 1.75), (0.35, 1.7, 3.5), mat_idx=2)
    bm_add_box(bm, (0.0, 8.85, 3.45), (4.4, 1.7, 0.35), mat_idx=2)
    # Ceiling lighting strips (sales floor + backroom)
    for lx in (-5.5, 0.0, 5.5):
        for ly in (-1.0, 3.5):
            bm_add_box(bm, (lx, ly, 5.32), (2.4, 0.4, 0.08), mat_idx=8)
    bm_add_box(bm, (-2.0, -5.8, 5.32), (2.4, 0.4, 0.08), mat_idx=8)
    # 4 supermarket gondola aisles in sales floor (y: -2.2 .. +4.0)
    for gx in (-7.2, -3.4, 3.4, 7.2):
        bm_add_shop_shelf(bm, (gx, 1.8, 0.06), 5.2, 2.0, 0.90, True, 4, (9, 10, 11, 12))
    bm_add_fridge_cooler(bm, (-10.1, 0.2, 0.06), 4.5, "+X", 0, 6, 8)
    bm_add_fridge_cooler(bm, (10.1, 0.2, 0.06), 4.5, "-X", 0, 6, 8)
    bm_add_counter_desk(bm, (-2.0, -2.6, 0.06), 3.8, 0.95, 2, 5, 4)

    # Rear backroom ('подсобка') partition wall at y = -4.0 with wide open 2.2m doorway at x = +5.2
    bm_add_box(bm, (-3.3, -4.0, 2.8), (14.6, 0.24, 5.5), mat_idx=0)   # x: -10.6 .. +4.0
    bm_add_box(bm, (8.45, -4.0, 2.8), (4.3, 0.24, 5.5), mat_idx=0)    # x: +6.3 .. +10.6
    bm_add_box(bm, (5.15, -4.0, 4.15), (2.3, 0.24, 2.8), mat_idx=0)   # header above doorway
    bm_add_box(bm, (4.05, -4.0, 1.38), (0.10, 0.30, 2.75), mat_idx=2) # left door jamb
    bm_add_box(bm, (6.25, -4.0, 1.38), (0.10, 0.30, 2.75), mat_idx=2) # right door jamb
    bm_add_box(bm, (5.15, -4.0, 2.75), (2.30, 0.30, 0.10), mat_idx=2) # top door lintel

    # Heavy steel safe inside backroom at (-4.2, -6.9) + storage boxes & accounting desk
    bm_add_beveled_box(bm, (-4.2, -6.85, 0.88), (1.18, 0.92, 1.64), bevel=0.04, mat_idx=14)
    bm_add_beveled_box(bm, (-4.2, -6.36, 0.88), (1.02, 0.08, 1.48), bevel=0.02, mat_idx=14)  # safe door
    bm_add_cyl(bm, (-4.05, -6.28, 0.96), 0.14, 0.14, 0.06, segments=14, mat_idx=15, rot_euler=(math.pi * 0.5, 0.0, 0.0))  # dial
    bm_add_box(bm, (-4.42, -6.28, 0.96), (0.04, 0.06, 0.28), mat_idx=15)  # lever handle
    bm_add_box(bm, (-3.82, -6.30, 1.36), (0.07, 0.03, 0.07), mat_idx=16)  # green status LED
    # Accounting desk + cash stacks next to safe
    bm_add_box(bm, (-1.6, -6.75, 0.42), (1.8, 0.85, 0.84), mat_idx=5)
    bm_add_box(bm, (-1.6, -6.75, 0.86), (1.9, 0.92, 0.06), mat_idx=2)
    for cx in (-1.9, -1.5, -1.1):
        bm_add_box(bm, (cx, -6.65, 0.95), (0.28, 0.18, 0.12), mat_idx=10)  # green cash bundles
    # Backroom stock crates on right side
    for bx, bz in ((-8.2, 0.42), (-7.2, 0.42), (-7.7, 1.18)):
        bm_add_box(bm, (bx, -6.6, bz), (0.90, 0.85, 0.72), mat_idx=11)

    add_signboard(bm, (0.0, 8.20, 4.75), 10.0, 2.4, "+Y", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_shop_seven.glb")


def build_bld_shop_lenta() -> None:
    """42x28x8.6m walk-in hypermarket 'Лента-Верёвка' with checkout lanes, Silicon's main vault office & emergency exit (Ch.9-10)."""
    clear_scene()
    mats = _std_mats((0.12, 0.30, 0.62), roof_col=(0.24, 0.26, 0.30), trim_col=(0.94, 0.76, 0.12), tex_name="sign_lenta.png")
    m_exit = make_mat("ExitSignGlow", (0.10, 0.86, 0.32), roughness=0.20, emission=(0.12, 0.95, 0.35), emission_strength=3.5)
    m_safe = make_mat("VaultSteel", (0.18, 0.20, 0.24), roughness=0.35, metallic=0.82)
    m_chrome = make_mat("VaultChrome", (0.84, 0.86, 0.90), roughness=0.20, metallic=0.92)
    mats.extend([m_exit, m_safe, m_chrome])  # 14=ExitSignGlow, 15=VaultSteel, 16=VaultChrome
    obj = new_mesh_obj("ShopLenta", mats)
    bm = bmesh.new()
    bm_add_hollow_shop_shell(bm, 42.0, 28.0, 8.6, 0.45, -8.0, 3.8, 3.2, 0, 7, 2, 6, 1, side_door=(-4.0, 3.8, 3.2))
    # Open Entry 1 vestibule (+Y at x=-8) & Emergency/Service Exit 2 (+X at y=-4)
    for vx in (-10.3, -5.7):
        bm_add_box(bm, (vx, 14.9, 2.1), (0.45, 1.8, 4.2), mat_idx=2)
    bm_add_box(bm, (-8.0, 14.9, 4.1), (5.0, 1.8, 0.45), mat_idx=2)
    for vy in (-6.3, -1.7):
        bm_add_box(bm, (21.9, vy, 2.1), (1.8, 0.45, 4.2), mat_idx=2)
    bm_add_box(bm, (21.9, -4.0, 4.1), (1.8, 5.0, 0.45), mat_idx=2)
    # Glowing green "ВЫХОД" emergency exit signs (inside & outside above +X side exit)
    bm_add_box(bm, (20.42, -4.0, 3.55), (0.08, 1.8, 0.42), mat_idx=14)
    bm_add_box(bm, (22.85, -4.0, 4.15), (0.10, 2.2, 0.50), mat_idx=14)

    # High-bay ceiling lamps
    for lx in (-12.0, -4.0, 4.0, 12.0):
        for ly in (-6.0, 2.0, 8.0):
            bm_add_box(bm, (lx, ly, 8.15), (2.8, 0.55, 0.12), mat_idx=8)

    # Warehouse racks in center/right (leaving clear combat lanes & vault corner)
    for rx in (-3.0, 4.5, 12.0):
        bm_add_shop_shelf(bm, (rx, -3.5, 0.06), 11.0, 3.4, 1.3, True, 2, (9, 11, 12, 10))
    # 4 Checkout conveyor lanes near front entrance
    for cx in (-12.5, -5.5, 1.5, 8.5):
        bm_add_counter_desk(bm, (cx, 7.2, 0.06), 3.4, 1.05, 2, 5, 4)

    # Silicon's Main Cash / Vault Office in rear-left corner (x: -20.5 .. -9.5, y: -13.5 .. -6.5)
    # Partition walls with open 2.4m entrance at y = -6.5, x = -12.2
    bm_add_box(bm, (-16.9, -6.5, 2.2), (7.0, 0.24, 4.4), mat_idx=0)    # x: -20.4 .. -13.4
    bm_add_box(bm, (-10.2, -6.5, 2.2), (1.6, 0.24, 4.4), mat_idx=0)    # x: -11.0 .. -9.4
    bm_add_box(bm, (-12.2, -6.5, 3.6), (2.4, 0.24, 1.6), mat_idx=0)    # header
    bm_add_box(bm, (-9.4, -10.0, 1.0), (0.24, 7.0, 2.0), mat_idx=0)    # right knee wall
    bm_add_box(bm, (-9.4, -10.0, 3.1), (0.06, 6.8, 2.2), mat_idx=6)    # armored glass window looking into hall
    bm_add_box(bm, (-15.0, -10.0, 4.45), (11.2, 7.2, 0.20), mat_idx=5) # office ceiling slab
    bm_add_box(bm, (-15.0, -10.0, 4.28), (2.6, 0.45, 0.08), mat_idx=8) # office lamp
    # Massive main hypermarket vault safe + Silicon's desk + cash bags
    bm_add_beveled_box(bm, (-18.4, -12.2, 1.15), (1.85, 1.25, 2.20), bevel=0.05, mat_idx=15)
    bm_add_cyl(bm, (-18.2, -11.54, 1.25), 0.24, 0.24, 0.08, segments=16, mat_idx=16, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    bm_add_box(bm, (-14.2, -11.4, 0.45), (2.6, 1.1, 0.90), mat_idx=4)
    for bx in (-14.8, -14.1, -13.4):
        bm_add_beveled_box(bm, (bx, -11.4, 1.02), (0.48, 0.28, 0.22), bevel=0.02, mat_idx=10)

    add_signboard(bm, (4.0, 14.22, 6.2), 14.0, 3.3, "+Y", 4, 13)
    add_signboard(bm, (21.22, 4.0, 6.2), 12.0, 2.9, "+X", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_shop_lenta.glb")


def build_bld_shop_grilnitsa() -> None:
    """10x8x4.0m hollow walk-in shawarma bistro 'Грильница №0' with Arbat outdoor pergola & warm bulbs (Chapter 8)."""
    clear_scene()
    mats = _std_mats((0.16, 0.16, 0.18), roof_col=(0.92, 0.42, 0.10), trim_col=(0.92, 0.42, 0.10), tex_name="sign_grilnitsa.png")
    obj = new_mesh_obj("ShopGrilnitsa", mats)
    bm = bmesh.new()
    bm_add_hollow_shop_shell(bm, 10.0, 8.0, 3.9, 0.26, -2.5, 2.2, 2.5, 0, 7, 2, 6, 1)
    bm_add_box(bm, (0.0, 0.0, 3.55), (3.0, 0.4, 0.08), mat_idx=8)
    # Interior window high table + stools + shawarma grill + order counter
    bm_add_box(bm, (2.4, 2.9, 1.02), (2.4, 0.55, 0.08), mat_idx=2)
    for sx in (1.7, 3.1):
        bm_add_cyl(bm, (sx, 2.1, 0.36), 0.20, 0.20, 0.72, segments=10, mat_idx=4)
    bm_add_counter_desk(bm, (0.8, -1.6, 0.06), 3.6, 0.85, 2, 5, 4)
    bm_add_box(bm, (1.4, -3.1, 1.35), (1.1, 0.65, 1.4), mat_idx=4)
    bm_add_cyl(bm, (1.4, -2.9, 1.45), 0.18, 0.14, 0.75, segments=12, mat_idx=8)
    # Arbat street pergola awning on front right (+Y) with warm string bulbs & high tables
    for px in (-0.4, 4.6):
        bm_add_cyl(bm, (px, 6.8, 1.50), 0.06, 0.06, 3.0, segments=8, mat_idx=4)
    bm_add_box(bm, (2.1, 5.4, 3.02), (5.4, 3.0, 0.10), mat_idx=2)
    for bx in (0.2, 1.5, 2.8, 4.0):
        bm_add_cyl(bm, (bx, 6.75, 2.88), 0.06, 0.06, 0.10, segments=8, mat_idx=8)
    for tx in (1.0, 3.3):
        bm_add_cyl(bm, (tx, 5.6, 0.52), 0.06, 0.06, 1.04, segments=8, mat_idx=4)
        bm_add_cyl(bm, (tx, 5.6, 1.05), 0.42, 0.42, 0.05, segments=12, mat_idx=2)
    add_signboard(bm, (0.0, 4.15, 3.25), 6.8, 1.65, "+Y", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_shop_grilnitsa.glb")


def build_phase3_buildings() -> None:
    """New Barnaul 2.0 Phase 3 landmark buildings & upgraded story interiors."""
    # 1) bld_stalinka_arch.glb (26x14x17m Stalinka with REAL drive-through/walk-through courtyard archway!)
    clear_scene()
    mats = _std_mats((0.86, 0.68, 0.45), roof_col=(0.20, 0.32, 0.24), trim_col=(0.95, 0.91, 0.82))
    obj = new_mesh_obj("StalinkaArch", mats)
    bm = bmesh.new()
    # Ground floor split into LEFT wing (x: -13..-2.4) and RIGHT wing (x: +2.4..+13) leaving 4.8m wide x 4.3m tall archway!
    for sx in (-1.0, 1.0):
        wx = sx * 7.7
        bm_add_box(bm, (wx, 0.0, 2.15), (10.6, 14.4, 4.30), mat_idx=5)
        bm_add_box(bm, (wx, 0.0, 4.42), (10.9, 14.8, 0.26), mat_idx=2)
    # Archway vault ceiling, decorative side pilasters & keystone on both +Y and -Y facades
    bm_add_box(bm, (0.0, 0.0, 4.38), (5.0, 14.4, 0.24), mat_idx=5)
    for ay in (-7.05, 7.05):
        for ax in (-2.55, 2.55):
            bm_add_box(bm, (ax, ay, 2.15), (0.42, 0.26, 4.30), mat_idx=2)
        bm_add_beveled_box(bm, (0.0, ay, 4.42), (5.5, 0.34, 0.42), bevel=0.04, mat_idx=2)
        bm_add_beveled_box(bm, (0.0, ay * 1.01, 4.52), (0.68, 0.42, 0.72), bevel=0.04, mat_idx=2)  # keystone
    # Warm lamps inside the archway tunnel
    for ly in (-3.5, 3.5):
        bm_add_box(bm, (0.0, ly, 4.22), (0.55, 0.55, 0.08), mat_idx=8)
    # Upper 3 floors spanning full 26m width above arch (z: 4.5..16.2)
    bm_add_box(bm, (0.0, 0.0, 10.35), (26.0, 14.0, 11.7), mat_idx=0)
    for px in (-12.7, -5.2, -2.5, 2.5, 5.2, 12.7):
        bm_add_box(bm, (px, 7.05, 10.35), (0.52, 0.18, 11.5), mat_idx=2)
        bm_add_box(bm, (px, -7.05, 10.35), (0.52, 0.18, 11.5), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 16.45), (26.9, 14.9, 0.52), mat_idx=2)
    bm_add_taper_box(bm, (0.0, 0.0, 17.45), (26.2, 14.2), (20.8, 9.0), 1.6, mat_idx=1)
    for dx in (-7.2, 0.0, 7.2):
        _add_roof_dormer(bm, dx, 5.2, 16.65, 2.0, "+Y", 0, 1, 3, 2)
    _add_chimney(bm, -8.5, -2.5, 17.25, 2.1, 0.95, 0.95, 0, 2, 4)
    _add_chimney(bm, 8.5, -2.5, 17.25, 2.1, 0.95, 0.95, 0, 2, 4)
    # Ground floor windows on left/right wings + upper 3 floors full-width windows
    bm_add_window_facade(bm, 7.0, 23.2, 4, 3.7, 0.85, 7, "+Y", 3, 2, 2, win_w=1.5, win_h=2.0, skip_ground_indices=(2, 3, 4))
    bm_add_window_facade(bm, -7.0, 23.2, 4, 3.7, 0.85, 7, "-Y", 3, 2, 2, win_w=1.5, win_h=2.0, skip_ground_indices=(2, 3, 4))
    bm_add_window_facade(bm, -13.0, 11.0, 4, 3.7, 0.85, 3, "-X", 3, 2, 2, win_w=1.5, win_h=2.0)
    bm_add_window_facade(bm, 13.0, 11.0, 4, 3.7, 0.85, 3, "+X", 3, 2, 2, win_w=1.5, win_h=2.0)
    for f in range(1, 4):
        zc = 0.85 + f * 3.7
        for bx in (-7.5, 0.0, 7.5):
            bm_add_balcony(bm, (bx, 7.0, zc), 3.1, 1.12, 1.0, "+Y", 2, 4, 2)
    for dx in (-12.0, 12.0):
        _add_drainpipe(bm, dx, 7.0, 0.35, 16.2, "+Y", 4)
        _add_drainpipe(bm, dx, -7.0, 0.35, 16.2, "-Y", 4)
    finalize_bmesh(obj, bm)
    export_glb("bld_stalinka_arch.glb")

    # 2) bld_villa_silicon.glb (20x14x10.5m Elite 2000s boss mansion on Zmeinogorsky Tract for Ch.7)
    clear_scene()
    mats = _std_mats((0.86, 0.78, 0.66), roof_col=(0.20, 0.16, 0.15), trim_col=(0.94, 0.92, 0.88))
    obj = new_mesh_obj("VillaSilicon", mats)
    bm = bmesh.new()
    # Natural stone plinth + 2-story main mansion massing
    bm_add_box(bm, (0.0, 0.0, 0.55), (16.6, 13.4, 1.10), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 4.25), (16.0, 12.8, 6.50), mat_idx=0)
    # Stone quoins / corner pilasters & mid-floor belt
    bm_add_box(bm, (0.0, 0.0, 4.30), (16.3, 13.1, 0.24), mat_idx=2)
    for sx in (-7.95, 7.95):
        for sy in (-6.35, 6.35):
            bm_add_box(bm, (sx, sy, 4.25), (0.52, 0.52, 6.55), mat_idx=5)
    # Overhanging dark hipped roof + attic dormer + brick chimney
    bm_add_box(bm, (0.0, 0.0, 7.62), (17.2, 14.0, 0.32), mat_idx=2)
    bm_add_taper_box(bm, (0.0, 0.0, 9.05), (17.4, 14.2), (8.2, 4.8), 2.55, mat_idx=1)
    _add_roof_dormer(bm, 0.0, 5.2, 7.8, 2.6, "+Y", 0, 1, 3, 2)
    _add_chimney(bm, -4.8, -2.0, 8.8, 2.2, 0.95, 0.95, 5, 2, 4)
    # Grand columned front entrance portico (+Y) with 2nd-floor balcony terrace & warm spotlights
    bm_add_box(bm, (0.0, 7.8, 0.25), (6.4, 3.0, 0.50), mat_idx=5)
    bm_add_box(bm, (0.0, 7.5, 0.58), (5.8, 2.4, 0.20), mat_idx=2)
    for cx in (-2.6, 2.6):
        bm_add_cyl(bm, (cx, 8.6, 2.45), 0.24, 0.20, 3.7, segments=14, mat_idx=2)
        bm_add_box(bm, (cx, 8.6, 0.72), (0.64, 0.64, 0.28), mat_idx=5)
    bm_add_beveled_box(bm, (0.0, 7.7, 4.38), (6.8, 3.2, 0.32), bevel=0.03, mat_idx=2)
    bm_add_balcony(bm, (0.0, 6.4, 4.52), 6.2, 2.4, 1.05, "+Y", 2, 4, 4)
    # Wide oak/glass double entrance door + porch lamps
    bm_add_box(bm, (0.0, 6.44, 2.05), (2.4, 0.16, 2.8), mat_idx=4)
    bm_add_box(bm, (0.0, 6.49, 2.15), (1.8, 0.08, 2.2), mat_idx=3)
    for lx in (-1.6, 1.6):
        bm_add_box(bm, (lx, 6.55, 2.75), (0.22, 0.16, 0.36), mat_idx=8)
    # Attached open luxury carport / garage pavilion on +X side (for Silicon's armored Land Cruiser!)
    bm_add_box(bm, (10.8, -0.5, 0.12), (5.8, 8.4, 0.24), mat_idx=5)
    bm_add_box(bm, (10.8, -0.5, 3.65), (6.2, 8.8, 0.34), mat_idx=1)
    bm_add_box(bm, (10.8, -0.5, 3.45), (6.0, 8.6, 0.12), mat_idx=2)
    for py in (-4.4, 3.4):
        bm_add_cyl(bm, (13.4, py, 1.85), 0.18, 0.18, 3.4, segments=10, mat_idx=2)
    bm_add_box(bm, (10.8, -0.5, 3.36), (1.8, 0.45, 0.08), mat_idx=8)  # bright carport spotlight
    # Panoramic windows on all facades
    bm_add_window_facade(bm, 6.4, 14.0, 2, 3.2, 1.0, 4, "+Y", 3, 2, 5, win_w=1.85, win_h=1.95, skip_ground_indices=(1, 2))
    bm_add_window_facade(bm, -6.4, 14.0, 2, 3.2, 1.0, 4, "-Y", 3, 2, 5, win_w=1.85, win_h=1.95)
    bm_add_window_facade(bm, -8.0, 10.6, 2, 3.2, 1.0, 3, "-X", 3, 2, 5, win_w=1.75, win_h=1.90)
    bm_add_window_facade(bm, 8.0, 10.6, 2, 3.2, 1.0, 3, "+X", 3, 2, 5, win_w=1.75, win_h=1.90, skip_ground_indices=(0, 1, 2))
    finalize_bmesh(obj, bm)
    export_glb("bld_villa_silicon.glb")

    # 3) bld_hospital.glb (26x15x12.5m City Hospital #1 for player respawn in Center — Section 8.1)
    clear_scene()
    mats = _std_mats((0.90, 0.91, 0.92), roof_col=(0.24, 0.26, 0.29), trim_col=(0.78, 0.14, 0.16), tex_name="sign_hospital.png")
    m_red_glow = make_mat("HospitalCrossGlow", (0.94, 0.10, 0.12), roughness=0.20, emission=(1.0, 0.12, 0.14), emission_strength=3.2)
    mats.append(m_red_glow)  # 14
    obj = new_mesh_obj("CityHospital", mats)
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 0.40), (26.4, 15.4, 0.80), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 6.20), (26.0, 15.0, 11.20), mat_idx=0)
    # Red clinical accent bands & rooftop parapet
    bm_add_box(bm, (0.0, 0.0, 11.55), (26.3, 15.3, 0.55), mat_idx=2)
    bm_add_roof_parapet_and_vents(bm, 26.0, 15.0, 11.82, 0, 1, 4)
    # 3D illuminated Red Cross emblem on front parapet
    bm_add_box(bm, (0.0, 7.62, 12.65), (2.2, 0.22, 2.2), mat_idx=0)
    bm_add_box(bm, (0.0, 7.76, 12.65), (0.48, 0.10, 1.55), mat_idx=14)
    bm_add_box(bm, (0.0, 7.76, 12.65), (1.55, 0.10, 0.48), mat_idx=14)
    # Ambulance drop-off canopy + wide glass doors + ramp steps
    bm_add_box(bm, (0.0, 9.6, 0.14), (10.4, 4.2, 0.28), mat_idx=5)
    bm_add_beveled_box(bm, (0.0, 9.6, 4.15), (11.2, 4.6, 0.48), bevel=0.04, mat_idx=0)
    bm_add_box(bm, (0.0, 9.6, 3.88), (11.28, 4.68, 0.12), mat_idx=2)
    for cx in (-4.8, 4.8):
        bm_add_cyl(bm, (cx, 11.4, 2.05), 0.18, 0.18, 3.8, segments=10, mat_idx=4)
    for lx in (-2.5, 0.0, 2.5):
        bm_add_box(bm, (lx, 9.6, 3.82), (0.9, 0.35, 0.06), mat_idx=8)
    bm_add_box(bm, (0.0, 7.55, 1.80), (4.2, 0.16, 3.0), mat_idx=6)
    bm_add_box(bm, (0.0, 7.60, 1.80), (0.10, 0.12, 3.0), mat_idx=4)
    bm_add_window_facade(bm, 7.5, 24.0, 3, 3.4, 1.0, 7, "+Y", 3, 4, 5, win_w=1.85, win_h=1.75, skip_ground_indices=(2, 3, 4))
    bm_add_window_facade(bm, -7.5, 24.0, 3, 3.4, 1.0, 7, "-Y", 3, 4, 5, win_w=1.85, win_h=1.75)
    bm_add_window_facade(bm, -13.0, 12.6, 3, 3.4, 1.0, 4, "-X", 3, 4, 5, win_w=1.75, win_h=1.75)
    bm_add_window_facade(bm, 13.0, 12.6, 3, 3.4, 1.0, 4, "+X", 3, 4, 5, win_w=1.75, win_h=1.75)
    add_signboard(bm, (0.0, 11.95, 4.95), 8.8, 1.95, "+Y", 4, 13)
    finalize_bmesh(obj, bm)
    export_glb("bld_hospital.glb")

    # 4) bld_factory_warehouse.glb (24x14x7.5m Hollow Barnaulmash non-ferrous metal warehouse for Ch.5)
    clear_scene()
    mats = _std_mats((0.46, 0.48, 0.50), roof_col=(0.24, 0.25, 0.28), trim_col=(0.88, 0.64, 0.14))
    m_copper = make_mat("CopperCoil", (0.76, 0.40, 0.20), roughness=0.32, metallic=0.84)
    m_alum = make_mat("AlumIngot", (0.78, 0.80, 0.84), roughness=0.28, metallic=0.88)
    m_wood = make_mat("PalletWood", (0.58, 0.42, 0.24), roughness=0.84)
    mats.extend([m_copper, m_alum, m_wood])  # 13=CopperCoil, 14=AlumIngot, 15=PalletWood
    obj = new_mesh_obj("FactoryWarehouse", mats)
    bm = bmesh.new()
    # Hollow walk-in/drive-in warehouse shell with 5.0m wide x 4.4m tall open loading bay on +Y
    bm_add_hollow_shop_shell(bm, 24.0, 14.0, 7.2, 0.40, 0.0, 5.0, 4.4, 0, 5, 2, 3, 1)
    # Exterior corrugated structural ribs
    for rx in range(-10, 11, 4):
        bm_add_box(bm, (float(rx), -7.08, 3.6), (0.35, 0.18, 7.2), mat_idx=4)
    # Interior yellow overhead crane bridge beam + hanging hook
    bm_add_box(bm, (0.0, -1.5, 6.15), (23.0, 0.65, 0.55), mat_idx=2)
    bm_add_box(bm, (2.2, -1.5, 5.65), (1.1, 0.85, 0.45), mat_idx=4)
    bm_add_cyl(bm, (2.2, -1.5, 4.45), 0.03, 0.03, 2.0, segments=6, mat_idx=4)
    # High-bay industrial lamps
    for lx in (-6.5, 0.0, 6.5):
        bm_add_box(bm, (lx, -1.0, 6.75), (2.2, 0.5, 0.12), mat_idx=8)
    # Pallets with copper coils & aluminum ingots inside (left & back bays, clear center lane for GAZelle!)
    for px, py in ((-8.2, -3.8), (-5.8, -3.8), (-8.2, -1.2), (6.5, -3.8), (8.8, -3.8)):
        bm_add_box(bm, (px, py, 0.14), (1.45, 1.45, 0.16), mat_idx=15)
        bm_add_cyl(bm, (px - 0.28, py, 0.62), 0.34, 0.34, 0.80, segments=14, mat_idx=13)
        bm_add_cyl(bm, (px + 0.32, py, 0.52), 0.28, 0.28, 0.60, segments=14, mat_idx=14)
    finalize_bmesh(obj, bm)
    export_glb("bld_factory_warehouse.glb")

    # 5-7) Also rebuild upgraded walk-in interiors for Ch.6, Ch.8, Ch.9-10
    build_bld_shop_seven()
    build_bld_shop_lenta()
    build_bld_shop_grilnitsa()


# ---------------------------------------------------------------------------
# 3. CITY, YARD & PARK PROPS
# ---------------------------------------------------------------------------

def build_props() -> None:
    # 1) prop_pine.glb
    clear_scene()
    m_bark = make_mat("PineBark", (0.36, 0.22, 0.14), roughness=0.90)
    m_needle = make_mat("PineNeedle", (0.11, 0.28, 0.14), roughness=0.82)
    obj = new_mesh_obj("PineTree", [m_bark, m_needle])
    bm = bmesh.new()
    bm_add_cyl(bm, (0.0, 0.0, 3.8), 0.28, 0.11, 7.6, segments=10, mat_idx=0)
    for z, r, h in ((4.7, 2.2, 2.8), (6.4, 1.75, 2.6), (7.9, 1.3, 2.4), (9.3, 0.78, 2.0)):
        bm_add_cyl(bm, (0.0, 0.0, z), r, 0.06, h, segments=10, mat_idx=1)
    finalize_bmesh(obj, bm)
    export_glb("prop_pine.glb")

    # 2) prop_birch.glb
    clear_scene()
    m_birch = make_mat("BirchBark", (0.90, 0.89, 0.86), roughness=0.85)
    m_mark = make_mat("BirchMark", (0.15, 0.15, 0.16), roughness=0.90)
    m_leaf = make_mat("BirchLeaf", (0.28, 0.56, 0.20), roughness=0.78)
    obj = new_mesh_obj("BirchTree", [m_birch, m_mark, m_leaf])
    bm = bmesh.new()
    bm_add_cyl(bm, (0.0, 0.0, 3.2), 0.19, 0.09, 6.4, segments=10, mat_idx=0)
    for mz in (1.1, 2.0, 3.0, 4.1):
        bm_add_cyl(bm, (0.0, 0.0, mz), 0.18, 0.175, 0.16, segments=10, mat_idx=1)
    for cx, cy, cz, r in ((0.0, 0.0, 6.4, 1.75), (-0.8, 0.6, 5.6, 1.35), (0.85, -0.5, 5.8, 1.35), (0.2, 0.7, 7.2, 1.15)):
        bm_add_beveled_box(bm, (cx, cy, cz), (r * 1.6, r * 1.6, r * 1.4), bevel=0.35, mat_idx=2, rot_euler=(0.3, 0.4, 0.2))
    finalize_bmesh(obj, bm)
    export_glb("prop_birch.glb")

    # 3) prop_streetlight.glb
    clear_scene()
    m_pole = make_mat("LampPole", (0.24, 0.26, 0.28), roughness=0.48, metallic=0.74)
    m_bulb = make_mat("LampBulb", (1.0, 0.92, 0.72), roughness=0.15, emission=(1.0, 0.90, 0.66), emission_strength=3.5)
    obj = new_mesh_obj("StreetLight", [m_pole, m_bulb])
    bm = bmesh.new()
    bm_add_cyl(bm, (0.0, 0.0, 0.3), 0.16, 0.12, 0.6, segments=10, mat_idx=0)
    bm_add_cyl(bm, (0.0, 0.0, 3.3), 0.09, 0.06, 6.0, segments=10, mat_idx=0)
    bm_add_box(bm, (0.0, 0.65, 6.35), (0.10, 1.45, 0.10), mat_idx=0, rot_euler=(0.18, 0.0, 0.0))
    bm_add_beveled_box(bm, (0.0, 1.32, 6.46), (0.32, 0.56, 0.14), bevel=0.03, mat_idx=0)
    bm_add_box(bm, (0.0, 1.32, 6.38), (0.26, 0.44, 0.06), mat_idx=1)
    finalize_bmesh(obj, bm)
    export_glb("prop_streetlight.glb")

    # 4) prop_tram_stop.glb
    clear_scene()
    m_frame = make_mat("StopFrame", (0.22, 0.25, 0.30), roughness=0.48, metallic=0.68)
    m_glass = make_mat("StopGlass", (0.45, 0.62, 0.72), roughness=0.12, alpha=0.42)
    m_bench = make_mat("StopBench", (0.58, 0.38, 0.18), roughness=0.70)
    m_sign = make_mat("StopSign", (0.94, 0.78, 0.14), roughness=0.45)
    obj = new_mesh_obj("TramStop", [m_frame, m_glass, m_bench, m_sign])
    bm = bmesh.new()
    for px in (-2.0, 2.0):
        bm_add_cyl(bm, (px, -0.7, 1.2), 0.05, 0.05, 2.4, segments=8, mat_idx=0)
        bm_add_cyl(bm, (px, 0.7, 1.2), 0.05, 0.05, 2.4, segments=8, mat_idx=0)
    bm_add_beveled_box(bm, (0.0, 0.0, 2.45), (4.4, 1.8, 0.12), bevel=0.02, mat_idx=0)
    bm_add_box(bm, (0.0, -0.72, 1.25), (3.8, 0.04, 2.0), mat_idx=1)
    bm_add_box(bm, (-2.0, 0.0, 1.25), (0.04, 1.25, 2.0), mat_idx=1)
    bm_add_box(bm, (2.0, 0.0, 1.25), (0.04, 1.25, 2.0), mat_idx=1)
    bm_add_box(bm, (0.0, -0.35, 0.48), (2.8, 0.45, 0.08), mat_idx=2)
    bm_add_cyl(bm, (2.45, 0.6, 1.45), 0.04, 0.04, 2.9, segments=8, mat_idx=0)
    bm_add_box(bm, (2.45, 0.6, 2.65), (0.48, 0.06, 0.62), mat_idx=3)
    finalize_bmesh(obj, bm)
    export_glb("prop_tram_stop.glb")

    # 5) prop_bench.glb (park/yard wooden bench)
    clear_scene()
    m_wood = make_mat("BenchWood", (0.56, 0.36, 0.18), roughness=0.72)
    m_iron = make_mat("BenchIron", (0.14, 0.15, 0.16), roughness=0.52, metallic=0.65)
    obj = new_mesh_obj("ParkBench", [m_wood, m_iron])
    bm = bmesh.new()
    for lx in (-0.75, 0.75):
        bm_add_box(bm, (lx, 0.0, 0.22), (0.07, 0.50, 0.44), mat_idx=1)
        bm_add_box(bm, (lx, -0.24, 0.62), (0.07, 0.07, 0.56), mat_idx=1, rot_euler=(0.18, 0.0, 0.0))
    for sy in (-0.14, 0.0, 0.14):
        bm_add_beveled_box(bm, (0.0, sy, 0.44), (1.76, 0.11, 0.04), bevel=0.008, mat_idx=0)
    for bz in (0.62, 0.78):
        bm_add_beveled_box(bm, (0.0, -0.24, bz), (1.76, 0.04, 0.11), bevel=0.008, mat_idx=0, rot_euler=(0.18, 0.0, 0.0))
    finalize_bmesh(obj, bm)
    export_glb("prop_bench.glb")

    # 6) prop_trashbin.glb
    clear_scene()
    m_bin = make_mat("BinMetal", (0.20, 0.34, 0.22), roughness=0.58, metallic=0.45)
    m_dark = make_mat("BinDark", (0.12, 0.12, 0.14), roughness=0.65, metallic=0.55)
    obj = new_mesh_obj("TrashBin", [m_bin, m_dark])
    bm = bmesh.new()
    bm_add_cyl(bm, (0.0, 0.0, 0.42), 0.22, 0.26, 0.76, segments=12, mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 0.04), (0.36, 0.36, 0.08), mat_idx=1)
    bm_add_cyl(bm, (0.0, 0.0, 0.83), 0.27, 0.27, 0.06, segments=12, mat_idx=1)
    finalize_bmesh(obj, bm)
    export_glb("prop_trashbin.glb")

    # 7) prop_fence_po2.glb (4.0m iconic Soviet concrete diamond fence ПО-2)
    clear_scene()
    m_conc = make_mat("PO2Concrete", (0.64, 0.63, 0.60), roughness=0.88)
    obj = new_mesh_obj("FencePO2", [m_conc])
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 1.25), (3.92, 0.16, 2.50), mat_idx=0)
    bm_add_box(bm, (-1.96, 0.0, 1.35), (0.24, 0.26, 2.70), mat_idx=0)
    bm_add_box(bm, (1.96, 0.0, 1.35), (0.24, 0.26, 2.70), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 2.52), (4.0, 0.22, 0.14), mat_idx=0)
    for dx in (-1.3, -0.45, 0.45, 1.3):
        bm_add_box(bm, (dx, 0.09, 1.35), (0.50, 0.06, 0.50), mat_idx=0, rot_euler=(0.0, math.pi * 0.25, 0.0))
        bm_add_box(bm, (dx, -0.09, 1.35), (0.50, 0.06, 0.50), mat_idx=0, rot_euler=(0.0, math.pi * 0.25, 0.0))
    finalize_bmesh(obj, bm)
    export_glb("prop_fence_po2.glb")

    # 8) prop_yard_fence.glb (3.0m low courtyard green/yellow railing)
    clear_scene()
    m_grn = make_mat("YardGreen", (0.18, 0.48, 0.22), roughness=0.55, metallic=0.25)
    m_yel = make_mat("YardYellow", (0.86, 0.72, 0.16), roughness=0.55, metallic=0.25)
    obj = new_mesh_obj("YardFence", [m_grn, m_yel])
    bm = bmesh.new()
    for px in (-1.45, 0.0, 1.45):
        bm_add_box(bm, (px, 0.0, 0.40), (0.06, 0.06, 0.80), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 0.72), (3.0, 0.05, 0.06), mat_idx=1)
    bm_add_box(bm, (0.0, 0.0, 0.24), (3.0, 0.05, 0.06), mat_idx=0)
    for bx in (-1.0, -0.5, 0.5, 1.0):
        bm_add_box(bm, (bx, 0.0, 0.48), (0.04, 0.04, 0.48), mat_idx=1)
    finalize_bmesh(obj, bm)
    export_glb("prop_yard_fence.glb")

    # 9) prop_playground.glb (courtyard slide + swing + sandbox cluster ~5x4m)
    clear_scene()
    m_red = make_mat("PlayRed", (0.82, 0.20, 0.16), roughness=0.45)
    m_blu = make_mat("PlayBlue", (0.18, 0.45, 0.82), roughness=0.45)
    m_yel = make_mat("PlayYellow", (0.92, 0.76, 0.16), roughness=0.45)
    m_sand = make_mat("PlaySand", (0.82, 0.74, 0.52), roughness=0.92)
    obj = new_mesh_obj("Playground", [m_red, m_blu, m_yel, m_sand])
    bm = bmesh.new()
    # Sandbox
    bm_add_box(bm, (-1.4, 0.8, 0.14), (2.2, 2.2, 0.28), mat_idx=2)
    bm_add_box(bm, (-1.4, 0.8, 0.22), (1.95, 1.95, 0.18), mat_idx=3)
    # Swing A-frame
    for sx in (0.6, 2.6):
        bm_add_cyl(bm, (sx, -0.5, 1.25), 0.05, 0.05, 2.5, segments=8, mat_idx=0, rot_euler=(0.25, 0.0, 0.0))
        bm_add_cyl(bm, (sx, -1.5, 1.25), 0.05, 0.05, 2.5, segments=8, mat_idx=0, rot_euler=(-0.25, 0.0, 0.0))
    bm_add_cyl(bm, (1.6, -1.0, 2.40), 0.05, 0.05, 2.2, segments=8, mat_idx=1, rot_euler=(0.0, math.pi * 0.5, 0.0))
    bm_add_box(bm, (1.6, -1.0, 0.55), (0.55, 0.28, 0.05), mat_idx=2)
    # Slide
    bm_add_box(bm, (-1.4, -1.2, 1.45), (0.9, 0.9, 0.10), mat_idx=1)
    for px in (-1.8, -1.0):
        for py in (-1.6, -0.8):
            bm_add_box(bm, (px, py, 0.72), (0.07, 0.07, 1.45), mat_idx=0)
    bm_add_box(bm, (-0.1, -1.2, 0.78), (2.1, 0.65, 0.08), mat_idx=2, rot_euler=(0.0, 0.62, 0.0))
    finalize_bmesh(obj, bm)
    export_glb("prop_playground.glb")

    # 10) prop_dumpster.glb
    clear_scene()
    m_dump = make_mat("DumpGreen", (0.18, 0.32, 0.20), roughness=0.65, metallic=0.40)
    m_lid = make_mat("DumpDark", (0.12, 0.13, 0.14), roughness=0.60, metallic=0.45)
    obj = new_mesh_obj("Dumpster", [m_dump, m_lid])
    bm = bmesh.new()
    bm_add_taper_box(bm, (0.0, 0.0, 0.65), (1.1, 0.95), (1.28, 1.10), 1.05, mat_idx=0)
    bm_add_beveled_box(bm, (0.0, 0.0, 1.22), (1.32, 1.14, 0.10), bevel=0.02, mat_idx=1)
    for wx in (-0.48, 0.48):
        for wy in (-0.38, 0.38):
            bm_add_cyl(bm, (wx, wy, 0.08), 0.08, 0.08, 0.06, segments=8, mat_idx=1, rot_euler=(0.0, math.pi * 0.5, 0.0))
    finalize_bmesh(obj, bm)
    export_glb("prop_dumpster.glb")

    # 11) prop_traffic_light.glb
    clear_scene()
    m_pole = make_mat("TLPole", (0.20, 0.22, 0.24), roughness=0.48, metallic=0.72)
    m_red = make_mat("TLRed", (0.95, 0.10, 0.08), roughness=0.2, emission=(1.0, 0.12, 0.08), emission_strength=2.4)
    m_yel = make_mat("TLYel", (0.95, 0.72, 0.10), roughness=0.2, emission=(1.0, 0.75, 0.12), emission_strength=1.2)
    m_grn = make_mat("TLGrn", (0.12, 0.92, 0.30), roughness=0.2, emission=(0.14, 0.95, 0.32), emission_strength=2.6)
    obj = new_mesh_obj("TrafficLight", [m_pole, m_red, m_yel, m_grn])
    bm = bmesh.new()
    bm_add_cyl(bm, (0.0, 0.0, 2.7), 0.09, 0.07, 5.4, segments=10, mat_idx=0)
    bm_add_box(bm, (0.0, 1.3, 5.2), (0.08, 2.7, 0.08), mat_idx=0)
    bm_add_beveled_box(bm, (0.0, 2.1, 4.95), (0.28, 0.32, 0.95), bevel=0.03, mat_idx=0)
    bm_add_cyl(bm, (0.0, 2.27, 5.24), 0.09, 0.09, 0.04, segments=10, mat_idx=1, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    bm_add_cyl(bm, (0.0, 2.27, 4.95), 0.09, 0.09, 0.04, segments=10, mat_idx=2, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    bm_add_cyl(bm, (0.0, 2.27, 4.66), 0.09, 0.09, 0.04, segments=10, mat_idx=3, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    finalize_bmesh(obj, bm)
    export_glb("prop_traffic_light.glb")

    # 12) prop_kiosk_news.glb (small street kiosk "Пресса / Роспечать")
    clear_scene()
    m_body = make_mat("KioskBody", (0.18, 0.32, 0.54), roughness=0.55)
    m_trim = make_mat("KioskTrim", (0.90, 0.72, 0.16), roughness=0.45)
    m_win = make_mat("KioskGlass", (0.22, 0.34, 0.44), roughness=0.14, emission=(0.95, 0.85, 0.58), emission_strength=0.35)
    obj = new_mesh_obj("NewsKiosk", [m_body, m_trim, m_win])
    bm = bmesh.new()
    bm_add_box(bm, (0.0, 0.0, 1.35), (2.6, 2.2, 2.7), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 2.82), (2.9, 2.5, 0.25), mat_idx=1)
    bm_add_box(bm, (0.0, 1.12, 1.55), (1.8, 0.06, 1.1), mat_idx=2)
    bm_add_box(bm, (0.0, 1.25, 0.96), (2.0, 0.32, 0.08), mat_idx=1)
    finalize_bmesh(obj, bm)
    export_glb("prop_kiosk_news.glb")

    # 13) prop_gazebo.glb (Nagorny Park rotunda gazebo)
    clear_scene()
    m_stone = make_mat("GazeboStone", (0.88, 0.85, 0.78), roughness=0.75)
    m_roof = make_mat("GazeboRoof", (0.20, 0.34, 0.26), roughness=0.55)
    obj = new_mesh_obj("Gazebo", [m_stone, m_roof])
    bm = bmesh.new()
    bm_add_cyl(bm, (0.0, 0.0, 0.20), 3.1, 2.9, 0.40, segments=12, mat_idx=0)
    for i in range(6):
        a = i * math.pi / 3.0
        bm_add_cyl(bm, (math.cos(a) * 2.4, math.sin(a) * 2.4, 1.85), 0.16, 0.14, 2.9, segments=10, mat_idx=0)
    bm_add_cyl(bm, (0.0, 0.0, 3.35), 2.9, 2.9, 0.25, segments=12, mat_idx=0)
    bm_add_cyl(bm, (0.0, 0.0, 4.30), 3.1, 0.15, 1.7, segments=12, mat_idx=1)
    finalize_bmesh(obj, bm)
    export_glb("prop_gazebo.glb")

    # 14) prop_power_pole.glb (concrete power line pole)
    clear_scene()
    m_conc = make_mat("PoleConc", (0.62, 0.61, 0.58), roughness=0.88)
    m_metal = make_mat("PoleMetal", (0.22, 0.24, 0.26), roughness=0.55, metallic=0.65)
    obj = new_mesh_obj("PowerPole", [m_conc, m_metal])
    bm = bmesh.new()
    bm_add_cyl(bm, (0.0, 0.0, 4.2), 0.18, 0.12, 8.4, segments=8, mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 7.8), (1.9, 0.10, 0.10), mat_idx=1)
    bm_add_box(bm, (0.0, 0.0, 7.1), (1.5, 0.10, 0.10), mat_idx=1)
    finalize_bmesh(obj, bm)
    export_glb("prop_power_pole.glb")
