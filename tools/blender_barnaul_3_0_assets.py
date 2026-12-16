"""Barnaul 3.0 additional 3D buildings & props generator for Blender 5.3+."""
import math
import os
import sys
from pathlib import Path

import bmesh
import bpy

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

from blender_common import (
    add_signboard,
    bm_add_balcony,
    bm_add_beveled_box,
    bm_add_box,
    bm_add_cyl,
    bm_add_detailed_window,
    bm_add_entrance_porch,
    bm_add_roof_parapet_and_vents,
    bm_add_taper_box,
    bm_add_window_facade,
    clear_scene,
    export_glb,
    finalize_bmesh,
    make_mat,
    new_mesh_obj,
)


def _std_mats(wall_col, roof_col=(0.24, 0.25, 0.28), trim_col=(0.82, 0.80, 0.76), accent_col=(0.22, 0.45, 0.65)):
    return [
        make_mat("Wall", wall_col, roughness=0.82),                                                        # 0
        make_mat("Roof", roof_col, roughness=0.78),                                                        # 1
        make_mat("Trim", trim_col, roughness=0.65),                                                        # 2
        make_mat("Window", (0.14, 0.22, 0.30), roughness=0.14, emission=(0.95, 0.85, 0.55), emission_strength=0.25), # 3
        make_mat("DarkMetal", (0.15, 0.16, 0.18), roughness=0.52, metallic=0.50),                          # 4
        make_mat("Plinth", (0.34, 0.34, 0.35), roughness=0.90),                                            # 5
        make_mat("GlassAtrium", (0.24, 0.42, 0.54), roughness=0.10, metallic=0.15, alpha=0.55),            # 6
        make_mat("Accent", accent_col, roughness=0.58),                                                    # 7
        make_mat("LampWarm", (1.0, 0.92, 0.72), roughness=0.20, emission=(1.0, 0.90, 0.68), emission_strength=3.0),  # 8
        make_mat("BrickRed", (0.62, 0.24, 0.18), roughness=0.84),                                          # 9
        make_mat("WoodWarm", (0.52, 0.34, 0.20), roughness=0.78),                                          # 10
        make_mat("WhiteStripe", (0.92, 0.92, 0.90), roughness=0.65),                                       # 11
    ]


def build_panel12_modern() -> None:
    """1) bld_panel12_modern.glb (26x18x38m) — 12-story modern/late-Soviet apartment tower."""
    clear_scene()
    mats = _std_mats((0.84, 0.81, 0.76), roof_col=(0.24, 0.25, 0.27), trim_col=(0.88, 0.86, 0.82), accent_col=(0.74, 0.36, 0.24))
    obj = new_mesh_obj("Panel12Modern", mats)
    bm = bmesh.new()

    bm_add_box(bm, (0.0, 0.0, 0.5), (26.4, 18.4, 1.0), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 19.0), (26.0, 18.0, 36.8), mat_idx=0)
    # Two-tone modern facade vertical bands
    for bx in (-11.8, -3.9, 3.9, 11.8):
        bm_add_box(bm, (bx, 9.04, 19.0), (2.2, 0.12, 36.2), mat_idx=7)
        bm_add_box(bm, (bx, -9.04, 19.0), (2.2, 0.12, 36.2), mat_idx=7)
    # Horizontal floor belt bands every 3 floors
    for f in (3, 6, 9, 12):
        fz = 0.8 + f * 2.95
        bm_add_box(bm, (0.0, 0.0, fz), (26.2, 18.2, 0.16), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 37.55), (26.6, 18.6, 0.42), mat_idx=5)
    bm_add_roof_parapet_and_vents(bm, 26.0, 18.0, 37.75, 0, 1, 4, with_elevator_boxes=True)

    # Windows on all 4 sides (12 floors)
    bm_add_window_facade(bm, 9.0, 23.0, 12, 2.95, 0.9, 8, "+Y", 3, 2, 5, skip_ground_indices=(3, 4))
    bm_add_window_facade(bm, -9.0, 23.0, 12, 2.95, 0.9, 8, "-Y", 3, 2, 5)
    bm_add_window_facade(bm, -13.0, 15.0, 12, 2.95, 0.9, 4, "-X", 3, 2, 5)
    bm_add_window_facade(bm, 13.0, 15.0, 12, 2.95, 0.9, 4, "+X", 3, 2, 5)

    # Glazed loggias & balconies
    for f in range(1, 12):
        zc = 0.9 + f * 2.95 + 0.05
        for idx, bx in enumerate((-7.8, 0.0, 7.8)):
            bm_add_balcony(bm, (bx, 9.0, zc), 3.1, 1.15, 1.05, "+Y", 5, 4, 7 if (idx + f) % 2 == 0 else 2)
            bm_add_balcony(bm, (bx, -9.0, zc), 3.1, 1.15, 1.05, "-Y", 5, 4, 2)

    bm_add_entrance_porch(bm, (0.0, 0.0), 9.0, "+Y", 5, 4, 4, 8, door_w=2.4)
    finalize_bmesh(obj, bm)
    export_glb("bld_panel12_modern.glb")


