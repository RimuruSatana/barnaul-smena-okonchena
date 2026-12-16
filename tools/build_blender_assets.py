"""Build all Blender 5.3 3D assets (.glb) for 'Barnaul: Smena Okonchena'.

Run via:
  blender.exe -b --python tools/build_blender_assets.py
Optional filter after '--':
  blender.exe -b --python tools/build_blender_assets.py -- --only humanoid
  (choices: humanoid, weapons, vehicles, buildings, props, all)
"""
import math
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

from blender_buildings import build_buildings, build_phase3_buildings, build_props
from blender_humanoid import build_humanoid
from blender_props_extra import build_phase3_props, build_props_extra
from blender_common import (
    FONT_BOLD,
    OUT_DIR,
    ROOT,
    TEX_DIR,
    add_signboard,
    bm_add_beveled_box,
    bm_add_box,
    bm_add_cyl,
    bm_add_window_facade,
    clear_scene,
    export_glb,
    finalize_bmesh,
    make_mat,
    make_tex_mat,
    new_mesh_obj,
)
from blender_vehicles import (
    build_veh_2109,
    build_veh_dps,
    build_veh_gazelle,
    build_veh_omon,
    build_veh_sedan,
    build_veh_suv,
    build_veh_tram,
    build_vehicles,
    build_weapons,
)


# ---------------------------------------------------------------------------
# 1. RIGGED HUMANOID + 39 ANIMATIONS + ACCESSORIES (imported from blender_humanoid.py)
# ---------------------------------------------------------------------------



