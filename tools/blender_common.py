"""Shared Blender 5.3 scene, material, architectural, and interior bmesh helpers."""
import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "blender"
TEX_DIR = OUT_DIR / "textures"
FONT_BOLD = r"C:\Windows\Fonts\arialbd.ttf"


# ---------------------------------------------------------------------------
# Scene, Material & Export Helpers
# ---------------------------------------------------------------------------

def clear_scene() -> None:
    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in (
        bpy.data.meshes,
        bpy.data.materials,
        bpy.data.images,
        bpy.data.armatures,
        bpy.data.actions,
        bpy.data.curves,
        bpy.data.lights,
        bpy.data.cameras,
    ):
        for item in list(col):
            if item.users == 0:
                col.remove(item)


def _find_bsdf(nt: bpy.types.NodeTree):
    for n in nt.nodes:
        if n.type == "BSDF_PRINCIPLED":
            return n
    return nt.nodes.new("ShaderNodeBsdfPrincipled")


def make_mat(
    name: str,
    color=(0.7, 0.7, 0.7, 1.0),
    roughness: float = 0.65,
    metallic: float = 0.0,
    emission=None,
    emission_strength: float = 0.0,
    alpha: float = 1.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = _find_bsdf(nt)
    rgba = tuple(color) + (1.0,) if len(color) == 3 else tuple(color)
    if "Base Color" in bsdf.inputs:
        bsdf.inputs["Base Color"].default_value = rgba
    if "Roughness" in bsdf.inputs:
        bsdf.inputs["Roughness"].default_value = roughness
    if "Metallic" in bsdf.inputs:
        bsdf.inputs["Metallic"].default_value = metallic
    if "Alpha" in bsdf.inputs:
        bsdf.inputs["Alpha"].default_value = alpha
    if emission is not None and "Emission Color" in bsdf.inputs:
        ergba = tuple(emission) + (1.0,) if len(emission) == 3 else tuple(emission)
        bsdf.inputs["Emission Color"].default_value = ergba
    if "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 0.99:
        mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else "OPAQUE"
    return mat


def make_tex_mat(name: str, tex_filename: str, roughness: float = 0.45, emit: float = 0.14) -> bpy.types.Material:
    mat = make_mat(name, color=(1.0, 1.0, 1.0, 1.0), roughness=roughness)
    tex_path = TEX_DIR / tex_filename
    if not tex_path.exists():
        return mat
    nt = mat.node_tree
    bsdf = _find_bsdf(nt)
    tex_node = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(str(tex_path), check_existing=True)
    tex_node.image = img
    nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
    if emit > 0.0 and "Emission Color" in bsdf.inputs:
        nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emit
    return mat


def new_mesh_obj(name: str, materials=None, location=(0.0, 0.0, 0.0)) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    bpy.context.collection.objects.link(obj)
    if materials:
        for m in materials:
            obj.data.materials.append(m)
    return obj


def finalize_bmesh(obj: bpy.types.Object, bm: bmesh.types.BMesh, smooth: bool = False) -> None:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = smooth
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def export_glb(filename: str, with_animations: bool = False) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    filepath = str(OUT_DIR / filename)
    bpy.ops.object.select_all(action="SELECT")
    kwargs = dict(
        filepath=filepath,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_animations=with_animations,
        export_image_format="AUTO",
    )
    if with_animations:
        kwargs.update(
            export_animation_mode="ACTIONS",
            export_nla_strips=False,
            export_anim_slide_to_zero=True,
            export_optimize_animation_size=False,
        )
    bpy.ops.export_scene.gltf(**kwargs)
    print(f"[EXPORTED] {filepath}")


# ---------------------------------------------------------------------------
# Primitive & Architectural BMesh Builders
# ---------------------------------------------------------------------------

def bm_add_box(bm: bmesh.types.BMesh, center, size, mat_idx: int = 0, rot_euler=(0.0, 0.0, 0.0)) -> list:
    sx, sy, sz = size
    mat = Matrix.Translation(Vector(center)) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    mat = mat @ Matrix.Diagonal(Vector((sx, sy, sz, 1.0)))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    verts = res["verts"]
    vset = set(verts)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx
    return verts


def bm_add_beveled_box(
    bm: bmesh.types.BMesh,
    center,
    size,
    bevel: float = 0.04,
    mat_idx: int = 0,
    rot_euler=(0.0, 0.0, 0.0),
    segments: int = 1,
) -> list:
    sx, sy, sz = size
    b_max = min(abs(sx), abs(sy), abs(sz)) * 0.35
    b = min(bevel, b_max)
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal(Vector((sx, sy, sz, 1.0))))
    verts = res["verts"]
    vset = set(verts)
    edges = [e for e in bm.edges if e.verts[0] in vset and e.verts[1] in vset]
    if b > 0.002 and edges:
        bev = bmesh.ops.bevel(bm, geom=edges, offset=b, segments=segments, affect="EDGES", clamp_overlap=True)
        verts = [v for v in bev.get("verts", []) if v.is_valid]
        vset = set(verts)
    xf = Matrix.Translation(Vector(center)) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    for f in bm.faces:
        if f.is_valid and all(v in vset for v in f.verts):
            f.material_index = mat_idx
    return verts