def build_panel5_brick() -> None:
    """2) bld_panel5_brick.glb (28x15x16m) — 5-story brick residential block with pitched roof."""
    clear_scene()
    mats = _std_mats((0.68, 0.34, 0.25), roof_col=(0.24, 0.34, 0.26), trim_col=(0.88, 0.85, 0.78), accent_col=(0.82, 0.74, 0.58))
    obj = new_mesh_obj("Panel5Brick", mats)
    bm = bmesh.new()

    bm_add_box(bm, (0.0, 0.0, 0.4), (28.3, 15.3, 0.8), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 7.65), (28.0, 15.0, 14.3), mat_idx=0)
    # Brick cornice + pitched hipped roof
    bm_add_box(bm, (0.0, 0.0, 14.95), (28.6, 15.6, 0.35), mat_idx=2)
    bm_add_taper_box(bm, (0.0, 0.0, 16.05), (28.4, 15.4), (22.0, 2.0), 1.9, mat_idx=1)

    bm_add_window_facade(bm, 7.5, 25.0, 5, 2.82, 0.75, 8, "+Y", 3, 2, 5, skip_ground_indices=(2, 5))
    bm_add_window_facade(bm, -7.5, 25.0, 5, 2.82, 0.75, 8, "-Y", 3, 2, 5)
    bm_add_window_facade(bm, -14.0, 11.5, 5, 2.82, 0.75, 3, "-X", 3, 2, 5)
    bm_add_window_facade(bm, 14.0, 11.5, 5, 2.82, 0.75, 3, "+X", 3, 2, 5)

    for f in range(1, 5):
        zc = 0.75 + f * 2.82 + 0.05
        for bx in (-9.2, -3.0, 3.0, 9.2):
            bm_add_balcony(bm, (bx, 7.5, zc), 2.8, 1.1, 0.96, "+Y", 5, 4, 2)
    for ex in (-6.5, 6.5):
        bm_add_entrance_porch(bm, (ex, 0.0), 7.5, "+Y", 5, 4, 4, 8)

    finalize_bmesh(obj, bm)
    export_glb("bld_panel5_brick.glb")