def build_bld_police_station() -> None:
    """Minimalist modern Russian Police / GIBDD precinct (22m x 14m x 8.5m, front = +Y in Blender = -Z in Godot)."""
    clear_scene()
    m_wall = make_mat("PoliceWall", (0.86, 0.88, 0.90), roughness=0.78)                                               # 0
    m_plinth = make_mat("PolicePlinth", (0.32, 0.34, 0.38), roughness=0.88)                                           # 1
    m_blue = make_mat("PoliceBlue", (0.06, 0.24, 0.68), roughness=0.35, metallic=0.18)                                # 2
    m_cyan = make_mat("PoliceCyan", (0.14, 0.58, 0.90), roughness=0.25, emission=(0.14, 0.58, 0.95), emission_strength=0.45)  # 3
    m_roof = make_mat("PoliceRoof", (0.22, 0.24, 0.27), roughness=0.80)                                               # 4
    m_metal = make_mat("PoliceMetal", (0.18, 0.20, 0.24), roughness=0.45, metallic=0.65)                              # 5
    m_window = make_mat("PoliceWindow", (0.14, 0.24, 0.36), roughness=0.12, metallic=0.15, emission=(0.82, 0.90, 1.0), emission_strength=0.38)  # 6
    m_lamp = make_mat("PoliceLamp", (0.96, 0.98, 1.0), roughness=0.18, emission=(0.95, 0.98, 1.0), emission_strength=3.2)      # 7
    m_beacon = make_mat("PoliceBeacon", (0.95, 0.10, 0.08), roughness=0.15, emission=(1.0, 0.12, 0.08), emission_strength=4.0) # 8
    m_white = make_mat("PoliceWhiteTrim", (0.95, 0.96, 0.98), roughness=0.42)                                         # 9
    m_sign = make_tex_mat("PoliceSignTex", "sign_police.png", roughness=0.35, emit=0.55)                              # 10

    obj = new_mesh_obj(
        "PoliceStation",
        [m_wall, m_plinth, m_blue, m_cyan, m_roof, m_metal, m_window, m_lamp, m_beacon, m_white, m_sign],
    )
    bm = bmesh.new()

    w, d, h = 22.0, 14.0, 8.5
    hw, hd = w * 0.5, d * 0.5

    # 1) Granite base plinth & main crisp concrete massing (origin Z=0 at ground center)
    bm_add_box(bm, (0.0, 0.0, 0.35), (w + 0.4, d + 0.4, 0.70), mat_idx=1)
    bm_add_box(bm, (0.0, 0.0, 4.15), (w, d, 7.20), mat_idx=0)
    # Clean horizontal mid-floor architectural reveal band
    bm_add_box(bm, (0.0, 0.0, 4.15), (w + 0.18, d + 0.18, 0.22), mat_idx=1)
    # Subtle corner pilasters
    for sx in (-hw + 0.30, hw - 0.30):
        for sy in (-hd + 0.30, hd - 0.30):
            bm_add_box(bm, (sx, sy, 4.15), (0.72, 0.72, 7.30), mat_idx=9)

    # 2) Bold Police-Blue horizontal roof fascia band + glowing cyan accent strip + roof slab
    bm_add_box(bm, (0.0, 0.0, 8.05), (w + 0.36, d + 0.36, 0.90), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, 7.62), (w + 0.42, d + 0.42, 0.10), mat_idx=3)
    bm_add_box(bm, (0.0, 0.0, 8.54), (w + 0.44, d + 0.44, 0.10), mat_idx=5)
    bm_add_box(bm, (0.0, 0.0, 8.35), (w - 0.4, d - 0.4, 0.20), mat_idx=4)

    # 3) Illuminated glass-look windows on 2 floors (front, back, sides)
    bm_add_window_facade(bm, hd, w - 1.6, 2, 3.4, 0.85, 6, "+Y", 6, 5, 9, win_w=1.85, win_h=1.75, skip_ground_indices=(2, 3))
    bm_add_window_facade(bm, -hd, w - 1.6, 2, 3.4, 0.85, 6, "-Y", 6, 5, 9, win_w=1.85, win_h=1.75)
    bm_add_window_facade(bm, hw, d - 1.6, 2, 3.4, 0.85, 3, "+X", 6, 5, 9, win_w=1.85, win_h=1.75)
    bm_add_window_facade(bm, -hw, d - 1.6, 2, 3.4, 0.85, 3, "-X", 6, 5, 9, win_w=1.85, win_h=1.75)

    # 4) Grand Modern Entrance: wide steps, blue-framed glass double doors, projecting blue canopy + columns
    # Wide 3-tier concrete steps leading up to Z=0.66
    bm_add_box(bm, (0.0, hd + 1.50, 0.11), (7.6, 3.0, 0.22), mat_idx=1)
    bm_add_box(bm, (0.0, hd + 1.15, 0.33), (7.0, 2.3, 0.22), mat_idx=1)
    bm_add_box(bm, (0.0, hd + 0.80, 0.55), (6.4, 1.6, 0.22), mat_idx=1)
    # Recessed blue-framed entrance portal & glass double doors
    bm_add_box(bm, (0.0, hd + 0.06, 2.25), (4.6, 0.20, 3.20), mat_idx=2)
    bm_add_box(bm, (0.0, hd + 0.10, 2.05), (3.8, 0.12, 2.75), mat_idx=6)
    bm_add_box(bm, (0.0, hd + 0.14, 2.05), (0.10, 0.10, 2.75), mat_idx=5)  # center door mullion
    for hx in (-0.24, 0.24):
        bm_add_box(bm, (hx, hd + 0.21, 1.75), (0.05, 0.08, 0.55), mat_idx=9)  # vertical door pull handles
    # Projecting police-blue entrance canopy + steel support columns + soffit downlights
    bm_add_beveled_box(bm, (0.0, hd + 1.55, 4.10), (8.6, 3.2, 0.56), bevel=0.04, mat_idx=2)
    bm_add_box(bm, (0.0, hd + 1.55, 3.84), (8.68, 3.28, 0.08), mat_idx=3)
    for cx in (-3.6, 3.6):
        bm_add_cyl(bm, (cx, hd + 2.75, 2.02), 0.16, 0.16, 3.65, segments=12, mat_idx=5)
        bm_add_box(bm, (cx, hd + 2.75, 0.32), (0.48, 0.48, 0.30), mat_idx=1)
    for lx in (-2.0, 0.0, 2.0):
        bm_add_box(bm, (lx, hd + 1.60, 3.80), (0.65, 0.35, 0.06), mat_idx=7)

    # 5) Glowing "ПОЛИЦИЯ • ДПС" Signboard mounted on front canopy fascia (+Y)
    add_signboard(bm, (0.0, hd + 3.22, 4.82), 7.2, 1.60, "+Y", frame_mat=5, tex_mat=10)

    # 6) Roof communications radio antenna mast, rooftop HVAC units & beacon light
    # Tall dispatch radio mast (Z=8.5..14.5m)
    mast_x, mast_y = 6.2, -2.5
    bm_add_box(bm, (mast_x, mast_y, 8.75), (1.2, 1.2, 0.50), mat_idx=1)
    bm_add_cyl(bm, (mast_x, mast_y, 11.75), 0.12, 0.045, 6.0, segments=10, mat_idx=5)
    for cz in (11.2, 12.6, 13.8):
        bm_add_box(bm, (mast_x, mast_y, cz), (1.8 - (cz - 11.2) * 0.25, 0.06, 0.06), mat_idx=5)
        bm_add_box(bm, (mast_x, mast_y, cz), (0.06, 1.8 - (cz - 11.2) * 0.25, 0.06), mat_idx=5)
    bm_add_cyl(bm, (mast_x, mast_y, 14.85), 0.11, 0.09, 0.24, segments=10, mat_idx=8)  # red aviation/police beacon
    # Rooftop HVAC / server cooling boxes
    for vx in (-5.5, -2.2):
        bm_add_beveled_box(bm, (vx, -2.0, 9.05), (2.2, 1.8, 1.1), bevel=0.05, mat_idx=5)
        bm_add_box(bm, (vx, -2.0, 9.64), (2.35, 1.95, 0.10), mat_idx=9)

    # 7) Security bollards (blue & white striped) flanking the front plaza
    for bx in (-7.2, -5.2, -3.8, 3.8, 5.2, 7.2):
        bm_add_cyl(bm, (bx, hd + 3.8, 0.45), 0.11, 0.10, 0.90, segments=10, mat_idx=2)
        bm_add_cyl(bm, (bx, hd + 3.8, 0.72), 0.115, 0.112, 0.16, segments=10, mat_idx=9)
        bm_add_cyl(bm, (bx, hd + 3.8, 0.92), 0.10, 0.06, 0.08, segments=10, mat_idx=3)

    finalize_bmesh(obj, bm)
    export_glb("bld_police_station.glb")