def bm_add_cyl(
    bm: bmesh.types.BMesh,
    center,
    radius1: float,
    radius2: float,
    depth: float,
    segments: int = 14,
    mat_idx: int = 0,
    rot_euler=(0.0, 0.0, 0.0),
) -> list:
    mat = Matrix.Translation(Vector(center)) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    res = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=radius1,
        radius2=radius2,
        depth=depth,
        matrix=mat,
    )
    verts = res["verts"]
    vset = set(verts)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx
    return verts


def bm_add_taper_box(
    bm: bmesh.types.BMesh,
    center,
    bottom_xy: tuple[float, float],
    top_xy: tuple[float, float],
    height: float,
    top_offset_xy: tuple[float, float] = (0.0, 0.0),
    mat_idx: int = 0,
    rot_euler=(0.0, 0.0, 0.0),
) -> list:
    """Create a tapered prism (great for sloped car cabins, hoods, roofs)."""
    bx, by = bottom_xy[0] * 0.5, bottom_xy[1] * 0.5
    tx, ty = top_xy[0] * 0.5, top_xy[1] * 0.5
    ox, oy = top_offset_xy
    hz = height * 0.5
    pts = [
        (-bx, -by, -hz), (bx, -by, -hz), (bx, by, -hz), (-bx, by, -hz),
        (-tx + ox, -ty + oy, hz), (tx + ox, -ty + oy, hz), (tx + ox, ty + oy, hz), (-tx + ox, ty + oy, hz),
    ]
    xf = Matrix.Translation(Vector(center)) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    vs = [bm.verts.new(xf @ Vector(p)) for p in pts]
    face_idxs = [
        (0, 3, 2, 1),
        (4, 5, 6, 7),
        (0, 1, 5, 4),
        (1, 2, 6, 5),
        (2, 3, 7, 6),
        (3, 0, 4, 7),
    ]
    for idxs in face_idxs:
        f = bm.faces.new([vs[i] for i in idxs])
        f.material_index = mat_idx
    return vs


def bm_add_uv_quad(
    bm: bmesh.types.BMesh,
    center,
    width: float,
    height: float,
    facing: str = "+Y",
    mat_idx: int = 0,
) -> None:
    uv_layer = bm.loops.layers.uv.verify()
    cx, cy, cz = center
    hw, hh = width * 0.5, height * 0.5
    if facing == "+Y":
        coords = [(cx + hw, cy, cz - hh), (cx - hw, cy, cz - hh), (cx - hw, cy, cz + hh), (cx + hw, cy, cz + hh)]
    elif facing == "-Y":
        coords = [(cx - hw, cy, cz - hh), (cx + hw, cy, cz - hh), (cx + hw, cy, cz + hh), (cx - hw, cy, cz + hh)]
    elif facing == "+X":
        coords = [(cx, cy - hw, cz - hh), (cx, cy + hw, cz - hh), (cx, cy + hw, cz + hh), (cx, cy - hw, cz + hh)]
    else:
        coords = [(cx, cy + hw, cz - hh), (cx, cy - hw, cz - hh), (cx, cy - hw, cz + hh), (cx, cy + hw, cz + hh)]
    vs = [bm.verts.new(c) for c in coords]
    f = bm.faces.new(vs)
    f.material_index = mat_idx
    for loop, uv in zip(f.loops, [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]):
        loop[uv_layer].uv = uv