def build_railway_station() -> None:
    """3) bld_railway_station.glb (46x22x18m) — Barnaul Railway Station (Pobedy Square)."""
    clear_scene()
    mats = _std_mats((0.88, 0.84, 0.74), roof_col=(0.24, 0.36, 0.32), trim_col=(0.95, 0.93, 0.88), accent_col=(0.24, 0.48, 0.68))
    obj = new_mesh_obj("RailwayStation", mats)
    bm = bmesh.new()

    # Granitic plinth & main wings
    bm_add_box(bm, (0.0, 0.0, 0.45), (46.6, 22.6, 0.9), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 5.5), (46.0, 18.0, 10.2), mat_idx=0)
    # Taller central portico hall
    bm_add_box(bm, (0.0, 0.6, 7.2), (18.0, 20.4, 13.6), mat_idx=0)
    bm_add_box(bm, (0.0, 0.6, 14.15), (18.8, 21.2, 0.5), mat_idx=2)
    # Clock pediment & roof spire
    bm_add_taper_box(bm, (0.0, 0.6, 15.65), (17.5, 19.5), (4.5, 12.0), 2.5, mat_idx=1)
    bm_add_box(bm, (0.0, 10.5, 13.2), (3.8, 0.5, 3.8), mat_idx=2)
    bm_add_cyl(bm, (0.0, 10.82, 13.2), 1.35, 1.35, 0.16, segments=18, mat_idx=11, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    bm_add_cyl(bm, (0.0, 0.6, 17.6), 0.35, 0.08, 2.2, segments=8, mat_idx=4)

    # Neoclassical columns along +Y main square portico
    for cx in (-7.2, -4.4, -1.6, 1.6, 4.4, 7.2):
        bm_add_cyl(bm, (cx, 10.9, 6.2), 0.46, 0.40, 11.4, segments=12, mat_idx=2)
    bm_add_box(bm, (0.0, 10.9, 12.1), (17.2, 1.6, 0.9), mat_idx=2)

    # Tall arched facade glazing in central hall + side wing windows
    for gx in (-4.8, 0.0, 4.8):
        bm_add_detailed_window(bm, (gx, 10.78, 5.6), 3.0, 7.2, "+Y", 3, 2, 2, mullions=True)
        bm_add_detailed_window(bm, (gx, -9.6, 7.6), 3.0, 5.2, "-Y", 3, 2, 2, mullions=True)
    bm_add_window_facade(bm, 9.0, 12.0, 2, 4.2, 1.6, 4, "+Y", 3, 2, 5, win_w=2.0, win_h=2.5)
    for wx in (-19.0, -15.5, -12.0, 12.0, 15.5, 19.0):
        bm_add_detailed_window(bm, (wx, 9.0, 3.4), 2.0, 2.8, "+Y", 3, 2, 5)
        bm_add_detailed_window(bm, (wx, 9.0, 7.6), 2.0, 2.6, "+Y", 3, 2, 5)
    bm_add_window_facade(bm, -9.0, 42.0, 2, 4.2, 1.6, 11, "-Y", 3, 2, 5, win_w=2.1, win_h=2.5)
    bm_add_window_facade(bm, -23.0, 14.0, 2, 4.2, 1.6, 3, "-X", 3, 2, 5, win_w=2.0, win_h=2.5)
    bm_add_window_facade(bm, 23.0, 14.0, 2, 4.2, 1.6, 3, "+X", 3, 2, 5, win_w=2.0, win_h=2.5)

    # Rear platform canopy (-Y)
    bm_add_box(bm, (0.0, -11.2, 4.2), (44.0, 4.4, 0.25), mat_idx=4)
    for px in (-18.0, -9.0, 0.0, 9.0, 18.0):
        bm_add_cyl(bm, (px, -12.8, 2.1), 0.16, 0.16, 4.2, segments=8, mat_idx=4)

    # Warm entrance lanterns
    for lx in (-5.8, 5.8):
        bm_add_box(bm, (lx, 11.2, 3.2), (0.35, 0.35, 0.45), mat_idx=8)

    finalize_bmesh(obj, bm)
    export_glb("bld_railway_station.glb")


def build_mall_galaxy() -> None:
    """4) bld_mall_galaxy.glb (54x36x16m) — Large modern Barnaul shopping mall (Galaxy/Evropa)."""
    clear_scene()
    mats = _std_mats((0.26, 0.29, 0.34), roof_col=(0.20, 0.22, 0.24), trim_col=(0.82, 0.84, 0.88), accent_col=(0.86, 0.28, 0.22))
    obj = new_mesh_obj("MallGalaxy", mats)
    bm = bmesh.new()

    bm_add_box(bm, (0.0, 0.0, 0.35), (54.4, 36.4, 0.7), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 7.6), (54.0, 36.0, 14.2), mat_idx=0)
    # Bright modern cladding panels on front & sides
    for i, px in enumerate(range(-24, 25, 6)):
        m = 7 if i % 2 == 0 else 2
        bm_add_box(bm, (float(px), 18.05, 11.5), (5.4, 0.16, 5.8), mat_idx=m)
    # Central glazed atrium + cantilevered canopy
    bm_add_box(bm, (0.0, 18.12, 6.2), (18.0, 0.35, 11.2), mat_idx=6)
    bm_add_box(bm, (0.0, 19.8, 4.6), (20.5, 3.8, 0.45), mat_idx=7)
    for sx in (-8.5, 0.0, 8.5):
        bm_add_cyl(bm, (sx, 21.3, 2.3), 0.22, 0.22, 4.6, segments=10, mat_idx=4)
    # Side display windows & roof HVAC units
    for sx in (-20.0, -10.0, 10.0, 20.0):
        bm_add_box(bm, (sx, 18.04, 3.2), (6.5, 0.12, 4.2), mat_idx=6)
    bm_add_box(bm, (0.0, 0.0, 14.95), (54.4, 36.4, 0.45), mat_idx=4)
    bm_add_roof_parapet_and_vents(bm, 54.0, 36.0, 15.18, 0, 1, 4, with_elevator_boxes=True)
    # Glowing mall roof fascia
    bm_add_box(bm, (0.0, 18.2, 13.6), (22.0, 0.25, 1.4), mat_idx=8)

    finalize_bmesh(obj, bm)
    export_glb("bld_mall_galaxy.glb")


