"""12 detailed PBR cutscene props exported to assets/blender/props/*.glb.

Conventions:
  - 1 Blender unit = 1 meter (METRIC, scale_length = 1.0).
  - Axes: +X = Right, +Y = Forward, +Z = Up.
  - Origin (0, 0, 0) placed at the natural grip/attachment center of each prop.
  - Scale & Rotation applied prior to GLB export.
"""
import math
from pathlib import Path
from typing import Callable, List, Tuple

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

from blender_common import (
    OUT_DIR,
    bm_add_beveled_box,
    bm_add_box,
    bm_add_cyl,
    clear_scene,
    finalize_bmesh,
    make_mat,
    new_mesh_obj,
)
from blender_rig_helpers import apply_scale_rotation, setup_scene_units

PROPS_DIR = OUT_DIR / "props"


# ---------------------------------------------------------------------------
# Geometry & Export Helpers
# ---------------------------------------------------------------------------

def _bm_add_sphere(
    bm: bmesh.types.BMesh,
    center,
    scale_xyz,
    mat_idx: int = 0,
    u_segs: int = 16,
    v_segs: int = 12,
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


def _bm_add_torus_ring(
    bm: bmesh.types.BMesh,
    center,
    major_r: float,
    minor_r: float,
    major_segs: int = 24,
    minor_segs: int = 10,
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
            p_local = Vector((r * cp, r * sp, minor_r * math.sin(theta)))
            v = bm.verts.new(xf @ p_local)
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
    _bm_set_smooth_subset(bm, vs, smooth)
    return vs


def _bm_set_smooth_subset(bm: bmesh.types.BMesh, verts: list, smooth: bool = True) -> None:
    vset = set(verts)
    for f in bm.faces:
        if f.is_valid and all(v in vset for v in f.verts):
            f.smooth = smooth


def _finalize_prop_bmesh(obj: bpy.types.Object, bm: bmesh.types.BMesh) -> None:
    """Recalculate outward normals while preserving per-face smooth/flat flags."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def _export_prop_glb(obj: bpy.types.Object, filename: str) -> Path:
    PROPS_DIR.mkdir(parents=True, exist_ok=True)
    apply_scale_rotation(obj)
    filepath = PROPS_DIR / filename

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    bpy.ops.export_scene.gltf(
        filepath=str(filepath),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_animations=False,
        export_image_format="AUTO",
    )
    print(f"[PROP EXPORTED] {filepath}")
    return filepath


# ---------------------------------------------------------------------------
# Individual Prop Builders (return created Object at origin (0, 0, 0))
# ---------------------------------------------------------------------------

def build_prop_phone() -> bpy.types.Object:
    """prop_phone.glb: Smartphone with dark glossy OLED screen & multi-lens camera island."""
    m_frame = make_mat("PhoneFrame", (0.10, 0.11, 0.13), roughness=0.28, metallic=0.82)
    m_back = make_mat("PhoneBack", (0.05, 0.06, 0.08), roughness=0.35, metallic=0.25)
    m_screen = make_mat("PhoneScreen", (0.012, 0.015, 0.022), roughness=0.05, metallic=0.10)
    m_lens = make_mat("PhoneLens", (0.02, 0.03, 0.06), roughness=0.04, metallic=0.20)
    m_chrome = make_mat("PhoneChrome", (0.72, 0.74, 0.78), roughness=0.18, metallic=0.92)
    m_flash = make_mat("PhoneFlash", (0.98, 0.90, 0.72), roughness=0.20, emission=(1.0, 0.92, 0.75), emission_strength=0.35)

    obj = new_mesh_obj("PropPhone", [m_frame, m_back, m_screen, m_lens, m_chrome, m_flash])
    bm = bmesh.new()

    # Offset slightly +Z so grip (0,0,0) is right at lower-middle palm center
    cz = 0.016
    # Outer metallic frame
    bm_add_beveled_box(bm, (0.0, 0.0, cz), (0.074, 0.009, 0.152), bevel=0.0025, mat_idx=0, segments=2)
    # Matte glass rear cover (+Y side)
    bm_add_beveled_box(bm, (0.0, 0.0044, cz), (0.070, 0.0014, 0.148), bevel=0.0005, mat_idx=1)
    # Dark glossy OLED display (-Y side, facing holder)
    bm_add_beveled_box(bm, (0.0, -0.0044, cz), (0.068, 0.0014, 0.144), bevel=0.0005, mat_idx=2)
    # Front selfie pinhole lens
    bm_add_cyl(bm, (0.0, -0.0052, cz + 0.066), 0.0020, 0.0020, 0.0008, segments=10, mat_idx=3, rot_euler=(math.pi * 0.5, 0.0, 0.0))

    # Rear camera island (+Y, upper-left corner)
    bm_add_beveled_box(bm, (-0.016, 0.0058, cz + 0.048), (0.030, 0.0024, 0.034), bevel=0.0010, mat_idx=0, segments=2)
    for lx, lz in ((-0.022, cz + 0.056), (-0.022, cz + 0.040), (-0.009, cz + 0.048)):
        bm_add_cyl(bm, (lx, 0.0072, lz), 0.0056, 0.0056, 0.0016, segments=14, mat_idx=4, rot_euler=(math.pi * 0.5, 0.0, 0.0))
        bm_add_cyl(bm, (lx, 0.0078, lz), 0.0042, 0.0042, 0.0010, segments=14, mat_idx=3, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    # LED flash dot
    bm_add_cyl(bm, (-0.009, 0.0071, cz + 0.058), 0.0022, 0.0022, 0.0008, segments=10, mat_idx=5, rot_euler=(math.pi * 0.5, 0.0, 0.0))

    # Side power & volume buttons
    bm_add_box(bm, (0.0375, 0.0, cz + 0.018), (0.0018, 0.0032, 0.018), mat_idx=4)
    bm_add_box(bm, (-0.0375, 0.0, cz + 0.024), (0.0018, 0.0030, 0.028), mat_idx=4)

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_coffee_cup() -> bpy.types.Object:
    """prop_coffee_cup.glb: Paper takeaway coffee cup with corrugated sleeve & sip lid."""
    m_cup = make_mat("CoffeePaper", (0.90, 0.86, 0.78), roughness=0.78)
    m_sleeve = make_mat("CoffeeSleeve", (0.48, 0.33, 0.20), roughness=0.90)
    m_lid = make_mat("CoffeeLid", (0.94, 0.94, 0.93), roughness=0.38)
    m_hole = make_mat("CoffeeDark", (0.06, 0.04, 0.03), roughness=0.45)

    obj = new_mesh_obj("PropCoffeeCup", [m_cup, m_sleeve, m_lid, m_hole])
    bm = bmesh.new()

    # Tapered paper body centered around Z=0 grip sleeve
    vs_body = bm_add_cyl(bm, (0.0, 0.0, 0.0), 0.029, 0.042, 0.118, segments=24, mat_idx=0)
    _bm_set_smooth_subset(bm, vs_body, True)

    # Corrugated kraft grip sleeve at grip center Z=0
    vs_sl = bm_add_cyl(bm, (0.0, 0.0, -0.004), 0.0345, 0.0395, 0.056, segments=24, mat_idx=1)
    _bm_set_smooth_subset(bm, vs_sl, True)
    for rz in (-0.024, -0.014, -0.004, 0.006, 0.016):
        t = (rz + 0.059) / 0.118
        r = 0.029 + (0.042 - 0.029) * t + 0.0014
        _bm_add_torus_ring(bm, (0.0, 0.0, rz), r, 0.0011, major_segs=24, minor_segs=6, mat_idx=1)

    # Rolled rim & snap-on dome lid
    _bm_add_torus_ring(bm, (0.0, 0.0, 0.059), 0.043, 0.0028, major_segs=24, minor_segs=8, mat_idx=2)
    vs_lid = bm_add_cyl(bm, (0.0, 0.0, 0.065), 0.045, 0.043, 0.010, segments=24, mat_idx=2)
    _bm_set_smooth_subset(bm, vs_lid, True)
    vs_dome = bm_add_cyl(bm, (0.0, 0.0, 0.074), 0.041, 0.037, 0.008, segments=24, mat_idx=2)
    _bm_set_smooth_subset(bm, vs_dome, True)
    _bm_add_torus_ring(bm, (0.0, 0.0, 0.078), 0.0365, 0.0022, major_segs=24, minor_segs=8, mat_idx=2)
    # Recessed top well & sip spout (+Y)
    bm_add_cyl(bm, (0.0, 0.0, 0.075), 0.034, 0.034, 0.003, segments=20, mat_idx=2)
    bm_add_beveled_box(bm, (0.0, 0.031, 0.080), (0.016, 0.010, 0.006), bevel=0.0015, mat_idx=2)
    bm_add_box(bm, (0.0, 0.033, 0.0832), (0.008, 0.003, 0.0012), mat_idx=3)
    bm_add_cyl(bm, (0.0, -0.012, 0.0768), 0.0015, 0.0015, 0.001, segments=8, mat_idx=3)

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_folder_docs() -> bpy.types.Object:
    """prop_folder_docs.glb: Red cardboard dossier folder with white paper sheets inside."""
    m_red = make_mat("FolderRed", (0.38, 0.032, 0.032), roughness=0.78)
    m_red_dk = make_mat("FolderSpine", (0.26, 0.022, 0.022), roughness=0.84)
    m_paper = make_mat("FolderPaper", (0.94, 0.93, 0.89), roughness=0.88)
    m_label = make_mat("FolderLabel", (0.92, 0.90, 0.84), roughness=0.75)
    m_ink = make_mat("FolderInk", (0.12, 0.12, 0.14), roughness=0.65)
    m_metal = make_mat("FolderClip", (0.72, 0.74, 0.78), roughness=0.26, metallic=0.88)

    obj = new_mesh_obj("PropFolderDocs", [m_red, m_red_dk, m_paper, m_label, m_ink, m_metal])
    bm = bmesh.new()

    # Spine near X=0, folder extends +X (0..0.22), centered in Y around grip (0,0,0)
    # Bottom cover
    bm_add_beveled_box(bm, (0.112, 0.0, -0.0085), (0.224, 0.308, 0.0032), bevel=0.0010, mat_idx=0)
    # Top cover (slightly angled open by ~2 deg for layered silhouette)
    bm_add_beveled_box(bm, (0.112, 0.0, 0.0085), (0.224, 0.308, 0.0032), bevel=0.0010, mat_idx=0, rot_euler=(0.0, -0.025, 0.0))
    # Spine fold at X = 0
    bm_add_beveled_box(bm, (0.0015, 0.0, 0.0), (0.005, 0.308, 0.019), bevel=0.0015, mat_idx=1)

    # White document sheets inside (fanned slightly so paper edges are unmistakable)
    for i, (dz, dy, yaw) in enumerate((
        (-0.0040, 0.002, 0.015),
        (-0.0012, -0.003, -0.020),
        (0.0016, 0.005, 0.028),
        (0.0042, 0.001, -0.010),
    )):
        bm_add_box(bm, (0.116, dy, dz), (0.208, 0.294, 0.0016), mat_idx=2, rot_euler=(0.0, -0.008 * i, yaw))

    # White printed dossier label on top cover
    bm_add_box(bm, (0.112, 0.045, 0.0104), (0.118, 0.068, 0.0010), mat_idx=3, rot_euler=(0.0, -0.025, 0.0))
    for ly in (0.062, 0.045, 0.028):
        bm_add_box(bm, (0.112, ly, 0.0110), (0.088, 0.005, 0.0005), mat_idx=4, rot_euler=(0.0, -0.025, 0.0))

    # Small metal paperclip / fastener at spine corner
    bm_add_beveled_box(bm, (0.195, 0.118, 0.0105), (0.024, 0.012, 0.003), bevel=0.0008, mat_idx=5, rot_euler=(0.0, -0.025, 0.0))

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_wrench() -> bpy.types.Object:
    """prop_wrench.glb: Chrome-vanadium steel combination wrench, grip at (0,0,0), length along +Y."""
    m_steel = make_mat("WrenchSteel", (0.68, 0.70, 0.74), roughness=0.26, metallic=0.92)
    m_recess = make_mat("WrenchRecess", (0.44, 0.46, 0.50), roughness=0.45, metallic=0.86)

    obj = new_mesh_obj("PropWrench", [m_steel, m_recess])
    bm = bmesh.new()

    # Main beam shaft centered near Y=0.02 (0,0,0 is middle hand grip)
    bm_add_beveled_box(bm, (0.0, 0.020, 0.0), (0.020, 0.165, 0.008), bevel=0.0022, mat_idx=0, segments=2)
    # Recessed grip channel on top & bottom
    bm_add_box(bm, (0.0, 0.020, 0.0038), (0.010, 0.118, 0.0016), mat_idx=1)
    bm_add_box(bm, (0.0, 0.020, -0.0038), (0.010, 0.118, 0.0016), mat_idx=1)

    # Open-end jaw (+Y = +0.105..+0.145) angled 15 deg
    bm_add_beveled_box(bm, (0.002, 0.106, 0.0), (0.040, 0.028, 0.010), bevel=0.0025, mat_idx=0, rot_euler=(0.0, 0.0, -0.26), segments=2)
    # Left & right jaw prongs forming U-opening
    bm_add_beveled_box(bm, (-0.012, 0.128, 0.0), (0.013, 0.030, 0.010), bevel=0.0020, mat_idx=0, rot_euler=(0.0, 0.0, -0.26))
    bm_add_beveled_box(bm, (0.015, 0.122, 0.0), (0.013, 0.028, 0.010), bevel=0.0020, mat_idx=0, rot_euler=(0.0, 0.0, -0.26))

    # Closed ring box-end (-Y = -0.072)
    _bm_add_torus_ring(bm, (0.0, -0.072, 0.0), 0.0145, 0.0052, major_segs=18, minor_segs=8, mat_idx=0)
    bm_add_beveled_box(bm, (0.0, -0.056, 0.0), (0.018, 0.018, 0.009), bevel=0.002, mat_idx=0)

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_crowbar_small() -> bpy.types.Object:
    """prop_crowbar_small.glb: Compact handheld pry-bar/crowbar along +Y, grip at (0,0,0)."""
    m_paint = make_mat("CrowbarBlue", (0.14, 0.22, 0.34), roughness=0.46, metallic=0.65)
    m_steel = make_mat("CrowbarSteel", (0.64, 0.66, 0.70), roughness=0.28, metallic=0.90)
    m_grip = make_mat("CrowbarRubber", (0.07, 0.07, 0.08), roughness=0.82)

    obj = new_mesh_obj("PropCrowbarSmall", [m_paint, m_steel, m_grip])
    bm = bmesh.new()

    # Hexagonal main bar shaft extending from Y=-0.10 to Y=+0.18
    vs_bar = bm_add_cyl(bm, (0.0, 0.040, 0.0), 0.0095, 0.0095, 0.270, segments=6, mat_idx=0, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    _bm_set_smooth_subset(bm, vs_bar, False)

    # Ribbed rubberized grip sleeve centered at (0, 0, 0)
    vs_gr = bm_add_cyl(bm, (0.0, 0.0, 0.0), 0.0125, 0.0125, 0.115, segments=12, mat_idx=2, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    _bm_set_smooth_subset(bm, vs_gr, True)
    for gy in (-0.042, -0.022, 0.0, 0.022, 0.042):
        _bm_add_torus_ring(bm, (0.0, gy, 0.0), 0.0128, 0.0018, major_segs=14, minor_segs=6, mat_idx=2, rot_euler=(math.pi * 0.5, 0.0, 0.0))

    # Flat chisel end at -Y
    bm_add_beveled_box(bm, (0.0, -0.108, 0.004), (0.022, 0.038, 0.006), bevel=0.0015, mat_idx=1, rot_euler=(0.18, 0.0, 0.0))

    # Curved gooseneck pry hook at +Y (continuous connected segments, curving up +Z then back)
    _bm_add_rod(bm, (0.0, 0.172, 0.0), (0.0, 0.205, 0.016), 0.0095, 0.0095, segments=8, mat_idx=0, smooth=False)
    _bm_add_rod(bm, (0.0, 0.205, 0.016), (0.0, 0.220, 0.044), 0.0095, 0.0090, segments=8, mat_idx=0, smooth=False)
    _bm_add_rod(bm, (0.0, 0.220, 0.044), (0.0, 0.208, 0.066), 0.0090, 0.0080, segments=8, mat_idx=1, smooth=False)
    bm_add_beveled_box(bm, (0.0, 0.198, 0.070), (0.022, 0.018, 0.007), bevel=0.0015, mat_idx=1, rot_euler=(-2.15, 0.0, 0.0))
    # Forked nail-puller prongs (overlapping claw plate cleanly with zero gap)
    bm_add_beveled_box(bm, (-0.007, 0.189, 0.073), (0.008, 0.024, 0.006), bevel=0.001, mat_idx=1, rot_euler=(-2.35, 0.0, 0.0))
    bm_add_beveled_box(bm, (0.007, 0.189, 0.073), (0.008, 0.024, 0.006), bevel=0.001, mat_idx=1, rot_euler=(-2.35, 0.0, 0.0))

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_usb_drive() -> bpy.types.Object:
    """prop_usb_drive.glb: Black & pink USB flash drive with metallic Type-A connector."""
    m_black = make_mat("UsbBlack", (0.05, 0.05, 0.06), roughness=0.40, metallic=0.10)
    m_pink = make_mat("UsbPink", (0.90, 0.18, 0.52), roughness=0.34)
    m_metal = make_mat("UsbMetal", (0.78, 0.80, 0.84), roughness=0.20, metallic=0.92)
    m_dark = make_mat("UsbSlot", (0.02, 0.02, 0.03), roughness=0.60)

    obj = new_mesh_obj("PropUsbDrive", [m_black, m_pink, m_metal, m_dark])
    bm = bmesh.new()

    # Main matte black body centered at grip (0, 0, 0)
    bm_add_beveled_box(bm, (0.0, -0.004, 0.0), (0.020, 0.042, 0.009), bevel=0.0018, mat_idx=0, segments=2)
    # Hot-pink accent collar & rear loop cap
    bm_add_beveled_box(bm, (0.0, 0.015, 0.0), (0.0208, 0.008, 0.0094), bevel=0.0012, mat_idx=1)
    bm_add_beveled_box(bm, (0.0, -0.026, 0.0), (0.018, 0.010, 0.0085), bevel=0.0020, mat_idx=1, segments=2)
    _bm_add_torus_ring(bm, (0.0, -0.032, 0.0), 0.0045, 0.0014, major_segs=14, minor_segs=6, mat_idx=2)
    # Pink top stripe indicator
    bm_add_box(bm, (0.0, -0.004, 0.0046), (0.006, 0.026, 0.0008), mat_idx=1)

    # Metallic USB Type-A plug extending +Y
    bm_add_beveled_box(bm, (0.0, 0.026, 0.0), (0.0124, 0.014, 0.0048), bevel=0.0004, mat_idx=2)
    bm_add_box(bm, (0.0, 0.028, 0.0012), (0.0108, 0.011, 0.0016), mat_idx=1)  # inner pink tongue
    bm_add_box(bm, (-0.0032, 0.027, 0.0025), (0.0024, 0.0024, 0.0004), mat_idx=3)
    bm_add_box(bm, (0.0032, 0.027, 0.0025), (0.0024, 0.0024, 0.0004), mat_idx=3)

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_keys() -> bpy.types.Object:
    """prop_keys.glb: Car key fob + split keyring + 2 dangling house/garage keys."""
    m_fob = make_mat("KeyFobBlack", (0.06, 0.06, 0.07), roughness=0.45)
    m_btn = make_mat("KeyFobBtn", (0.16, 0.17, 0.19), roughness=0.65)
    m_steel = make_mat("KeySteel", (0.76, 0.78, 0.82), roughness=0.22, metallic=0.92)
    m_brass = make_mat("KeyBrass", (0.82, 0.66, 0.28), roughness=0.28, metallic=0.88)

    obj = new_mesh_obj("PropKeys", [m_fob, m_btn, m_steel, m_brass])
    bm = bmesh.new()

    # Main car key fob centered at grip (0, 0, 0)
    bm_add_beveled_box(bm, (0.0, 0.0, 0.0), (0.032, 0.056, 0.013), bevel=0.0040, mat_idx=0, segments=2)
    # 2 buttons on top face (+Z)
    bm_add_beveled_box(bm, (0.0, 0.010, 0.0068), (0.016, 0.012, 0.0022), bevel=0.0008, mat_idx=1)
    bm_add_beveled_box(bm, (0.0, -0.006, 0.0068), (0.016, 0.012, 0.0022), bevel=0.0008, mat_idx=1)
    # Car metal blade extending +Y
    bm_add_box(bm, (0.0, 0.048, 0.0), (0.007, 0.042, 0.0026), mat_idx=2)
    bm_add_box(bm, (0.0, 0.049, 0.0014), (0.0024, 0.034, 0.0008), mat_idx=1)

    # Split metal keyring at rear (-Y = -0.032)
    _bm_add_torus_ring(bm, (0.0, -0.034, 0.0), 0.013, 0.0018, major_segs=20, minor_segs=6, mat_idx=2)

    # Brass house key dangling at slight angle
    bm_add_cyl(bm, (-0.014, -0.056, -0.004), 0.010, 0.010, 0.0024, segments=10, mat_idx=3, rot_euler=(0.15, 0.0, 0.28))
    bm_add_box(bm, (-0.024, -0.080, -0.008), (0.006, 0.038, 0.0020), mat_idx=3, rot_euler=(0.15, 0.0, 0.28))
    bm_add_box(bm, (-0.028, -0.088, -0.009), (0.003, 0.014, 0.0020), mat_idx=3, rot_euler=(0.15, 0.0, 0.28))

    # Steel garage key dangling on opposite side
    bm_add_beveled_box(bm, (0.014, -0.054, -0.006), (0.018, 0.018, 0.0026), bevel=0.001, mat_idx=2, rot_euler=(0.22, 0.12, -0.30))
    bm_add_box(bm, (0.024, -0.078, -0.012), (0.006, 0.036, 0.0022), mat_idx=2, rot_euler=(0.22, 0.12, -0.30))

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_cigarette() -> bpy.types.Object:
    """prop_cigarette.glb: Cigarette along +Y with cork filter, paper tube, ash & glowing ember."""
    m_filter = make_mat("CigFilter", (0.76, 0.54, 0.30), roughness=0.82)
    m_band = make_mat("CigGoldBand", (0.85, 0.72, 0.32), roughness=0.35, metallic=0.75)
    m_paper = make_mat("CigPaper", (0.94, 0.93, 0.90), roughness=0.88)
    m_ash = make_mat("CigAsh", (0.24, 0.23, 0.22), roughness=0.96)
    m_ember = make_mat("CigEmber", (1.0, 0.26, 0.03), roughness=0.55, emission=(1.0, 0.30, 0.04), emission_strength=4.0)

    obj = new_mesh_obj("PropCigarette", [m_filter, m_band, m_paper, m_ash, m_ember])
    bm = bmesh.new()

    # Origin (0,0,0) right at the finger pinch near filter-paper seam
    rx90 = (math.pi * 0.5, 0.0, 0.0)
    # Filter (-Y = -0.022 .. 0.0)
    vs_f = bm_add_cyl(bm, (0.0, -0.011, 0.0), 0.0041, 0.0041, 0.022, segments=14, mat_idx=0, rot_euler=rx90)
    _bm_set_smooth_subset(bm, vs_f, True)
    # Thin gold ring
    vs_b = bm_add_cyl(bm, (0.0, 0.0006, 0.0), 0.00415, 0.00415, 0.0014, segments=14, mat_idx=1, rot_euler=rx90)
    _bm_set_smooth_subset(bm, vs_b, True)
    # White paper tube (+Y = 0.001 .. 0.056)
    vs_p = bm_add_cyl(bm, (0.0, 0.0285, 0.0), 0.0040, 0.0040, 0.055, segments=14, mat_idx=2, rot_euler=rx90)
    _bm_set_smooth_subset(bm, vs_p, True)
    # Charred ash collar + glowing ember tip (+Y = 0.056 .. 0.064)
    vs_a = bm_add_cyl(bm, (0.0, 0.058, 0.0), 0.0040, 0.0036, 0.0045, segments=12, mat_idx=3, rot_euler=rx90)
    _bm_set_smooth_subset(bm, vs_a, True)
    _bm_add_sphere(bm, (0.0, 0.0605, 0.0), (0.0033, 0.0028, 0.0033), mat_idx=4, u_segs=12, v_segs=8)

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_thermos() -> bpy.types.Object:
    """prop_thermos.glb: Brushed stainless steel thermos mug/flask, grip at (0,0,0)."""
    m_steel = make_mat("ThermosSteel", (0.72, 0.74, 0.78), roughness=0.28, metallic=0.88)
    m_rubber = make_mat("ThermosRubber", (0.07, 0.07, 0.08), roughness=0.76)
    m_rim = make_mat("ThermosChrome", (0.82, 0.84, 0.88), roughness=0.18, metallic=0.94)

    obj = new_mesh_obj("PropThermos", [m_steel, m_rubber, m_rim])
    bm = bmesh.new()

    # Main stainless cylindrical flask (Z = -0.115 .. +0.115)
    vs_body = bm_add_cyl(bm, (0.0, 0.0, -0.015), 0.039, 0.041, 0.175, segments=24, mat_idx=0)
    _bm_set_smooth_subset(bm, vs_body, True)
    # Rubber bottom bumper
    vs_bot = bm_add_cyl(bm, (0.0, 0.0, -0.106), 0.040, 0.040, 0.014, segments=24, mat_idx=1)
    _bm_set_smooth_subset(bm, vs_bot, True)
    # Matte black grip band right around Z=0
    vs_grip = bm_add_cyl(bm, (0.0, 0.0, 0.0), 0.0418, 0.0422, 0.072, segments=24, mat_idx=1)
    _bm_set_smooth_subset(bm, vs_grip, True)
    for gz in (-0.025, 0.0, 0.025):
        _bm_add_torus_ring(bm, (0.0, 0.0, gz), 0.0424, 0.0014, major_segs=24, minor_segs=6, mat_idx=1)

    # Shoulder taper & dark insulated neck collar
    vs_neck = bm_add_cyl(bm, (0.0, 0.0, 0.078), 0.041, 0.034, 0.014, segments=24, mat_idx=1)
    _bm_set_smooth_subset(bm, vs_neck, True)
    # Screw-on stainless drinking cup lid
    vs_cap = bm_add_cyl(bm, (0.0, 0.0, 0.104), 0.039, 0.036, 0.042, segments=24, mat_idx=0)
    _bm_set_smooth_subset(bm, vs_cap, True)
    _bm_add_torus_ring(bm, (0.0, 0.0, 0.124), 0.0345, 0.0022, major_segs=24, minor_segs=8, mat_idx=2)
    bm_add_cyl(bm, (0.0, 0.0, 0.125), 0.034, 0.034, 0.002, segments=20, mat_idx=0)

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_laptop() -> bpy.types.Object:
    """prop_laptop.glb: Open matte-black laptop with glowing display & keyboard."""
    m_chassis = make_mat("LaptopChassis", (0.07, 0.07, 0.08), roughness=0.38, metallic=0.55)
    m_keys = make_mat("LaptopKeys", (0.03, 0.03, 0.035), roughness=0.68)
    m_track = make_mat("LaptopTrackpad", (0.10, 0.10, 0.12), roughness=0.30, metallic=0.35)
    m_screen = make_mat("LaptopScreen", (0.14, 0.28, 0.44), roughness=0.14, emission=(0.26, 0.56, 0.88), emission_strength=1.55)
    m_ui = make_mat("LaptopUI", (0.85, 0.92, 1.0), roughness=0.20, emission=(0.75, 0.88, 1.0), emission_strength=2.2)

    obj = new_mesh_obj("PropLaptop", [m_chassis, m_keys, m_track, m_screen, m_ui])
    bm = bmesh.new()

    # Base resting at Z=0..0.014, centered in X, front edge at Y=-0.115, hinge at Y=+0.115
    bm_add_beveled_box(bm, (0.0, 0.0, 0.007), (0.335, 0.230, 0.013), bevel=0.0025, mat_idx=0, segments=2)
    # Recessed keyboard deck & key rows
    bm_add_box(bm, (0.0, 0.025, 0.0132), (0.286, 0.108, 0.0014), mat_idx=1)
    for r in range(5):
        ry = -0.018 + r * 0.021
        bm_add_box(bm, (0.0, ry, 0.0144), (0.278, 0.015, 0.0016), mat_idx=1)
    # Trackpad in front
    bm_add_beveled_box(bm, (0.0, -0.068, 0.0138), (0.102, 0.064, 0.0010), bevel=0.0005, mat_idx=2)
    # Hinge barrel
    bm_add_cyl(bm, (0.0, 0.110, 0.014), 0.0065, 0.0065, 0.240, segments=12, mat_idx=0, rot_euler=(0.0, math.pi * 0.5, 0.0))

    # Open screen lid (~108 deg open, tilted slightly back +Y)
    tilt = math.radians(-18.0)  # tilts top toward +Y, screen faces -Y
    pivot = Vector((0.0, 0.112, 0.014))
    lid_center_local = Vector((0.0, 0.0, 0.110))
    xf_lid = Matrix.Translation(pivot) @ Euler((tilt, 0.0, 0.0), "XYZ").to_matrix().to_4x4()

    def _lid_pos(local_xyz):
        return tuple(xf_lid @ Vector(local_xyz))

    bm_add_beveled_box(bm, _lid_pos((0.0, 0.0, 0.110)), (0.335, 0.007, 0.216), bevel=0.0020, mat_idx=0, rot_euler=(tilt, 0.0, 0.0), segments=2)
    # Glowing display panel facing -Y
    bm_add_box(bm, _lid_pos((0.0, -0.0036, 0.112)), (0.312, 0.0014, 0.194), mat_idx=3, rot_euler=(tilt, 0.0, 0.0))
    # Subtle active UI window bars on screen
    bm_add_box(bm, _lid_pos((-0.055, -0.0046, 0.135)), (0.145, 0.0006, 0.088), mat_idx=4, rot_euler=(tilt, 0.0, 0.0))
    bm_add_box(bm, _lid_pos((0.078, -0.0046, 0.095)), (0.095, 0.0006, 0.110), mat_idx=4, rot_euler=(tilt, 0.0, 0.0))

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_tracker() -> bpy.types.Object:
    """prop_tracker.glb: Compact black magnetic GPS tracker with glowing red LED."""
    m_case = make_mat("TrackerBody", (0.05, 0.05, 0.06), roughness=0.52, metallic=0.12)
    m_mag = make_mat("TrackerMagnet", (0.14, 0.15, 0.17), roughness=0.38, metallic=0.72)
    m_bezel = make_mat("TrackerBezel", (0.28, 0.30, 0.34), roughness=0.25, metallic=0.85)
    m_led = make_mat("TrackerRedLED", (1.0, 0.06, 0.04), roughness=0.15, emission=(1.0, 0.08, 0.05), emission_strength=5.5)

    obj = new_mesh_obj("PropTracker", [m_case, m_mag, m_bezel, m_led])
    bm = bmesh.new()

    # Main rugged housing centered at (0, 0, 0)
    bm_add_beveled_box(bm, (0.0, 0.0, 0.0), (0.050, 0.074, 0.020), bevel=0.0040, mat_idx=0, segments=2)
    # Rubberized side grip ribs
    for ry in (-0.018, 0.0, 0.018):
        bm_add_box(bm, (0.0, ry, 0.0), (0.0525, 0.005, 0.013), mat_idx=0)
    # Magnetic base plate (-Z)
    bm_add_beveled_box(bm, (0.0, 0.0, -0.0095), (0.044, 0.066, 0.003), bevel=0.001, mat_idx=1)
    # Stubby GPS antenna bump (+Y)
    bm_add_beveled_box(bm, (0.014, 0.040, -0.002), (0.012, 0.014, 0.012), bevel=0.003, mat_idx=0)
    # Metallic LED bezel + glowing red diode (+Z)
    bm_add_cyl(bm, (0.0, 0.014, 0.0102), 0.0058, 0.0058, 0.0020, segments=14, mat_idx=2)
    _bm_add_sphere(bm, (0.0, 0.014, 0.0110), (0.0040, 0.0040, 0.0026), mat_idx=3, u_segs=12, v_segs=8)
    # Corner screws
    for sx in (-0.018, 0.018):
        for sy in (-0.028, 0.028):
            bm_add_cyl(bm, (sx, sy, 0.0101), 0.0022, 0.0022, 0.0010, segments=8, mat_idx=2)

    _finalize_prop_bmesh(obj, bm)
    return obj


def build_prop_hat_cap_kolya() -> bpy.types.Object:
    """prop_hat_cap_kolya.glb: Classic 8-panel flat cap (vosmiklinka) with front peak (+Y)."""
    m_wool_a = make_mat("KolyaCapWoolA", (0.13, 0.12, 0.11), roughness=0.88)
    m_wool_b = make_mat("KolyaCapWoolB", (0.18, 0.16, 0.14), roughness=0.88)
    m_seam = make_mat("KolyaCapSeam", (0.08, 0.07, 0.07), roughness=0.92)
    m_band = make_mat("KolyaCapSweatband", (0.06, 0.05, 0.05), roughness=0.78)

    obj = new_mesh_obj("PropHatCapKolya", [m_wool_a, m_wool_b, m_seam, m_band])
    bm = bmesh.new()

    # Origin (0,0,0) at lower-brow rim center; peak extends +Y (works on Head bone & in hand)
    # Inner sweatband rim
    vs_band = bm_add_cyl(bm, (0.0, -0.004, 0.016), 0.096, 0.098, 0.032, segments=24, mat_idx=3)
    _bm_set_smooth_subset(bm, vs_band, True)

    # 8-panel crown (constructed from 8 radial lofted wedges converging at top crown button)
    segs_total = 32
    rings_spec = [
        # (y_off, z, rx, ry)
        (-0.004, 0.004, 0.098, 0.108),
        (0.014, 0.036, 0.116, 0.128),
        (0.022, 0.068, 0.122, 0.136),
        (0.014, 0.094, 0.096, 0.108),
        (0.004, 0.106, 0.042, 0.048),
    ]
    ring_verts = []
    for y_off, z, rx, ry in rings_spec:
        rv = []
        for s in range(segs_total):
            th = (2.0 * math.pi * s) / segs_total
            # Subtle puffy 8-panel scallop (cos(8*th) crease at panel seams)
            seam_dip = 1.0 - 0.035 * abs(math.sin(4.0 * th))
            x = math.cos(th) * rx * seam_dip
            y = y_off + math.sin(th) * ry * seam_dip
            rv.append(bm.verts.new((x, y, z)))
        ring_verts.append(rv)

    for r_idx in range(len(rings_spec) - 1):
        r0, r1 = ring_verts[r_idx], ring_verts[r_idx + 1]
        for s in range(segs_total):
            sn = (s + 1) % segs_total
            panel = (s // 4) % 2
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.material_index = panel  # alternating subtle herringbone/panel tone
            f.smooth = True

    # Cap top pole
    top_pole = bm.verts.new((0.0, 0.004, 0.108))
    rn = ring_verts[-1]
    for s in range(segs_total):
        sn = (s + 1) % segs_total
        f = bm.faces.new((top_pole, rn[s], rn[sn]))
        f.material_index = (s // 4) % 2
        f.smooth = True

    # 8 stitched seam ribs hugging the crown contour from top button down to rim
    p_top = Vector((0.0, 0.004, 0.108))
    for p_idx in range(8):
        ang = (2.0 * math.pi * p_idx) / 8.0
        seam_pts = []
        for y_off, z, rx, ry in rings_spec[1:]:
            seam_dip = 1.0 - 0.035 * abs(math.sin(4.0 * ang))
            seam_pts.append(Vector((math.cos(ang) * rx * seam_dip, y_off + math.sin(ang) * ry * seam_dip, z)))
        seam_pts.append(p_top)
        for k in range(len(seam_pts) - 1):
            _bm_add_rod(bm, seam_pts[k], seam_pts[k + 1], 0.0020, 0.0020, segments=6, mat_idx=2, smooth=True)

    # Top covered crown button ("пипка")
    _bm_add_sphere(bm, (0.0, 0.004, 0.110), (0.012, 0.012, 0.0065), mat_idx=2, u_segs=14, v_segs=8)

    # Smooth curved stitched front visor / peak extending +Y (single clean lofted brim)
    visor_u = 13
    visor_top_inner, visor_top_outer = [], []
    visor_bot_inner, visor_bot_outer = [], []
    for u in range(visor_u):
        t = -1.0 + 2.0 * (u / (visor_u - 1))  # -1..+1 across front arc
        ang = t * math.radians(52.0)
        x_in = math.sin(ang) * 0.090
        y_in = math.cos(ang) * 0.098
        z_in = 0.008 - 0.005 * (t * t)
        reach = 0.056 * math.cos(t * 0.65)
        x_out = math.sin(ang) * (0.090 + reach)
        y_out = math.cos(ang) * (0.098 + reach)
        z_out = -0.005 - 0.008 * (t * t)
        th = 0.0045
        visor_top_inner.append(bm.verts.new((x_in, y_in, z_in + th)))
        visor_bot_inner.append(bm.verts.new((x_in, y_in, z_in - th)))
        visor_top_outer.append(bm.verts.new((x_out, y_out, z_out + th * 0.7)))
        visor_bot_outer.append(bm.verts.new((x_out, y_out, z_out - th * 0.7)))

    for u in range(visor_u - 1):
        for quad in (
            (visor_top_inner[u], visor_top_inner[u + 1], visor_top_outer[u + 1], visor_top_outer[u]),
            (visor_bot_outer[u], visor_bot_outer[u + 1], visor_bot_inner[u + 1], visor_bot_inner[u]),
            (visor_top_outer[u], visor_top_outer[u + 1], visor_bot_outer[u + 1], visor_bot_outer[u]),
            (visor_bot_inner[u], visor_bot_inner[u + 1], visor_top_inner[u + 1], visor_top_inner[u]),
        ):
            f = bm.faces.new(quad)
            f.material_index = 0
            f.smooth = True
    for end_quad in (
        (visor_top_inner[0], visor_top_outer[0], visor_bot_outer[0], visor_bot_inner[0]),
        (visor_bot_inner[-1], visor_bot_outer[-1], visor_top_outer[-1], visor_top_inner[-1]),
    ):
        f = bm.faces.new(end_quad)
        f.material_index = 0
        f.smooth = True

    _finalize_prop_bmesh(obj, bm)
    return obj


PROP_BUILDERS: List[Tuple[str, Callable[[], bpy.types.Object]]] = [
    ("prop_phone.glb", build_prop_phone),
    ("prop_coffee_cup.glb", build_prop_coffee_cup),
    ("prop_folder_docs.glb", build_prop_folder_docs),
    ("prop_wrench.glb", build_prop_wrench),
    ("prop_crowbar_small.glb", build_prop_crowbar_small),
    ("prop_usb_drive.glb", build_prop_usb_drive),
    ("prop_keys.glb", build_prop_keys),
    ("prop_cigarette.glb", build_prop_cigarette),
    ("prop_thermos.glb", build_prop_thermos),
    ("prop_laptop.glb", build_prop_laptop),
    ("prop_tracker.glb", build_prop_tracker),
    ("prop_hat_cap_kolya.glb", build_prop_hat_cap_kolya),
]


def build_all_cutscene_props(arrange_preview: bool = True) -> None:
    """Build and export all 12 cutscene props to assets/blender/props/*.glb.

    When arrange_preview=True, lays all 12 props neatly on a grid alongside HumanoidRig
    for visual inspection and rendering.
    """
    setup_scene_units(fps=30)
    exported: List[Tuple[str, bpy.types.Object]] = []

    for fname, builder in PROP_BUILDERS:
        clear_scene()
        setup_scene_units(fps=30)
        obj = builder()
        _export_prop_glb(obj, fname)

    if arrange_preview:
        clear_scene()
        setup_scene_units(fps=30)
        from blender_rig_helpers import create_humanoid_rig

        create_humanoid_rig("HumanoidRig")

        # Arrange all 12 props cleanly on a 4x3 display grid in front/right of the rig
        cols = 4
        spacing_x = 0.48
        spacing_y = 0.45
        start_x = 0.65
        start_y = -0.45
        for idx, (fname, builder) in enumerate(PROP_BUILDERS):
            obj = builder()
            apply_scale_rotation(obj)
            col = idx % cols
            row = idx // cols
            obj.location = Vector((start_x + col * spacing_x, start_y + row * spacing_y, 0.25))
            exported.append((fname, obj))

        print(f"[PREVIEW] Arranged {len(exported)} props alongside HumanoidRig.")