def add_signboard(bm: bmesh.types.BMesh, center, width: float, height: float, facing: str, frame_mat: int, tex_mat: int) -> None:
    cx, cy, cz = center
    depth = 0.12
    if facing == "+Y":
        bm_add_box(bm, (cx, cy, cz), (width + 0.18, depth, height + 0.18), mat_idx=frame_mat)
        bm_add_uv_quad(bm, (cx, cy + depth * 0.5 + 0.015, cz), width, height, facing="+Y", mat_idx=tex_mat)
    elif facing == "-Y":
        bm_add_box(bm, (cx, cy, cz), (width + 0.18, depth, height + 0.18), mat_idx=frame_mat)
        bm_add_uv_quad(bm, (cx, cy - depth * 0.5 - 0.015, cz), width, height, facing="-Y", mat_idx=tex_mat)
    elif facing == "+X":
        bm_add_box(bm, (cx, cy, cz), (depth, width + 0.18, height + 0.18), mat_idx=frame_mat)
        bm_add_uv_quad(bm, (cx + depth * 0.5 + 0.015, cy, cz), width, height, facing="+X", mat_idx=tex_mat)
    else:
        bm_add_box(bm, (cx, cy, cz), (depth, width + 0.18, height + 0.18), mat_idx=frame_mat)
        bm_add_uv_quad(bm, (cx - depth * 0.5 - 0.015, cy, cz), width, height, facing="-X", mat_idx=tex_mat)


# ---------------------------------------------------------------------------
# Detailed Architectural Helpers
# ---------------------------------------------------------------------------

def bm_add_detailed_window(
    bm: bmesh.types.BMesh,
    center,
    w: float,
    h: float,
    facing: str,
    glass_mat: int,
    frame_mat: int,
    sill_mat: int = -1,
    mullions: bool = True,
) -> None:
    """Lightweight low-poly window: proud outer frame quad, glass pane quad, and protruding windowsill."""
    if sill_mat < 0:
        sill_mat = frame_mat
    cx, cy, cz = center
    fw = 0.08
    if facing in ("+Y", "-Y"):
        s = 1.0 if facing == "+Y" else -1.0
        bm_add_uv_quad(bm, (cx, cy + s * 0.032, cz), w, h, facing=facing, mat_idx=frame_mat)
        bm_add_uv_quad(bm, (cx, cy + s * 0.052, cz), w - fw * 2.0, h - fw * 2.0, facing=facing, mat_idx=glass_mat)
        bm_add_box(bm, (cx, cy + s * 0.10, cz - h * 0.5 - 0.02), (w + 0.18, 0.20, 0.10), mat_idx=sill_mat)
    else:
        s = 1.0 if facing == "+X" else -1.0
        bm_add_uv_quad(bm, (cx + s * 0.032, cy, cz), w, h, facing=facing, mat_idx=frame_mat)
        bm_add_uv_quad(bm, (cx + s * 0.052, cy, cz), w - fw * 2.0, h - fw * 2.0, facing=facing, mat_idx=glass_mat)
        bm_add_box(bm, (cx + s * 0.10, cy, cz - h * 0.5 - 0.02), (0.20, w + 0.18, 0.10), mat_idx=sill_mat)