def build_school_kindergarten() -> None:
    """5) bld_school_kindergarten.glb (38x24x12m) — Soviet H-shaped 3-story school."""
    clear_scene()
    mats = _std_mats((0.88, 0.78, 0.56), roof_col=(0.28, 0.28, 0.30), trim_col=(0.92, 0.90, 0.85), accent_col=(0.72, 0.28, 0.22))
    obj = new_mesh_obj("SchoolKindergarten", mats)
    bm = bmesh.new()

    bm_add_box(bm, (0.0, 0.0, 0.35), (38.4, 24.4, 0.7), mat_idx=5)
    # H-shaped wings: two long side wings + central hall bar
    bm_add_box(bm, (-13.0, 0.0, 5.8), (12.0, 24.0, 10.6), mat_idx=0)
    bm_add_box(bm, (13.0, 0.0, 5.8), (12.0, 24.0, 10.6), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 5.8), (16.0, 13.0, 10.6), mat_idx=0)
    # Cornices
    bm_add_box(bm, (-13.0, 0.0, 11.25), (12.5, 24.5, 0.36), mat_idx=2)
    bm_add_box(bm, (13.0, 0.0, 11.25), (12.5, 24.5, 0.36), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 11.25), (16.2, 13.5, 0.36), mat_idx=2)

    # Large classroom windows
    bm_add_window_facade(bm, 6.5, 13.0, 3, 3.2, 1.1, 4, "+Y", 3, 2, 5, win_w=2.1, win_h=1.9, skip_ground_indices=(1, 2))
    bm_add_window_facade(bm, -6.5, 13.0, 3, 3.2, 1.1, 4, "-Y", 3, 2, 5, win_w=2.1, win_h=1.9)
    for wx in (-13.0, 13.0):
        for f in range(3):
            wz = 1.6 + f * 3.2 + 0.6
            for cx in (wx - 3.0, wx + 3.0):
                bm_add_detailed_window(bm, (cx, 12.0, wz), 2.2, 1.9, "+Y", 3, 2, 5)
                bm_add_detailed_window(bm, (cx, -12.0, wz), 2.2, 1.9, "-Y", 3, 2, 5)

    bm_add_entrance_porch(bm, (0.0, 0.0), 6.5, "+Y", 5, 2, 4, 8, door_w=2.8)
    finalize_bmesh(obj, bm)
    export_glb("bld_school_kindergarten.glb")


