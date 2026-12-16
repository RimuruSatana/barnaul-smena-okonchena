"""Pack 1 (75 animations, 30 FPS Bezier + NLA) baked onto the canonical 17-bone HumanoidRig.

Exports:
  - assets/blender/master_animations.blend (HumanoidRig + 75 Actions + 75 NLA tracks)

Groups:
  1. Locomotion & Cover (37 clips)
  2. Melee, Damage & States (11 clips)
  3. Full Weapon Lineup: Pistol, Shotgun, Rifle (27 clips)
"""
from pathlib import Path
from typing import Dict

import bpy

from blender_common import OUT_DIR, clear_scene
from blender_rig_helpers import create_humanoid_rig, make_action, setup_scene_units

MASTER_ANIM_BLEND = OUT_DIR / "master_animations.blend"


def _merge(base: dict, **overrides) -> dict:
    out = dict(base)
    out.update(overrides)
    return out


def build_pack1_animations(arm_obj: bpy.types.Object) -> Dict[str, tuple]:
    """Bake all 75 Pack-1 animations onto arm_obj and return expected frame ranges."""
    setup_scene_units(fps=30)
    recorded: Dict[str, tuple] = {}

    def bake(name: str, frames_poses: dict) -> None:
        make_action(arm_obj, name, frames_poses, fps=30, add_nla=True)
        keys = sorted(frames_poses.keys())
        recorded[name] = (keys[0], keys[-1])

    # ==================================================================
    # 1. LOCOMOTION & COVER (37 clips)
    # ==================================================================

    idle_0 = {
        "Hips": ((0, 1, 2), (0.008, 0, 0)),
        "Spine": (-1, -1, -1), "Chest": (-2, 0, -2), "Neck": (1, 0, 1), "Head": (1, 0, 2),
        "Thigh_L": (3, 3, 2), "Shin_L": (-4, 0, 0), "Foot_L": (0, 0, 4),
        "Thigh_R": (-2, -3, -2), "Shin_R": (-2, 0, 0), "Foot_R": (0, 0, -4),
        "UpperArm_L": (3, 6, 0), "Forearm_L": (14, 2, -4), "Hand_L": (10, 0, -4),
        "UpperArm_R": (5, -6, 0), "Forearm_R": (16, -2, 4), "Hand_R": (12, 0, 4),
    }
    idle_1 = {
        "Hips": ((0, -1, -2), (-0.008, 0, 0.006)),
        "Spine": (1, 1, 1), "Chest": (2, 0, 2), "Neck": (-1, 0, -1), "Head": (2, 1, -2),
        "Thigh_L": (-1, 3, 2), "Shin_L": (-2, 0, 0), "Foot_L": (0, 0, 4),
        "Thigh_R": (3, -3, -2), "Shin_R": (-4, 0, 0), "Foot_R": (0, 0, -4),
        "UpperArm_L": (6, 7, 0), "Forearm_L": (18, 2, -4), "Hand_L": (14, 0, -4),
        "UpperArm_R": (2, -7, 0), "Forearm_R": (12, -2, 4), "Hand_R": (8, 0, 4),
    }
    bake("Idle", {0: idle_0, 30: idle_1, 60: idle_0})

    # Idle_Alya (60f, confident feminine hip-shift stance)
    alya_0 = {
        "Hips": ((0, -5, 5), (-0.022, 0, -0.006)),
        "Spine": (2, 4, -3), "Chest": (3, 3, -5), "Neck": (-1, -1, 2), "Head": (1, -2, 4),
        "Thigh_L": (2, 5, 4), "Shin_L": (-3, 0, 0), "Foot_L": (0, 0, 6),
        "Thigh_R": (10, -8, -8), "Shin_R": (-16, 0, 0), "Foot_R": (-4, 0, -8),
        "UpperArm_L": (4, 8, -2), "Forearm_L": (24, 6, -8), "Hand_L": (18, 4, -12),
        "UpperArm_R": (-4, -10, 4), "Forearm_R": (28, -8, 12), "Hand_R": (20, -6, 16),
    }
    alya_1 = _merge(
        alya_0,
        Hips=((0, -4, 3), (-0.018, 0, 0.002)),
        Chest=(5, 2, -3), Head=(2, -1, -2),
        UpperArm_L=(6, 9, -2), Forearm_L=(28, 6, -8),
        UpperArm_R=(-2, -11, 4), Forearm_R=(32, -8, 12),
    )
    bake("Idle_Alya", {0: alya_0, 30: alya_1, 60: alya_0})

    # Idle_LookAround (90f)
    la_l = _merge(idle_0, Hips=((0, 2, 4), (0.014, 0, 0)), Chest=(-1, 1, 10), Neck=(0, 0, 16), Head=(2, 2, 34))
    la_r = _merge(idle_1, Hips=((0, -2, -4), (-0.014, 0, 0)), Chest=(-1, -1, -10), Neck=(0, 0, -16), Head=(2, -2, -34))
    bake("Idle_LookAround", {0: idle_0, 22: la_l, 45: idle_1, 68: la_r, 90: idle_0})

    # Idle_HandsInPockets (60f, elbows flared slightly out so forearms clear hips cleanly)
    hip_a = {
        "Hips": ((2, 2, 4), (0.010, 0, -0.01)), "Spine": (-2, -1, -2), "Chest": (-4, -1, -3), "Head": (2, 1, 4),
        "Thigh_L": (5, 4, 4), "Shin_L": (-6, 0, 0), "Thigh_R": (-2, -4, -4), "Shin_R": (-2, 0, 0),
        "UpperArm_L": (-8, 16, 4), "Forearm_L": (26, -12, -18), "Hand_L": (18, -12, -14),
        "UpperArm_R": (-8, -16, -4), "Forearm_R": (26, 12, 18), "Hand_R": (18, 12, 14),
    }
    hip_b = _merge(hip_a, Hips=((1, -2, -3), (-0.010, 0, -0.005)), Chest=(-2, 1, 2), Head=(0, -1, -3))
    bake("Idle_HandsInPockets", {0: hip_a, 30: hip_b, 60: hip_a})

    # Idle_CombatReady (45f)
    cb_a = {
        "Hips": ((-6, 0, -16), (0, 0, -0.05)), "Spine": (-8, 0, -12), "Chest": (-10, 0, -10), "Head": (-4, 0, 4),
        "Thigh_L": (22, 6, 8), "Shin_L": (-16, 0, 0), "Thigh_R": (-14, -6, -10), "Shin_R": (-24, 0, 0),
        "UpperArm_L": (48, 14, -10), "Forearm_L": (122, 6, -22), "Hand_L": (126, 0, -18),
        "UpperArm_R": (38, -16, 12), "Forearm_R": (126, -8, 24), "Hand_R": (130, 0, 20),
    }
    cb_b = _merge(
        cb_a,
        Hips=((-8, 0, -16), (0, 0, -0.08)), Chest=(-12, 0, -8),
        Thigh_L=(28, 6, 8), Shin_L=(-24, 0, 0), Thigh_R=(-10, -6, -10), Shin_R=(-32, 0, 0),
        UpperArm_L=(52, 14, -10), UpperArm_R=(42, -16, 12),
    )
    bake("Idle_CombatReady", {0: cb_a, 22: cb_b, 45: cb_a})

    # Idle_Tired (60f, slumped shoulders, heavy breathing, head low)
    tr_a = {
        "Hips": ((-4, 1, 0), (0.006, 0, -0.025)),
        "Spine": (-10, 0, 0), "Chest": (-16, 0, 0), "Neck": (-10, 0, 0), "Head": (-14, 0, 0),
        "Thigh_L": (8, 4, 2), "Shin_L": (-12, 0, 0), "Thigh_R": (6, -4, -2), "Shin_R": (-10, 0, 0),
        "UpperArm_L": (12, 10, 0), "Forearm_L": (22, 4, -4), "Hand_L": (14, 0, 0),
        "UpperArm_R": (14, -10, 0), "Forearm_R": (24, -4, 4), "Hand_R": (16, 0, 0),
    }
    tr_b = _merge(
        tr_a,
        Hips=((-5, -1, 0), (-0.006, 0, -0.010)),
        Chest=(-11, 0, 0), Head=(-10, 2, 0),
        UpperArm_L=(15, 12, 0), UpperArm_R=(17, -12, 0),
    )
    bake("Idle_Tired", {0: tr_a, 28: tr_b, 60: tr_a})

    # Walk (32f, 8-phase gait)
    w_cl = {
        "Hips": ((-2, -3.5, 7), (-0.015, 0, 0.008)), "Spine": (-3, 1.5, -2.5), "Chest": (-4, 2.5, -9), "Neck": (1, 0, 2), "Head": (1, -0.5, 4),
        "Thigh_L": (28, 2, 0), "Shin_L": (22, 0, 0), "Foot_L": (18, 0, 0),
        "Thigh_R": (-24, -2, 0), "Shin_R": (-34, 0, 0), "Foot_R": (-28, 0, 0),
        "UpperArm_L": (-22, 5, 0), "Forearm_L": (-4, 2, -4), "Hand_L": (-8, 0, -4),
        "UpperArm_R": (24, -5, 0), "Forearm_R": (46, -2, 6), "Hand_R": (40, -1, 6),
    }
    w_dl = {
        "Hips": ((-3.5, -5.0, 4), (-0.024, 0, -0.022)), "Spine": (-4, 2.5, -1.5), "Chest": (-5, 3, -5), "Neck": (1.5, -1, 1), "Head": (2, -1, 2),
        "Thigh_L": (18, 2, 0), "Shin_L": (-6, 0, 0), "Foot_L": (-1, 0, 0),
        "Thigh_R": (-14, -2, 0), "Shin_R": (-56, 0, 0), "Foot_R": (-18, 0, 0),
        "UpperArm_L": (-15, 5, 0), "Forearm_L": (10, 2, -4), "Hand_L": (4, 0, -4),
        "UpperArm_R": (17, -5, 0), "Forearm_R": (38, -2, 6), "Hand_R": (34, -1, 6),
    }
    w_pl = {
        "Hips": ((-1.5, -2.0, 0), (-0.010, 0, 0.024)), "Spine": (-2, 1, 0), "Chest": (-3, 1, 0), "Neck": (0, 0, 0), "Head": (0, 0, 0),
        "Thigh_L": (3, 1, 0), "Shin_L": (-2, 0, 0), "Foot_L": (0, 0, 0),
        "Thigh_R": (10, -1, 0), "Shin_R": (-52, 0, 0), "Foot_R": (-8, 0, 0),
        "UpperArm_L": (-1, 5, 0), "Forearm_L": (18, 2, -3), "Hand_L": (14, 0, -3),
        "UpperArm_R": (1, -5, 0), "Forearm_R": (20, -2, 3), "Hand_R": (16, 0, 3),
    }
    w_psl = {
        "Hips": ((-2, 1.5, -4), (0.006, 0, 0.018)), "Spine": (-3, -1, 1.5), "Chest": (-4, -1.5, 5), "Neck": (0.5, 0, -1), "Head": (0.5, 0, -2),
        "Thigh_L": (-14, 1, 0), "Shin_L": (-18, 0, 0), "Foot_L": (-18, 0, 0),
        "Thigh_R": (24, -1.5, 0), "Shin_R": (-8, 0, 0), "Foot_R": (8, 0, 0),
        "UpperArm_L": (14, 5, 0), "Forearm_L": (34, 2, -5), "Hand_L": (28, 0, -5),
        "UpperArm_R": (-12, -5, 0), "Forearm_R": (8, -2, 4), "Hand_R": (4, 0, 4),
    }
    w_cr = {
        "Hips": ((-2, 3.5, -7), (0.015, 0, 0.008)), "Spine": (-3, -1.5, 2.5), "Chest": (-4, -2.5, 9), "Neck": (1, 0, -2), "Head": (1, 0.5, -4),
        "Thigh_R": (28, -2, 0), "Shin_R": (22, 0, 0), "Foot_R": (18, 0, 0),
        "Thigh_L": (-24, 2, 0), "Shin_L": (-34, 0, 0), "Foot_L": (-28, 0, 0),
        "UpperArm_R": (-22, -5, 0), "Forearm_R": (-4, -2, 4), "Hand_R": (-8, 0, 4),
        "UpperArm_L": (24, 5, 0), "Forearm_L": (46, 2, -6), "Hand_L": (40, 1, -6),
    }
    w_dr = {
        "Hips": ((-3.5, 5.0, -4), (0.024, 0, -0.022)), "Spine": (-4, -2.5, 1.5), "Chest": (-5, -3, 5), "Neck": (1.5, 1, -1), "Head": (2, 1, -2),
        "Thigh_R": (18, -2, 0), "Shin_R": (-6, 0, 0), "Foot_R": (-1, 0, 0),
        "Thigh_L": (-14, 2, 0), "Shin_L": (-56, 0, 0), "Foot_L": (-18, 0, 0),
        "UpperArm_R": (-15, -5, 0), "Forearm_R": (10, -2, 4), "Hand_R": (4, 0, 4),
        "UpperArm_L": (17, 5, 0), "Forearm_L": (38, 2, -6), "Hand_L": (34, 1, -6),
    }
    w_pr = {
        "Hips": ((-1.5, 2.0, 0), (0.010, 0, 0.024)), "Spine": (-2, -1, 0), "Chest": (-3, -1, 0), "Neck": (0, 0, 0), "Head": (0, 0, 0),
        "Thigh_R": (3, -1, 0), "Shin_R": (-2, 0, 0), "Foot_R": (0, 0, 0),
        "Thigh_L": (10, 1, 0), "Shin_L": (-52, 0, 0), "Foot_L": (-8, 0, 0),
        "UpperArm_L": (1, 5, 0), "Forearm_L": (20, 2, -3), "Hand_L": (16, 0, -3),
        "UpperArm_R": (-1, -5, 0), "Forearm_R": (18, -2, 3), "Hand_R": (14, 0, 3),
    }
    w_psr = {
        "Hips": ((-2, -1.5, 4), (-0.006, 0, 0.018)), "Spine": (-3, 1, -1.5), "Chest": (-4, 1.5, -5), "Neck": (0.5, 0, 1), "Head": (0.5, 0, 2),
        "Thigh_R": (-14, -1, 0), "Shin_R": (-18, 0, 0), "Foot_R": (-18, 0, 0),
        "Thigh_L": (24, 1.5, 0), "Shin_L": (-8, 0, 0), "Foot_L": (8, 0, 0),
        "UpperArm_R": (14, -5, 0), "Forearm_R": (34, -2, 5), "Hand_R": (28, 0, 5),
        "UpperArm_L": (-12, 5, 0), "Forearm_L": (8, 2, -4), "Hand_L": (4, 0, -4),
    }
    bake("Walk", {0: w_cl, 4: w_dl, 8: w_pl, 12: w_psl, 16: w_cr, 20: w_dr, 24: w_pr, 28: w_psr, 32: w_cl})

    # Walk_Alya (32f, confident light female hip-sway walk)
    wa_cl = _merge(w_cl, Hips=((-1, -6.5, 10), (-0.022, 0, 0.008)), Spine=(0, 3.0, -3), Chest=(1, 3.5, -8),
                   Thigh_L=(25, -2, 2), Thigh_R=(-22, 2, -2),
                   UpperArm_L=(-18, 7, 0), Forearm_L=(2, 4, -8), Hand_L=(-4, 2, -10),
                   UpperArm_R=(20, -7, 0), Forearm_R=(42, -4, 8), Hand_R=(36, -2, 10))
    wa_dl = _merge(w_dl, Hips=((-2, -8.0, 6), (-0.032, 0, -0.018)), Spine=(-1, 4.0, -2), Chest=(0, 4.0, -5),
                   Thigh_L=(16, -2, 2), Thigh_R=(-13, 2, -2))
    wa_pl = _merge(w_pl, Hips=((0, -3.0, 0), (-0.014, 0, 0.022)), Spine=(0, 1.5, 0), Chest=(0, 1.5, 0))
    wa_psl = _merge(w_psl, Hips=((-1, 2.5, -5), (0.008, 0, 0.016)), Spine=(0, -1.5, 2), Chest=(0, -2.0, 5))
    wa_cr = _merge(w_cr, Hips=((-1, 6.5, -10), (0.022, 0, 0.008)), Spine=(0, -3.0, 3), Chest=(1, -3.5, 8),
                   Thigh_R=(25, 2, -2), Thigh_L=(-22, -2, 2),
                   UpperArm_R=(-18, -7, 0), Forearm_R=(2, -4, 8), Hand_R=(-4, -2, 10),
                   UpperArm_L=(20, 7, 0), Forearm_L=(42, 4, -8), Hand_L=(36, 2, -10))
    wa_dr = _merge(w_dr, Hips=((-2, 8.0, -6), (0.032, 0, -0.018)), Spine=(-1, -4.0, 2), Chest=(0, -4.0, 5),
                   Thigh_R=(16, 2, -2), Thigh_L=(-13, -2, 2))
    wa_pr = _merge(w_pr, Hips=((0, 3.0, 0), (0.014, 0, 0.022)), Spine=(0, -1.5, 0), Chest=(0, -1.5, 0))
    wa_psr = _merge(w_psr, Hips=((-1, -2.5, 5), (-0.008, 0, 0.016)), Spine=(0, 1.5, -2), Chest=(0, 2.0, -5))
    bake("Walk_Alya", {0: wa_cl, 4: wa_dl, 8: wa_pl, 12: wa_psl, 16: wa_cr, 20: wa_dr, 24: wa_pr, 28: wa_psr, 32: wa_cl})

    # Walk_Start (16f) / Walk_Stop (18f)
    ws_mid = {
        "Hips": ((-5, -2, 3), (-0.008, 0.02, -0.01)), "Spine": (-6, 1, -2), "Chest": (-8, 1, -5), "Head": (2, 0, 0),
        "Thigh_L": (20, 2, 0), "Shin_L": (-16, 0, 0), "Thigh_R": (-10, -2, 0), "Shin_R": (-20, 0, 0),
        "UpperArm_L": (-10, 5, 0), "Forearm_L": (14, 0, 0), "UpperArm_R": (14, -5, 0), "Forearm_R": (28, 0, 0),
    }
    bake("Walk_Start", {0: idle_0, 8: ws_mid, 16: w_cl})

    wst_plant = {
        "Hips": ((2, 1, 2), (0.004, 0.01, -0.022)), "Spine": (1, 0, -1), "Chest": (2, 0, -2), "Head": (0, 0, 0),
        "Thigh_L": (14, 3, 2), "Shin_L": (-10, 0, 0), "Thigh_R": (-4, -3, -2), "Shin_R": (-10, 0, 0),
        "UpperArm_L": (-6, 6, 0), "Forearm_L": (16, 0, 0), "UpperArm_R": (10, -6, 0), "Forearm_R": (22, 0, 0),
    }
    bake("Walk_Stop", {0: w_cl, 9: wst_plant, 18: idle_0})

    # Walk_Bwd (32f)
    wb_l = {
        "Hips": ((3, -3, -5), (-0.012, 0, -0.014)), "Spine": (-4, 1, 2), "Chest": (-6, 2, 5), "Head": (2, 0, 0),
        "Thigh_L": (-24, 3, 0), "Shin_L": (-34, 0, 0), "Foot_L": (-18, 0, 0),
        "Thigh_R": (18, -3, 0), "Shin_R": (-6, 0, 0), "Foot_R": (10, 0, 0),
        "UpperArm_L": (12, 8, -4), "Forearm_L": (28, 4, -6),
        "UpperArm_R": (-8, -8, 4), "Forearm_R": (16, -4, 6),
    }
    wb_m = {
        "Hips": ((2, 0, 0), (0, 0, 0.012)), "Spine": (-3, 0, 0), "Chest": (-5, 0, 0), "Head": (1, 0, 0),
        "Thigh_L": (-4, 2, 0), "Shin_L": (-28, 0, 0), "Foot_L": (-6, 0, 0),
        "Thigh_R": (4, -2, 0), "Shin_R": (-16, 0, 0), "Foot_R": (0, 0, 0),
        "UpperArm_L": (4, 8, -2), "Forearm_L": (22, 3, -5),
        "UpperArm_R": (4, -8, 2), "Forearm_R": (22, -3, 5),
    }
    wb_r = {
        "Hips": ((3, 3, 5), (0.012, 0, -0.014)), "Spine": (-4, -1, -2), "Chest": (-6, -2, -5), "Head": (2, 0, 0),
        "Thigh_R": (-24, -3, 0), "Shin_R": (-34, 0, 0), "Foot_R": (-18, 0, 0),
        "Thigh_L": (18, 3, 0), "Shin_L": (-6, 0, 0), "Foot_L": (10, 0, 0),
        "UpperArm_R": (12, -8, 4), "Forearm_R": (28, -4, 6),
        "UpperArm_L": (-8, 8, -4), "Forearm_L": (16, 4, -6),
    }
    bake("Walk_Bwd", {0: wb_l, 8: wb_m, 16: wb_r, 24: wb_m, 32: wb_l})

    # Jog (24f)
    j_a = {
        "Hips": ((-6, -3, 7), (-0.012, 0, 0.030)), "Spine": (-7, 1, -2), "Chest": (-8, 2, -9), "Head": (2, 0, 0),
        "Thigh_L": (38, 2, 0), "Shin_L": (14, 0, 0), "Foot_L": (10, 0, 0),
        "Thigh_R": (-30, -2, 0), "Shin_R": (-66, 0, 0), "Foot_R": (-22, 0, 0),
        "UpperArm_L": (-30, 6, 0), "Forearm_L": (46, 3, -6),
        "UpperArm_R": (34, -6, 0), "Forearm_R": (88, -3, 8),
    }
    j_m = {
        "Hips": ((-7, 0, 0), (0, 0, -0.024)), "Spine": (-7, 0, 0), "Chest": (-8, 0, 0), "Head": (2, 0, 0),
        "Thigh_L": (10, 1, 0), "Shin_L": (-10, 0, 0), "Thigh_R": (4, -1, 0), "Shin_R": (-58, 0, 0),
        "UpperArm_L": (-2, 6, 0), "Forearm_L": (64, 2, -5), "UpperArm_R": (-2, -6, 0), "Forearm_R": (64, -2, 5),
    }
    j_b = {
        "Hips": ((-6, 3, -7), (0.012, 0, 0.030)), "Spine": (-7, -1, 2), "Chest": (-8, -2, 9), "Head": (2, 0, 0),
        "Thigh_R": (38, -2, 0), "Shin_R": (14, 0, 0), "Foot_R": (10, 0, 0),
        "Thigh_L": (-30, 2, 0), "Shin_L": (-66, 0, 0), "Foot_L": (-22, 0, 0),
        "UpperArm_R": (-30, -6, 0), "Forearm_R": (46, -3, 6),
        "UpperArm_L": (34, 6, 0), "Forearm_L": (88, 3, -8),
    }
    bake("Jog", {0: j_a, 6: j_m, 12: j_b, 18: j_m, 24: j_a})

    # Run (20f)
    r_a = {
        "Hips": ((-10, -4.5, 11), (-0.016, 0, 0.048)), "Spine": (-11, 2, -3.5), "Chest": (-12, 3.5, -14), "Neck": (3, -1, 3), "Head": (4, -1, 5),
        "Thigh_L": (56, 2, 0), "Shin_L": (18, 0, 0), "Foot_L": (14, 0, 0),
        "Thigh_R": (-44, -2, 0), "Shin_R": (-92, 0, 0), "Foot_R": (-34, 0, 0),
        "UpperArm_L": (-46, 8, 0), "Forearm_L": (48, 4, -8), "Hand_L": (44, 2, -8),
        "UpperArm_R": (50, -8, 0), "Forearm_R": (110, -4, 12), "Hand_R": (106, -2, 12),
    }
    r_ll = {
        "Hips": ((-11.5, -5.5, 5), (-0.022, 0, -0.036)), "Spine": (-12, 2.5, -2), "Chest": (-13, 3, -7), "Neck": (4, -1, 1), "Head": (5, -1, 2),
        "Thigh_L": (26, 2, 0), "Shin_L": (-20, 0, 0), "Foot_L": (-2, 0, 0),
        "Thigh_R": (-16, -2, 0), "Shin_R": (-96, 0, 0), "Foot_R": (-24, 0, 0),
        "UpperArm_L": (-26, 7, 0), "Forearm_L": (64, 3, -7), "Hand_L": (60, 2, -7),
        "UpperArm_R": (26, -7, 0), "Forearm_R": (96, -3, 9), "Hand_R": (92, -2, 9),
    }
    r_m = {
        "Hips": ((-10, 0, 0), (0.0, 0, -0.010)), "Spine": (-10, 0, 0), "Chest": (-11, 0, 0), "Neck": (3, 0, 0), "Head": (4, 0, 0),
        "Thigh_L": (4, 1, 0), "Shin_L": (-14, 0, 0), "Foot_L": (-4, 0, 0),
        "Thigh_R": (20, -1, 0), "Shin_R": (-78, 0, 0), "Foot_R": (-16, 0, 0),
        "UpperArm_L": (-4, 7, 0), "Forearm_L": (78, 3, -6), "Hand_L": (74, 2, -6),
        "UpperArm_R": (-4, -7, 0), "Forearm_R": (78, -3, 6), "Hand_R": (74, -2, 6),
    }
    r_b = {
        "Hips": ((-10, 4.5, -11), (0.016, 0, 0.048)), "Spine": (-11, -2, 3.5), "Chest": (-12, -3.5, 14), "Neck": (3, 1, -3), "Head": (4, 1, -5),
        "Thigh_R": (56, -2, 0), "Shin_R": (18, 0, 0), "Foot_R": (14, 0, 0),
        "Thigh_L": (-44, 2, 0), "Shin_L": (-92, 0, 0), "Foot_L": (-34, 0, 0),
        "UpperArm_R": (-46, -8, 0), "Forearm_R": (48, -4, 8), "Hand_R": (44, -2, 8),
        "UpperArm_L": (50, 8, 0), "Forearm_L": (110, 4, -12), "Hand_L": (106, 2, -12),
    }
    r_lr = {
        "Hips": ((-11.5, 5.5, -5), (0.022, 0, -0.036)), "Spine": (-12, -2.5, 2), "Chest": (-13, -3, 7), "Neck": (4, 1, -1), "Head": (5, 1, -2),
        "Thigh_R": (26, -2, 0), "Shin_R": (-20, 0, 0), "Foot_R": (-2, 0, 0),
        "Thigh_L": (-16, 2, 0), "Shin_L": (-96, 0, 0), "Foot_L": (-24, 0, 0),
        "UpperArm_R": (-26, -7, 0), "Forearm_R": (64, -3, 7), "Hand_R": (60, -2, 7),
        "UpperArm_L": (26, 7, 0), "Forearm_L": (96, 3, -9), "Hand_L": (92, 2, -9),
    }
    bake("Run", {0: r_a, 3: r_ll, 6: r_m, 10: r_b, 13: r_lr, 16: r_m, 20: r_a})

    # Sprint (16f, strong forward lean, explosive drive)
    sp_a = {
        "Hips": ((-17, -5.5, 15), (-0.020, 0, 0.060)), "Spine": (-18, 2.5, -5), "Chest": (-20, 4.5, -18), "Neck": (6, -1.5, 4), "Head": (7, -1, 7),
        "Thigh_L": (72, 2, 0), "Shin_L": (14, 0, 0), "Foot_L": (16, 0, 0),
        "Thigh_R": (-54, -2, 0), "Shin_R": (-108, 0, 0), "Foot_R": (-40, 0, 0),
        "UpperArm_L": (-60, 10, 0), "Forearm_L": (38, 5, -12), "Hand_L": (34, 2, -10),
        "UpperArm_R": (66, -10, 0), "Forearm_R": (128, -5, 16), "Hand_R": (124, -2, 16),
    }
    sp_ll = _merge(sp_a, Hips=((-18, -6.5, 7), (-0.024, 0, -0.040)), Thigh_L=(32, 2, 0), Shin_L=(-26, 0, 0), Thigh_R=(-18, -2, 0), Shin_R=(-112, 0, 0),
                   UpperArm_L=(-30, 9, 0), Forearm_L=(70, 4, -9), UpperArm_R=(32, -9, 0), Forearm_R=(108, -4, 12))
    sp_b = {
        "Hips": ((-17, 5.5, -15), (0.020, 0, 0.060)), "Spine": (-18, -2.5, 5), "Chest": (-20, -4.5, 18), "Neck": (6, 1.5, -4), "Head": (7, 1, -7),
        "Thigh_R": (72, -2, 0), "Shin_R": (14, 0, 0), "Foot_R": (16, 0, 0),
        "Thigh_L": (-54, 2, 0), "Shin_L": (-108, 0, 0), "Foot_L": (-40, 0, 0),
        "UpperArm_R": (-60, -10, 0), "Forearm_R": (38, -5, 12), "Hand_R": (34, -2, 10),
        "UpperArm_L": (66, 10, 0), "Forearm_L": (128, 5, -16), "Hand_L": (124, 2, -16),
    }
    sp_lr = _merge(sp_b, Hips=((-18, 6.5, -7), (0.024, 0, -0.040)), Thigh_R=(32, -2, 0), Shin_R=(-26, 0, 0), Thigh_L=(-18, 2, 0), Shin_L=(-112, 0, 0),
                   UpperArm_R=(-30, -9, 0), Forearm_R=(70, -4, 9), UpperArm_L=(32, 9, 0), Forearm_L=(108, 4, -12))
    bake("Sprint", {0: sp_a, 3: sp_ll, 8: sp_b, 11: sp_lr, 16: sp_a})

    # Sprint_Stop_Skid (20f)
    bake("Sprint_Stop_Skid", {
        0: sp_a,
        7: {"Hips": ((14, 4, -16), (0, -0.04, -0.14)), "Spine": (12, 3, -12), "Chest": (10, 2, -8), "Head": (-4, 0, 6),
            "Thigh_L": (46, 8, 8), "Shin_L": (26, 0, 0), "Foot_L": (22, 0, 0),
            "Thigh_R": (-12, -8, -8), "Shin_R": (-42, 0, 0), "Foot_R": (-8, 0, 0),
            "UpperArm_L": (24, 44, -12), "Forearm_L": (46, 36, -10), "UpperArm_R": (-18, -42, 12), "Forearm_R": (18, -32, 10)},
        14: {"Hips": ((6, 2, -6), (0, -0.02, -0.06)), "Spine": (4, 1, -4), "Chest": (2, 0, -2),
             "Thigh_L": (22, 4, 4), "Shin_L": (-8, 0, 0), "Thigh_R": (-6, -4, -4), "Shin_R": (-16, 0, 0),
             "UpperArm_L": (12, 24, 0), "Forearm_L": (28, 14, 0), "UpperArm_R": (4, -22, 0), "Forearm_R": (22, -12, 0)},
        20: idle_0,
    })

    # Turn_180_Pivot (20f)
    bake("Turn_180_Pivot", {
        0: idle_0,
        6: {"Hips": ((-4, -3, -38), (0.01, 0, -0.04)), "Spine": (-4, -2, -52), "Chest": (-4, 0, -68), "Head": (0, 0, -86),
            "Thigh_R": (24, -8, -36), "Shin_R": (-34, 0, -32), "Thigh_L": (-10, 4, -16), "Shin_L": (-18, 0, -16),
            "UpperArm_R": (-16, -20, -52), "Forearm_R": (36, -12, -52), "UpperArm_L": (26, 16, -58), "Forearm_L": (64, 8, -58)},
        14: {"Hips": ((-2, 2, -18), (0, 0, -0.02)), "Chest": (-2, 0, -18), "Head": (0, 0, -12),
             "Thigh_L": (16, 4, -12), "Shin_L": (-22, 0, -10), "Thigh_R": (4, -4, -8), "Shin_R": (-8, 0, -6),
             "UpperArm_L": (10, 12, -14), "Forearm_L": (28, 6, -14), "UpperArm_R": (6, -12, -14), "Forearm_R": (24, -6, -14)},
        20: idle_0,
    })

    # Strafe_L / Strafe_R (28f)
    sl_1 = {
        "Hips": ((-3, -6, 6), (-0.030, 0, -0.020)), "Spine": (-4, 3, -4), "Chest": (-5, 4, -8), "Head": (1, -2, 4),
        "Thigh_L": (12, 24, 10), "Shin_L": (-14, 0, 0), "Foot_L": (4, 12, 6),
        "Thigh_R": (4, -8, -4), "Shin_R": (-22, 0, 0), "Foot_R": (-8, -6, -4),
        "UpperArm_L": (14, 12, -4), "Forearm_L": (34, 4, -8), "UpperArm_R": (8, -10, 4), "Forearm_R": (32, -4, 8),
    }
    sl_2 = {
        "Hips": ((-2, -2, 2), (0.0, 0, 0.018)), "Spine": (-3, 1, -2), "Chest": (-4, 2, -4), "Head": (0, 0, 2),
        "Thigh_L": (8, 4, 2), "Shin_L": (-12, 0, 0), "Foot_L": (0, 0, 0),
        "Thigh_R": (14, 8, 6), "Shin_R": (-32, 0, 0), "Foot_R": (-6, 4, 0),
        "UpperArm_L": (10, 10, -4), "Forearm_L": (30, 3, -6), "UpperArm_R": (12, -10, 4), "Forearm_R": (34, -3, 6),
    }
    sl_3 = {
        "Hips": ((-3, 3, -3), (0.016, 0, -0.016)), "Spine": (-4, -1, 2), "Chest": (-5, -1, 4), "Head": (1, 1, -2),
        "Thigh_L": (6, -6, -4), "Shin_L": (-20, 0, 0), "Foot_L": (-6, -4, 0),
        "Thigh_R": (10, 14, 10), "Shin_R": (-16, 0, 0), "Foot_R": (2, 6, 4),
        "UpperArm_L": (12, 10, -4), "Forearm_L": (32, 3, -6), "UpperArm_R": (10, -10, 4), "Forearm_R": (30, -3, 6),
    }
    bake("Strafe_L", {0: sl_1, 7: sl_2, 14: sl_3, 21: sl_2, 28: sl_1})

    sr_1 = {
        "Hips": ((-3, 6, -6), (0.030, 0, -0.020)), "Spine": (-4, -3, 4), "Chest": (-5, -4, 8), "Head": (1, 2, -4),
        "Thigh_R": (12, -24, -10), "Shin_R": (-14, 0, 0), "Foot_R": (4, -12, -6),
        "Thigh_L": (4, 8, 4), "Shin_L": (-22, 0, 0), "Foot_L": (-8, 6, 4),
        "UpperArm_R": (14, -12, 4), "Forearm_R": (34, -4, 8), "UpperArm_L": (8, 10, -4), "Forearm_L": (32, 4, -8),
    }
    sr_2 = {
        "Hips": ((-2, 2, -2), (0.0, 0, 0.018)), "Spine": (-3, -1, 2), "Chest": (-4, -2, 4), "Head": (0, 0, -2),
        "Thigh_R": (8, -4, -2), "Shin_R": (-12, 0, 0), "Foot_R": (0, 0, 0),
        "Thigh_L": (14, -8, -6), "Shin_L": (-32, 0, 0), "Foot_L": (-6, -4, 0),
        "UpperArm_R": (10, -10, 4), "Forearm_R": (30, -3, 6), "UpperArm_L": (12, 10, -4), "Forearm_L": (34, 3, -6),
    }
    sr_3 = {
        "Hips": ((-3, -3, 3), (-0.016, 0, -0.016)), "Spine": (-4, 1, -2), "Chest": (-5, 1, -4), "Head": (1, -1, 2),
        "Thigh_R": (6, 6, 4), "Shin_R": (-20, 0, 0), "Foot_R": (-6, 4, 0),
        "Thigh_L": (10, -14, -10), "Shin_L": (-16, 0, 0), "Foot_L": (2, -6, -4),
        "UpperArm_R": (12, -10, 4), "Forearm_R": (32, -3, 6), "UpperArm_L": (10, 10, -4), "Forearm_L": (30, 3, -6),
    }
    bake("Strafe_R", {0: sr_1, 7: sr_2, 14: sr_3, 21: sr_2, 28: sr_1})

    # Run_Bwd / Run_Strafe_L / Run_Strafe_R (20f)
    rb_l = _merge(wb_l, Hips=((5, -4, -8), (-0.016, 0, -0.024)), Thigh_L=(-34, 3, 0), Shin_L=(-54, 0, 0), Thigh_R=(26, -3, 0), Shin_R=(-12, 0, 0))
    rb_r = _merge(wb_r, Hips=((5, 4, 8), (0.016, 0, -0.024)), Thigh_R=(-34, -3, 0), Shin_R=(-54, 0, 0), Thigh_L=(26, 3, 0), Shin_L=(-12, 0, 0))
    bake("Run_Bwd", {0: rb_l, 5: wb_m, 10: rb_r, 15: wb_m, 20: rb_l})
    bake("Run_Strafe_L", {0: sl_1, 5: sl_2, 10: sl_3, 15: sl_2, 20: sl_1})
    bake("Run_Strafe_R", {0: sr_1, 5: sr_2, 10: sr_3, 15: sr_2, 20: sr_1})

    # Crouch_Idle (45f) & Crouch_Walk (32f)
    cr_a = {
        "Hips": ((-12, 0, -4), (0, -0.02, -0.32)), "Spine": (-16, 0, -2), "Chest": (-22, 0, 0), "Head": (-2, 0, 2),
        "Thigh_L": (64, 6, 4), "Shin_L": (-64, 0, 0), "Foot_L": (2, 0, 4),
        "Thigh_R": (50, -6, -4), "Shin_R": (-76, 0, 0), "Foot_R": (-14, 0, -4),
        "UpperArm_L": (26, 14, -8), "Forearm_L": (72, 6, -16),
        "UpperArm_R": (32, -14, 8), "Forearm_R": (78, -6, 16),
    }
    cr_b = _merge(cr_a, Hips=((-12, 0, -4), (0, -0.02, -0.335)), Chest=(-20, 0, 2), UpperArm_L=(28, 14, -8), UpperArm_R=(34, -14, 8))
    bake("Crouch_Idle", {0: cr_a, 22: cr_b, 45: cr_a})

    cw_l = _merge(cr_a, Hips=((-14, -3, 4), (-0.012, 0, -0.33)), Thigh_L=(76, 6, 4), Shin_L=(-52, 0, 0), Thigh_R=(34, -6, -4), Shin_R=(-84, 0, 0),
                  UpperArm_L=(14, 14, -6), UpperArm_R=(44, -14, 10))
    cw_r = _merge(cr_a, Hips=((-14, 3, -4), (0.012, 0, -0.33)), Thigh_R=(76, -6, -4), Shin_R=(-52, 0, 0), Thigh_L=(34, 6, 4), Shin_L=(-84, 0, 0),
                  UpperArm_R=(14, -14, 6), UpperArm_L=(44, 14, -10))
    bake("Crouch_Walk", {0: cw_l, 8: cr_a, 16: cw_r, 24: cr_a, 32: cw_l})

    # Jump (18f) / Fall_Loop (30f) / Land_Soft (14f) / Land_Heavy (24f)
    bake("Jump", {
        0: {"Hips": ((-6, 0, 0), (0, -0.02, -0.14)), "Spine": (-12, 0, 0), "Chest": (-16, 0, 0), "Head": (4, 0, 0),
            "Thigh_L": (34, 3, 0), "Shin_L": (-28, 0, 0), "Thigh_R": (34, -3, 0), "Shin_R": (-28, 0, 0),
            "UpperArm_L": (-32, 12, 0), "Forearm_L": (8, 0, 0), "UpperArm_R": (-32, -12, 0), "Forearm_R": (8, 0, 0)},
        6: {"Hips": ((4, 0, 0), (0, 0.02, 0.08)), "Spine": (2, 0, 0), "Chest": (0, 0, 0), "Head": (6, 0, 0),
            "Thigh_L": (48, 2, 0), "Shin_L": (-18, 0, 0), "Foot_L": (-18, 0, 0), "Thigh_R": (-14, -2, 0), "Shin_R": (-28, 0, 0), "Foot_R": (-25, 0, 0),
            "UpperArm_L": (88, 22, 0), "Forearm_L": (112, 18, 0), "UpperArm_R": (96, -20, 0), "Forearm_R": (116, -16, 0)},
        12: {"Hips": ((-4, 0, 0), (0, 0, 0.12)), "Spine": (-6, 0, 0), "Chest": (-8, 0, 0), "Head": (-2, 0, 0),
             "Thigh_L": (64, 4, 0), "Shin_L": (-36, 0, 0), "Thigh_R": (38, -4, 0), "Shin_R": (-30, 0, 0),
             "UpperArm_L": (66, 28, 0), "Forearm_L": (92, 22, 0), "UpperArm_R": (72, -26, 0), "Forearm_R": (96, -20, 0)},
        18: {"Hips": ((-2, 0, 0), (0, 0, 0.0)), "Spine": (-4, 0, 0), "Chest": (-4, 0, 0),
             "Thigh_L": (24, 3, 0), "Shin_L": (-12, 0, 0), "Thigh_R": (18, -3, 0), "Shin_R": (-12, 0, 0),
             "UpperArm_L": (28, 18, 0), "Forearm_L": (52, 12, 0), "UpperArm_R": (28, -18, 0), "Forearm_R": (52, -12, 0)},
    })

    fl_a = {
        "Hips": ((-6, 2, 4), (0, 0, 0.04)), "Spine": (-8, 2, 2), "Chest": (-10, 2, 4), "Head": (-8, 0, 0),
        "Thigh_L": (42, 8, 4), "Shin_L": (-36, 0, 0), "Foot_L": (-18, 0, 0),
        "Thigh_R": (24, -8, -4), "Shin_R": (-24, 0, 0), "Foot_R": (-16, 0, 0),
        "UpperArm_L": (118, 48, 0), "Forearm_L": (136, 36, 0), "UpperArm_R": (96, -42, 0), "Forearm_R": (118, -32, 0),
    }
    fl_b = {
        "Hips": ((-6, -2, -4), (0, 0, 0.02)), "Spine": (-8, -2, -2), "Chest": (-10, -2, -4), "Head": (-6, 0, 0),
        "Thigh_L": (26, 8, 4), "Shin_L": (-24, 0, 0), "Foot_L": (-16, 0, 0),
        "Thigh_R": (44, -8, -4), "Shin_R": (-38, 0, 0), "Foot_R": (-18, 0, 0),
        "UpperArm_L": (96, 42, 0), "Forearm_L": (118, 32, 0), "UpperArm_R": (118, -48, 0), "Forearm_R": (136, -36, 0),
    }
    bake("Fall_Loop", {0: fl_a, 15: fl_b, 30: fl_a})

    bake("Land_Soft", {
        0: {"Hips": ((-4, 0, 0), (0, 0, 0.02)), "Chest": (-6, 0, 0), "Thigh_L": (18, 4, 0), "Shin_L": (-10, 0, 0), "Thigh_R": (14, -4, 0), "Shin_R": (-10, 0, 0),
            "UpperArm_L": (24, 22, 0), "Forearm_L": (46, 14, 0), "UpperArm_R": (24, -22, 0), "Forearm_R": (46, -14, 0)},
        5: {"Hips": ((-10, 0, 0), (0, -0.02, -0.15)), "Spine": (-12, 0, 0), "Chest": (-14, 0, 0), "Head": (4, 0, 0),
            "Thigh_L": (42, 6, 0), "Shin_L": (-36, 0, 0), "Thigh_R": (38, -6, 0), "Shin_R": (-34, 0, 0),
            "UpperArm_L": (8, 24, 0), "Forearm_L": (34, 14, 0), "UpperArm_R": (8, -24, 0), "Forearm_R": (34, -14, 0)},
        14: idle_0,
    })

    bake("Land_Heavy", {
        0: {"Hips": ((-6, 0, 0), (0, 0, 0.02)), "Chest": (-10, 0, 0), "Thigh_L": (24, 5, 0), "Shin_L": (-14, 0, 0), "Thigh_R": (20, -5, 0), "Shin_R": (-14, 0, 0),
            "UpperArm_L": (32, 28, 0), "Forearm_L": (56, 18, 0), "UpperArm_R": (32, -28, 0), "Forearm_R": (56, -18, 0)},
        7: {"Hips": ((-22, 0, 0), (0, -0.04, -0.38)), "Spine": (-28, 0, 0), "Chest": (-36, 0, 0), "Head": (-8, 0, 0),
            "Thigh_L": (76, 10, 0), "Shin_L": (-70, 0, 0), "Thigh_R": (70, -10, 0), "Shin_R": (-64, 0, 0),
            "UpperArm_L": (56, 18, -10), "Forearm_L": (42, 10, -8), "Hand_L": (12, 0, 0),  # hand brace toward ground
            "UpperArm_R": (38, -24, 12), "Forearm_R": (68, -10, 14)},
        15: {"Hips": ((-10, 0, 0), (0, -0.02, -0.16)), "Spine": (-12, 0, 0), "Chest": (-16, 0, 0),
             "Thigh_L": (42, 6, 0), "Shin_L": (-36, 0, 0), "Thigh_R": (38, -6, 0), "Shin_R": (-34, 0, 0),
             "UpperArm_L": (16, 14, 0), "Forearm_L": (36, 6, 0), "UpperArm_R": (16, -14, 0), "Forearm_R": (36, -6, 0)},
        24: idle_0,
    })

    # Climb_Fence (36f) & Vault_Stone_Wall (30f)
    bake("Climb_Fence", {
        0: idle_0,
        8: {"Hips": ((-10, 0, 0), (0, 0.04, 0.14)), "Spine": (-12, 0, 0), "Chest": (-14, 0, 0), "Head": (12, 0, 0),
            "UpperArm_L": (136, 18, 0), "Forearm_L": (146, 10, -8), "UpperArm_R": (136, -18, 0), "Forearm_R": (146, -10, 8),
            "Thigh_L": (68, 8, 0), "Shin_L": (-48, 0, 0), "Thigh_R": (20, -6, 0), "Shin_R": (-24, 0, 0)},
        18: {"Hips": ((-20, 4, -8), (0, 0.10, 0.48)), "Spine": (-24, 4, -6), "Chest": (-28, 4, -4), "Head": (-8, 0, 0),
             "UpperArm_L": (42, 16, 0), "Forearm_L": (78, 8, -10), "UpperArm_R": (46, -16, 0), "Forearm_R": (82, -8, 10),
             "Thigh_L": (74, 14, 12), "Shin_L": (-74, 0, 0), "Thigh_R": (46, -12, -10), "Shin_R": (-68, 0, 0)},
        27: {"Hips": ((-12, 0, 0), (0, 0.06, 0.12)), "Spine": (-14, 0, 0), "Chest": (-16, 0, 0),
             "Thigh_L": (26, 6, 0), "Shin_L": (-22, 0, 0), "Thigh_R": (36, -6, 0), "Shin_R": (-34, 0, 0),
             "UpperArm_L": (18, 20, 0), "Forearm_L": (44, 10, 0), "UpperArm_R": (18, -20, 0), "Forearm_R": (44, -10, 0)},
        36: idle_0,
    })

    bake("Vault_Stone_Wall", {
        0: r_a,
        7: {"Hips": ((-16, 4, -10), (0, 0.06, 0.12)), "Spine": (-22, 4, -10), "Chest": (-28, 4, -12),
            "UpperArm_L": (54, 16, 0), "Forearm_L": (48, 8, 0), "Hand_L": (10, 0, 0),
            "UpperArm_R": (22, -26, 12), "Forearm_R": (58, -12, 14),
            "Thigh_L": (54, 12, 8), "Shin_L": (-56, 0, 0), "Thigh_R": (18, -14, -8), "Shin_R": (-62, 0, 0)},
        15: {"Hips": ((-24, 18, -14), (0, 0.12, 0.34)), "Spine": (-26, 14, -10), "Chest": (-28, 10, -8),
             "UpperArm_L": (36, 22, 0), "Forearm_L": (34, 14, 0),
             "UpperArm_R": (-16, -34, 16), "Forearm_R": (22, -24, 14),
             "Thigh_L": (42, 46, 12), "Shin_L": (-52, 0, 0), "Thigh_R": (28, 34, 8), "Shin_R": (-44, 0, 0)},
        23: {"Hips": ((-10, 0, 0), (0, 0.04, -0.14)), "Spine": (-14, 0, 0), "Chest": (-18, 0, 0),
             "Thigh_L": (40, 6, 0), "Shin_L": (-36, 0, 0), "Thigh_R": (26, -6, 0), "Shin_R": (-28, 0, 0),
             "UpperArm_L": (14, 24, 0), "Forearm_L": (36, 12, 0), "UpperArm_R": (14, -24, 0), "Forearm_R": (36, -12, 0)},
        30: idle_0,
    })

    # Ladder_Climb (30f cycle) & Ladder_Slide (24f)
    lc_a = {
        "Hips": ((-6, 2, 4), (-0.014, 0, 0.02)), "Spine": (-8, 1, 3), "Chest": (-10, 1, 5), "Head": (10, 0, 0),
        "UpperArm_L": (126, 14, 0), "Forearm_L": (132, 8, -10), "Hand_L": (128, 0, -6),
        "UpperArm_R": (58, -16, 4), "Forearm_R": (106, -8, 14), "Hand_R": (102, 0, 10),
        "Thigh_L": (68, 6, 4), "Shin_L": (-58, 0, 0), "Thigh_R": (14, -4, -4), "Shin_R": (-14, 0, 0),
    }
    lc_b = {
        "Hips": ((-6, -2, -4), (0.014, 0, 0.02)), "Spine": (-8, -1, -3), "Chest": (-10, -1, -5), "Head": (10, 0, 0),
        "UpperArm_R": (126, -14, 0), "Forearm_R": (132, -8, 10), "Hand_R": (128, 0, 6),
        "UpperArm_L": (58, 16, -4), "Forearm_L": (106, 8, -14), "Hand_L": (102, 0, -10),
        "Thigh_R": (68, -6, -4), "Shin_R": (-58, 0, 0), "Thigh_L": (14, 4, 4), "Shin_L": (-14, 0, 0),
    }
    bake("Ladder_Climb", {0: lc_a, 15: lc_b, 30: lc_a})

    ls_a = {
        "Hips": ((-8, 0, 0), (0, -0.02, -0.08)), "Spine": (-6, 0, 0), "Chest": (-4, 0, 0), "Head": (-8, 0, 0),
        "UpperArm_L": (76, 16, -8), "Forearm_L": (118, 6, -18),
        "UpperArm_R": (76, -16, 8), "Forearm_R": (118, -6, 18),
        "Thigh_L": (22, 16, 8), "Shin_L": (-16, 12, 0), "Thigh_R": (22, -16, -8), "Shin_R": (-16, -12, 0),
    }
    ls_b = _merge(ls_a, Hips=((-8, 0, 0), (0, -0.02, -0.10)), Chest=(-6, 0, 0))
    bake("Ladder_Slide", {0: ls_a, 12: ls_b, 24: ls_a})

    # Cover_Idle_L / R (45f) & Cover_Move_L / R (28f) & Cover_Peek_Fire_L / R (24f)
    cov_l = {
        "Hips": ((-6, 4, 12), (0, 0.02, -0.22)), "Spine": (-8, 2, 6), "Chest": (-10, 2, 10), "Head": (6, 0, -18),
        "Thigh_L": (48, 8, 8), "Shin_L": (-46, 0, 0), "Foot_L": (2, 0, 6),
        "Thigh_R": (36, -8, -8), "Shin_R": (-54, 0, 0), "Foot_R": (-10, 0, -6),
        "UpperArm_L": (26, 12, -8), "Forearm_L": (78, 6, -14), "UpperArm_R": (32, -12, 8), "Forearm_R": (84, -6, 14),
    }
    cov_l2 = _merge(cov_l, Hips=((-6, 3, 12), (0, 0.02, -0.235)), Chest=(-11, 2, 12), Head=(8, 0, -22))
    bake("Cover_Idle_L", {0: cov_l, 22: cov_l2, 45: cov_l})

    cov_r = {
        "Hips": ((-6, -4, -12), (0, 0.02, -0.22)), "Spine": (-8, -2, -6), "Chest": (-10, -2, -10), "Head": (6, 0, 18),
        "Thigh_R": (48, -8, -8), "Shin_R": (-46, 0, 0), "Foot_R": (2, 0, -6),
        "Thigh_L": (36, 8, 8), "Shin_L": (-54, 0, 0), "Foot_L": (-10, 0, 6),
        "UpperArm_L": (32, 12, -8), "Forearm_L": (84, 6, -14), "UpperArm_R": (26, -12, 8), "Forearm_R": (78, -6, 14),
    }
    cov_r2 = _merge(cov_r, Hips=((-6, -3, -12), (0, 0.02, -0.235)), Chest=(-11, -2, -12), Head=(8, 0, 22))
    bake("Cover_Idle_R", {0: cov_r, 22: cov_r2, 45: cov_r})

    cm_l1 = _merge(cov_l, Hips=((-7, 6, 14), (-0.025, 0.02, -0.23)), Thigh_L=(54, 18, 12), Shin_L=(-42, 0, 0), Thigh_R=(32, -4, -4), Shin_R=(-56, 0, 0))
    cm_l2 = _merge(cov_l, Hips=((-7, 1, 10), (0.015, 0.02, -0.20)), Thigh_L=(42, 4, 4), Shin_L=(-50, 0, 0), Thigh_R=(46, -16, -10), Shin_R=(-44, 0, 0))
    bake("Cover_Move_L", {0: cm_l1, 14: cm_l2, 28: cm_l1})

    cm_r1 = _merge(cov_r, Hips=((-7, -6, -14), (0.025, 0.02, -0.23)), Thigh_R=(54, -18, -12), Shin_R=(-42, 0, 0), Thigh_L=(32, 4, 4), Shin_L=(-56, 0, 0))
    cm_r2 = _merge(cov_r, Hips=((-7, -1, -10), (-0.015, 0.02, -0.20)), Thigh_R=(42, -4, -4), Shin_R=(-50, 0, 0), Thigh_L=(46, 16, 10), Shin_L=(-44, 0, 0))
    bake("Cover_Move_R", {0: cm_r1, 14: cm_r2, 28: cm_r1})

    peek_l_fire = {
        "Hips": ((-6, 8, -4), (-0.14, 0.06, -0.18)), "Spine": (-8, 6, 0), "Chest": (-10, 6, 6), "Head": (0, 2, 0),
        "Thigh_L": (46, 14, 10), "Shin_L": (-42, 0, 0), "Thigh_R": (28, -10, -8), "Shin_R": (-44, 0, 0),
        "UpperArm_R": (88, -6, 6), "Forearm_R": (90, 0, 6), "Hand_R": (88, 0, 0),
        "UpperArm_L": (62, 10, -24), "Forearm_L": (88, 0, -34), "Hand_L": (88, 0, -22),
    }
    bake("Cover_Peek_Fire_L", {0: cov_l, 8: peek_l_fire, 15: peek_l_fire, 24: cov_l})

    peek_r_fire = {
        "Hips": ((-6, -8, 4), (0.14, 0.06, -0.18)), "Spine": (-8, -6, 0), "Chest": (-10, -6, -6), "Head": (0, -2, 0),
        "Thigh_R": (46, -14, -10), "Shin_R": (-42, 0, 0), "Thigh_L": (28, 10, 8), "Shin_L": (-44, 0, 0),
        "UpperArm_R": (88, -6, 6), "Forearm_R": (90, 0, 6), "Hand_R": (88, 0, 0),
        "UpperArm_L": (62, 10, -24), "Forearm_L": (88, 0, -34), "Hand_L": (88, 0, -22),
    }
    bake("Cover_Peek_Fire_R", {0: cov_r, 8: peek_r_fire, 15: peek_r_fire, 24: cov_r})

    # ==================================================================
    # 2. MELEE, DAMAGE & STATES (11 clips)
    # ==================================================================

    # Punch_Combo_1 (18f, left jab)
    bake("Punch_Combo_1", {
        0: cb_a,
        5: {"Hips": ((-6, 0, -24), (0, 0.04, -0.05)), "Spine": (-8, 0, -26), "Chest": (-10, 0, -32), "Head": (-2, 0, 8),
            "Thigh_L": (26, 6, 8), "Shin_L": (-18, 0, 0), "Thigh_R": (-18, -6, -10), "Shin_R": (-26, 0, 0),
            "UpperArm_L": (92, -4, -16), "Forearm_L": (94, 0, -18), "Hand_L": (92, 0, -16),
            "UpperArm_R": (36, -16, 12), "Forearm_R": (130, -8, 24), "Hand_R": (132, 0, 20)},
        10: {"Hips": ((-6, 0, -18), (0, 0.02, -0.05)), "Chest": (-10, 0, -16), "UpperArm_L": (64, 10, -14), "Forearm_L": (110, 4, -20),
             "UpperArm_R": (38, -16, 12), "Forearm_R": (126, -8, 24)},
        18: cb_a,
    })

    # Punch_Combo_2 (20f, right cross with torso rotation)
    bake("Punch_Combo_2", {
        0: cb_a,
        5: {"Hips": ((-6, 2, -26), (0, -0.02, -0.06)), "Spine": (-6, 2, -24), "Chest": (-4, 2, -26),
            "UpperArm_R": (18, -22, 6), "Forearm_R": (116, -10, 18), "UpperArm_L": (48, 14, -10), "Forearm_L": (120, 6, -22)},
        10: {"Hips": ((-8, -4, 26), (0, 0.08, -0.05)), "Spine": (-10, -4, 30), "Chest": (-12, -4, 38), "Head": (-2, 0, -10),
             "Thigh_L": (28, 6, 6), "Shin_L": (-20, 0, 0), "Thigh_R": (-22, -6, 14), "Shin_R": (-28, 0, 10),
             "UpperArm_R": (94, 4, 20), "Forearm_R": (96, 0, 22), "Hand_R": (94, 0, 20),
             "UpperArm_L": (26, 20, 6), "Forearm_L": (118, 8, -14)},
        20: cb_a,
    })

    # Punch_Combo_3 (24f, heavy hook / elbow smash)
    bake("Punch_Combo_3", {
        0: cb_a,
        7: {"Hips": ((-4, 5, -36), (0, -0.04, -0.07)), "Spine": (2, 5, -38), "Chest": (6, 5, -46), "Head": (0, 0, 12),
            "Thigh_L": (24, 6, 4), "Shin_L": (-20, 0, 0), "Thigh_R": (-16, -6, -14), "Shin_R": (-30, 0, 0),
            "UpperArm_R": (-18, -44, -36), "Forearm_R": (72, -20, -24), "UpperArm_L": (48, 22, -10), "Forearm_L": (116, 8, -20)},
        13: {"Hips": ((-10, -6, 36), (0, 0.10, -0.06)), "Spine": (-14, -6, 42), "Chest": (-18, -6, 52), "Head": (-2, 0, -14),
             "Thigh_L": (30, 8, 12), "Shin_L": (-22, 0, 0), "Thigh_R": (-24, -8, 18), "Shin_R": (-32, 0, 14),
             "UpperArm_R": (92, -16, 48), "Forearm_R": (96, 0, 74), "Hand_R": (92, 0, 74),
             "UpperArm_L": (-16, 22, 16), "Forearm_L": (72, 4, 8)},
        24: cb_a,
    })

    # Melee_Swing (24f, bat / crowbar wide swing)
    bake("Melee_Swing", {
        0: {"Hips": ((0, 0, -6), (0, 0, -0.02)), "Chest": (-4, 0, -8), "UpperArm_R": (22, -14, 0), "Forearm_R": (64, 0, 0), "UpperArm_L": (32, 14, -8), "Forearm_L": (78, 0, -16)},
        7: {"Hips": ((-2, 4, -26), (0, -0.03, -0.04)), "Spine": (2, 4, -30), "Chest": (6, 4, -40), "Head": (0, 0, 12),
            "UpperArm_R": (-24, -38, -28), "Forearm_R": (54, -10, -20), "UpperArm_L": (42, 22, -10), "Forearm_L": (86, 6, -18)},
        13: {"Hips": ((-6, -4, 28), (0, 0.06, -0.03)), "Spine": (-10, -4, 32), "Chest": (-14, -4, 42), "Head": (-2, 0, -10),
             "UpperArm_R": (94, -18, 38), "Forearm_R": (98, 0, 48), "Hand_R": (94, 0, 48),
             "UpperArm_L": (-14, 18, 12), "Forearm_L": (58, 0, 6)},
        24: {"Hips": ((0, 0, 0), (0, 0, 0)), "Chest": (-3, 0, 0), "UpperArm_R": (14, -8, 0), "Forearm_R": (32, 0, 0), "UpperArm_L": (12, 8, 0), "Forearm_L": (28, 0, 0)},
    })

    # Takedown_Stealth_Rear (42f, sneak -> grab shoulder/neck -> twist slam down -> stand)
    bake("Takedown_Stealth_Rear", {
        0: cr_a,
        10: {"Hips": ((-10, 0, -6), (0, 0.06, -0.14)), "Spine": (-14, 0, -8), "Chest": (-16, 0, -10),
             "Thigh_L": (38, 6, 4), "Shin_L": (-36, 0, 0), "Thigh_R": (22, -6, -4), "Shin_R": (-32, 0, 0),
             "UpperArm_L": (78, 10, -14), "Forearm_L": (92, 4, -28), "Hand_L": (86, 0, -22),
             "UpperArm_R": (84, -10, 12), "Forearm_R": (106, -4, 28), "Hand_R": (100, 0, 22)},
        20: {"Hips": ((-6, 4, 24), (0, 0.04, -0.10)), "Spine": (-8, 4, 28), "Chest": (-10, 4, 34), "Head": (-4, 0, -8),
             "Thigh_L": (28, 8, 10), "Shin_L": (-28, 0, 0), "Thigh_R": (16, -8, 12), "Shin_R": (-26, 0, 0),
             "UpperArm_L": (72, 18, 12), "Forearm_L": (118, 8, 22), "UpperArm_R": (78, -14, 26), "Forearm_R": (112, -8, 34)},
        30: {"Hips": ((-18, -6, -30), (0, 0.08, -0.30)), "Spine": (-26, -6, -34), "Chest": (-32, -6, -38), "Head": (-14, 0, 10),
             "Thigh_L": (64, 10, 4), "Shin_L": (-64, 0, 0), "Thigh_R": (46, -10, -10), "Shin_R": (-70, 0, 0),
             "UpperArm_L": (42, 22, -16), "Forearm_L": (62, 10, -18), "UpperArm_R": (36, -20, -18), "Forearm_R": (54, -10, -12)},
        42: idle_0,
    })

    # Block_Guard (30f)
    bg_a = {
        "Hips": ((-8, 0, -12), (0, -0.02, -0.07)), "Spine": (-12, 0, -8), "Chest": (-16, 0, -6), "Head": (-10, 0, 4),
        "Thigh_L": (26, 6, 6), "Shin_L": (-22, 0, 0), "Thigh_R": (-14, -6, -8), "Shin_R": (-28, 0, 0),
        "UpperArm_L": (66, 8, -22), "Forearm_L": (144, 0, -32), "Hand_L": (146, 0, -24),
        "UpperArm_R": (66, -8, 22), "Forearm_R": (144, 0, 32), "Hand_R": (146, 0, 24),
    }
    bg_b = _merge(bg_a, Chest=(-18, 0, -4), UpperArm_L=(70, 8, -22), UpperArm_R=(70, -8, 22))
    bake("Block_Guard", {0: bg_a, 15: bg_b, 30: bg_a})

    # Hit_React (16f)
    bake("Hit_React", {
        0: idle_0,
        5: {"Hips": ((8, -2, -4), (0, -0.07, -0.02)), "Spine": (14, -2, -6), "Chest": (22, -3, -10), "Neck": (26, 0, 6), "Head": (30, 4, 10),
            "Thigh_L": (12, 4, 0), "Shin_L": (-14, 0, 0), "Thigh_R": (-8, -4, 0), "Shin_R": (-12, 0, 0),
            "UpperArm_L": (34, 28, 0), "Forearm_L": (64, 14, 0), "UpperArm_R": (32, -28, 0), "Forearm_R": (60, -14, 0)},
        11: {"Hips": ((3, 0, -1), (0, -0.02, -0.01)), "Spine": (4, 0, -2), "Chest": (6, 0, -3), "Head": (8, 0, 2),
             "UpperArm_L": (14, 12, 0), "Forearm_L": (32, 4, 0), "UpperArm_R": (14, -12, 0), "Forearm_R": (32, -4, 0)},
        16: idle_0,
    })

    # Death (40f: lose balance -> drop to knee -> collapse flat to Z=0)
    bake("Death", {
        0: idle_0,
        12: {"Hips": ((-18, 3, -6), (0, 0.04, -0.26)), "Spine": (-22, 4, -4), "Chest": (-26, 4, 8), "Head": (-14, 6, 12),
             "Thigh_L": (48, 6, 0), "Shin_L": (-74, 0, 0), "Thigh_R": (12, -6, 0), "Shin_R": (-84, 0, 0),
             "UpperArm_L": (38, 28, 0), "Forearm_L": (68, 12, 0), "UpperArm_R": (28, -32, 0), "Forearm_R": (58, -14, 0)},
        26: {"Hips": ((-62, 6, -4), (0, 0.16, -0.58)), "Spine": (-66, 5, 0), "Chest": (-68, 4, 6), "Head": (-58, 8, 14),
             "Thigh_L": (-42, 8, 0), "Shin_L": (-74, 0, 0), "Thigh_R": (-48, -10, 0), "Shin_R": (-78, 0, 0),
             "UpperArm_L": (-36, 40, 0), "Forearm_L": (-16, 44, 0), "UpperArm_R": (-42, -38, 0), "Forearm_R": (-22, -40, 0)},
        40: {"Hips": ((-86, 4, 0), (0, 0.25, -0.78)), "Spine": (-85, 3, 0), "Chest": (-86, 2, 6), "Head": (-76, 6, 16),
             "Thigh_L": (-82, 9, 0), "Shin_L": (-88, 0, 0), "Thigh_R": (-85, -11, 0), "Shin_R": (-88, 0, 0),
             "UpperArm_L": (-62, 44, 0), "Forearm_L": (-42, 46, 0), "UpperArm_R": (-66, -40, 0), "Forearm_R": (-46, -42, 0)},
    })

    # Injured_Walk (36f, limping with right hand clutching side/ribs)
    inj_0 = {
        "Hips": ((-6, 6, 6), (0.024, 0, -0.04)), "Spine": (-8, 6, -4), "Chest": (-10, 8, -8), "Head": (-4, 2, 4),
        "Thigh_L": (26, 4, 0), "Shin_L": (-16, 0, 0), "Thigh_R": (-10, -4, 0), "Shin_R": (-26, 0, 0),
        "UpperArm_R": (18, -16, 10), "Forearm_R": (82, -10, 32), "Hand_R": (86, 0, 28),
        "UpperArm_L": (-14, 14, 0), "Forearm_L": (22, 6, -6),
    }
    inj_1 = _merge(inj_0, Hips=((-8, -4, -4), (-0.018, 0, -0.07)), Chest=(-12, 4, -4),
                   Thigh_L=(-14, 4, 0), Shin_L=(-24, 0, 0), Thigh_R=(18, -4, 0), Shin_R=(-36, 0, 0),
                   UpperArm_L=(18, 16, 0), Forearm_L=(38, 6, -6))
    inj_2 = _merge(inj_0, Hips=((-6, 2, 2), (0.008, 0, -0.02)), Thigh_L=(10, 4, 0), Shin_L=(-8, 0, 0), Thigh_R=(-4, -4, 0), Shin_R=(-18, 0, 0))
    bake("Injured_Walk", {0: inj_0, 10: inj_2, 18: inj_1, 28: inj_2, 36: inj_0})

    # Panic_Flee (20f, frantic hunched run with raised arms)
    pf_a = _merge(r_a, Spine=(-18, 3, -6), Chest=(-22, 4, -14), UpperArm_L=(116, 34, 0), Forearm_L=(142, 18, 0), UpperArm_R=(124, -30, 0), Forearm_R=(130, -18, 0), Head=(10, 4, -14))
    pf_b = _merge(r_b, Spine=(-18, -3, 6), Chest=(-22, -4, 14), UpperArm_L=(124, 30, 0), Forearm_L=(130, 18, 0), UpperArm_R=(116, -34, 0), Forearm_R=(142, -18, 0), Head=(10, -4, 14))
    bake("Panic_Flee", {0: pf_a, 10: pf_b, 20: pf_a})

    # Hands_Up (45f)
    hu_a = {
        "Hips": ((0, 1, 2), (0.008, 0, 0)), "Chest": (4, 1, 2), "Head": (2, 0, -4),
        "UpperArm_L": (146, 22, 0), "Forearm_L": (166, 8, 0), "Hand_L": (170, 0, 0),
        "UpperArm_R": (144, -22, 0), "Forearm_R": (164, -8, 0), "Hand_R": (170, 0, 0),
    }
    hu_b = {
        "Hips": ((0, -1, -2), (-0.008, 0, 0)), "Chest": (6, -1, -3), "Head": (0, 0, 6),
        "UpperArm_L": (152, 20, 0), "Forearm_L": (168, 6, 0), "Hand_L": (172, 0, 0),
        "UpperArm_R": (140, -24, 0), "Forearm_R": (160, -10, 0), "Hand_R": (168, 0, 0),
    }
    bake("Hands_Up", {0: hu_a, 22: hu_b, 45: hu_a})

    # ==================================================================
    # 3. FULL WEAPON LINEUP: PISTOL, SHOTGUN, RIFLE (27 clips)
    #    (Careful clearance: elbows stay outside torso, hands forward of Y=+0.26m)
    # ==================================================================

    # --- A) PISTOL (PM) - 9 clips ---
    p_idle_0 = {
        "Hips": ((-2, 1, -6), (0, 0, -0.02)), "Spine": (-3, 0, 2), "Chest": (-4, 0, 6), "Head": (0, 0, -2),
        "Thigh_L": (10, 4, 4), "Shin_L": (-6, 0, 0), "Thigh_R": (-8, -4, -4), "Shin_R": (-14, 0, 0),
        "UpperArm_R": (36, -12, 8), "Forearm_R": (66, -4, 14), "Hand_R": (62, 0, 10),
        "UpperArm_L": (24, 12, -10), "Forearm_L": (58, 4, -20), "Hand_L": (54, 0, -16),
    }
    p_idle_1 = _merge(p_idle_0, Chest=(-2, 0, 6), UpperArm_R=(38, -12, 8), Forearm_R=(68, -4, 14))
    bake("Pistol_Idle", {0: p_idle_0, 22: p_idle_1, 45: p_idle_0})

    p_aim_0 = {
        "Hips": ((-2, 0, -6), (0, 0, -0.02)), "Spine": (-3, 0, 4), "Chest": (-4, 0, 10), "Head": (0, 0, 0),
        "Thigh_L": (12, 4, 4), "Shin_L": (-6, 0, 0), "Thigh_R": (-10, -4, -4), "Shin_R": (-18, 0, 0),
        "UpperArm_R": (88, -6, 6), "Forearm_R": (90, 0, 8), "Hand_R": (88, 0, 2),
        "UpperArm_L": (64, 10, -22), "Forearm_L": (88, 0, -32), "Hand_L": (88, 0, -20),
    }
    p_aim_1 = _merge(p_aim_0, Chest=(-2.5, 0, 10), UpperArm_R=(89.5, -6, 6), Forearm_R=(91.5, 0, 8))
    bake("Pistol_Aim", {0: p_aim_0, 15: p_aim_1, 30: p_aim_0})

    p_hip_draw = _merge(p_idle_0, Chest=(-4, 2, -8), Head=(0, 0, 6), UpperArm_R=(-18, -18, 6), Forearm_R=(44, -10, 18), Hand_R=(28, 0, 12), UpperArm_L=(18, 14, -6), Forearm_L=(44, 4, -10))
    p_mid_draw = _merge(p_idle_0, UpperArm_R=(58, -10, 8), Forearm_R=(88, -2, 12), Hand_R=(80, 0, 6), UpperArm_L=(44, 10, -18), Forearm_L=(76, 2, -24))
    bake("Equip_Pistol", {0: idle_0, 5: p_hip_draw, 10: p_mid_draw, 14: p_idle_0})
    bake("Holster_Pistol", {0: p_idle_0, 5: p_mid_draw, 10: p_hip_draw, 14: idle_0})

    # Pistol_Cock_Check (28f: pull slide back with left hand to inspect chamber)
    p_cock_1 = _merge(p_idle_0, Chest=(-6, 0, 8), Head=(-8, 0, 2), UpperArm_R=(74, -8, 14), Forearm_R=(92, -4, 24), Hand_R=(88, 0, 18),
                      UpperArm_L=(62, 12, -20), Forearm_L=(102, 4, -30), Hand_L=(98, 0, -20))
    p_cock_2 = _merge(p_cock_1, UpperArm_L=(52, 14, -18), Forearm_L=(114, 4, -26), Hand_L=(108, 0, -16))
    bake("Pistol_Cock_Check", {0: p_idle_0, 8: p_cock_1, 16: p_cock_2, 22: p_cock_1, 28: p_idle_0})

    # Pistol_Walk (32f) & Pistol_Run (22f)
    pw_cl = _merge(w_cl, Spine=(-3, 1, 2), Chest=(-4, 1, 6), UpperArm_R=p_idle_0["UpperArm_R"], Forearm_R=p_idle_0["Forearm_R"], Hand_R=p_idle_0["Hand_R"],
                   UpperArm_L=p_idle_0["UpperArm_L"], Forearm_L=p_idle_0["Forearm_L"], Hand_L=p_idle_0["Hand_L"])
    pw_pl = _merge(w_pl, Spine=(-2, 0.5, 2), Chest=(-3, 0.5, 6), UpperArm_R=(38, -12, 8), Forearm_R=(68, -4, 14), Hand_R=(64, 0, 10),
                   UpperArm_L=(26, 12, -10), Forearm_L=(60, 4, -20), Hand_L=(56, 0, -16))
    pw_cr = _merge(w_cr, Spine=(-3, -1, 2), Chest=(-4, -1, 6), UpperArm_R=p_idle_0["UpperArm_R"], Forearm_R=p_idle_0["Forearm_R"], Hand_R=p_idle_0["Hand_R"],
                   UpperArm_L=p_idle_0["UpperArm_L"], Forearm_L=p_idle_0["Forearm_L"], Hand_L=p_idle_0["Hand_L"])
    bake("Pistol_Walk", {0: pw_cl, 8: pw_pl, 16: pw_cr, 24: pw_pl, 32: pw_cl})

    pr_a = _merge(r_a, Spine=(-10, 1, 2), Chest=(-12, 1, 6), UpperArm_R=(58, -12, 10), Forearm_R=(82, -4, 18), Hand_R=(78, 0, 12),
                  UpperArm_L=(44, 14, -14), Forearm_L=(76, 4, -24), Hand_L=(72, 0, -18))
    pr_b = _merge(r_b, Spine=(-10, -1, 2), Chest=(-12, -1, 6), UpperArm_R=(62, -12, 10), Forearm_R=(86, -4, 18), Hand_R=(82, 0, 12),
                  UpperArm_L=(48, 14, -14), Forearm_L=(80, 4, -24), Hand_L=(76, 0, -18))
    bake("Pistol_Run", {0: pr_a, 11: pr_b, 22: pr_a})

    # Pistol_Shoot (12f)
    p_kick = _merge(p_aim_0, Chest=(4, 0, 10), Head=(3, 0, 0), UpperArm_R=(106, -6, 6), Forearm_R=(112, 0, 8), Hand_R=(116, 0, 2),
                    UpperArm_L=(78, 10, -22), Forearm_L=(104, 0, -32), Hand_L=(108, 0, -20))
    p_rec = _merge(p_aim_0, Chest=(-5, 0, 10), UpperArm_R=(86, -6, 6), Forearm_R=(88, 0, 8))
    bake("Pistol_Shoot", {0: p_aim_0, 3: p_kick, 7: p_rec, 12: p_aim_0})

    # Pistol_Reload (48f: tilt pistol -> left drops mag -> reach left pouch -> insert mag -> release slide)
    pr_tilt = _merge(p_aim_0, Chest=(-8, 2, 10), Head=(-12, 0, 4), UpperArm_R=(74, -8, 16), Forearm_R=(96, -12, 26), Hand_R=(92, -18, 24),
                     UpperArm_L=(48, 14, -14), Forearm_L=(82, 4, -24))
    pr_pouch = _merge(pr_tilt, Chest=(-10, 4, 8), Head=(-16, 0, 6), UpperArm_L=(-12, 16, -4), Forearm_L=(48, 8, -14), Hand_L=(36, 0, -10))
    pr_insert = _merge(pr_tilt, Chest=(-6, 0, 10), Head=(-10, 0, 2), UpperArm_L=(62, 12, -20), Forearm_L=(96, 0, -28), Hand_L=(92, 0, -20))
    pr_slide = _merge(p_aim_0, Chest=(-4, -2, 12), Head=(-4, 0, 0), UpperArm_L=(56, 12, -18), Forearm_L=(108, 2, -26), Hand_L=(102, 0, -18))
    bake("Pistol_Reload", {0: p_aim_0, 9: pr_tilt, 20: pr_pouch, 31: pr_insert, 39: pr_slide, 48: p_aim_0})

    # --- B) SHOTGUN / SAWED-OFF - 9 clips ---
    sg_idle_0 = {
        "Hips": ((-3, 0, -10), (0, 0, -0.025)), "Spine": (-4, 0, 8), "Chest": (-6, 0, 16), "Head": (-2, -2, 0),
        "Thigh_L": (14, 6, 6), "Shin_L": (-6, 0, 0), "Thigh_R": (-12, -6, -6), "Shin_R": (-18, 0, 0),
        "UpperArm_R": (40, -16, 10), "Forearm_R": (78, -2, 20), "Hand_R": (72, 0, 12),
        "UpperArm_L": (46, 12, -20), "Forearm_L": (72, 0, -30), "Hand_L": (68, 0, -20),
    }
    sg_idle_1 = _merge(sg_idle_0, Chest=(-4.5, 0, 16), UpperArm_R=(42, -16, 10))
    bake("Shotgun_Idle", {0: sg_idle_0, 22: sg_idle_1, 45: sg_idle_0})

    sg_aim_0 = {
        "Hips": ((-4, 0, -12), (0, 0, -0.03)), "Spine": (-5, 0, 10), "Chest": (-7, 0, 20), "Head": (-2, -4, 0),
        "Thigh_L": (16, 6, 6), "Shin_L": (-8, 0, 0), "Thigh_R": (-12, -6, -6), "Shin_R": (-20, 0, 0),
        "UpperArm_R": (56, -18, 12), "Forearm_R": (96, 0, 24), "Hand_R": (90, 0, 12),
        "UpperArm_L": (64, 12, -22), "Forearm_L": (86, 0, -34), "Hand_L": (86, 0, -22),
    }
    sg_aim_1 = _merge(sg_aim_0, Chest=(-5.5, 0, 20), UpperArm_R=(57.5, -18, 12))
    bake("Shotgun_Aim", {0: sg_aim_0, 15: sg_aim_1, 30: sg_aim_0})

    sg_sling = _merge(idle_0, Chest=(-6, 2, -12), Head=(2, 0, 8),
                      UpperArm_R=(122, -22, 12), Forearm_R=(154, -10, 20), Hand_R=(142, 0, 14),
                      UpperArm_L=(34, 14, -12), Forearm_L=(82, 4, -18))
    sg_trans = _merge(sg_idle_0, UpperArm_R=(64, -14, 10), Forearm_R=(108, -2, 18), UpperArm_L=(52, 12, -18), Forearm_L=(86, 2, -24))
    bake("Equip_Shotgun", {0: idle_0, 8: sg_sling, 14: sg_trans, 20: sg_idle_0})
    bake("Holster_Shotgun", {0: sg_idle_0, 6: sg_trans, 13: sg_sling, 20: idle_0})

    # Shotgun_Rack_Sync (24f: crisp pump rack forward -> back -> forward)
    sg_rack_back = _merge(sg_aim_0, Chest=(-5, 0, 22), UpperArm_L=(52, 14, -18), Forearm_L=(106, 2, -28), Hand_L=(96, 0, -18))
    bake("Shotgun_Rack_Sync", {0: sg_aim_0, 7: sg_rack_back, 15: sg_aim_0, 24: sg_aim_0})

    sg_w_cl = _merge(w_cl, Spine=(-4, 1, 8), Chest=(-6, 1, 16), UpperArm_R=sg_idle_0["UpperArm_R"], Forearm_R=sg_idle_0["Forearm_R"], Hand_R=sg_idle_0["Hand_R"],
                     UpperArm_L=sg_idle_0["UpperArm_L"], Forearm_L=sg_idle_0["Forearm_L"], Hand_L=sg_idle_0["Hand_L"])
    sg_w_pl = _merge(w_pl, Spine=(-3, 0.5, 8), Chest=(-5, 0.5, 16), UpperArm_R=(42, -16, 10), Forearm_R=(80, -2, 20), Hand_R=(74, 0, 12),
                     UpperArm_L=(48, 12, -20), Forearm_L=(74, 0, -30), Hand_L=(70, 0, -20))
    sg_w_cr = _merge(w_cr, Spine=(-4, -1, 8), Chest=(-6, -1, 16), UpperArm_R=sg_idle_0["UpperArm_R"], Forearm_R=sg_idle_0["Forearm_R"], Hand_R=sg_idle_0["Hand_R"],
                     UpperArm_L=sg_idle_0["UpperArm_L"], Forearm_L=sg_idle_0["Forearm_L"], Hand_L=sg_idle_0["Hand_L"])
    bake("Shotgun_Walk", {0: sg_w_cl, 8: sg_w_pl, 16: sg_w_cr, 24: sg_w_pl, 32: sg_w_cl})

    sg_r_a = _merge(r_a, Spine=(-11, 1, 8), Chest=(-13, 1, 16), UpperArm_R=(50, -16, 10), Forearm_R=(86, -2, 20), Hand_R=(80, 0, 12),
                    UpperArm_L=(54, 14, -20), Forearm_L=(82, 2, -30), Hand_L=(78, 0, -20))
    sg_r_b = _merge(r_b, Spine=(-11, -1, 8), Chest=(-13, -1, 16), UpperArm_R=(54, -16, 10), Forearm_R=(90, -2, 20), Hand_R=(84, 0, 12),
                    UpperArm_L=(58, 14, -20), Forearm_L=(86, 2, -30), Hand_L=(82, 0, -20))
    bake("Shotgun_Run", {0: sg_r_a, 11: sg_r_b, 22: sg_r_a})

    # Shotgun_Shoot (16f: heavy torso + shoulder kickback)
    sg_kick = _merge(sg_aim_0, Hips=((-2, 0, -14), (0, -0.04, -0.04)), Spine=(4, 0, 12), Chest=(10, 0, 22), Head=(6, -4, 0),
                     UpperArm_R=(74, -18, 12), Forearm_R=(116, 0, 24), Hand_R=(112, 0, 12),
                     UpperArm_L=(80, 12, -22), Forearm_L=(102, 0, -34))
    bake("Shotgun_Shoot", {0: sg_aim_0, 4: sg_kick, 10: sg_aim_1, 16: sg_aim_0})

    # Shotgun_Reload (58f: feed shells from belt -> rack pump)
    sg_tilt = _merge(sg_aim_0, Chest=(-10, 2, 18), Head=(-14, 0, 4), UpperArm_R=(46, -16, 14), Forearm_R=(86, -8, 22))
    sg_belt = _merge(sg_tilt, Chest=(-12, 4, 14), Head=(-18, 0, 6), UpperArm_L=(-12, 16, -4), Forearm_L=(48, 8, -14), Hand_L=(34, 0, -10))
    sg_feed = _merge(sg_tilt, Chest=(-8, 0, 18), Head=(-12, 0, 2), UpperArm_L=(56, 12, -20), Forearm_L=(96, 2, -28), Hand_L=(90, 0, -18))
    bake("Shotgun_Reload", {0: sg_aim_0, 10: sg_tilt, 19: sg_belt, 28: sg_feed, 36: sg_belt, 44: sg_feed, 51: sg_rack_back, 58: sg_aim_0})

    # --- C) RIFLE (AKS-74U) - 9 clips ---
    rf_idle_0 = _merge(sg_idle_0, Chest=(-5, 0, 14), UpperArm_R=(42, -16, 10), Forearm_R=(82, -2, 20), UpperArm_L=(48, 12, -20), Forearm_L=(76, 0, -30))
    rf_idle_1 = _merge(rf_idle_0, Chest=(-3.5, 0, 14), UpperArm_R=(44, -16, 10))
    bake("Rifle_Idle", {0: rf_idle_0, 22: rf_idle_1, 45: rf_idle_0})

    rf_aim_0 = {
        "Hips": ((-3, 0, -10), (0, 0, -0.025)), "Spine": (-4, 0, 8), "Chest": (-6, 0, 18), "Head": (-2, -4, 0),
        "Thigh_L": (14, 6, 6), "Shin_L": (-6, 0, 0), "Thigh_R": (-12, -6, -6), "Shin_R": (-20, 0, 0),
        "UpperArm_R": (56, -18, 12), "Forearm_R": (96, 0, 22), "Hand_R": (90, 0, 10),
        "UpperArm_L": (64, 12, -22), "Forearm_L": (86, 0, -34), "Hand_L": (86, 0, -22),
    }
    rf_aim_1 = _merge(rf_aim_0, Chest=(-4.5, 0, 18), UpperArm_R=(57.5, -18, 12))
    bake("Rifle_Aim", {0: rf_aim_0, 15: rf_aim_1, 30: rf_aim_0})

    bake("Equip_Rifle", {0: idle_0, 8: sg_sling, 14: sg_trans, 20: rf_idle_0})
    bake("Holster_Rifle", {0: rf_idle_0, 6: sg_trans, 13: sg_sling, 20: idle_0})

    # Inspect_Rifle_Cock (32f: inspect magazine & pull charging handle with right hand)
    rf_insp = _merge(rf_idle_0, Chest=(-8, -2, 16), Head=(-12, 0, 4), UpperArm_L=(62, 12, -22), Forearm_L=(94, 0, -32))
    rf_cock = _merge(rf_insp, Chest=(-6, 2, 18), UpperArm_R=(64, -22, 6), Forearm_R=(118, -8, 18), Hand_R=(112, 0, 10))
    bake("Inspect_Rifle_Cock", {0: rf_idle_0, 9: rf_insp, 18: rf_cock, 25: rf_insp, 32: rf_idle_0})

    rf_w_cl = _merge(sg_w_cl, UpperArm_R=rf_idle_0["UpperArm_R"], Forearm_R=rf_idle_0["Forearm_R"])
    rf_w_pl = _merge(sg_w_pl, UpperArm_R=(44, -16, 10), Forearm_R=(84, -2, 20))
    rf_w_cr = _merge(sg_w_cr, UpperArm_R=rf_idle_0["UpperArm_R"], Forearm_R=rf_idle_0["Forearm_R"])
    bake("Rifle_Walk", {0: rf_w_cl, 8: rf_w_pl, 16: rf_w_cr, 24: rf_w_pl, 32: rf_w_cl})
    bake("Rifle_Run", {0: sg_r_a, 11: sg_r_b, 22: sg_r_a})

    # Rifle_Fire (10f: rapid rhythmic automatic burst vibration)
    rf_k1 = _merge(rf_aim_0, Chest=(-2, 0, 18), Head=(1, -4, 0), UpperArm_R=(64, -18, 12), Forearm_R=(104, 0, 22), UpperArm_L=(70, 12, -22))
    rf_k2 = _merge(rf_aim_0, Chest=(-4, 0, 18), UpperArm_R=(60, -18, 12), Forearm_R=(100, 0, 22))
    bake("Rifle_Fire", {0: rf_aim_0, 2: rf_k1, 4: rf_k2, 6: rf_k1, 10: rf_aim_0})

    # Rifle_Reload (56f: drop mag -> reach pouch -> lock mag -> right hand rack charging handle)
    rf_drop = _merge(rf_aim_0, Chest=(-10, 2, 16), Head=(-14, 0, 6), UpperArm_L=(44, 14, -16), Forearm_L=(78, 4, -24))
    rf_pouch = _merge(rf_aim_0, Chest=(-12, 4, 12), Head=(-18, 0, 8), UpperArm_L=(-12, 16, -4), Forearm_L=(48, 8, -14), Hand_L=(36, 0, -10))
    rf_insert = _merge(rf_aim_0, Chest=(-8, 0, 16), Head=(-12, 0, 2), UpperArm_L=(58, 12, -20), Forearm_L=(96, 2, -28), Hand_L=(90, 0, -18))
    rf_rack = _merge(rf_aim_0, Chest=(-4, -2, 20), Head=(-4, -4, 0), UpperArm_R=(66, -24, 6), Forearm_R=(122, -8, 18), Hand_R=(116, 0, 10))
    bake("Rifle_Reload", {0: rf_aim_0, 10: rf_drop, 22: rf_pouch, 35: rf_insert, 46: rf_rack, 56: rf_aim_0})

    return recorded


def generate_master_pack1(save_blend: bool = True) -> bpy.types.Object:
    clear_scene()
    setup_scene_units(fps=30)
    arm_obj = create_humanoid_rig("HumanoidRig")
    recorded = build_pack1_animations(arm_obj)
    print(f"[PACK 1] Baked {len(recorded)} actions and {len(arm_obj.animation_data.nla_tracks)} NLA tracks.")

    if save_blend:
        MASTER_ANIM_BLEND.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=str(MASTER_ANIM_BLEND))
        print(f"[SAVED] {MASTER_ANIM_BLEND}")
    return arm_obj
