use std::cmp::Ordering;
use std::collections::{BinaryHeap, HashMap};
use std::sync::RwLock;

use godot::prelude::*;
use rayon::prelude::*;

struct BarnaulNativeExtension;

#[gdextension]
unsafe impl ExtensionLibrary for BarnaulNativeExtension {}

#[inline]
fn cell_coord(v: f32, cell_size: f32) -> i32 {
    (v / cell_size).floor() as i32
}

#[inline]
fn write_transform3d_12(out: &mut [f32], xf: Transform3D) {
    let r0 = xf.basis.rows[0];
    let r1 = xf.basis.rows[1];
    let r2 = xf.basis.rows[2];
    out[0] = r0.x;
    out[1] = r0.y;
    out[2] = r0.z;
    out[3] = xf.origin.x;
    out[4] = r1.x;
    out[5] = r1.y;
    out[6] = r1.z;
    out[7] = xf.origin.y;
    out[8] = r2.x;
    out[9] = r2.y;
    out[10] = r2.z;
    out[11] = xf.origin.z;
}

// ==============================================================================
// 1. MULTI-CORE SIMULATION & BUFFER PACKING ENGINE (RAYON)
// ==============================================================================
#[derive(GodotClass)]
#[class(init, base=RefCounted)]
pub struct BarnaulNativeEngine {
    base: Base<RefCounted>,
}

#[godot_api]
impl BarnaulNativeEngine {
    #[func]
    fn get_rayon_threads(&self) -> i64 {
        rayon::current_num_threads() as i64
    }

    #[func]
    fn get_backend_info(&self) -> GString {
        GString::from(&format!("Rust/Rayon {}T", rayon::current_num_threads()))
    }

    #[func]
    #[allow(clippy::too_many_arguments)]
    fn solve_population_step(
        &self,
        veh_pos: PackedVector3Array,
        veh_vel: PackedVector3Array,
        veh_fwd: PackedVector3Array,
        veh_siren: PackedByteArray,
        tc_pos: PackedVector3Array,
        tc_fwd: PackedVector3Array,
        tc_check_dist: PackedFloat32Array,
        ped_pos: PackedVector3Array,
        npc_pos: PackedVector3Array,
    ) -> VarDictionary {
        const VEH_CELL: f32 = 24.0;
        const NPC_CELL: f32 = 4.0;

        let vp = veh_pos.as_slice();
        let vv = veh_vel.as_slice();
        let vf = veh_fwd.as_slice();
        let vs = veh_siren.as_slice();
        let veh_len = vp.len().min(vv.len()).min(vf.len()).min(vs.len());

        let tp = tc_pos.as_slice();
        let tf = tc_fwd.as_slice();
        let td = tc_check_dist.as_slice();
        let tc_len = tp.len().min(tf.len()).min(td.len());

        let pp = ped_pos.as_slice();
        let np = npc_pos.as_slice();

        let mut veh_grid: HashMap<(i32, i32), Vec<usize>> = HashMap::with_capacity(veh_len * 2 + 16);
        let mut siren_indices: Vec<usize> = Vec::with_capacity(8);
        for vi in 0..veh_len {
            let p = vp[vi];
            let key = (cell_coord(p.x, VEH_CELL), cell_coord(p.z, VEH_CELL));
            veh_grid.entry(key).or_default().push(vi);
            if vs[vi] != 0 {
                siren_indices.push(vi);
            }
        }

        let mut npc_grid: HashMap<(i32, i32), Vec<usize>> = HashMap::with_capacity(np.len() * 2 + 16);
        for ni in 0..np.len() {
            let p = np[ni];
            let key = (cell_coord(p.x, NPC_CELL), cell_coord(p.z, NPC_CELL));
            npc_grid.entry(key).or_default().push(ni);
        }

        // Parallel Pass 1: Traffic blocking & siren yielding
        let tc_results: Vec<(u8, u8)> = (0..tc_len)
            .into_par_iter()
            .map(|ti| {
                let p = tp[ti];
                let fwd = tf[ti];
                let right = Vector3::new(-fwd.z, 0.0, fwd.x);
                let chk_d = td[ti];
                let cx = cell_coord(p.x, VEH_CELL);
                let cz = cell_coord(p.z, VEH_CELL);

                let mut is_blk: u8 = 0;
                'outer: for gx in (cx - 1)..=(cx + 1) {
                    for gz in (cz - 1)..=(cz + 1) {
                        if let Some(bucket) = veh_grid.get(&(gx, gz)) {
                            for &vi in bucket {
                                let v_p = vp[vi];
                                let dx = v_p.x - p.x;
                                let dz = v_p.z - p.z;
                                let dsq = dx * dx + dz * dz;
                                if dsq < 0.8 {
                                    continue;
                                }
                                let f_dist = dx * fwd.x + dz * fwd.z;
                                if f_dist < 1.6 || f_dist > chk_d {
                                    continue;
                                }
                                let lat_dist = (dx * right.x + dz * right.z).abs();
                                if lat_dist >= 2.15 {
                                    continue;
                                }
                                let ofwd = vf[vi];
                                if (ofwd.x * fwd.x + ofwd.z * fwd.z) < -0.50 && lat_dist > 1.20 {
                                    continue;
                                }
                                is_blk = 1;
                                break 'outer;
                            }
                        }
                    }
                }

                let mut yield_sir: u8 = 0;
                for &si in &siren_indices {
                    let sp = vp[si];
                    let dx = p.x - sp.x;
                    let dz = p.z - sp.z;
                    let dsq = dx * dx + dz * dz;
                    if dsq < 58.0 * 58.0 {
                        yield_sir = 1;
                        break;
                    }
                }
                (is_blk, yield_sir)
            })
            .collect();

