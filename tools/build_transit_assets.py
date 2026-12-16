#!/usr/bin/env python3
"""Clean, crisp glTF 2.0 (.glb) builder for Barnaul public transit:
  - assets/blender/veh_bus.glb        (LiAZ-5292 municipal city bus, 11.4m — wheels mounted in Godot via veh_wheel.glb!)
  - assets/blender/veh_marshrutka.glb (GAZelle Next marshrutka, 6.2m — wheels mounted in Godot via veh_wheel.glb!)
  - assets/blender/prop_bus_stop.glb  (Modern Barnaul bus/marshrutka shelter)

Zero gaps, zero twisted quads, clean flush seams matching veh_tram.glb & veh_gazelle.glb.
Coordinate contract (glTF Y-up): +Y up, -Z forward, +X right/doors side.
"""
import json
import math
import struct
from pathlib import Path
from typing import Dict, List, Optional, Tuple

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "blender"
Vec3 = Tuple[float, float, float]


def _sub(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _cross(a: Vec3, b: Vec3) -> Vec3:
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _norm(v: Vec3) -> Vec3:
    l = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    return (v[0] / l, v[1] / l, v[2] / l) if l > 1e-7 else (0.0, 1.0, 0.0)


class MeshBuilder:
    def __init__(self, name: str) -> None:
        self.name = name
        self.primitives: Dict[int, Dict[str, List[float]]] = {}

    def _prim(self, mat_idx: int) -> Dict[str, List]:
        if mat_idx not in self.primitives:
            self.primitives[mat_idx] = {"pos": [], "nrm": [], "idx": []}
        return self.primitives[mat_idx]

    def add_quad(self, p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, mat_idx: int, nrm: Optional[Vec3] = None) -> None:
        if nrm is None:
            nrm = _norm(_cross(_sub(p1, p0), _sub(p2, p0)))
        pr = self._prim(mat_idx)
        base = len(pr["pos"]) // 3
        for p in (p0, p1, p2, p3):
            pr["pos"].extend(p)
            pr["nrm"].extend(nrm)
        pr["idx"].extend([base, base + 1, base + 2, base, base + 2, base + 3])

    def add_box(self, center: Vec3, size: Vec3, mat_idx: int) -> None:
        cx, cy, cz = center
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        x0, x1 = cx - hx, cx + hx
        y0, y1 = cy - hy, cy + hy
        z0, z1 = cz - hz, cz + hz
        self.add_quad((x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1), mat_idx, (1.0, 0.0, 0.0))
        self.add_quad((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0), mat_idx, (-1.0, 0.0, 0.0))
        self.add_quad((x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0), mat_idx, (0.0, 1.0, 0.0))
        self.add_quad((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), mat_idx, (0.0, -1.0, 0.0))
        self.add_quad((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), mat_idx, (0.0, 0.0, 1.0))
        self.add_quad((x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0), mat_idx, (0.0, 0.0, -1.0))

    def add_chamfered_box(self, center: Vec3, size: Vec3, mat_idx: int, chamfer: float = 0.06) -> None:
        """Clean stepped-bevel box (zero skewing, crisp automotive edges)."""
        cx, cy, cz = center
        sx, sy, sz = size
        c = min(chamfer, sx * 0.2, sy * 0.2, sz * 0.2)
        self.add_box((cx, cy, cz), (sx - 2 * c, sy, sz - 2 * c), mat_idx)
        self.add_box((cx, cy, cz), (sx, sy - 2 * c, sz - 2 * c), mat_idx)
        self.add_box((cx, cy, cz), (sx - 2 * c, sy - 2 * c, sz), mat_idx)


def make_pbr_mat(
    name: str,
    rgba: Tuple[float, float, float, float],
    roughness: float = 0.45,
    metallic: float = 0.1,
    emission: Optional[Tuple[float, float, float]] = None,
    double_sided: bool = False,
) -> dict:
    mat = {
        "name": name,
        "pbrMetallicRoughness": {
            "baseColorFactor": list(rgba),
            "roughnessFactor": roughness,
            "metallicFactor": metallic,
        },
        "doubleSided": double_sided,
    }
    if rgba[3] < 0.99:
        mat["alphaMode"] = "BLEND"
    if emission is not None:
        mat["emissiveFactor"] = list(emission)
    return mat


def write_glb(out_path: Path, materials: List[dict], nodes_spec: List[Tuple[MeshBuilder, Vec3]]) -> None:
    bin_chunks = bytearray()
    buffer_views = []
    accessors = []
    meshes = []
    nodes = []

    def append_buffer(raw: bytes, target: int) -> int:
        while len(bin_chunks) % 4 != 0:
            bin_chunks.append(0)
        offset = len(bin_chunks)
        bin_chunks.extend(raw)
        bv_idx = len(buffer_views)
        buffer_views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(raw), "target": target})
        return bv_idx

    for mb, translation in nodes_spec:
        prims_gltf = []
        for mat_idx, data in mb.primitives.items():
            pos, nrm, idx = data["pos"], data["nrm"], data["idx"]
            if not idx:
                continue
            vcount = len(pos) // 3
            xs, ys, zs = pos[0::3], pos[1::3], pos[2::3]
            bv_pos = append_buffer(struct.pack(f"<{len(pos)}f", *pos), 34962)
            bv_nrm = append_buffer(struct.pack(f"<{len(nrm)}f", *nrm), 34962)
            bv_idx = append_buffer(struct.pack(f"<{len(idx)}I", *idx), 34963)
            acc_pos = len(accessors)
            accessors.append({"bufferView": bv_pos, "componentType": 5126, "count": vcount, "type": "VEC3", "min": [min(xs), min(ys), min(zs)], "max": [max(xs), max(ys), max(zs)]})
            acc_nrm = len(accessors)
            accessors.append({"bufferView": bv_nrm, "componentType": 5126, "count": vcount, "type": "VEC3"})
            acc_idx = len(accessors)
            accessors.append({"bufferView": bv_idx, "componentType": 5125, "count": len(idx), "type": "SCALAR"})
            prims_gltf.append({"attributes": {"POSITION": acc_pos, "NORMAL": acc_nrm}, "indices": acc_idx, "material": mat_idx})

        mesh_idx = len(meshes)
        meshes.append({"name": mb.name, "primitives": prims_gltf})
        node_dict: dict = {"name": mb.name, "mesh": mesh_idx}
        if any(abs(v) > 1e-5 for v in translation):
            node_dict["translation"] = list(translation)
        nodes.append(node_dict)

    while len(bin_chunks) % 4 != 0:
        bin_chunks.append(0)

    gltf = {
        "asset": {"version": "2.0", "generator": "BarnaulTransitBuilderV3"},
        "scene": 0,
        "scenes": [{"name": "Scene", "nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": materials,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(bin_chunks)}],
    }
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "

    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_chunks)
    header = struct.pack("<III", 0x46546C67, 2, total_len)
    chunk0 = struct.pack("<II", len(json_bytes), 0x4E4F534A) + json_bytes
    chunk1 = struct.pack("<II", len(bin_chunks), 0x004E4942) + bytes(bin_chunks)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(header + chunk0 + chunk1)
    print(f"  [GLB] {out_path.name} ({out_path.stat().st_size // 1024} KB, {len(nodes)} nodes)")