def bm_add_window_facade(
    bm: bmesh.types.BMesh,
    wall_coord: float,
    span_len: float,
    floors: int,
    floor_h: float,
    z0: float,
    cols: int,
    facing: str,
    glass_mat: int,
    frame_mat: int,
    sill_mat: int = -1,
    win_w: float = 1.45,
    win_h: float = 1.55,
    skip_ground_indices=(),
) -> None:
    usable = span_len - 2.8
    step = usable / max(1, cols - 1) if cols > 1 else 0.0
    for f in range(floors):
        zc = z0 + f * floor_h + floor_h * 0.52
        for c in range(cols):
            if f == 0 and c in skip_ground_indices:
                continue
            off = -usable * 0.5 + c * step if cols > 1 else 0.0
            if facing in ("+Y", "-Y"):
                bm_add_detailed_window(bm, (off, wall_coord, zc), win_w, win_h, facing, glass_mat, frame_mat, sill_mat)
            else:
                bm_add_detailed_window(bm, (wall_coord, off, zc), win_w, win_h, facing, glass_mat, frame_mat, sill_mat)


def bm_add_balcony(
    bm: bmesh.types.BMesh,
    center,
    w: float,
    d: float,
    h: float,
    facing: str,
    slab_mat: int,
    rail_mat: int,
    screen_mat: int,
) -> None:
    cx, cy, cz = center
    if facing in ("+Y", "-Y"):
        s = 1.0 if facing == "+Y" else -1.0
        bm_add_box(bm, (cx, cy + s * d * 0.5, cz), (w, d, 0.12), mat_idx=slab_mat)
        bm_add_box(bm, (cx, cy + s * (d - 0.04), cz + h * 0.52), (w - 0.08, 0.07, h * 0.88), mat_idx=screen_mat)
        bm_add_box(bm, (cx - w * 0.5 + 0.04, cy + s * d * 0.5, cz + h * 0.52), (0.07, d, h * 0.88), mat_idx=screen_mat)
        bm_add_box(bm, (cx + w * 0.5 - 0.04, cy + s * d * 0.5, cz + h * 0.52), (0.07, d, h * 0.88), mat_idx=screen_mat)
    else:
        s = 1.0 if facing == "+X" else -1.0
        bm_add_box(bm, (cx + s * d * 0.5, cy, cz), (d, w, 0.12), mat_idx=slab_mat)
        bm_add_box(bm, (cx + s * (d - 0.04), cy, cz + h * 0.52), (0.07, w - 0.08, h * 0.88), mat_idx=screen_mat)


def bm_add_entrance_porch(
    bm: bmesh.types.BMesh,
    center_xy,
    wall_y: float,
    facing: str,
    concrete_mat: int,
    door_mat: int,
    metal_mat: int,
    lamp_mat: int,
    door_w: float = 1.6,
) -> None:
    """Residential/office entrance with steps, recessed door, canopy, struts, and porch lamp."""
    s = 1.0 if facing == "+Y" else -1.0
    x, _ = center_xy
    # Steps
    bm_add_box(bm, (x, wall_y + s * 0.75, 0.12), (door_w + 1.0, 1.5, 0.24), mat_idx=concrete_mat)
    bm_add_box(bm, (x, wall_y + s * 0.45, 0.28), (door_w + 0.8, 0.9, 0.18), mat_idx=concrete_mat)
    # Recessed doorframe + metal door
    bm_add_box(bm, (x, wall_y + s * 0.05, 1.45), (door_w + 0.24, 0.16, 2.30), mat_idx=concrete_mat)
    bm_add_box(bm, (x, wall_y + s * 0.07, 1.42), (door_w, 0.10, 2.15), mat_idx=door_mat)
    bm_add_box(bm, (x + 0.25, wall_y + s * 0.14, 1.35), (0.06, 0.08, 0.28), mat_idx=metal_mat)
    # Canopy + struts + light
    bm_add_box(bm, (x, wall_y + s * 0.90, 2.78), (door_w + 1.1, 1.80, 0.18), mat_idx=concrete_mat)
    for sx in (-door_w * 0.5 - 0.35, door_w * 0.5 + 0.35):
        bm_add_box(bm, (x + sx, wall_y + s * 0.65, 2.50), (0.06, 1.35, 0.06), mat_idx=metal_mat, rot_euler=(s * -0.45, 0.0, 0.0))
    bm_add_box(bm, (x, wall_y + s * 0.95, 2.66), (0.35, 0.18, 0.06), mat_idx=lamp_mat)