def build_industrial_chimney_plant() -> None:
    """6) bld_industrial_chimney_plant.glb (36x24x32m) — CHP / Industrial plant with twin stacks."""
    clear_scene()
    mats = _std_mats((0.52, 0.50, 0.48), roof_col=(0.24, 0.24, 0.26), trim_col=(0.72, 0.24, 0.18), accent_col=(0.90, 0.88, 0.84))
    obj = new_mesh_obj("IndustrialChimneyPlant", mats)
    bm = bmesh.new()

    bm_add_box(bm, (0.0, 0.0, 0.45), (36.4, 24.4, 0.9), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 7.4), (36.0, 24.0, 13.6), mat_idx=0)
    for px in range(-16, 17, 6):
        bm_add_box(bm, (float(px), 12.1, 7.4), (0.65, 0.25, 13.6), mat_idx=5)
        bm_add_box(bm, (float(px), -12.1, 7.4), (0.65, 0.25, 13.6), mat_idx=5)
    bm_add_window_facade(bm, 12.0, 31.0, 2, 5.0, 2.2, 7, "+Y", 3, 4, 5, win_w=2.8, win_h=2.8, skip_ground_indices=(3,))
    bm_add_window_facade(bm, -12.0, 31.0, 2, 5.0, 2.2, 7, "-Y", 3, 4, 5, win_w=2.8, win_h=2.8)
    bm_add_box(bm, (0.0, 12.05, 2.4), (5.2, 0.2, 4.8), mat_idx=4)

    # Twin tall red/white banded smokestacks (32m height)
    for sx in (-9.5, 9.5):
        bm_add_cyl(bm, (sx, -6.5, 16.0), 2.1, 1.35, 32.0, segments=16, mat_idx=5)
        for band_i, bz in enumerate((22.0, 25.5, 29.0, 31.0)):
            r = 1.62 - (bz - 16.0) * 0.02
            bm_add_cyl(bm, (sx, -6.5, bz), r, r - 0.05, 1.6, segments=16, mat_idx=2 if band_i % 2 == 0 else 11)
        bm_add_box(bm, (sx, -6.5, 31.9), (0.2, 0.2, 0.2), mat_idx=8)

    finalize_bmesh(obj, bm)
    export_glb("bld_industrial_chimney_plant.glb")


def build_house_cottage() -> None:
    """7) bld_house_cottage.glb (16x14x9m) — 2-story brick suburban cottage."""
    clear_scene()
    mats = _std_mats((0.72, 0.42, 0.28), roof_col=(0.38, 0.16, 0.14), trim_col=(0.92, 0.90, 0.84), accent_col=(0.32, 0.28, 0.26))
    obj = new_mesh_obj("HouseCottage", mats)
    bm = bmesh.new()

    bm_add_box(bm, (0.0, 0.0, 0.3), (12.4, 11.4, 0.6), mat_idx=5)
    bm_add_box(bm, (-1.6, 0.0, 3.4), (11.6, 11.0, 5.8), mat_idx=0)
    # Attached garage wing (+X)
    bm_add_box(bm, (5.8, -0.5, 2.1), (4.4, 8.0, 3.6), mat_idx=0)
    bm_add_box(bm, (5.8, 3.55, 1.6), (3.0, 0.15, 2.6), mat_idx=4)
    # Hipped roofs
    bm_add_taper_box(bm, (-1.6, 0.0, 7.6), (12.4, 11.8), (3.5, 2.5), 2.6, mat_idx=1)
    bm_add_taper_box(bm, (5.8, -0.5, 4.45), (4.8, 8.4), (1.0, 5.0), 1.1, mat_idx=1)
    # Chimney
    bm_add_box(bm, (-4.2, -2.5, 8.2), (0.85, 0.85, 2.4), mat_idx=9)

    bm_add_window_facade(bm, 5.5, 8.6, 2, 2.6, 0.85, 3, "+Y", 3, 2, 5, win_w=1.35, win_h=1.45, skip_ground_indices=(1,))
    bm_add_window_facade(bm, -5.5, 8.6, 2, 2.6, 0.85, 3, "-Y", 3, 2, 5, win_w=1.35, win_h=1.45)
    bm_add_entrance_porch(bm, (-1.6, 0.0), 5.5, "+Y", 5, 2, 4, 8, door_w=1.5)

    finalize_bmesh(obj, bm)
    export_glb("bld_house_cottage.glb")