def build_veh_bus() -> None:
    """Clean, flush-assembled LiAZ-5292 Barnaul Bus (11.4m x 2.50m x 3.04m).
    Wheel wells open at z = -2.85 and +2.85 (x = +-1.12, y = 0.45) for spinning veh_wheel.glb!
    """
    mats = [
        make_pbr_mat("BusWhite", (0.91, 0.92, 0.91, 1.0), roughness=0.28, metallic=0.14),            # 0
        make_pbr_mat("BusBlue", (0.10, 0.34, 0.58, 1.0), roughness=0.30, metallic=0.20),             # 1
        make_pbr_mat("BusTrim", (0.12, 0.13, 0.15, 1.0), roughness=0.68, metallic=0.25),             # 2
        make_pbr_mat("BusGlass", (0.18, 0.28, 0.34, 0.36), roughness=0.06, metallic=0.12, double_sided=True), # 3
        make_pbr_mat("BusHead", (1.0, 0.95, 0.80, 1.0), roughness=0.12, emission=(1.0, 0.94, 0.78)), # 4
        make_pbr_mat("BusTail", (0.88, 0.10, 0.08, 1.0), roughness=0.16, emission=(0.92, 0.10, 0.08)), # 5
        make_pbr_mat("BusAmber", (0.96, 0.64, 0.12, 1.0), roughness=0.22, emission=(0.95, 0.62, 0.12)), # 6
        make_pbr_mat("BusFloor", (0.20, 0.22, 0.24, 1.0), roughness=0.88),                           # 7
        make_pbr_mat("BusSeat", (0.14, 0.32, 0.50, 1.0), roughness=0.62),                            # 8
        make_pbr_mat("BusChrome", (0.82, 0.84, 0.86, 1.0), roughness=0.20, metallic=0.85),           # 9
        make_pbr_mat("BusIntLamp", (1.0, 0.92, 0.72, 1.0), roughness=0.22, emission=(0.92, 0.84, 0.62)), # 10
        make_pbr_mat("BusPlate", (0.94, 0.94, 0.92, 1.0), roughness=0.45),                           # 11
    ]

    body = MeshBuilder("BusBody")
    hw = 1.25
    hl = 5.65
    wt = 0.09
    y_floor = 0.46
    y_belt = 1.30
    y_wtop = 2.48
    y_roof = 2.86
    lh = y_belt - y_floor
    ly = (y_floor + y_belt) * 0.5
    wh = y_wtop - y_belt
    wy = (y_belt + y_wtop) * 0.5
    wheel_zs = (-2.85, 2.85)
    door_zs = (-4.55, -0.35, 4.45)

    # Underbody chassis (narrowed strictly inside wheels so zero clipping!)
    body.add_box((0.0, y_floor - 0.08, 0.0), (1.56, 0.16, hl * 1.92), 2)
    body.add_box((0.0, y_floor + 0.02, 0.0), (hw * 2.0 - wt * 2.0, 0.05, hl * 2.0 - 0.26), 7)

    # Bumpers
    body.add_chamfered_box((0.0, 0.46, -hl - 0.04), (hw * 2.02, 0.34, 0.24), 2, 0.05)
    body.add_chamfered_box((0.0, 0.46, hl + 0.04), (hw * 2.02, 0.34, 0.24), 2, 0.05)

    # Left lower side wall (-X) with clean wheel arch cutouts around -2.85 and +2.85
    for za, zb in [(-hl, -3.45), (-2.25, 2.25), (3.45, hl)]:
        zc, zl = (za + zb) * 0.5, zb - za
        body.add_box((-hw + wt * 0.5, ly, zc), (wt, lh, zl), 0)
        body.add_box((-hw - 0.01, y_floor + 0.22, zc), (0.02, 0.44, zl), 1)
        body.add_box((-hw - 0.012, y_belt - 0.06, zc), (0.02, 0.04, zl), 9)
    for wz in wheel_zs:
        body.add_box((-hw + wt * 0.5, 1.15, wz), (wt, 0.30, 1.22), 0)
        body.add_box((-hw - 0.015, 0.99, wz), (0.03, 0.06, 1.26), 2)  # crisp wheel arch lip

    # Right lower side wall (+X) with 3 door openings & 2 wheel arch cutouts
    for za, zb in [(-hl, -5.13), (-3.97, -3.45), (-2.25, -0.93), (0.23, 2.25), (3.45, 3.87), (5.03, hl)]:
        zc, zl = (za + zb) * 0.5, zb - za
        body.add_box((hw - wt * 0.5, ly, zc), (wt, lh, zl), 0)
        body.add_box((hw + 0.01, y_floor + 0.22, zc), (0.02, 0.44, zl), 1)
        body.add_box((hw + 0.012, y_belt - 0.06, zc), (0.02, 0.04, zl), 9)
    for wz in wheel_zs:
        body.add_box((hw - wt * 0.5, 1.15, wz), (wt, 0.30, 1.22), 0)
        body.add_box((hw + 0.015, 0.99, wz), (0.03, 0.06, 1.26), 2)

    # Front & rear lower masks (flush & crisp)
    body.add_box((0.0, ly, -hl + 0.07), (hw * 2.0, lh, 0.14), 0)
    body.add_box((0.0, y_floor + 0.22, -hl - 0.01), (hw * 1.96, 0.42, 0.02), 1)
    body.add_box((0.0, 0.88, -hl - 0.02), (1.32, 0.30, 0.04), 2)
    body.add_box((0.0, 0.94, -hl - 0.04), (0.86, 0.04, 0.02), 9)
    body.add_box((0.0, 0.52, -hl - 0.15), (0.50, 0.11, 0.02), 11)
    for sx in (-0.94, 0.94):
        body.add_box((sx, 0.88, -hl - 0.015), (0.36, 0.18, 0.04), 4)
        body.add_box((sx, 0.48, -hl - 0.15), (0.20, 0.09, 0.03), 4)

    body.add_box((0.0, ly, hl - 0.07), (hw * 2.0, lh, 0.14), 0)
    body.add_box((0.0, y_floor + 0.22, hl + 0.01), (hw * 1.96, 0.42, 0.02), 1)
    for vy in (0.78, 0.90, 1.02):
        body.add_box((0.0, vy, hl + 0.015), (1.30, 0.04, 0.03), 2)
    body.add_box((0.0, 0.52, hl + 0.15), (0.50, 0.11, 0.02), 11)
    for sx in (-0.96, 0.96):
        body.add_box((sx, 0.94, hl + 0.015), (0.26, 0.40, 0.04), 5)
        body.add_box((sx, 1.18, hl + 0.015), (0.24, 0.08, 0.04), 6)

    # Upper header & stepped-bevel roof
    hh = y_roof - y_wtop
    hy = (y_wtop + y_roof) * 0.5
    body.add_box((-hw + 0.05, hy, 0.0), (0.10, hh, hl * 2.0), 1)
    body.add_box((hw - 0.05, hy, 0.0), (0.10, hh, hl * 2.0), 1)
    body.add_box((0.0, hy, -hl + 0.07), (hw * 2.0, hh, 0.14), 1)
    body.add_box((0.0, hy, hl - 0.07), (hw * 2.0, hh, 0.14), 1)
    body.add_chamfered_box((0.0, y_roof + 0.02, 0.0), (hw * 1.98, 0.16, hl * 1.98), 0, 0.06)
    # Roof AC pod & hatches
    body.add_chamfered_box((0.0, y_roof + 0.18, -1.0), (1.42, 0.20, 2.40), 0, 0.06)
    body.add_box((0.0, y_roof + 0.14, 2.50), (0.95, 0.10, 1.10), 2)

    # Window pillars & dark-framed panoramic glass
    for pz in (-5.58, -3.55, -1.65, 0.30, 2.15, 3.85, 5.58):
        body.add_box((-hw + 0.05, wy, pz), (0.10, wh, 0.13), 2)
        body.add_box((hw - 0.05, wy, pz), (0.10, wh, 0.13), 2)
    body.add_box((-hw + 0.03, wy, 0.0), (0.03, wh - 0.02, hl * 2.0 - 0.24), 3)
    for za, zb in [(-hl + 0.12, -5.13), (-3.97, -0.93), (0.23, 3.87), (5.03, hl - 0.12)]:
        body.add_box((hw - 0.03, wy, (za + zb) * 0.5), (0.03, wh - 0.02, max(0.2, zb - za)), 3)
    body.add_box((0.0, wy, -hl + 0.04), (hw * 1.88, wh - 0.02, 0.04), 3)
    body.add_box((0.0, wy, hl - 0.04), (hw * 1.86, wh - 0.04, 0.04), 3)
    # Route LED displays & wipers & mirrors
    body.add_box((0.0, y_wtop + 0.18, -hl - 0.015), (1.36, 0.20, 0.03), 6)
    body.add_box((hw + 0.015, y_wtop + 0.16, -2.30), (0.03, 0.18, 0.90), 6)
    for sx in (-0.42, 0.42):
        body.add_box((sx, y_belt + 0.08, -hl - 0.01), (0.68, 0.03, 0.03), 2)
    for sx in (-1.0, 1.0):
        body.add_box((sx * (hw + 0.16), 2.12, -hl + 0.30), (0.28, 0.04, 0.04), 2)
        body.add_box((sx * (hw + 0.26), 1.94, -hl + 0.26), (0.08, 0.38, 0.16), 2)

    # Interior seats, partition, handrails, lamps
    for sz in (-3.1, -1.9, 0.8, 1.9, 3.1, 4.9):
        body.add_box((-0.80, y_floor + 0.34, sz), (0.56, 0.10, 0.46), 8)
        body.add_box((-0.80, y_floor + 0.64, sz + 0.19), (0.56, 0.56, 0.09), 8)
    for sz in (-2.5, 1.1, 2.2, 5.0):
        body.add_box((0.80, y_floor + 0.34, sz), (0.52, 0.10, 0.46), 8)
        body.add_box((0.80, y_floor + 0.64, sz + 0.19), (0.52, 0.56, 0.09), 8)
    body.add_box((-0.44, y_floor + 0.90, -4.25), (1.30, 1.80, 0.07), 2)
    for rx in (-0.40, 0.40):
        body.add_box((rx, y_wtop - 0.12, 0.0), (0.035, 0.035, hl * 1.62), 9)
    for lz in (-3.2, 0.0, 3.2):
        body.add_box((0.0, y_roof - 0.04, lz), (0.40, 0.04, 0.85), 10)

    nodes: List[Tuple[MeshBuilder, Vec3]] = [(body, (0.0, 0.0, 0.0))]
    for dname, dz in zip(("BusDoor_Front", "BusDoor_Mid", "BusDoor_Rear"), door_zs):
        dm = MeshBuilder(dname)
        dm.add_box((0.0, ly, 0.0), (0.06, lh, 1.12), 1)
        dm.add_box((0.0, wy, 0.0), (0.04, wh - 0.04, 1.06), 3)
        dm.add_box((0.0, y_belt, 0.0), (0.07, 0.07, 1.12), 2)
        dm.add_box((0.0, (y_floor + y_wtop) * 0.5, 0.0), (0.07, y_wtop - y_floor, 0.045), 2)
        nodes.append((dm, (hw - 0.03, 0.0, dz)))

    write_glb(OUT_DIR / "veh_bus.glb", mats, nodes)