def bm_add_roof_parapet_and_vents(
    bm: bmesh.types.BMesh,
    w: float,
    d: float,
    roof_z: float,
    wall_mat: int,
    roof_mat: int,
    metal_mat: int,
    with_elevator_boxes: bool = False,
) -> None:
    pt = 0.28
    ph = 0.52
    # Parapet rim
    bm_add_box(bm, (0.0, d * 0.5 - pt * 0.5, roof_z + ph * 0.5), (w, pt, ph), mat_idx=wall_mat)
    bm_add_box(bm, (0.0, -d * 0.5 + pt * 0.5, roof_z + ph * 0.5), (w, pt, ph), mat_idx=wall_mat)
    bm_add_box(bm, (-w * 0.5 + pt * 0.5, 0.0, roof_z + ph * 0.5), (pt, d - pt * 2.0, ph), mat_idx=wall_mat)
    bm_add_box(bm, (w * 0.5 - pt * 0.5, 0.0, roof_z + ph * 0.5), (pt, d - pt * 2.0, ph), mat_idx=wall_mat)
    # Metal coping cap
    bm_add_box(bm, (0.0, d * 0.5 - pt * 0.5, roof_z + ph + 0.03), (w + 0.08, pt + 0.08, 0.06), mat_idx=metal_mat)
    bm_add_box(bm, (0.0, -d * 0.5 + pt * 0.5, roof_z + ph + 0.03), (w + 0.08, pt + 0.08, 0.06), mat_idx=metal_mat)
    # Vents & antennas
    for vx in (-w * 0.26, w * 0.26):
        bm_add_box(bm, (vx, 0.0, roof_z + 0.45), (1.1, 1.1, 0.9), mat_idx=roof_mat)
        bm_add_box(bm, (vx, 0.0, roof_z + 0.96), (1.28, 1.28, 0.12), mat_idx=metal_mat)
    bm_add_cyl(bm, (-w * 0.12, -d * 0.18, roof_z + 1.4), 0.04, 0.02, 2.8, segments=6, mat_idx=metal_mat)
    bm_add_box(bm, (-w * 0.12, -d * 0.18, roof_z + 2.4), (0.85, 0.04, 0.04), mat_idx=metal_mat)
    if with_elevator_boxes:
        for ex in (-w * 0.22, w * 0.22):
            bm_add_box(bm, (ex, 0.0, roof_z + 1.0), (4.2, 3.6, 2.0), mat_idx=wall_mat)
            bm_add_box(bm, (ex, 0.0, roof_z + 2.08), (4.4, 3.8, 0.16), mat_idx=roof_mat)


# ---------------------------------------------------------------------------
# Hollow Walk-In Shop Shells & Interior Furniture Builders
# ---------------------------------------------------------------------------