def build_airport_terminal() -> None:
    """8) bld_airport_terminal.glb (42x20x14m) — Regional Barnaul Airport terminal + ATC wing."""
    clear_scene()
    mats = _std_mats((0.88, 0.90, 0.92), roof_col=(0.24, 0.28, 0.34), trim_col=(0.18, 0.44, 0.72), accent_col=(0.88, 0.48, 0.14))
    obj = new_mesh_obj("AirportTerminal", mats)
    bm = bmesh.new()

    bm_add_box(bm, (0.0, 0.0, 0.35), (42.4, 20.4, 0.7), mat_idx=5)
    bm_add_box(bm, (-2.5, 0.0, 4.6), (36.0, 18.0, 8.2), mat_idx=0)
    # Sweeping curved/sloped concourse roof
    bm_add_taper_box(bm, (-2.5, 0.5, 9.45), (38.0, 21.0), (36.5, 18.0), 1.5, mat_idx=1)
    # Full front glass concourse wall
    bm_add_box(bm, (-2.5, 9.05, 4.4), (32.0, 0.24, 6.8), mat_idx=6)
    for mx in range(-18, 14, 4):
        bm_add_box(bm, (float(mx), 9.16, 4.4), (0.18, 0.14, 7.0), mat_idx=4)
    # Blue fascia stripe + canopy
    bm_add_box(bm, (-2.5, 9.3, 8.4), (34.0, 0.4, 1.1), mat_idx=7)
    bm_add_box(bm, (-2.5, 11.2, 4.2), (18.0, 4.2, 0.35), mat_idx=7)
    for px in (-10.5, -3.5, 3.5, 10.5):
        bm_add_cyl(bm, (px - 2.5, 12.8, 2.1), 0.18, 0.18, 4.2, segments=10, mat_idx=4)

    # Air Traffic Control tower wing on +X
    bm_add_box(bm, (18.0, -2.0, 6.8), (6.0, 6.0, 13.0), mat_idx=0)
    bm_add_taper_box(bm, (18.0, -2.0, 14.3), (5.4, 5.4), (7.4, 7.4), 2.2, mat_idx=6)
    bm_add_box(bm, (18.0, -2.0, 15.6), (7.8, 7.8, 0.45), mat_idx=1)
    bm_add_cyl(bm, (18.0, -2.0, 16.9), 0.08, 0.04, 2.2, segments=8, mat_idx=4)
    bm_add_box(bm, (18.0, -2.0, 18.0), (0.28, 0.28, 0.28), mat_idx=8)

    finalize_bmesh(obj, bm)
    export_glb("bld_airport_terminal.glb")


def build_prop_courtyard_sports() -> None:
    """9) prop_courtyard_sports.glb (16x10x3.2m) — Courtyard hockey/football sports box."""
    clear_scene()
    mats = _std_mats((0.22, 0.46, 0.28), roof_col=(0.24, 0.34, 0.46), trim_col=(0.92, 0.90, 0.84), accent_col=(0.82, 0.24, 0.18))
    obj = new_mesh_obj("CourtyardSports", mats)
    bm = bmesh.new()

    # Rubber court surface + painted center line
    bm_add_box(bm, (0.0, 0.0, 0.03), (15.8, 9.8, 0.06), mat_idx=0)
    bm_add_box(bm, (0.0, 0.0, 0.065), (0.18, 9.4, 0.015), mat_idx=11)
    # Perimeter wooden/painted hockey boards (1.15m high)
    bm_add_box(bm, (0.0, 4.9, 0.58), (16.0, 0.18, 1.15), mat_idx=1)
    bm_add_box(bm, (0.0, -4.9, 0.58), (16.0, 0.18, 1.15), mat_idx=1)
    bm_add_box(bm, (-7.95, 0.0, 0.58), (0.18, 9.8, 1.15), mat_idx=1)
    bm_add_box(bm, (7.95, 0.0, 0.58), (0.18, 9.8, 1.15), mat_idx=1)
    # Top fence posts + horizontal bars behind goals
    for gx in (-7.95, 7.95):
        for py in (-4.2, -2.1, 0.0, 2.1, 4.2):
            bm_add_cyl(bm, (gx, py, 1.8), 0.05, 0.05, 2.4, segments=6, mat_idx=4)
        bm_add_box(bm, (gx, 0.0, 2.95), (0.06, 8.6, 0.06), mat_idx=4)
    # Two mini-goals
    for sgn in (-1.0, 1.0):
        gx = sgn * 7.2
        bm_add_box(bm, (gx, -1.1, 0.65), (0.08, 0.08, 1.3), mat_idx=7)
        bm_add_box(bm, (gx, 1.1, 0.65), (0.08, 0.08, 1.3), mat_idx=7)
        bm_add_box(bm, (gx, 0.0, 1.3), (0.08, 2.28, 0.08), mat_idx=7)
    # Workout pull-up bars outside court edge
    for wx in (-1.4, 0.0, 1.4):
        bm_add_cyl(bm, (wx, 5.45, 1.15), 0.045, 0.045, 2.3, segments=6, mat_idx=4)
    bm_add_cyl(bm, (-0.7, 5.45, 2.2), 0.03, 0.03, 1.4, segments=6, mat_idx=4, rot_euler=(0.0, math.pi * 0.5, 0.0))
    bm_add_cyl(bm, (0.7, 5.45, 1.85), 0.03, 0.03, 1.4, segments=6, mat_idx=4, rot_euler=(0.0, math.pi * 0.5, 0.0))

    finalize_bmesh(obj, bm)
    export_glb("prop_courtyard_sports.glb")