def main() -> None:
    only = "all"
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]
        if "--only" in args:
            idx = args.index("--only")
            if idx + 1 < len(args):
                only = args[idx + 1].lower()

    if only in ("all", "humanoid"):
        build_humanoid()
    if only in ("all", "weapons"):
        build_weapons()
    if only in ("all", "vehicles"):
        build_vehicles()
    elif only == "veh_2109":
        build_veh_2109()
    elif only == "veh_dps":
        build_veh_dps()
    elif only == "veh_omon":
        build_veh_omon()
    elif only == "veh_gazelle":
        build_veh_gazelle()
    elif only == "veh_sedan":
        build_veh_sedan()
    elif only == "veh_suv":
        build_veh_suv()
    elif only == "veh_tram":
        build_veh_tram()
    if only == "phase3":
        build_veh_tram()
        build_phase3_buildings()
        build_phase3_props()
    if only in ("all", "buildings"):
        build_buildings()
        build_phase3_buildings()
        build_bld_police_station()
    elif only == "bld_police_station":
        build_bld_police_station()
    if only == "police":
        build_veh_dps()
        build_veh_omon()
        build_bld_police_station()
    if only in ("all", "props"):
        build_props()
        build_props_extra()
        build_phase3_props()


if __name__ == "__main__":
    main()