        let mut tc_blocked = Vec::with_capacity(tc_len);
        let mut tc_siren = Vec::with_capacity(tc_len);
        for (b, s) in tc_results {
            tc_blocked.push(b);
            tc_siren.push(s);
        }

        // Parallel Pass 2: Pedestrian vehicle threats
        let ped_results: Vec<(u8, Vector3, Vector3)> = pp
            .par_iter()
            .map(|&p| {
                let cx = cell_coord(p.x, VEH_CELL);
                let cz = cell_coord(p.z, VEH_CELL);
                let mut best_sq = 49.0_f32;
                let mut has_threat: u8 = 0;
                let mut best_pos = Vector3::ZERO;
                let mut best_vel = Vector3::ZERO;

                for gx in (cx - 1)..=(cx + 1) {
                    for gz in (cz - 1)..=(cz + 1) {
                        if let Some(bucket) = veh_grid.get(&(gx, gz)) {
                            for &vi in bucket {
                                let v_p = vp[vi];
                                let dx = p.x - v_p.x;
                                let dz = p.z - v_p.z;
                                let dsq = dx * dx + dz * dz;
                                if dsq >= best_sq || dsq < 0.25 {
                                    continue;
                                }
                                let v_vel = vv[vi];
                                let sp_sq = v_vel.x * v_vel.x + v_vel.z * v_vel.z;
                                let spd = sp_sq.sqrt();
                                if spd > 5.5 {
                                    let vdir_x = v_vel.x / spd;
                                    let vdir_z = v_vel.z / spd;
                                    let fwd_d = dx * vdir_x + dz * vdir_z;
                                    if fwd_d > 0.8 && fwd_d < 7.0 {
                                        let lat_d = (dx * (-vdir_z) + dz * vdir_x).abs();
                                        if lat_d < 2.0 {
                                            best_sq = dsq;
                                            has_threat = 1;
                                            best_pos = v_p;
                                            best_vel = Vector3::new(v_vel.x, 0.0, v_vel.z);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                (has_threat, best_pos, best_vel)
            })
            .collect();

        let mut ped_threat_valid = Vec::with_capacity(pp.len());
        let mut ped_threat_pos = Vec::with_capacity(pp.len());
        let mut ped_threat_vel = Vec::with_capacity(pp.len());
        for (valid, pos, vel) in ped_results {
            ped_threat_valid.push(valid);
            ped_threat_pos.push(pos);
            ped_threat_vel.push(vel);
        }

        // Parallel Pass 3: NPC separation push
        let npc_sep: Vec<Vector3> = (0..np.len())
            .into_par_iter()
            .map(|ni| {
                let p = np[ni];
                let cx = cell_coord(p.x, NPC_CELL);
                let cz = cell_coord(p.z, NPC_CELL);
                let mut push_x = 0.0_f32;
                let mut push_z = 0.0_f32;
                let mut count = 0_usize;

                'sep_outer: for gx in (cx - 1)..=(cx + 1) {
                    for gz in (cz - 1)..=(cz + 1) {
                        if let Some(bucket) = npc_grid.get(&(gx, gz)) {
                            for &oi in bucket {
                                if oi == ni {
                                    continue;
                                }
                                let op = np[oi];
                                let dx = p.x - op.x;
                                let dz = p.z - op.z;
                                let dsq = dx * dx + dz * dz;
                                if dsq > 0.001 && dsq < 1.35 * 1.35 {
                                    let d = dsq.sqrt();
                                    let w = ((1.35 - d) / 1.35) / d;
                                    push_x += dx * w;
                                    push_z += dz * w;
                                    count += 1;
                                    if count >= 4 {
                                        break 'sep_outer;
                                    }
                                }
                            }
                        }
                    }
                }

                let len_sq = push_x * push_x + push_z * push_z;
                if len_sq > 1.2 * 1.2 {
                    let s = 1.2 / len_sq.sqrt();
                    push_x *= s;
                    push_z *= s;
                }
                Vector3::new(push_x, 0.0, push_z)
            })
            .collect();

        let mut out = VarDictionary::new();
        out.set("tc_blocked", &PackedByteArray::from(&tc_blocked[..]));
        out.set("tc_siren", &PackedByteArray::from(&tc_siren[..]));
        out.set("ped_threat_valid", &PackedByteArray::from(&ped_threat_valid[..]));
        out.set("ped_threat_pos", &PackedVector3Array::from(&ped_threat_pos[..]));
        out.set("ped_threat_vel", &PackedVector3Array::from(&ped_threat_vel[..]));
        out.set("npc_sep", &PackedVector3Array::from(&npc_sep[..]));
        out.set("rayon_threads", rayon::current_num_threads() as i64);
        out
    }

    #[func]
    #[allow(clippy::too_many_arguments)]
    fn pack_cloud_buffer(
        &self,
        cluster_pos: PackedVector3Array,
        cluster_threshold: PackedFloat32Array,
        cluster_bob_phase: PackedFloat32Array,
        lobe_cluster_idx: PackedInt32Array,
        lobe_offsets: PackedVector3Array,
        lobe_scales: PackedVector3Array,
        lobe_rot_y: PackedFloat32Array,
        lobe_phase_norm: PackedFloat32Array,
        cloud_time: f32,
        coverage: f32,
    ) -> PackedFloat32Array {
        let c_pos = cluster_pos.as_slice();
        let c_thr = cluster_threshold.as_slice();
        let c_bob = cluster_bob_phase.as_slice();
        let n_clusters = c_pos.len().min(c_thr.len()).min(c_bob.len());
        if n_clusters == 0 {
            return PackedFloat32Array::new();
        }

        let mut vis_scales = Vec::with_capacity(n_clusters);
        let mut bobs = Vec::with_capacity(n_clusters);
        for ci in 0..n_clusters {
            vis_scales.push(((coverage - c_thr[ci] * 0.55) / 0.45).clamp(0.35, 1.25));
            bobs.push((cloud_time * 0.22 + c_bob[ci]).sin() * 1.4);
        }

        let l_cidx = lobe_cluster_idx.as_slice();
        let l_off = lobe_offsets.as_slice();
        let l_scl = lobe_scales.as_slice();
        let l_rot = lobe_rot_y.as_slice();
        let l_ph = lobe_phase_norm.as_slice();
        let total = l_cidx
            .len()
            .min(l_off.len())
            .min(l_scl.len())
            .min(l_rot.len())
            .min(l_ph.len());
        if total == 0 {
            return PackedFloat32Array::new();
        }

        let mut buf = vec![0.0_f32; total * 16];
        buf.par_chunks_mut(16).enumerate().for_each(|(i, chunk)| {
            let ci = (l_cidx[i] as usize).min(n_clusters - 1);
            let vis = vis_scales[ci];
            let pos = c_pos[ci];
            let offset = l_off[i] * vis;
            let scale = l_scl[i] * vis;
            let b = Basis::from_scale(scale) * Basis::from_axis_angle(Vector3::UP, l_rot[i]);
            let xf = Transform3D::new(
                b,
                Vector3::new(pos.x + offset.x, pos.y + offset.y + bobs[ci], pos.z + offset.z),
            );
            write_transform3d_12(&mut chunk[0..12], xf);
            chunk[12] = l_ph[i];
            chunk[13] = vis;
            chunk[14] = 0.0;
            chunk[15] = 1.0;
        });

        PackedFloat32Array::from(&buf[..])
    }

    #[func]
    fn pack_prop_multimesh_buffer(
        &self,
        positions: PackedVector3Array,
        yaws_rad: PackedFloat32Array,
        scales: PackedFloat32Array,
        rel_xf: Transform3D,
    ) -> PackedFloat32Array {
        let p_slice = positions.as_slice();
        let y_slice = yaws_rad.as_slice();
        let s_slice = scales.as_slice();
        let count = p_slice.len().min(y_slice.len()).min(s_slice.len());
        if count == 0 {
            return PackedFloat32Array::new();
        }

        let mut buf = vec![0.0_f32; count * 12];
        buf.par_chunks_mut(12).enumerate().for_each(|(i, chunk)| {
            let b = Basis::from_scale(Vector3::splat(s_slice[i]))
                * Basis::from_axis_angle(Vector3::UP, y_slice[i]);
            let xf = Transform3D::new(b, p_slice[i]) * rel_xf;
            write_transform3d_12(chunk, xf);
        });

        PackedFloat32Array::from(&buf[..])
    }

    #[func]
    fn pack_box_batch_buffer(
        &self,
        origins: PackedVector3Array,
        sizes: PackedVector3Array,
        rot_x: PackedVector3Array,
        rot_y: PackedVector3Array,
        rot_z: PackedVector3Array,
    ) -> PackedFloat32Array {
        let o_s = origins.as_slice();
        let sz_s = sizes.as_slice();
        let rx_s = rot_x.as_slice();
        let ry_s = rot_y.as_slice();
        let rz_s = rot_z.as_slice();
        let count = o_s
            .len()
            .min(sz_s.len())
            .min(rx_s.len())
            .min(ry_s.len())
            .min(rz_s.len());
        if count == 0 {
            return PackedFloat32Array::new();
        }

        let mut buf = vec![0.0_f32; count * 12];
        buf.par_chunks_mut(12).enumerate().for_each(|(i, chunk)| {
            let b = Basis::from_cols(rx_s[i], ry_s[i], rz_s[i]) * Basis::from_scale(sz_s[i]);
            let xf = Transform3D::new(b, o_s[i]);
            write_transform3d_12(chunk, xf);
        });

        PackedFloat32Array::from(&buf[..])
    }

    #[func]
    fn pack_lod_box_buffer(
        &self,
        origins: PackedVector3Array,
        sizes: PackedVector3Array,
        yaws_rad: PackedFloat32Array,
    ) -> PackedFloat32Array {
        let o_s = origins.as_slice();
        let sz_s = sizes.as_slice();
        let y_s = yaws_rad.as_slice();
        let count = o_s.len().min(sz_s.len()).min(y_s.len());
        if count == 0 {
            return PackedFloat32Array::new();
        }

        let mut buf = vec![0.0_f32; count * 12];
        buf.par_chunks_mut(12).enumerate().for_each(|(i, chunk)| {
            let b = Basis::from_axis_angle(Vector3::UP, y_s[i]) * Basis::from_scale(sz_s[i]);
            let xf = Transform3D::new(b, o_s[i]);
            write_transform3d_12(chunk, xf);
        });

        PackedFloat32Array::from(&buf[..])
    }

    #[func]
    #[allow(clippy::too_many_arguments)]
    fn solve_traffic_steering_batch(
        &self,
        veh_pos: PackedVector3Array,
        veh_vel: PackedVector3Array,
        veh_fwd: PackedVector3Array,
        veh_siren: PackedByteArray,
        tc_pos: PackedVector3Array,
        tc_fwd: PackedVector3Array,
        tc_target: PackedVector3Array,
        tc_speed: PackedFloat32Array,
    ) -> VarDictionary {
        const VEH_CELL: f32 = 24.0;

        let vp = veh_pos.as_slice();
        let vv = veh_vel.as_slice();
        let vf = veh_fwd.as_slice();
        let vs = veh_siren.as_slice();
        let veh_len = vp.len().min(vv.len()).min(vf.len()).min(vs.len());

        let tp = tc_pos.as_slice();
        let tf = tc_fwd.as_slice();
        let tt = tc_target.as_slice();
        let ts = tc_speed.as_slice();
        let tc_len = tp.len().min(tf.len()).min(tt.len()).min(ts.len());

        let mut veh_grid: HashMap<(i32, i32), Vec<usize>> = HashMap::with_capacity(veh_len * 2 + 16);
        let mut siren_indices: Vec<usize> = Vec::with_capacity(8);
        for vi in 0..veh_len {
            let p = vp[vi];
            veh_grid
                .entry((cell_coord(p.x, VEH_CELL), cell_coord(p.z, VEH_CELL)))
                .or_default()
                .push(vi);
            if vs[vi] != 0 {
                siren_indices.push(vi);
            }
        }

        let results: Vec<(f32, f32, u8, u8, f32)> = (0..tc_len)
            .into_par_iter()
            .map(|ti| {
                let p = tp[ti];
                let fwd = tf[ti];
                let tgt = tt[ti];
                let my_spd = ts[ti];
                let right = Vector3::new(-fwd.z, 0.0, fwd.x);
                let cx = cell_coord(p.x, VEH_CELL);
                let cz = cell_coord(p.z, VEH_CELL);

                let to_tgt_x = tgt.x - p.x;
                let to_tgt_z = tgt.z - p.z;
                let tgt_len_sq = to_tgt_x * to_tgt_x + to_tgt_z * to_tgt_z;
                let mut base_steer = 0.0_f32;
                if tgt_len_sq > 0.25 {
                    let inv_l = 1.0 / tgt_len_sq.sqrt();
                    let tx = to_tgt_x * inv_l;
                    let tz = to_tgt_z * inv_l;
                    let lat_dot = tx * right.x + tz * right.z;
                    base_steer = (-lat_dot * 1.4).clamp(-1.0, 1.0);
                }

                let mut min_gap = 99.0_f32;
                let mut emerg_brake: u8 = 0;
                let mut avoid_steer = 0.0_f32;
                let stop_thresh = (5.8 + my_spd * 0.65).clamp(6.2, 16.0);
                let slow_thresh = stop_thresh + 9.5;

                for gx in (cx - 1)..=(cx + 1) {
                    for gz in (cz - 1)..=(cz + 1) {
                        if let Some(bucket) = veh_grid.get(&(gx, gz)) {
                            for &vi in bucket {
                                let op = vp[vi];
                                let dx = op.x - p.x;
                                let dz = op.z - p.z;
                                let dsq = dx * dx + dz * dz;
                                if dsq < 0.8 || dsq > slow_thresh * slow_thresh {
                                    continue;
                                }
                                let f_dist = dx * fwd.x + dz * fwd.z;
                                if f_dist < 1.2 || f_dist > slow_thresh {
                                    continue;
                                }
                                let lat = dx * right.x + dz * right.z;
                                let abs_lat = lat.abs();
                                if abs_lat > 2.35 {
                                    continue;
                                }
                                let ofwd = vf[vi];
                                let heading_dot = ofwd.x * fwd.x + ofwd.z * fwd.z;
                                // Oncoming car on adjacent lane: don't slam brakes unless inside our lane
                                if heading_dot < -0.45 && abs_lat > 1.35 {
                                    continue;
                                }
                                if f_dist < min_gap {
                                    min_gap = f_dist;
                                }
                                if f_dist <= stop_thresh && abs_lat < 1.95 {
                                    emerg_brake = 1;
                                } else if abs_lat < 2.2 {
                                    avoid_steer += if lat >= 0.0 { 0.25 } else { -0.25 };
                                }
                            }
                        }
                    }
                }

                let mut yield_sir: u8 = 0;
                for &si in &siren_indices {
                    let sp = vp[si];
                    let dx = p.x - sp.x;
                    let dz = p.z - sp.z;
                    if dx * dx + dz * dz < 58.0 * 58.0 {
                        yield_sir = 1;
                        break;
                    }
                }

                let spd_factor = if emerg_brake != 0 || yield_sir != 0 {
                    0.0
                } else if min_gap < slow_thresh {
                    ((min_gap - stop_thresh) / (slow_thresh - stop_thresh)).clamp(0.15, 1.0)
                } else {
                    1.0
                };
                let final_steer = (base_steer + avoid_steer.clamp(-0.35, 0.35)).clamp(-1.0, 1.0);
                (spd_factor, final_steer, emerg_brake, yield_sir, min_gap)
            })
            .collect();

        let mut speed_factor = Vec::with_capacity(tc_len);
        let mut steer_bias = Vec::with_capacity(tc_len);
        let mut emergency_brake = Vec::with_capacity(tc_len);
        let mut siren_yield = Vec::with_capacity(tc_len);
        let mut gap_dist = Vec::with_capacity(tc_len);
        for (sf, sb, eb, sy, gd) in results {
            speed_factor.push(sf);
            steer_bias.push(sb);
            emergency_brake.push(eb);
            siren_yield.push(sy);
            gap_dist.push(gd);
        }

        let mut out = VarDictionary::new();
        out.set("speed_factor", &PackedFloat32Array::from(&speed_factor[..]));
        out.set("steer_bias", &PackedFloat32Array::from(&steer_bias[..]));
        out.set("emergency_brake", &PackedByteArray::from(&emergency_brake[..]));
        out.set("siren_yield", &PackedByteArray::from(&siren_yield[..]));
        out.set("gap_dist", &PackedFloat32Array::from(&gap_dist[..]));
        out
    }
}

// ==============================================================================
// 2. THREAD-SAFE ROAD GRAPH (A* + LANE SMOOTHING IN NATIVE RUST)
// ==============================================================================
#[derive(Copy, Clone, PartialEq)]
struct OpenNode {
    f: f32,
    idx: usize,
}

impl Eq for OpenNode {}

impl Ord for OpenNode {
    fn cmp(&self, other: &Self) -> Ordering {
        other.f.partial_cmp(&self.f).unwrap_or(Ordering::Equal)
    }
}

impl PartialOrd for OpenNode {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

#[derive(Default)]
struct RoadGraphData {
    nodes: Vec<Vector3>,
    lane_offsets: Vec<f32>,
    adj: Vec<Vec<(usize, f32)>>,
    blocked: Vec<(f32, f32, f32)>,
}

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
pub struct BarnaulRoadGraphNative {
    base: Base<RefCounted>,
    data: RwLock<RoadGraphData>,
}

impl BarnaulRoadGraphNative {
    fn closest_node_locked(nodes: &[Vector3], p: Vector2) -> Option<usize> {
        if nodes.is_empty() {
            return None;
        }
        let mut best_idx = 0_usize;
        let mut best_sq = f32::INFINITY;
        for (i, &np) in nodes.iter().enumerate() {
            let dx = np.x - p.x;
            let dz = np.z - p.y;
            let dsq = dx * dx + dz * dz;
            if dsq < best_sq {
                best_sq = dsq;
                best_idx = i;
            }
        }
        Some(best_idx)
    }

    fn node_dist_2d(a: Vector3, b: Vector3) -> f32 {
        let dx = a.x - b.x;
        let dz = a.z - b.z;
        (dx * dx + dz * dz).sqrt()
    }

    fn astar_path_locked(data: &RoadGraphData, from_pos: Vector3, to_pos: Vector3) -> Vec<Vector3> {
        let mut result = Vec::new();
        if data.nodes.is_empty() {
            result.push(to_pos);
            return result;
        }
        let from2 = Vector2::new(from_pos.x, from_pos.z);
        let to2 = Vector2::new(to_pos.x, to_pos.z);
        let Some(start_id) = Self::closest_node_locked(&data.nodes, from2) else {
            result.push(to_pos);
            return result;
        };
        let Some(end_id) = Self::closest_node_locked(&data.nodes, to2) else {
            result.push(to_pos);
            return result;
        };

        let n = data.nodes.len();
        let mut g_score = vec![f32::INFINITY; n];
        let mut came_from = vec![usize::MAX; n];
        let mut closed = vec![false; n];
        let mut open = BinaryHeap::new();

        let goal_p = data.nodes[end_id];
        let h0 = Self::node_dist_2d(data.nodes[start_id], goal_p);
        g_score[start_id] = 0.0;
        open.push(OpenNode { f: h0, idx: start_id });

        let mut found = start_id == end_id;
        while let Some(OpenNode { idx, .. }) = open.pop() {
            if idx == end_id {
                found = true;
                break;
            }
            if closed[idx] {
                continue;
            }
            closed[idx] = true;
            let base_g = g_score[idx];

            for &(nb, cost) in &data.adj[idx] {
                if closed[nb] {
                    continue;
                }
                let cand_g = base_g + cost;
                if cand_g < g_score[nb] {
                    g_score[nb] = cand_g;
                    came_from[nb] = idx;
                    let f = cand_g + Self::node_dist_2d(data.nodes[nb], goal_p);
                    open.push(OpenNode { f, idx: nb });
                }
            }
        }

        if !found {
            result.push(to_pos);
            return result;
        }

        let mut rev = Vec::new();
        let mut cur = end_id;
        rev.push(cur);
        while cur != start_id {
            let prev = came_from[cur];
            if prev == usize::MAX {
                break;
            }
            rev.push(prev);
            cur = prev;
        }
        for &id in rev.iter().rev() {
            result.push(data.nodes[id]);
        }

        if let Some(&last) = result.last() {
            let dx = last.x - to_pos.x;
            let dz = last.z - to_pos.z;
            if (dx * dx + dz * dz).sqrt() > 6.0 {
                result.push(Vector3::new(to_pos.x, last.y, to_pos.z));
            }
        }
        result
    }

    fn smooth_path_slice(
        world_pts: &[Vector3],
        default_lane_offset: f32,
        nodes: &[Vector3],
        lane_offsets: &[f32],
    ) -> Vec<Vector3> {
        if world_pts.len() <= 1 {
            return world_pts.to_vec();
        }
        let n = world_pts.len();
        let mut shifted = Vec::with_capacity(n);

        for i in 0..n {
            let p = world_pts[i];
            let prev_p = world_pts[i.saturating_sub(1)];
            let next_p = world_pts[(i + 1).min(n - 1)];
            let dir_in = Vector3::new(p.x - prev_p.x, 0.0, p.z - prev_p.z);
            let dir_out = Vector3::new(next_p.x - p.x, 0.0, next_p.z - p.z);
            let d_in_ok = dir_in.length_squared() > 0.25;
            let d_out_ok = dir_out.length_squared() > 0.25;

            let mut avg_dir = Vector3::ZERO;
            if d_in_ok {
                avg_dir += dir_in.normalized();
            }
            if d_out_ok {
                avg_dir += dir_out.normalized();
            }
            if avg_dir.length_squared() < 0.01 {
                avg_dir = if d_out_ok {
                    dir_out.normalized()
                } else if d_in_ok {
                    dir_in.normalized()
                } else {
                    Vector3::FORWARD
                };
            } else {
                avg_dir = avg_dir.normalized();
            }

            let right = Vector3::new(-avg_dir.z, 0.0, avg_dir.x);
            let mut off = default_lane_offset;
            if !nodes.is_empty() && lane_offsets.len() == nodes.len() {
                if let Some(nid) = Self::closest_node_locked(nodes, Vector2::new(p.x, p.z)) {
                    let node_lane = lane_offsets[nid];
                    if node_lane > 0.1 {
                        off = node_lane.max(default_lane_offset);
                    }
                }
            }

            let mut sp = p + right * off;
            sp.y = p.y;
            shifted.push(sp);
        }

        let mut out = Vec::with_capacity(shifted.len() * 2);
        out.push(shifted[0]);
        for i in 1..(shifted.len() - 1) {
            let a = shifted[i - 1];
            let b = shifted[i];
            let c = shifted[i + 1];
            let v1 = Vector3::new(b.x - a.x, 0.0, b.z - a.z);
            let v2 = Vector3::new(c.x - b.x, 0.0, c.z - b.z);
            let l1 = v1.length();
            let l2 = v2.length();
            if l1 < 2.0 || l2 < 2.0 {
                out.push(b);
                continue;
            }
            let d1 = v1 / l1;
            let d2 = v2 / l2;
            let dot_turn = d1.dot(d2).clamp(-1.0, 1.0);
            if dot_turn < 0.88 {
                let r = 11.0_f32.min(l1.min(l2) * 0.42);
                let mut p0 = b - d1 * r;
                let mut p2 = b + d2 * r;
                p0.y = b.y.lerp(a.y, (r / l1).clamp(0.0, 1.0));
                p2.y = b.y.lerp(c.y, (r / l2).clamp(0.0, 1.0));
                for step_idx in 0..=2 {
                    let t = (step_idx as f32) * 0.5;
                    let omt = 1.0 - t;
                    let bp = p0 * (omt * omt) + b * (2.0 * omt * t) + p2 * (t * t);
                    out.push(bp);
                }
            } else {
                out.push(b);
            }
        }
        out.push(shifted[shifted.len() - 1]);
        out
    }
}

#[godot_api]
impl BarnaulRoadGraphNative {
    #[func]
    fn build_from_arrays(
        &self,
        positions: PackedVector2Array,
        edge_from: PackedInt32Array,
        edge_to: PackedInt32Array,
    ) {
        let p_slice = positions.as_slice();
        let pos3: Vec<Vector3> = p_slice
            .iter()
            .map(|p| Vector3::new(p.x, 0.05, p.y))
            .collect();
        let lanes = vec![0.0_f32; pos3.len()];
        self.build_internal(pos3, lanes, edge_from.as_slice(), edge_to.as_slice());
    }

    #[func]
    fn build_from_arrays_3d(
        &self,
        positions: PackedVector3Array,
        lane_offsets: PackedFloat32Array,
        edge_from: PackedInt32Array,
        edge_to: PackedInt32Array,
    ) {
        let p_slice = positions.as_slice().to_vec();
        let mut l_slice = lane_offsets.as_slice().to_vec();
        if l_slice.len() != p_slice.len() {
            l_slice.resize(p_slice.len(), 0.0);
        }
        self.build_internal(p_slice, l_slice, edge_from.as_slice(), edge_to.as_slice());
    }

    fn build_internal(
        &self,
        nodes: Vec<Vector3>,
        lane_offsets: Vec<f32>,
        ef_slice: &[i32],
        et_slice: &[i32],
    ) {
        let n = nodes.len();
        let mut adj: Vec<Vec<(usize, f32)>> = vec![Vec::new(); n];
        let e_len = ef_slice.len().min(et_slice.len());
        for i in 0..e_len {
            let a = ef_slice[i] as usize;
            let b = et_slice[i] as usize;
            if a < n && b < n && a != b {
                let dist = Self::node_dist_2d(nodes[a], nodes[b]);
                adj[a].push((b, dist));
                adj[b].push((a, dist));
            }
        }
        if let Ok(mut guard) = self.data.write() {
            guard.nodes = nodes;
            guard.lane_offsets = lane_offsets;
            guard.adj = adj;
        }
    }

    #[func]
    fn set_blocked_zones(&self, centers_and_radii: PackedVector3Array) {
        let s = centers_and_radii.as_slice();
        if let Ok(mut guard) = self.data.write() {
            guard.blocked.clear();
            guard.blocked.reserve(s.len());
            for &v in s {
                guard.blocked.push((v.x, v.y, v.z));
            }
        }
    }

    #[func]
    fn clear_blocked_zones(&self) {
        if let Ok(mut guard) = self.data.write() {
            guard.blocked.clear();
        }
    }

    #[func]
    fn is_point_blocked(&self, pos: Vector3, margin: f32) -> bool {
        if let Ok(guard) = self.data.read() {
            for &(zx, zz, zr) in &guard.blocked {
                let r = zr + margin;
                let dx = pos.x - zx;
                let dz = pos.z - zz;
                if dx * dx + dz * dz <= r * r {
                    return true;
                }
            }
        }
        false
    }

    #[func]
    fn get_nearest_road_point(&self, pos: Vector3) -> Vector3 {
        if let Ok(guard) = self.data.read() {
            if let Some(idx) =
                Self::closest_node_locked(&guard.nodes, Vector2::new(pos.x, pos.z))
            {
                return guard.nodes[idx];
            }
        }
        pos
    }

    #[func]
    fn find_path(&self, from_pos: Vector3, to_pos: Vector3) -> PackedVector3Array {
        if let Ok(guard) = self.data.read() {
            let pts = Self::astar_path_locked(&guard, from_pos, to_pos);
            return PackedVector3Array::from(&pts[..]);
        }
        PackedVector3Array::from(&[to_pos][..])
    }

    #[func]
    fn build_lane_smoothed_path(
        &self,
        world_pts: PackedVector3Array,
        default_lane_offset: f32,
    ) -> PackedVector3Array {
        if let Ok(guard) = self.data.read() {
            let out = Self::smooth_path_slice(
                world_pts.as_slice(),
                default_lane_offset,
                &guard.nodes,
                &guard.lane_offsets,
            );
            return PackedVector3Array::from(&out[..]);
        }
        world_pts
    }

    #[func]
    fn find_smoothed_path(
        &self,
        from_pos: Vector3,
        to_pos: Vector3,
        lane_offset: f32,
    ) -> PackedVector3Array {
        if let Ok(guard) = self.data.read() {
            let raw = Self::astar_path_locked(&guard, from_pos, to_pos);
            let out = Self::smooth_path_slice(
                &raw,
                lane_offset,
                &guard.nodes,
                &guard.lane_offsets,
            );
            return PackedVector3Array::from(&out[..]);
        }
        PackedVector3Array::from(&[to_pos][..])
    }
}

// ==============================================================================
// 3. O(1) SPATIAL RECT GRID FOR WORLD GENERATION OVERLAP CHECKS
// ==============================================================================
#[derive(Copy, Clone)]
struct RectBounds {
    min_x: f32,
    min_z: f32,
    max_x: f32,
    max_z: f32,
}

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
pub struct BarnaulRectGridNative {
    base: Base<RefCounted>,
    rects: Vec<RectBounds>,
    cells: HashMap<(i32, i32), Vec<usize>>,
    #[init(val = -1850.0)]
    min_bound_x: f32,
    #[init(val = -1600.0)]
    min_bound_z: f32,
    #[init(val = 1850.0)]
    max_bound_x: f32,
    #[init(val = 1600.0)]
    max_bound_z: f32,
}

impl BarnaulRectGridNative {
    const CELL: f32 = 32.0;

    fn insert_bounds(&mut self, min_x: f32, min_z: f32, max_x: f32, max_z: f32) {
        let idx = self.rects.len();
        self.rects.push(RectBounds {
            min_x,
            min_z,
            max_x,
            max_z,
        });
        let cx0 = cell_coord(min_x, Self::CELL);
        let cz0 = cell_coord(min_z, Self::CELL);
        let cx1 = cell_coord(max_x, Self::CELL);
        let cz1 = cell_coord(max_z, Self::CELL);
        for gx in cx0..=cx1 {
            for gz in cz0..=cz1 {
                self.cells.entry((gx, gz)).or_default().push(idx);
            }
        }
    }

    fn intersects_bounds(&self, min_x: f32, min_z: f32, max_x: f32, max_z: f32) -> bool {
        let cx0 = cell_coord(min_x, Self::CELL);
        let cz0 = cell_coord(min_z, Self::CELL);
        let cx1 = cell_coord(max_x, Self::CELL);
        let cz1 = cell_coord(max_z, Self::CELL);
        for gx in cx0..=cx1 {
            for gz in cz0..=cz1 {
                if let Some(bucket) = self.cells.get(&(gx, gz)) {
                    for &ri in bucket {
                        let r = self.rects[ri];
                        if min_x < r.max_x && max_x > r.min_x && min_z < r.max_z && max_z > r.min_z
                        {
                            return true;
                        }
                    }
                }
            }
        }
        false
    }
}

#[godot_api]
impl BarnaulRectGridNative {
    #[func]
    fn clear(&mut self) {
        self.rects.clear();
        self.cells.clear();
    }

    #[func]
    fn set_world_bounds(&mut self, min_x: f32, min_z: f32, max_x: f32, max_z: f32) {
        self.min_bound_x = min_x;
        self.min_bound_z = min_z;
        self.max_bound_x = max_x;
        self.max_bound_z = max_z;
    }

    #[func]
    fn reserve_rect(&mut self, cx: f32, cz: f32, sx: f32, sz: f32, pad: f32) {
        let min_x = cx - sx * 0.5 - pad;
        let min_z = cz - sz * 0.5 - pad;
        let max_x = min_x + sx + pad * 2.0;
        let max_z = min_z + sz + pad * 2.0;
        self.insert_bounds(min_x, min_z, max_x, max_z);
    }

    #[func]
    fn reserve_box(&mut self, x0: f32, z0: f32, x1: f32, z1: f32, pad: f32) {
        let min_x = x0.min(x1) - pad;
        let min_z = z0.min(z1) - pad;
        let max_x = min_x + (x1 - x0).abs() + pad * 2.0;
        let max_z = min_z + (z1 - z0).abs() + pad * 2.0;
        self.insert_bounds(min_x, min_z, max_x, max_z);
    }

    #[func]
    fn reserve_segment(&mut self, x0: f32, z0: f32, x1: f32, z1: f32, half_width: f32, pad: f32) {
        let dx = x1 - x0;
        let dz = z1 - z0;
        let len = (dx * dx + dz * dz).sqrt();
        let hw = half_width + pad;
        if len < 0.01 {
            self.insert_bounds(x0 - hw, z0 - hw, x0 + hw, z0 + hw);
            return;
        }
        let step = half_width.min(4.0).max(2.0);
        let steps = ((len / step).ceil() as i32).max(1);
        for i in 0..=steps {
            let t = (i as f32) / (steps as f32);
            let px = x0 + dx * t;
            let pz = z0 + dz * t;
            self.insert_bounds(px - hw, pz - hw, px + hw, pz + hw);
        }
    }

    #[func]
    fn is_free_rect(&self, cx: f32, cz: f32, sx: f32, sz: f32, pad: f32) -> bool {
        let half_x = sx * 0.5 + pad;
        let half_z = sz * 0.5 + pad;
        let min_x = cx - half_x;
        let max_x = cx + half_x;
        let min_z = cz - half_z;
        let max_z = cz + half_z;
        if min_x < self.min_bound_x
            || max_x > self.max_bound_x
            || min_z < self.min_bound_z
            || max_z > self.max_bound_z
        {
            return false;
        }
        !self.intersects_bounds(min_x, min_z, max_x, max_z)
    }

    #[func]
    fn intersects_any(&self, min_x: f32, min_z: f32, max_x: f32, max_z: f32) -> bool {
        self.intersects_bounds(min_x, min_z, max_x, max_z)
    }
}