def bm_add_hollow_shop_shell(
    bm: bmesh.types.BMesh,
    w: float,
    d: float,
    h: float,
    wall_t: float,
    door_x: float,
    door_w: float,
    door_h: float,
    wall_mat: int,
    floor_mat: int,
    trim_mat: int,
    glass_mat: int,
    roof_mat: int,
    side_door=None,
) -> None:
    """Build a real hollow walkable building shell with an open front (+Y) doorway and display windows."""
    hw, hd = w * 0.5, d * 0.5
    # Floor (slightly raised 0.06m with entry ramp/threshold)
    bm_add_box(bm, (0.0, 0.0, 0.03), (w, d, 0.06), mat_idx=floor_mat)
    # Ceiling & roof overhang
    bm_add_box(bm, (0.0, 0.0, h - 0.15), (w, d, 0.30), mat_idx=roof_mat)
    bm_add_box(bm, (0.0, 0.0, h + 0.14), (w + 0.5, d + 0.5, 0.28), mat_idx=roof_mat)
    bm_add_box(bm, (0.0, 0.0, h - 0.02), (w + 0.35, d + 0.35, 0.16), mat_idx=trim_mat)

    # Back wall (-Y)
    bm_add_box(bm, (0.0, -hd + wall_t * 0.5, h * 0.5), (w, wall_t, h), mat_idx=wall_mat)

    # Left wall (-X)
    bm_add_box(bm, (-hw + wall_t * 0.5, 0.0, h * 0.5), (wall_t, d - wall_t * 2.0, h), mat_idx=wall_mat)

    # Right wall (+X) - optionally with a second open doorway (e.g. Lenta)
    if side_door is None:
        bm_add_box(bm, (hw - wall_t * 0.5, 0.0, h * 0.5), (wall_t, d - wall_t * 2.0, h), mat_idx=wall_mat)
    else:
        sd_y, sd_w, sd_h = side_door
        y_min = -hd + wall_t
        y_max = hd - wall_t
        gap_a = sd_y - sd_w * 0.5
        gap_b = sd_y + sd_w * 0.5
        if gap_a > y_min + 0.1:
            seg_len = gap_a - y_min
            bm_add_box(bm, (hw - wall_t * 0.5, (y_min + gap_a) * 0.5, h * 0.5), (wall_t, seg_len, h), mat_idx=wall_mat)
        if y_max > gap_b + 0.1:
            seg_len = y_max - gap_b
            bm_add_box(bm, (hw - wall_t * 0.5, (gap_b + y_max) * 0.5, h * 0.5), (wall_t, seg_len, h), mat_idx=wall_mat)
        if h > sd_h + 0.1:
            bm_add_box(bm, (hw - wall_t * 0.5, sd_y, (sd_h + h) * 0.5), (wall_t, sd_w, h - sd_h), mat_idx=wall_mat)

    # Front wall (+Y) split around open doorway [door_x - door_w/2 .. door_x + door_w/2]
    fy = hd - wall_t * 0.5
    x_min = -hw + wall_t
    x_max = hw - wall_t
    d_left = door_x - door_w * 0.5
    d_right = door_x + door_w * 0.5

    def _front_panel(xa: float, xb: float) -> None:
        pw = xb - xa
        if pw <= 0.15:
            return
        xc = (xa + xb) * 0.5
        # Low knee wall + upper header + storefront window glass in middle
        if pw >= 2.2:
            bm_add_box(bm, (xc, fy, 0.45), (pw, wall_t, 0.90), mat_idx=wall_mat)
            bm_add_box(bm, (xc, fy, h - 0.55), (pw, wall_t, 1.10), mat_idx=wall_mat)
            bm_add_box(bm, (xc, fy, (0.90 + h - 1.10) * 0.5), (pw - 0.25, 0.06, h - 2.0), mat_idx=glass_mat)
            bm_add_box(bm, (xa + 0.10, fy, h * 0.5), (0.20, wall_t, h), mat_idx=wall_mat)
            bm_add_box(bm, (xb - 0.10, fy, h * 0.5), (0.20, wall_t, h), mat_idx=wall_mat)
        else:
            bm_add_box(bm, (xc, fy, h * 0.5), (pw, wall_t, h), mat_idx=wall_mat)

    _front_panel(x_min, d_left)
    _front_panel(d_right, x_max)

    # Lintel above front doorway + side jamb frames
    if h > door_h + 0.05:
        bm_add_box(bm, (door_x, fy, (door_h + h) * 0.5), (door_w, wall_t, h - door_h), mat_idx=wall_mat)
    bm_add_box(bm, (d_left + 0.05, fy, door_h * 0.5), (0.10, wall_t + 0.06, door_h), mat_idx=trim_mat)
    bm_add_box(bm, (d_right - 0.05, fy, door_h * 0.5), (0.10, wall_t + 0.06, door_h), mat_idx=trim_mat)
    bm_add_box(bm, (door_x, fy, door_h + 0.05), (door_w + 0.16, wall_t + 0.08, 0.10), mat_idx=trim_mat)