def build_veh_marshrutka() -> None:
    """Clean, flush-assembled GAZelle Next Barnaul Marshrutka (6.2m x 2.10m x 2.58m).
    Wheel wells open at z = -1.85 and +1.70 (x = +-0.94, y = 0.37) for spinning veh_wheel.glb!
    """
    mats = [
        make_pbr_mat("MarshYellow", (0.92, 0.70, 0.14, 1.0), roughness=0.28, metallic=0.14),         # 0
        make_pbr_mat("MarshWhite", (0.93, 0.93, 0.92, 1.0), roughness=0.30, metallic=0.10),          # 1
        make_pbr_mat("MarshTrim", (0.12, 0.13, 0.15, 1.0), roughness=0.68, metallic=0.25),           # 2
        make_pbr_mat("MarshGlass", (0.18, 0.28, 0.34, 0.36), roughness=0.06, metallic=0.12, double_sided=True), # 3
        make_pbr_mat("MarshHead", (1.0, 0.95, 0.80, 1.0), roughness=0.12, emission=(1.0, 0.94, 0.78)), # 4
        make_pbr_mat("MarshTail", (0.88, 0.10, 0.08, 1.0), roughness=0.16, emission=(0.92, 0.10, 0.08)), # 5
        make_pbr_mat("MarshSign", (0.98, 0.84, 0.18, 1.0), roughness=0.22, emission=(0.96, 0.82, 0.18)), # 6
        make_pbr_mat("MarshFloor", (0.20, 0.22, 0.24, 1.0), roughness=0.88),                         # 7
        make_pbr_mat("MarshSeat", (0.34, 0.24, 0.18, 1.0), roughness=0.62),                          # 8
        make_pbr_mat("MarshChrome", (0.82, 0.84, 0.86, 1.0), roughness=0.20, metallic=0.85),         # 9
        make_pbr_mat("MarshPlate", (0.94, 0.94, 0.92, 1.0), roughness=0.45),                         # 10
    ]

    body = MeshBuilder("MarshrutkaBody")
    hw = 1.05
    hl = 3.08
    wt = 0.08
    y_floor = 0.42
    y_belt = 1.22
    y_wtop = 2.14
    y_roof = 2.48
    lh = y_belt - y_floor
    ly = (y_floor + y_belt) * 0.5
    wh = y_wtop - y_belt
    wy = (y_belt + y_wtop) * 0.5
    wheel_zs = (-1.85, 1.70)

    # Underbody & floor (narrowed strictly inside wheels)
    body.add_box((0.0, y_floor - 0.07, 0.10), (1.36, 0.14, hl * 1.84), 2)
    body.add_box((0.0, y_floor + 0.02, 0.24), (hw * 2.0 - wt * 2.0, 0.04, hl * 2.0 - 0.82), 7)

    # Clean semi-bonnet front hood (-Z: -3.08 .. -2.30) + bumpers
    body.add_chamfered_box((0.0, 0.44, -hl - 0.04), (hw * 2.0, 0.28, 0.22), 2, 0.04)
    body.add_chamfered_box((0.0, 0.44, hl + 0.04), (hw * 2.0, 0.28, 0.22), 2, 0.04)
    body.add_chamfered_box((0.0, 0.88, -hl + 0.40), (hw * 1.96, 0.68, 0.82), 0, 0.06)
    body.add_box((0.0, 0.82, -hl - 0.015), (1.04, 0.30, 0.04), 2)
    body.add_box((0.0, 0.86, -hl - 0.035), (0.94, 0.04, 0.02), 9)
    body.add_box((0.0, 0.48, -hl - 0.14), (0.46, 0.10, 0.02), 10)
    for sx in (-0.74, 0.74):
        body.add_box((sx, 0.84, -hl - 0.01), (0.32, 0.18, 0.04), 4)

    # Left lower side wall (-X) with wheel arch cutouts
    for za, zb in [(-2.35, -2.34), (-1.35, 1.20), (2.20, hl)]:
        if zb - za < 0.05:
            continue
        zc, zl = (za + zb) * 0.5, zb - za
        body.add_box((-hw + wt * 0.5, ly, zc), (wt, lh, zl), 0)
        body.add_box((-hw - 0.012, 0.70, zc), (0.02, 0.09, zl), 2)
    for wz in wheel_zs:
        body.add_box((-hw + wt * 0.5, 1.07, wz), (wt, 0.30, 1.02), 0)
        body.add_box((-hw - 0.015, 0.91, wz), (0.03, 0.05, 1.06), 2)

    # Right lower side wall (+X) with sliding door opening [-1.10 .. -0.02] & wheel cutouts
    for za, zb in [(-1.35, -1.10), (-0.02, 1.20), (2.20, hl)]:
        zc, zl = (za + zb) * 0.5, zb - za
        body.add_box((hw - wt * 0.5, ly, zc), (wt, lh, zl), 0)
        body.add_box((hw + 0.012, 0.70, zc), (0.02, 0.09, zl), 2)
    for wz in wheel_zs:
        body.add_box((hw - wt * 0.5, 1.07, wz), (wt, 0.30, 1.02), 0)
        body.add_box((hw + 0.015, 0.91, wz), (0.03, 0.05, 1.06), 2)

    # Rear lower body + vertical taillights + rear door seam + plate
    body.add_box((0.0, ly, hl - 0.06), (hw * 2.0, lh, 0.12), 0)
    body.add_box((0.0, 1.32, hl + 0.01), (0.03, 1.56, 0.02), 2)
    body.add_box((0.0, 0.72, hl + 0.015), (0.46, 0.10, 0.02), 10)
    for sx in (-0.84, 0.84):
        body.add_box((sx, 0.90, hl + 0.015), (0.20, 0.44, 0.04), 5)

    # Upper white fascia + chamfered roof (z = -2.28 .. +3.08)
    hh = y_roof - y_wtop
    hy = (y_wtop + y_roof) * 0.5
    cab_zc, cab_len = (-2.28 + hl) * 0.5, hl + 2.28
    body.add_box((-hw + 0.05, hy, cab_zc), (0.09, hh, cab_len), 1)
    body.add_box((hw - 0.05, hy, cab_zc), (0.09, hh, cab_len), 1)
    body.add_box((0.0, hy, -2.28 + 0.07), (hw * 2.0, hh, 0.14), 1)
    body.add_box((0.0, hy, hl - 0.07), (hw * 2.0, hh, 0.14), 1)
    body.add_chamfered_box((0.0, y_roof + 0.02, cab_zc), (hw * 1.96, 0.14, cab_len - 0.04), 1, 0.05)
    body.add_box((0.0, y_roof + 0.11, 0.50), (0.72, 0.08, 0.78), 2)

    # Window pillars & dark-framed glass
    for pz in (-2.24, -1.14, 0.02, 1.55, 3.02):
        body.add_box((-hw + 0.045, wy, pz), (0.09, wh, 0.11), 2)
        body.add_box((hw - 0.045, wy, pz), (0.09, wh, 0.11), 2)
    body.add_box((-hw + 0.03, wy, cab_zc), (0.03, wh - 0.02, cab_len - 0.18), 3)
    body.add_box((hw - 0.03, wy, 1.52), (0.03, wh - 0.02, 3.02), 3)
    body.add_box((hw - 0.03, wy, -1.68), (0.03, wh - 0.02, 1.04), 3)
    body.add_box((0.0, wy, -2.26), (hw * 1.84, wh - 0.02, 0.04), 3)
    body.add_box((0.0, wy, hl - 0.04), (hw * 1.80, wh - 0.04, 0.04), 3)

    # Route signs, wipers & mirrors
    body.add_box((0.0, y_wtop + 0.15, -2.30), (0.90, 0.20, 0.03), 6)
    body.add_box((hw + 0.015, y_belt + 0.16, 0.65), (0.03, 0.20, 0.65), 6)
    for sx in (-0.36, 0.36):
        body.add_box((sx, y_belt + 0.08, -2.29), (0.56, 0.025, 0.025), 2)
    for sx in (-1.0, 1.0):
        body.add_box((sx * (hw + 0.13), 1.54, -2.02), (0.24, 0.04, 0.04), 2)
        body.add_box((sx * (hw + 0.22), 1.46, -2.06), (0.07, 0.28, 0.14), 2)

    # Interior seats
    for sz in (-0.4, 0.7, 1.8, 2.70):
        body.add_box((-0.60, y_floor + 0.34, sz), (0.46, 0.09, 0.44), 8)
        body.add_box((-0.60, y_floor + 0.60, sz + 0.18), (0.46, 0.48, 0.08), 8)
    for sz in (0.7, 1.8, 2.70):
        body.add_box((0.60, y_floor + 0.34, sz), (0.44, 0.09, 0.44), 8)
        body.add_box((0.60, y_floor + 0.60, sz + 0.18), (0.44, 0.48, 0.08), 8)

    # Animated sliding side door on +X
    door = MeshBuilder("BusDoor_Mid")
    door.add_box((0.0, ly, 0.0), (0.06, lh, 1.06), 0)
    door.add_box((0.0, 0.70, 0.0), (0.075, 0.09, 1.06), 2)
    door.add_box((0.0, wy, 0.0), (0.04, wh - 0.04, 1.00), 3)
    door.add_box((0.0, y_belt, 0.0), (0.07, 0.06, 1.06), 2)

    write_glb(OUT_DIR / "veh_marshrutka.glb", mats, [(body, (0.0, 0.0, 0.0)), (door, (hw - 0.03, 0.0, -0.56))])


if __name__ == "__main__":
    print("=== Rebuilding Clean Barnaul Bus & Marshrutka (with Godot spinning veh_wheel.glb) ===")
    build_veh_bus()
    build_veh_marshrutka()
    print("=== Done ===")
