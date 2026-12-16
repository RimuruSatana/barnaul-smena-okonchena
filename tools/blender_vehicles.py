"""Upgraded stylized Blender 5.3 vehicles, wheels, and weapons for 'Barnaul: Smena Okonchena'."""
import math

import bmesh
from blender_vehicles_modular import build_car, build_wheel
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


# ---------------------------------------------------------------------------
# WEAPONS (Grip at origin 0,0,0, barrel pointing +Y)
# ---------------------------------------------------------------------------

def build_weapons() -> None:
    # 1) Crowbar
    clear_scene()
    m_red = make_mat("CrowbarRed", (0.72, 0.10, 0.08), roughness=0.42, metallic=0.25)
    m_steel = make_mat("CrowbarSteel", (0.62, 0.64, 0.68), roughness=0.32, metallic=0.88)
    obj = new_mesh_obj("Crowbar", [m_red, m_steel])
    bm = bmesh.new()
    bm_add_cyl(bm, (0.0, 0.22, 0.0), 0.014, 0.014, 0.56, segments=10, mat_idx=0, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    bm_add_beveled_box(bm, (0.0, 0.53, 0.03), (0.024, 0.12, 0.022), bevel=0.004, mat_idx=1, rot_euler=(0.45, 0.0, 0.0))
    bm_add_beveled_box(bm, (0.0, 0.59, 0.05), (0.036, 0.075, 0.012), bevel=0.003, mat_idx=1, rot_euler=(0.85, 0.0, 0.0))
    bm_add_beveled_box(bm, (0.0, -0.07, -0.015), (0.024, 0.085, 0.014), bevel=0.003, mat_idx=1, rot_euler=(-0.35, 0.0, 0.0))
    finalize_bmesh(obj, bm)
    export_glb("weapon_crowbar.glb")

    # 2) Makarov PM 2.0 (Separate Frame, moving Slide, removable Magazine, Hammer)
    clear_scene()
    m_gun = make_mat("GunMetal", (0.13, 0.14, 0.16), roughness=0.32, metallic=0.86)
    m_slide = make_mat("GunSlide", (0.16, 0.17, 0.20), roughness=0.28, metallic=0.90)
    m_grip = make_mat("Bakelite", (0.42, 0.15, 0.08), roughness=0.45, metallic=0.05)
    m_chrome = make_mat("GunBarrelChrome", (0.72, 0.74, 0.78), roughness=0.22, metallic=0.92)
    pm_mats = [m_gun, m_slide, m_grip, m_chrome]

    pm_frame = new_mesh_obj("Pistol_PM", pm_mats)
    bm = bmesh.new()
    # Bakelite grip + lower steel frame + trigger guard + fixed barrel
    bm_add_beveled_box(bm, (0.0, 0.0, -0.036), (0.028, 0.044, 0.105), bevel=0.004, mat_idx=2, rot_euler=(-0.20, 0.0, 0.0))
    bm_add_beveled_box(bm, (0.0, 0.070, 0.008), (0.022, 0.155, 0.016), bevel=0.003, mat_idx=0)
    bm_add_cyl(bm, (0.0, 0.112, 0.024), 0.007, 0.007, 0.125, segments=12, mat_idx=3, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    bm_add_box(bm, (0.0, 0.048, -0.012), (0.010, 0.040, 0.024), mat_idx=0)
    bm_add_box(bm, (0.0, 0.042, -0.006), (0.004, 0.006, 0.018), mat_idx=3, rot_euler=(0.25, 0.0, 0.0))  # trigger
    bm_add_box(bm, (0.0, -0.014, 0.026), (0.007, 0.012, 0.016), mat_idx=0, rot_euler=(-0.35, 0.0, 0.0))  # hammer
    finalize_bmesh(pm_frame, bm)

    pm_slide = new_mesh_obj("Slide", pm_mats)
    bm = bmesh.new()
    bm_add_beveled_box(bm, (0.0, 0.076, 0.027), (0.026, 0.178, 0.030), bevel=0.004, mat_idx=1)
    bm_add_box(bm, (0.0, 0.156, 0.045), (0.004, 0.012, 0.007), mat_idx=1)  # front sight
    bm_add_box(bm, (0.0, 0.004, 0.044), (0.014, 0.006, 0.006), mat_idx=1)  # rear sight
    finalize_bmesh(pm_slide, bm)
    pm_slide.parent = pm_frame

    pm_mag = new_mesh_obj("Magazine", pm_mats)
    bm = bmesh.new()
    bm_add_beveled_box(bm, (0.0, -0.006, -0.044), (0.018, 0.030, 0.095), bevel=0.002, mat_idx=0, rot_euler=(-0.20, 0.0, 0.0))
    bm_add_box(bm, (0.0, -0.016, -0.092), (0.024, 0.036, 0.009), mat_idx=2)
    finalize_bmesh(pm_mag, bm)
    pm_mag.parent = pm_frame
    export_glb("weapon_pm.glb")

    # 3) Sawed-off IZh-43 / BM-16 Shotgun 2.0 (Receiver + hinged Barrels_Pivot for break-action reload!)
    clear_scene()
    m_gun = make_mat("ShotgunSteel", (0.16, 0.17, 0.19), roughness=0.34, metallic=0.86)
    m_wood = make_mat("StockWood", (0.38, 0.19, 0.08), roughness=0.56)
    m_brass = make_mat("ShotgunBrass", (0.82, 0.66, 0.24), roughness=0.28, metallic=0.88)
    sg_mats = [m_gun, m_wood, m_brass]

    sg_rec = new_mesh_obj("Shotgun_BM16", sg_mats)
    bm = bmesh.new()
    bm_add_beveled_box(bm, (0.0, -0.04, -0.03), (0.038, 0.15, 0.065), bevel=0.006, mat_idx=1, rot_euler=(-0.32, 0.0, 0.0))
    bm_add_beveled_box(bm, (0.0, 0.06, 0.015), (0.044, 0.105, 0.046), bevel=0.005, mat_idx=0)
    bm_add_box(bm, (0.0, 0.032, -0.015), (0.014, 0.055, 0.024), mat_idx=0)  # trigger guard
    finalize_bmesh(sg_rec, bm)

    # Break-action barrels pivoted right at hinge (0, 0.11, 0.012)
    sg_barrels = new_mesh_obj("Barrels_Pivot", sg_mats, location=(0.0, 0.11, 0.012))
    bm = bmesh.new()
    bm_add_beveled_box(bm, (0.0, 0.08, -0.010), (0.042, 0.145, 0.032), bevel=0.005, mat_idx=1)  # wooden forend
    for sx in (-0.013, 0.013):
        bm_add_cyl(bm, (sx, 0.17, 0.014), 0.012, 0.012, 0.36, segments=12, mat_idx=0, rot_euler=(math.pi * 0.5, 0.0, 0.0))
        bm_add_cyl(bm, (sx, -0.002, 0.014), 0.009, 0.009, 0.010, segments=10, mat_idx=2, rot_euler=(math.pi * 0.5, 0.0, 0.0))  # brass shell rim
    bm_add_box(bm, (0.0, 0.17, 0.026), (0.010, 0.34, 0.005), mat_idx=0)  # top rib
    finalize_bmesh(sg_barrels, bm)
    sg_barrels.parent = sg_rec
    export_glb("weapon_shotgun.glb")

    # 4) AKS-74U 2.0 (Receiver + moving Bolt + removable curved Magazine)
    clear_scene()
    m_gun = make_mat("AKSteel", (0.11, 0.12, 0.13), roughness=0.36, metallic=0.84)
    m_bolt = make_mat("AKBoltSteel", (0.26, 0.28, 0.31), roughness=0.26, metallic=0.90)
    m_wood = make_mat("AKWood", (0.48, 0.24, 0.09), roughness=0.55)
    m_mag = make_mat("AKMag", (0.54, 0.22, 0.08), roughness=0.50)
    ak_mats = [m_gun, m_bolt, m_wood, m_mag]

    ak_rec = new_mesh_obj("Rifle_AKSU", ak_mats)
    bm = bmesh.new()
    bm_add_beveled_box(bm, (0.0, -0.01, -0.04), (0.028, 0.042, 0.10), bevel=0.004, mat_idx=3, rot_euler=(-0.22, 0.0, 0.0))
    bm_add_beveled_box(bm, (0.0, 0.10, 0.028), (0.036, 0.24, 0.058), bevel=0.005, mat_idx=0)
    bm_add_beveled_box(bm, (0.0, 0.27, 0.028), (0.038, 0.13, 0.046), bevel=0.006, mat_idx=2)
    bm_add_cyl(bm, (0.0, 0.39, 0.028), 0.009, 0.009, 0.14, segments=10, mat_idx=0, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    bm_add_cyl(bm, (0.0, 0.47, 0.028), 0.016, 0.012, 0.045, segments=12, mat_idx=0, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    # Folding skeleton stock
    bm_add_box(bm, (0.0, -0.12, 0.042), (0.026, 0.20, 0.016), mat_idx=0)
    bm_add_box(bm, (0.0, -0.12, 0.002), (0.026, 0.20, 0.014), mat_idx=0, rot_euler=(-0.12, 0.0, 0.0))
    bm_add_box(bm, (0.0, -0.22, 0.015), (0.028, 0.022, 0.095), mat_idx=0)
    finalize_bmesh(ak_rec, bm)

    ak_bolt = new_mesh_obj("Bolt", ak_mats)
    bm = bmesh.new()
    bm_add_beveled_box(bm, (0.015, 0.12, 0.032), (0.012, 0.095, 0.018), bevel=0.002, mat_idx=1)
    bm_add_box(bm, (0.030, 0.145, 0.032), (0.024, 0.012, 0.010), mat_idx=1)  # charging handle
    finalize_bmesh(ak_bolt, bm)
    ak_bolt.parent = ak_rec

    ak_mag = new_mesh_obj("Magazine", ak_mats)
    bm = bmesh.new()
    bm_add_beveled_box(bm, (0.0, 0.13, -0.055), (0.024, 0.055, 0.11), bevel=0.003, mat_idx=3, rot_euler=(0.15, 0.0, 0.0))
    bm_add_beveled_box(bm, (0.0, 0.155, -0.145), (0.024, 0.055, 0.10), bevel=0.003, mat_idx=3, rot_euler=(0.40, 0.0, 0.0))
    finalize_bmesh(ak_mag, bm)
    ak_mag.parent = ak_rec
    export_glb("weapon_aksu.glb")


# ---------------------------------------------------------------------------
# VEHICLES (Face +Y in Blender = -Z in Godot; Left = -X)
# Slot contract on Body: 0=Paint, 1=Trim, 2=Glass, 3=Headlight, 4=Taillight
# ---------------------------------------------------------------------------

def build_veh_2109() -> None:
    build_car("2109")


def build_veh_sedan() -> None:
    build_car("sedan")


def build_veh_suv() -> None:
    build_car("suv")


def build_veh_dps() -> None:
    build_car("dps")


def build_veh_gazelle() -> None:
    build_car("gazelle")


def build_veh_omon() -> None:
    build_car("omon")


def build_veh_tram() -> None:
    """Detailed hollow transparent Tatra T3 / KTM-5 Barnaul Tram (12.4m x 2.48m x 3.38m).

    Coordinate contract:
      - Blender +Y = forward (-Z in Godot), +X = right/doors side, +Z = up (Z=0 at rail top)
      - Truly hollow passenger cabin with clear transparent windows (alpha=0.22)
      - Driver cab with partition, console & seat; 12+ passenger seats (1+2 Tatra layout)
      - Vertical stanchions, overhead grab rails, warm interior ceiling lamps
      - Separate TramDoor_Front / TramDoor_Mid / TramDoor_Rear nodes on +X side for intro exit
    """
    clear_scene()
    m_red = make_mat("TramRed", (0.76, 0.12, 0.10), roughness=0.30, metallic=0.18)                      # 0
    m_cream = make_mat("TramCream", (0.94, 0.87, 0.56), roughness=0.34)                                 # 1
    m_trim = make_mat("TramTrim", (0.16, 0.17, 0.19), roughness=0.58, metallic=0.52)                    # 2
    m_glass = make_mat("TramGlassClear", (0.68, 0.82, 0.90), roughness=0.06, metallic=0.08, alpha=0.22) # 3
    m_head = make_mat("TramHead", (1.0, 0.95, 0.80), roughness=0.12, emission=(1.0, 0.95, 0.78), emission_strength=3.0)   # 4
    m_tail = make_mat("TramTail", (0.90, 0.08, 0.06), roughness=0.18, emission=(0.95, 0.10, 0.06), emission_strength=2.0) # 5
    m_lamp = make_mat("TramInteriorLamp", (1.0, 0.92, 0.72), roughness=0.18, emission=(1.0, 0.90, 0.66), emission_strength=3.6) # 6
    m_floor = make_mat("TramFloor", (0.28, 0.29, 0.30), roughness=0.84)                                 # 7
    m_seat = make_mat("TramSeat", (0.78, 0.24, 0.12), roughness=0.45)                                   # 8
    m_chrome = make_mat("TramRailChrome", (0.78, 0.80, 0.84), roughness=0.22, metallic=0.88)            # 9
    m_int_wall = make_mat("TramIntWall", (0.86, 0.84, 0.76), roughness=0.68)                            # 10
    m_route = make_mat("TramRouteSign", (0.98, 0.82, 0.18), roughness=0.35, emission=(0.98, 0.82, 0.20), emission_strength=1.2) # 11

    mats = [m_red, m_cream, m_trim, m_glass, m_head, m_tail, m_lamp, m_floor, m_seat, m_chrome, m_int_wall, m_route]
    tram = new_mesh_obj("TramBody", mats)
    bm = bmesh.new()

    half_w = 1.24      # 2.48m total width
    wall_t = 0.09
    z_floor = 0.56
    z_belt = 1.32      # bottom of windows
    z_win_top = 2.24   # top of windows
    z_roof = 2.58
    y_front = 5.95
    y_rear = -5.95
    body_len = y_front - y_rear  # 11.9m main + bumpers = ~12.4m

    # 1. Underframe skirt & interior floor deck
    bm_add_box(bm, (0.0, 0.0, z_floor - 0.06), (half_w * 2.0 - 0.04, body_len - 0.12, 0.12), mat_idx=2)
    bm_add_box(bm, (0.0, 0.0, z_floor + 0.02), (half_w * 2.0 - wall_t * 2.0, body_len - 0.20, 0.04), mat_idx=7)
    # Center aisle rubber runner
    bm_add_box(bm, (0.0, -0.20, z_floor + 0.042), (0.68, body_len - 1.8, 0.01), mat_idx=2)

    # 2. Lower body walls (red exterior + cream interior lining), leaving 3 door openings on +X side
    lower_h = z_belt - z_floor
    lower_zc = (z_floor + z_belt) * 0.5
    # Left wall (-X): continuous full length
    bm_add_box(bm, (-half_w + wall_t * 0.5, 0.0, lower_zc), (wall_t, body_len, lower_h), mat_idx=0)
    bm_add_box(bm, (-half_w + wall_t + 0.01, 0.0, lower_zc), (0.02, body_len - 0.24, lower_h - 0.06), mat_idx=10)
    # Cream decorative belt stripe along left side
    bm_add_box(bm, (-half_w - 0.008, 0.0, z_belt - 0.06), (0.018, body_len + 0.02, 0.11), mat_idx=1)

    # Right wall (+X): split around 3 passenger door openings:
    # Front door: [3.95..5.05], Mid door: [-0.55..0.55], Rear door: [-5.05..-3.95]
    right_solid_spans = [
        (y_rear, -5.05),
        (-3.95, -0.55),
        (0.55, 3.95),
        (5.05, y_front),
    ]
    for ya, yb in right_solid_spans:
        seg_l = yb - ya
        yc = (ya + yb) * 0.5
        bm_add_box(bm, (half_w - wall_t * 0.5, yc, lower_zc), (wall_t, seg_l, lower_h), mat_idx=0)
        bm_add_box(bm, (half_w - wall_t - 0.01, yc, lower_zc), (0.02, seg_l - 0.04, lower_h - 0.06), mat_idx=10)
        bm_add_box(bm, (half_w + 0.008, yc, z_belt - 0.06), (0.018, seg_l + 0.01, 0.11), mat_idx=1)

    # Step wells at the 3 right-side doors
    for dy in (-4.50, 0.0, 4.50):
        bm_add_box(bm, (half_w - 0.16, dy, z_floor - 0.12), (0.30, 1.08, 0.06), mat_idx=2)

    # Front & rear lower masks (tapered classic Tatra nose)
    bm_add_beveled_box(bm, (0.0, y_front - 0.06, lower_zc), (half_w * 2.0, 0.20, lower_h), bevel=0.04, mat_idx=0)
    bm_add_box(bm, (0.0, y_front + 0.05, z_belt - 0.06), (half_w * 1.94, 0.03, 0.11), mat_idx=1)
    bm_add_beveled_box(bm, (0.0, y_rear + 0.06, lower_zc), (half_w * 2.0, 0.20, lower_h), bevel=0.04, mat_idx=0)
    bm_add_box(bm, (0.0, y_rear - 0.05, z_belt - 0.06), (half_w * 1.94, 0.03, 0.11), mat_idx=1)

    # 3. Upper cream fascia header (above windows) & curved roof with vents
    header_h = z_roof - z_win_top
    header_zc = (z_win_top + z_roof) * 0.5
    bm_add_box(bm, (-half_w + wall_t * 0.5, 0.0, header_zc), (wall_t, body_len, header_h), mat_idx=1)
    bm_add_box(bm, (half_w - wall_t * 0.5, 0.0, header_zc), (wall_t, body_len, header_h), mat_idx=1)
    bm_add_box(bm, (0.0, y_front - 0.05, header_zc), (half_w * 2.0, 0.14, header_h), mat_idx=1)
    bm_add_box(bm, (0.0, y_rear + 0.05, header_zc), (half_w * 2.0, 0.14, header_h), mat_idx=1)
    # Ceiling panel + slightly crowned roof slab
    bm_add_box(bm, (0.0, 0.0, z_roof - 0.03), (half_w * 2.0 - 0.08, body_len - 0.10, 0.06), mat_idx=10)
    bm_add_taper_box(bm, (0.0, 0.0, z_roof + 0.09), (half_w * 1.98, body_len), (half_w * 1.66, body_len - 0.45), 0.18, mat_idx=1)
    # Roof hatches
    for hy in (-3.2, 0.0, 3.2):
        bm_add_beveled_box(bm, (0.0, hy, z_roof + 0.21), (0.85, 0.75, 0.08), bevel=0.015, mat_idx=1)

    # 4. Window pillars (thin structural mullions) & REAL TRANSPARENT GLASS PANES!
    win_h = z_win_top - z_belt
    win_zc = (z_belt + z_win_top) * 0.5
    # Corner pillars
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            bm_add_box(bm, (sx * (half_w - 0.055), sy * (y_front - 0.055), win_zc), (0.11, 0.11, win_h), mat_idx=1)

    # Left side (-X) window pillars & transparent panes (7 large panoramic windows)
    left_pillars = [-5.88, -4.20, -2.52, -0.84, 0.84, 2.52, 4.20, 5.88]
    for py in left_pillars:
        bm_add_box(bm, (-half_w + 0.05, py, win_zc), (0.09, 0.11, win_h), mat_idx=1)
    for i in range(len(left_pillars) - 1):
        y0, y1 = left_pillars[i] + 0.055, left_pillars[i + 1] - 0.055
        yc = (y0 + y1) * 0.5
        wl = y1 - y0
        # Rubber seal frame top/bottom + crystal clear glass pane
        bm_add_box(bm, (-half_w + 0.04, yc, z_belt + 0.02), (0.05, wl, 0.04), mat_idx=2)
        bm_add_box(bm, (-half_w + 0.04, yc, z_win_top - 0.02), (0.05, wl, 0.04), mat_idx=2)
        # Upper sliding transom bar (iconic Tatra/KTM window bar)
        bm_add_box(bm, (-half_w + 0.04, yc, z_win_top - 0.26), (0.04, wl, 0.03), mat_idx=2)
        bm_add_box(bm, (-half_w + 0.04, yc, win_zc), (0.018, wl - 0.02, win_h - 0.08), mat_idx=3)

    # Right side (+X) pillars & transparent windows between doors
    right_win_spans = [
        (-5.88, -5.05),
        (-3.95, -2.25),
        (-2.25, -0.55),
        (0.55, 2.25),
        (2.25, 3.95),
        (5.05, 5.88),
    ]
    for py in (-5.88, -5.05, -3.95, -2.25, -0.55, 0.55, 2.25, 3.95, 5.05, 5.88):
        bm_add_box(bm, (half_w - 0.05, py, win_zc), (0.09, 0.11, win_h), mat_idx=1)
    for ya, yb in right_win_spans:
        y0, y1 = ya + 0.055, yb - 0.055
        yc = (y0 + y1) * 0.5
        wl = y1 - y0
        bm_add_box(bm, (half_w - 0.04, yc, z_belt + 0.02), (0.05, wl, 0.04), mat_idx=2)
        bm_add_box(bm, (half_w - 0.04, yc, z_win_top - 0.02), (0.05, wl, 0.04), mat_idx=2)
        bm_add_box(bm, (half_w - 0.04, yc, z_win_top - 0.26), (0.04, wl, 0.03), mat_idx=2)
        bm_add_box(bm, (half_w - 0.04, yc, win_zc), (0.018, wl - 0.02, win_h - 0.08), mat_idx=3)

    # Front & rear windshields (transparent with center mullion & wipers)
    bm_add_box(bm, (0.0, y_front - 0.03, win_zc), (half_w * 2.0 - 0.24, 0.02, win_h - 0.08), mat_idx=3)
    bm_add_box(bm, (0.0, y_front - 0.01, win_zc), (0.07, 0.06, win_h), mat_idx=2)
    for wx in (-0.45, 0.45):
        bm_add_box(bm, (wx, y_front + 0.03, z_belt + 0.22), (0.025, 0.02, 0.44), mat_idx=2, rot_euler=(0.0, 0.22, 0.0))
    bm_add_box(bm, (0.0, y_rear + 0.03, win_zc), (half_w * 2.0 - 0.24, 0.02, win_h - 0.08), mat_idx=3)
    bm_add_box(bm, (0.0, y_rear + 0.01, win_zc), (0.07, 0.06, win_h), mat_idx=2)

    # Illuminated route number box on front & side ("№1")
    bm_add_box(bm, (0.0, y_front + 0.02, z_roof - 0.14), (0.72, 0.08, 0.24), mat_idx=2)
    bm_add_box(bm, (0.0, y_front + 0.062, z_roof - 0.14), (0.62, 0.02, 0.17), mat_idx=11)
    bm_add_box(bm, (half_w + 0.01, 2.80, z_roof - 0.15), (0.04, 0.80, 0.20), mat_idx=11)

    # 5. DETAILED INTERIOR: Driver Cab, 14 Passenger Seats, Handrails & Ceiling Lamps
    # Driver cab partition wall at y = 4.10 (lower solid + upper glass)
    bm_add_box(bm, (-0.18, 4.10, (z_floor + z_belt) * 0.5), (1.88, 0.06, lower_h), mat_idx=10)
    bm_add_box(bm, (-0.18, 4.10, win_zc), (1.88, 0.02, win_h - 0.06), mat_idx=3)
    bm_add_box(bm, (0.74, 4.10, (z_floor + z_roof) * 0.5), (0.06, 0.06, z_roof - z_floor), mat_idx=2)
    # Driver dashboard console & seat
    bm_add_beveled_box(bm, (0.0, 5.42, z_floor + 0.42), (1.85, 0.55, 0.64), bevel=0.03, mat_idx=2)
    bm_add_box(bm, (-0.30, 4.82, z_floor + 0.44), (0.48, 0.46, 0.10), mat_idx=8)
    bm_add_box(bm, (-0.30, 4.62, z_floor + 0.78), (0.46, 0.09, 0.58), mat_idx=8, rot_euler=(-0.12, 0.0, 0.0))
    bm_add_cyl(bm, (-0.30, 4.82, z_floor + 0.22), 0.06, 0.06, 0.42, segments=8, mat_idx=2)

    def _add_tram_seat(sx: float, sy: float) -> None:
        # Steel pedestal legs
        bm_add_cyl(bm, (sx - 0.14, sy, z_floor + 0.22), 0.018, 0.018, 0.42, segments=6, mat_idx=2)
        bm_add_cyl(bm, (sx + 0.14, sy, z_floor + 0.22), 0.018, 0.018, 0.42, segments=6, mat_idx=2)
        # Sculpted red/orange plastic seat cushion & backrest (facing +Y forward)
        bm_add_beveled_box(bm, (sx, sy + 0.03, z_floor + 0.45), (0.44, 0.42, 0.07), bevel=0.015, mat_idx=8)
        bm_add_beveled_box(bm, (sx, sy - 0.16, z_floor + 0.78), (0.44, 0.07, 0.56), bevel=0.015, mat_idx=8, rot_euler=(-0.14, 0.0, 0.0))
        # Chrome top grab handle on seat back
        bm_add_box(bm, (sx, sy - 0.19, z_floor + 1.07), (0.40, 0.025, 0.025), mat_idx=9)

    # Left side (-X) single window seats (great view for Oleg at the window!)
    for sy in (-4.4, -3.2, -2.0, -0.8, 0.6, 1.8, 3.0):
        _add_tram_seat(-0.82, sy)
    # Right side (+X) single/double seats between doors
    for sy in (-3.2, -2.0, -1.0, 1.2, 2.3, 3.3):
        _add_tram_seat(0.82, sy)
        if sy in (-2.0, 2.3):
            _add_tram_seat(0.34, sy)

    # Overhead longitudinal chrome handrails + vertical stanchion poles + hanging straps
    for hx in (-0.38, 0.38):
        bm_add_cyl(bm, (hx, -0.20, z_roof - 0.34), 0.018, 0.018, body_len - 2.6, segments=8, mat_idx=9, rot_euler=(math.pi * 0.5, 0.0, 0.0))
        for py in (-4.2, -1.6, 1.0, 3.6):
            bm_add_cyl(bm, (hx, py, (z_floor + z_roof) * 0.5), 0.020, 0.020, z_roof - z_floor - 0.04, segments=8, mat_idx=9)
        for st_y in (-3.4, -2.4, -0.6, 0.2, 1.8, 2.8):
            bm_add_box(bm, (hx, st_y, z_roof - 0.46), (0.02, 0.02, 0.18), mat_idx=2)
            bm_add_box(bm, (hx, st_y, z_roof - 0.56), (0.09, 0.025, 0.09), mat_idx=2)

    # Warm glowing interior ceiling light fixtures (4 lamps)
    for ly in (-3.6, -1.2, 1.2, 3.3):
        bm_add_beveled_box(bm, (0.0, ly, z_roof - 0.08), (0.34, 1.15, 0.07), bevel=0.012, mat_idx=6)

    # 6. Exterior Headlights, Taillights, Bumpers, Bogies & Detailed Pantograph
    # Front/rear steel bumpers & coupler
    bm_add_beveled_box(bm, (0.0, y_front + 0.14, 0.62), (2.28, 0.20, 0.18), bevel=0.03, mat_idx=2)
    bm_add_beveled_box(bm, (0.0, y_rear - 0.14, 0.62), (2.28, 0.20, 0.18), bevel=0.03, mat_idx=2)
    bm_add_box(bm, (0.0, y_front + 0.28, 0.58), (0.28, 0.24, 0.14), mat_idx=2)
    # Round classic Tatra headlights + side markers + taillights
    for sx in (-0.68, 0.68):
        bm_add_cyl(bm, (sx, y_front + 0.07, 0.88), 0.14, 0.14, 0.06, segments=14, mat_idx=4, rot_euler=(math.pi * 0.5, 0.0, 0.0))
        bm_add_box(bm, (sx, y_rear - 0.06, 0.90), (0.24, 0.05, 0.12), mat_idx=5)
    bm_add_cyl(bm, (0.0, y_front + 0.07, 1.14), 0.09, 0.09, 0.05, segments=12, mat_idx=4, rot_euler=(math.pi * 0.5, 0.0, 0.0))

    # 2 Rail Bogies with flanged steel wheels (Z=0 at rail top)
    for by in (-3.1, 3.1):
        bm_add_box(bm, (0.0, by, 0.34), (1.84, 2.15, 0.26), mat_idx=2)
        for wy in (by - 0.74, by + 0.74):
            bm_add_cyl(bm, (0.0, wy, 0.34), 0.06, 0.06, 1.64, segments=10, mat_idx=2, rot_euler=(0.0, math.pi * 0.5, 0.0))
            for wx in (-0.78, 0.78):
                bm_add_cyl(bm, (wx, wy, 0.34), 0.34, 0.34, 0.13, segments=16, mat_idx=2, rot_euler=(0.0, math.pi * 0.5, 0.0))
                bm_add_cyl(bm, (wx * 0.92, wy, 0.34), 0.37, 0.37, 0.025, segments=16, mat_idx=9, rot_euler=(0.0, math.pi * 0.5, 0.0))

    # Detailed diamond pantograph on roof
    bm_add_box(bm, (0.0, 1.6, z_roof + 0.22), (1.15, 1.15, 0.07), mat_idx=2)
    for sx in (-0.42, 0.42):
        bm_add_box(bm, (sx, 1.92, z_roof + 0.48), (0.04, 0.72, 0.04), mat_idx=2, rot_euler=(0.72, 0.0, 0.0))
        bm_add_box(bm, (sx, 1.28, z_roof + 0.48), (0.04, 0.72, 0.04), mat_idx=2, rot_euler=(-0.72, 0.0, 0.0))
        bm_add_box(bm, (sx, 1.92, z_roof + 0.88), (0.04, 0.68, 0.04), mat_idx=2, rot_euler=(-0.72, 0.0, 0.0))
        bm_add_box(bm, (sx, 1.28, z_roof + 0.88), (0.04, 0.68, 0.04), mat_idx=2, rot_euler=(0.72, 0.0, 0.0))
    bm_add_box(bm, (0.0, 1.60, z_roof + 1.12), (1.46, 0.16, 0.05), mat_idx=9)

    finalize_bmesh(tram, bm)

    # 7. Separate Door Nodes on +X side (can slide/fold open in Intro cutscene!)
    for dname, dy in (("TramDoor_Front", 4.50), ("TramDoor_Mid", 0.0), ("TramDoor_Rear", -4.50)):
        d_obj = new_mesh_obj(dname, mats, location=(half_w - 0.03, dy, z_floor))
        dbm = bmesh.new()
        # Bi-fold door panels with transparent upper glass
        bm_add_box(dbm, (0.0, 0.0, (z_belt - z_floor) * 0.5), (0.06, 1.04, z_belt - z_floor - 0.02), mat_idx=0)
        bm_add_box(dbm, (0.0, -0.50, (z_win_top - z_floor) * 0.5), (0.06, 0.06, z_win_top - z_floor), mat_idx=1)
        bm_add_box(dbm, (0.0, 0.50, (z_win_top - z_floor) * 0.5), (0.06, 0.06, z_win_top - z_floor), mat_idx=1)
        bm_add_box(dbm, (0.0, 0.0, (z_win_top - z_floor) * 0.5), (0.06, 0.05, z_win_top - z_floor), mat_idx=2)
        bm_add_box(dbm, (0.0, 0.0, z_win_top - z_floor - 0.03), (0.06, 1.04, 0.06), mat_idx=1)
        bm_add_box(dbm, (0.0, 0.0, (z_belt + z_win_top) * 0.5 - z_floor), (0.018, 0.92, win_h - 0.08), mat_idx=3)
        finalize_bmesh(d_obj, dbm)
        d_obj.parent = tram

    export_glb("veh_tram.glb")


def build_vehicles() -> None:
    build_wheel()

    # 1) veh_2109.glb (Lada Samara hatchback 4.00m x 1.68m)
    build_veh_2109()

    # 2) veh_sedan.glb (Modern-classic Russian street sedan — VAZ-2110 / Priora / Granta style)
    build_veh_sedan()

    # 3) veh_dps.glb (Modern White & Blue Russian DPS patrol sedan + LED Lightbar)
    build_veh_dps()

    # 4) veh_suv.glb (Prestigious "Крузак" / Land Cruiser 100 luxury SUV)
    build_veh_suv()

    # 5) veh_gazelle.glb (Russian GAZelle 3302 Cargo Truck / Box Van)
    build_veh_gazelle()

    # 6) veh_omon.glb (Sleek Armored Russian OMON "Тигр" ~5.25m x 2.16m)
    build_veh_omon()

    # 7) veh_tram.glb (Detailed hollow transparent Tatra T3 with cabin, seats, handrails & doors)
    build_veh_tram()