def bm_add_shop_shelf(
    bm: bmesh.types.BMesh,
    center,
    length: float,
    height: float,
    depth: float,
    along_y: bool,
    frame_mat: int,
    goods_mats: tuple,
) -> None:
    """Grocery shelf unit populated with varied low-poly colorful packages."""
    cx, cy, cz = center
    if along_y:
        bm_add_box(bm, (cx, cy, cz + height * 0.5), (0.06, length, height), mat_idx=frame_mat)
        for lvl in range(3):
            sz = cz + 0.28 + lvl * (height * 0.30)
            bm_add_box(bm, (cx, cy, sz), (depth, length, 0.05), mat_idx=frame_mat)
            steps = max(2, int(length / 0.55))
            for i in range(steps):
                py = cy - length * 0.42 + (i + 0.5) * (length * 0.84 / steps)
                m = goods_mats[(i + lvl) % len(goods_mats)]
                bm_add_box(bm, (cx - depth * 0.24, py, sz + 0.16), (depth * 0.32, 0.34, 0.26), mat_idx=m)
                bm_add_box(bm, (cx + depth * 0.24, py, sz + 0.14), (depth * 0.32, 0.30, 0.22), mat_idx=goods_mats[(i + lvl + 1) % len(goods_mats)])
    else:
        bm_add_box(bm, (cx, cy, cz + height * 0.5), (length, 0.06, height), mat_idx=frame_mat)
        for lvl in range(3):
            sz = cz + 0.28 + lvl * (height * 0.30)
            bm_add_box(bm, (cx, cy, sz), (length, depth, 0.05), mat_idx=frame_mat)
            steps = max(2, int(length / 0.55))
            for i in range(steps):
                px = cx - length * 0.42 + (i + 0.5) * (length * 0.84 / steps)
                m = goods_mats[(i + lvl) % len(goods_mats)]
                bm_add_box(bm, (px, cy - depth * 0.24, sz + 0.16), (0.34, depth * 0.32, 0.26), mat_idx=m)
                bm_add_box(bm, (px, cy + depth * 0.24, sz + 0.14), (0.30, depth * 0.32, 0.22), mat_idx=goods_mats[(i + lvl + 1) % len(goods_mats)])


def bm_add_fridge_cooler(bm: bmesh.types.BMesh, center, w: float, facing: str, body_mat: int, glass_mat: int, glow_mat: int) -> None:
    cx, cy, cz = center
    if facing in ("+X", "-X"):
        s = 1.0 if facing == "+X" else -1.0
        bm_add_box(bm, (cx, cy, cz + 1.05), (0.78, w, 2.10), mat_idx=body_mat)
        bm_add_box(bm, (cx + s * 0.39, cy, cz + 1.08), (0.04, w - 0.16, 1.55), mat_idx=glass_mat)
        bm_add_box(bm, (cx + s * 0.34, cy, cz + 1.94), (0.12, w - 0.12, 0.14), mat_idx=glow_mat)
    else:
        s = 1.0 if facing == "+Y" else -1.0
        bm_add_box(bm, (cx, cy, cz + 1.05), (w, 0.78, 2.10), mat_idx=body_mat)
        bm_add_box(bm, (cx, cy + s * 0.39, cz + 1.08), (w - 0.16, 0.04, 1.55), mat_idx=glass_mat)
        bm_add_box(bm, (cx, cy + s * 0.34, cz + 1.94), (w - 0.12, 0.12, 0.14), mat_idx=glow_mat)


def bm_add_counter_desk(bm: bmesh.types.BMesh, center, w: float, d: float, desk_mat: int, top_mat: int, metal_mat: int) -> None:
    cx, cy, cz = center
    bm_add_box(bm, (cx, cy, cz + 0.48), (w, d, 0.96), mat_idx=desk_mat)
    bm_add_box(bm, (cx, cy, cz + 0.99), (w + 0.08, d + 0.10, 0.07), mat_idx=top_mat)
    # Cash register terminal on counter
    bm_add_box(bm, (cx + w * 0.18, cy, cz + 1.12), (0.42, 0.36, 0.20), mat_idx=metal_mat)
    bm_add_box(bm, (cx + w * 0.18, cy - 0.08, cz + 1.28), (0.28, 0.06, 0.22), mat_idx=metal_mat, rot_euler=(0.25, 0.0, 0.0))