def build_prop_rail_crossing() -> None:
    """10) prop_rail_crossing.glb (14x6x4.5m) — Railway level crossing deck & barrier posts."""
    clear_scene()
    mats = _std_mats((0.32, 0.30, 0.28), roof_col=(0.24, 0.25, 0.27), trim_col=(0.88, 0.88, 0.88), accent_col=(0.86, 0.16, 0.14))
    obj = new_mesh_obj("RailCrossing", mats)
    bm = bmesh.new()

    # Rubber/concrete crossing deck plates between & beside rails
    bm_add_box(bm, (0.0, 0.0, 0.04), (14.0, 3.6, 0.08), mat_idx=5)
    # Twin steel crossing guard rails
    for ry in (-0.82, 0.82):
        bm_add_box(bm, (0.0, ry, 0.10), (14.2, 0.12, 0.08), mat_idx=4)
    # Crossing signal posts + barriers on both sides
    for sx, sy in ((-6.8, -2.5), (6.8, 2.5)):
        bm_add_cyl(bm, (sx, sy, 1.8), 0.09, 0.09, 3.6, segments=8, mat_idx=4)
        # Red signal housing
        bm_add_box(bm, (sx, sy, 2.75), (0.65, 0.25, 0.38), mat_idx=4)
        bm_add_cyl(bm, (sx - 0.16, sy, 2.75), 0.11, 0.11, 0.28, segments=10, mat_idx=7, rot_euler=(math.pi * 0.5, 0.0, 0.0))
        bm_add_cyl(bm, (sx + 0.16, sy, 2.75), 0.11, 0.11, 0.28, segments=10, mat_idx=7, rot_euler=(math.pi * 0.5, 0.0, 0.0))
        # St. Andrew's cross X sign
        bm_add_box(bm, (sx, sy, 3.35), (0.95, 0.08, 0.16), mat_idx=11, rot_euler=(0.0, 0.65, 0.0))
        bm_add_box(bm, (sx, sy, 3.35), (0.95, 0.08, 0.16), mat_idx=11, rot_euler=(0.0, -0.65, 0.0))
        # Red-white raised barrier arm (45 deg up so cars drive freely)
        arm_dir = 1.0 if sx < 0.0 else -1.0
        for seg_i in range(4):
            dist = 0.65 + seg_i * 0.9
            bm_add_box(
                bm,
                (sx + arm_dir * dist * 0.82, sy, 1.05 + dist * 0.55),
                (0.92, 0.08, 0.11),
                mat_idx=7 if seg_i % 2 == 0 else 11,
                rot_euler=(0.0, -0.58 * arm_dir, 0.0),
            )

    finalize_bmesh(obj, bm)
    export_glb("prop_rail_crossing.glb")


def build_all() -> None:
    build_panel12_modern()
    build_panel5_brick()
    build_railway_station()
    build_mall_galaxy()
    build_school_kindergarten()
    build_industrial_chimney_plant()
    build_house_cottage()
    build_airport_terminal()
    build_prop_courtyard_sports()
    build_prop_rail_crossing()
    print("[BARNAUL 3.0 ASSETS] Built all 10 GLB files successfully.")


if __name__ == "__main__":
    build_all()
