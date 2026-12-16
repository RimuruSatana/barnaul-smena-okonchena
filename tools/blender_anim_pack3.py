"""Pack 3 (51 cutscene, paired story, & GTA-6 switch animations) + final master export.

Combines Pack 1 (75) + Pack 2 (33) + Pack 3 (51) = 159 clips @ 30 FPS onto HumanoidRig:
  - Saves assets/blender/master_animations.blend
  - Exports assets/blender/humanoid_rig_master.glb (HumanoidRig + Oleg base mesh + all 159 NLA clips)
"""
import json
import struct
from pathlib import Path
from typing import Dict, List

import bpy

from blender_anim_pack1 import MASTER_ANIM_BLEND, _merge, build_pack1_animations
from blender_anim_pack2 import build_pack2_animations
from blender_characters import build_char_oleg
from blender_common import OUT_DIR, clear_scene
from blender_rig_helpers import apply_scale_rotation, create_humanoid_rig, make_action, setup_scene_units

MASTER_GLB_PATH = OUT_DIR / "humanoid_rig_master.glb"


def build_pack3_animations(arm_obj: bpy.types.Object) -> Dict[str, tuple]:
    """Bake all 51 Pack-3 cutscene & GTA-switch animations onto arm_obj."""
    setup_scene_units(fps=30)
    recorded: Dict[str, tuple] = {}

    def bake(name: str, frames_poses: dict) -> None:
        make_action(arm_obj, name, frames_poses, fps=30, add_nla=True)
        keys = sorted(frames_poses.keys())
        recorded[name] = (keys[0], keys[-1])

    idle_0 = {
        "Hips": ((0, 1, 2), (0.008, 0, 0)),
        "Spine": (-1, -1, -1), "Chest": (-2, 0, -2), "Neck": (1, 0, 1), "Head": (1, 0, 2),
        "Thigh_L": (3, 3, 2), "Shin_L": (-4, 0, 0), "Foot_L": (0, 0, 4),
        "Thigh_R": (-2, -3, -2), "Shin_R": (-2, 0, 0), "Foot_R": (0, 0, -4),
        "UpperArm_L": (3, 6, 0), "Forearm_L": (14, 2, -4), "Hand_L": (10, 0, -4),
        "UpperArm_R": (5, -6, 0), "Forearm_R": (16, -2, 4), "Hand_R": (12, 0, 4),
    }
    idle_1 = _merge(idle_0, Hips=((0, -1, -2), (-0.008, 0, 0.006)), Spine=(1, 1, 1), Chest=(2, 0, 2), Head=(2, 1, -2))

    # ==================================================================
    # 1. DIALOGUE GESTURES & CUTSCENE EMOTIONS (14 clips)
    # ==================================================================

    # Talk_Calm (60f, cycle)
    tc_a = _merge(idle_0, Chest=(-2, 0, 2), Head=(0, 2, 6),
                  UpperArm_R=(34, -14, 8), Forearm_R=(78, -2, 14), Hand_R=(72, 0, 12),
                  UpperArm_L=(10, 8, 0), Forearm_L=(28, 2, -6))
    tc_b = _merge(idle_1, Chest=(-3, -2, -4), Head=(3, -2, -6),
                  UpperArm_R=(44, -18, 12), Forearm_R=(92, -4, 8), Hand_R=(84, 6, 8),
                  UpperArm_L=(18, 10, -4), Forearm_L=(42, 4, -8))
    bake("Talk_Calm", {0: tc_a, 30: tc_b, 60: tc_a})

    # Talk_Explain (60f, cycle: two-hand open palm explanations)
    te_a = _merge(idle_0, Chest=(-4, 0, 0), Head=(-2, 2, 4),
                  UpperArm_L=(32, 16, -8), Forearm_L=(84, 4, -14), Hand_L=(76, 12, -12),
                  UpperArm_R=(32, -16, 8), Forearm_R=(84, -4, 14), Hand_R=(76, -12, 12))
    te_b = _merge(idle_1, Chest=(-2, 0, 0), Head=(2, -2, -4),
                  UpperArm_L=(40, 22, -2), Forearm_L=(72, 10, -4), Hand_L=(68, 18, 0),
                  UpperArm_R=(40, -22, 2), Forearm_R=(72, -10, 4), Hand_R=(68, -18, 0))
    bake("Talk_Explain", {0: te_a, 20: te_b, 40: _merge(te_a, Head=(1, 0, -6)), 60: te_a})

    # Talk_Emphatic (48f, cycle: passionate accented hand chops)
    tem_a = _merge(idle_0, Spine=(-4, 0, 4), Chest=(-6, 0, 8), Head=(2, -2, -4),
                   UpperArm_R=(58, -16, 10), Forearm_R=(108, -4, 16), Hand_R=(102, 0, 12),
                   UpperArm_L=(36, 14, -8), Forearm_L=(88, 2, -14))
    tem_b = _merge(idle_1, Spine=(-6, 0, -4), Chest=(-8, 0, -6), Head=(-4, 2, 4),
                   UpperArm_R=(38, -14, 6), Forearm_R=(72, -2, 12), Hand_R=(66, 0, 10),
                   UpperArm_L=(52, 16, -10), Forearm_L=(98, 4, -16))
    bake("Talk_Emphatic", {0: tem_a, 12: tem_b, 24: tem_a, 36: tem_b, 48: tem_a})

    # Talk_Listen_Nod (60f, cycle)
    tl_a = _merge(idle_0, Head=(-2, 2, 4))
    tl_nod = _merge(idle_0, Chest=(-3, 0, -2), Head=(-12, 2, 4))
    tl_b = _merge(idle_1, Head=(2, -2, -4))
    bake("Talk_Listen_Nod", {0: tl_a, 14: tl_nod, 26: tl_a, 42: tl_b, 50: _merge(tl_b, Head=(-10, -2, -4)), 60: tl_a})

    # Talk_CrossedArms (60f, cycle: stacked forearms cleanly in front of chest Y=+0.22..+0.25m)
    tca_a = _merge(
        idle_0,
        Chest=(2, -2, -4), Head=(2, -3, 6),
        UpperArm_L=(38, 12, -16), Forearm_L=(76, 0, -64), Hand_L=(76, 0, -68),
        UpperArm_R=(34, -12, 16), Forearm_R=(70, 0, 64), Hand_R=(70, 0, 68),
    )
    tca_b = _merge(tca_a, Hips=((0, -2, -2), (-0.010, 0, 0.004)), Chest=(4, 2, 4), Head=(0, 3, -6))
    bake("Talk_CrossedArms", {0: tca_a, 30: tca_b, 60: tca_a})

    # Talk_Shrug (30f)
    shrug_up = _merge(
        idle_0,
        Hips=((0, 0, 0), (0, 0, 0.015)), Chest=(4, 0, 0), Head=(4, 6, -4),
        UpperArm_L=(18, 28, -8), Forearm_L=(76, 22, 6), Hand_L=(72, 26, 8),
        UpperArm_R=(18, -28, 8), Forearm_R=(76, -22, -6), Hand_R=(72, -26, -8),
    )
    bake("Talk_Shrug", {0: idle_0, 10: shrug_up, 20: shrug_up, 30: idle_0})

    # Talk_Point_At (28f)
    pnt = _merge(
        idle_0,
        Hips=((-3, 0, 8), (0, 0.02, -0.01)), Spine=(-4, 0, 10), Chest=(-6, 0, 14), Head=(0, 0, -4),
        UpperArm_R=(84, -8, 4), Forearm_R=(88, 0, 4), Hand_R=(86, 0, 2),
        UpperArm_L=(12, 10, 0), Forearm_L=(32, 4, -4),
    )
    bake("Talk_Point_At", {0: idle_0, 9: pnt, 19: pnt, 28: idle_0})

    # Argue_Shove_Chest (26f)
    shv_wind = _merge(idle_0, Hips=((2, 0, -4), (0, -0.03, -0.02)), Chest=(4, 0, -6),
                      UpperArm_L=(32, 16, -12), Forearm_L=(112, 4, -22),
                      UpperArm_R=(32, -16, 12), Forearm_R=(112, -4, 22))
    shv_push = _merge(idle_0, Hips=((-10, 0, 4), (0, 0.08, -0.04)), Spine=(-14, 0, 4), Chest=(-18, 0, 6),
                      Thigh_L=(28, 4, 0), Shin_L=(-24, 0, 0), Thigh_R=(-20, -4, 0), Shin_R=(-14, 0, 0),
                      UpperArm_L=(88, 8, -10), Forearm_L=(92, 0, -10), Hand_L=(82, 0, -6),
                      UpperArm_R=(88, -8, 10), Forearm_R=(92, 0, 10), Hand_R=(82, 0, 6))
    bake("Argue_Shove_Chest", {0: idle_0, 6: shv_wind, 13: shv_push, 19: shv_wind, 26: idle_0})

    # Whisper_Urgent_Pass (36f)
    wh_in = _merge(
        idle_0,
        Hips=((-4, 4, -8), (0.02, 0.02, -0.02)), Spine=(-8, 6, -8), Chest=(-12, 10, -10), Neck=(-4, 10, -8), Head=(-6, 12, -14),
        UpperArm_R=(38, -10, 12), Forearm_R=(74, -2, 22), Hand_R=(70, 0, 16),
        UpperArm_L=(22, 12, -8), Forearm_L=(56, 4, -14),
    )
    bake("Whisper_Urgent_Pass", {0: idle_0, 11: wh_in, 24: _merge(wh_in, Head=(-4, 10, 8)), 36: idle_0})

    # Laugh_Catch_Breath (36f)
    lg_a = _merge(idle_0, Spine=(8, 0, 0), Chest=(16, 0, 4), Neck=(18, 0, 4), Head=(24, 4, 8),
                  UpperArm_L=(-6, 16, 4), Forearm_L=(36, -10, -18),
                  UpperArm_R=(44, -16, 12), Forearm_R=(98, -6, 18))
    lg_b = _merge(lg_a, Chest=(10, 0, -4), Head=(16, -4, -6), UpperArm_R=(52, -18, 10), Forearm_R=(112, -6, 18))
    bake("Laugh_Catch_Breath", {0: idle_0, 10: lg_a, 20: lg_b, 29: _merge(idle_0, Spine=(-8, 0, 0), Chest=(-12, 0, 0)), 36: idle_0})

    # Face_Drop_Shock (28f)
    ph_ear = _merge(idle_0, Chest=(-2, -2, 2), Head=(2, -6, -4),
                    UpperArm_R=(64, -22, 16), Forearm_R=(152, -16, 28), Hand_R=(156, -8, 22),
                    UpperArm_L=(28, 12, -6), Forearm_L=(72, 4, -14))
    ph_shock = _merge(ph_ear, Chest=(-4, 0, 0), Head=(-10, -4, 0), UpperArm_L=(-2, 6, 0), Forearm_L=(6, 0, 0), Hand_L=(2, 0, 0))
    bake("Face_Drop_Shock", {0: ph_ear, 9: _merge(ph_ear, Head=(0, -6, 0)), 18: ph_shock, 28: ph_shock})

    # Slam_Roof_Frustrated (24f)
    slm_up = _merge(idle_0, Chest=(8, 2, -10), Head=(6, 0, -4),
                    UpperArm_R=(132, -22, 6), Forearm_R=(148, -10, 12), Hand_R=(146, 0, 8))
    slm_hit = _merge(idle_0, Hips=((-6, 0, 6), (0, 0.03, -0.04)), Spine=(-10, 0, 8), Chest=(-14, 0, 12), Head=(-8, 0, 0),
                     UpperArm_R=(78, -12, 6), Forearm_R=(84, 0, 6), Hand_R=(82, 0, 4))
    bake("Slam_Roof_Frustrated", {0: idle_0, 7: slm_up, 13: slm_hit, 18: slm_hit, 24: idle_0})

    # Nod_Regret_Respect (28f)
    bake("Nod_Regret_Respect", {
        0: idle_0,
        8: _merge(idle_0, Chest=(-4, 0, 0), Neck=(-6, 0, 0), Head=(-16, 0, 0)),
        15: _merge(idle_0, Chest=(-5, 0, 0), Neck=(-8, 0, 0), Head=(-22, 0, 0)),
        22: _merge(idle_0, Chest=(-3, 0, 0), Head=(-4, 0, 0)),
        28: idle_0,
    })

    # Glance_Suspicion (36f)
    bake("Glance_Suspicion", {
        0: idle_0,
        9: _merge(idle_0, Chest=(-2, 0, 8), Neck=(0, 0, 14), Head=(0, 0, 32)),
        22: _merge(idle_0, Chest=(-2, 0, -10), Neck=(0, 0, -16), Head=(0, 0, -38)),
        36: idle_0,
    })

    # ==================================================================
    # 2. PAIRED & STORY CUTSCENES (19 clips)
    # ==================================================================

    # Hand_Over_Prop (26f) & Take_Prop (26f)
    hop_out = _merge(idle_0, Hips=((-2, 0, 4), (0, 0.02, -0.01)), Chest=(-4, 0, 8),
                     UpperArm_R=(72, -10, 8), Forearm_R=(84, 0, 10), Hand_R=(80, 0, 6))
    bake("Hand_Over_Prop", {0: idle_0, 10: hop_out, 17: hop_out, 26: idle_0})
    bake("Take_Prop", {0: idle_0, 10: hop_out, 18: _merge(idle_0, UpperArm_R=(32, -10, 8), Forearm_R=(78, 0, 14)), 26: idle_0})

    # Toss_Weapon_Hood (24f)
    bake("Toss_Weapon_Hood", {
        0: idle_0,
        6: _merge(idle_0, Chest=(2, 0, -10), UpperArm_R=(-16, -16, -6), Forearm_R=(34, -4, 6)),
        13: _merge(idle_0, Chest=(-6, 0, 12), UpperArm_R=(74, -12, 10), Forearm_R=(88, 0, 10), Hand_R=(96, 0, 8)),
        24: idle_0,
    })

    # Pat_Shoulder (26f) & Comfort_Shoulder_Touch (36f)
    pat_hi = _merge(idle_0, Chest=(-4, 0, 6), UpperArm_R=(78, -10, 10), Forearm_R=(96, 0, 14), Hand_R=(92, 0, 10))
    pat_tap = _merge(pat_hi, UpperArm_R=(72, -10, 10), Forearm_R=(88, 0, 14))
    bake("Pat_Shoulder", {0: idle_0, 9: pat_hi, 12: pat_tap, 15: pat_hi, 18: pat_tap, 26: idle_0})
    bake("Comfort_Shoulder_Touch", {
        0: idle_0,
        12: _merge(pat_hi, Head=(0, 6, -4), Chest=(-5, 2, 6)),
        24: _merge(pat_hi, Head=(0, 6, -4), Chest=(-5, 2, 6)),
        36: idle_0,
    })

    # Hug_Motherly (45f) & Brief_Embrace_Relief (45f)
    hug_open = _merge(idle_0, Chest=(4, 0, 0),
                      UpperArm_L=(52, 28, -4), Forearm_L=(72, 16, -10),
                      UpperArm_R=(52, -28, 4), Forearm_R=(72, -16, 10))
    hug_wrap = _merge(idle_0, Hips=((-4, 0, 0), (0, 0.04, -0.02)), Spine=(-6, 0, 0), Chest=(-8, 0, 0), Head=(0, 8, -12),
                      UpperArm_L=(68, 12, -22), Forearm_L=(118, 0, -48), Hand_L=(112, 0, -46),
                      UpperArm_R=(68, -12, 22), Forearm_R=(118, 0, 48), Hand_R=(112, 0, 46))
    bake("Hug_Motherly", {0: idle_0, 10: hug_open, 22: hug_wrap, 32: _merge(hug_wrap, Head=(2, 8, -14)), 45: idle_0})
    bake("Brief_Embrace_Relief", {
        0: idle_0, 9: hug_open,
        18: hug_wrap,
        24: _merge(hug_wrap, Forearm_R=(110, 0, 44)),
        30: hug_wrap,
        45: idle_0,
    })

    # TwoHand_Handshake_Solemn (36f)
    hs_1 = _merge(idle_0, Chest=(-4, 0, 6), UpperArm_R=(62, -10, 10), Forearm_R=(84, 0, 14), Hand_R=(80, 0, 10))
    hs_2 = _merge(hs_1, Chest=(-6, 0, 4), Head=(-6, 0, 0), UpperArm_L=(58, 10, -18), Forearm_L=(88, 0, -28), Hand_L=(84, 0, -20))
    bake("TwoHand_Handshake_Solemn", {0: idle_0, 10: hs_1, 18: hs_2, 26: _merge(hs_2, Head=(-12, 0, 0)), 36: idle_0})

    # Hold_Hands_Hood (60f, cycle: seated on hood reaching hand to partner)
    sit_hood_base = {
        "Hips": ((10, 0, 0), (0, -0.02, -0.26)), "Spine": (6, 0, 0), "Chest": (4, 0, 0), "Head": (0, 0, 0),
        "Thigh_L": (64, 6, 4), "Shin_L": (-14, 0, 0), "Foot_L": (-10, 0, 0),
        "Thigh_R": (64, -6, -4), "Shin_R": (-14, 0, 0), "Foot_R": (-10, 0, 0),
        "UpperArm_L": (-12, 18, 4), "Forearm_L": (8, 10, -4), "Hand_L": (-14, 0, 0),
        "UpperArm_R": (-12, -18, -4), "Forearm_R": (8, -10, 4), "Hand_R": (-14, 0, 0),
    }
    hh_a = _merge(sit_hood_base, Chest=(2, 4, -8), Head=(0, 2, -16),
                  UpperArm_R=(22, -26, 6), Forearm_R=(44, -18, 10), Hand_R=(38, -12, 8))
    hh_b = _merge(hh_a, Chest=(3, 5, -10), Head=(-2, 4, -18), Forearm_R=(48, -18, 12))
    bake("Hold_Hands_Hood", {0: hh_a, 30: hh_b, 60: hh_a})

    # Rest_Head_Shoulder (60f, cycle: seated side-by-side resting head onto partner's shoulder)
    rhs_a = _merge(sit_hood_base, Spine=(4, -6, -2), Chest=(2, -12, -4), Neck=(0, -14, -4), Head=(-4, -22, -6))
    rhs_b = _merge(rhs_a, Chest=(4, -13, -4), Head=(-2, -23, -6))
    bake("Rest_Head_Shoulder", {0: rhs_a, 30: rhs_b, 60: rhs_a})

    # Arm_Around_Waist_Walk (36f, cycle: romantic/close finale walk, right arm around partner's waist)
    w_cl = {
        "Hips": ((-2, -3.5, 5), (-0.015, 0, 0.008)), "Spine": (-3, 1.5, -2), "Chest": (-4, 2, -4), "Head": (1, 0, -6),
        "Thigh_L": (26, 2, 0), "Shin_L": (20, 0, 0), "Foot_L": (16, 0, 0),
        "Thigh_R": (-22, -2, 0), "Shin_R": (-32, 0, 0), "Foot_R": (-26, 0, 0),
        "UpperArm_L": (-18, 6, 0), "Forearm_L": (2, 2, -4), "Hand_L": (-4, 0, -4),
        "UpperArm_R": (12, -32, -8), "Forearm_R": (46, -24, 16), "Hand_R": (54, -16, 26),
    }
    w_mid = _merge(w_cl, Hips=((-2, 0, 0), (0, 0, 0.020)), Thigh_L=(4, 1, 0), Shin_L=(-2, 0, 0), Thigh_R=(10, -1, 0), Shin_R=(-48, 0, 0),
                   UpperArm_L=(0, 6, 0), Forearm_L=(18, 2, -4))
    w_cr = _merge(w_cl, Hips=((-2, 3.5, -5), (0.015, 0, 0.008)), Spine=(-3, -1.5, 2), Chest=(-4, -2, 4), Head=(1, 0, -10),
                  Thigh_R=(26, -2, 0), Shin_R=(20, 0, 0), Foot_R=(16, 0, 0),
                  Thigh_L=(-22, 2, 0), Shin_L=(-32, 0, 0), Foot_L=(-26, 0, 0),
                  UpperArm_L=(20, 6, 0), Forearm_L=(40, 2, -4))
    bake("Arm_Around_Waist_Walk", {0: w_cl, 9: w_mid, 18: w_cr, 27: w_mid, 36: w_cl})

    # Back_To_Back_Reload (45f)
    bbr_0 = _merge(idle_0, Hips=((-3, 0, -8), (0, 0, -0.02)), Chest=(-6, 0, 14),
                   UpperArm_R=(56, -18, 12), Forearm_R=(96, 0, 22), UpperArm_L=(62, 12, -20), Forearm_L=(88, 0, -32))
    bbr_rel = _merge(bbr_0, Chest=(-8, 2, 16), UpperArm_L=(-12, 16, -4), Forearm_L=(48, 8, -14))
    bbr_glance = _merge(bbr_0, Chest=(-6, 0, 14), Neck=(0, 0, -34), Head=(0, 0, -92))
    bake("Back_To_Back_Reload", {0: bbr_0, 12: bbr_rel, 24: bbr_0, 34: bbr_glance, 45: bbr_0})

    # Pin_Against_Wall (32f)
    pin_lunge = {
        "Hips": ((-12, 0, 4), (0, 0.08, -0.06)), "Spine": (-16, 0, 6), "Chest": (-22, 0, 8), "Head": (-6, 0, 0),
        "Thigh_L": (38, 6, 4), "Shin_L": (-36, 0, 0), "Thigh_R": (-24, -6, -4), "Shin_R": (-16, 0, 0),
        "UpperArm_L": (86, 8, -12), "Forearm_L": (92, 0, -14), "Hand_L": (88, 0, -10),
        "UpperArm_R": (86, -8, 12), "Forearm_R": (92, 0, 14), "Hand_R": (88, 0, 10),
    }
    bake("Pin_Against_Wall", {0: idle_0, 10: pin_lunge, 22: pin_lunge, 32: idle_0})

    # Hold_Hostage_Knife (45f, cycle)
    hhk_0 = {
        "Hips": ((-4, 0, -8), (0, 0, -0.03)), "Spine": (-6, 0, -4), "Chest": (-8, 0, 4), "Head": (0, 0, 10),
        "Thigh_L": (14, 4, 4), "Shin_L": (-14, 0, 0), "Thigh_R": (-8, -4, -4), "Shin_R": (-16, 0, 0),
        "UpperArm_L": (64, 14, -18), "Forearm_L": (94, 4, -34), "Hand_L": (90, 0, -28),
        "UpperArm_R": (58, -14, 18), "Forearm_R": (132, -8, 34), "Hand_R": (128, 0, 26),
    }
    hhk_1 = _merge(hhk_0, Head=(2, 0, -24), Chest=(-8, 0, -2))
    bake("Hold_Hostage_Knife", {0: hhk_0, 22: hhk_1, 45: hhk_0})

    # Lower_Partner_Gun (28f)
    lpg_up = _merge(idle_0, Chest=(-4, 0, 10), UpperArm_R=(78, -12, 10), Forearm_R=(92, 0, 14), Hand_R=(88, 0, 10))
    lpg_dn = _merge(idle_0, Chest=(-2, 0, 6), Head=(-4, 0, -4), UpperArm_R=(36, -12, 8), Forearm_R=(54, 0, 10), Hand_R=(48, 0, 6))
    bake("Lower_Partner_Gun", {0: idle_0, 9: lpg_up, 19: lpg_dn, 28: idle_0})

    # Shoot_Execution_Cold (26f: ice-cold straight-arm PM raise, single crisp shot, no flinch)
    sec_aim = {
        "Hips": ((0, 0, -4), (0, 0, 0)), "Spine": (0, 0, 2), "Chest": (0, 0, 6), "Neck": (0, 0, -2), "Head": (0, 0, -4),
        "Thigh_L": (4, 3, 2), "Shin_L": (-4, 0, 0), "Thigh_R": (-2, -3, -2), "Shin_R": (-2, 0, 0),
        "UpperArm_L": (2, 6, 0), "Forearm_L": (10, 2, -4), "Hand_L": (6, 0, -4),
        "UpperArm_R": (88, -4, 4), "Forearm_R": (90, 0, 4), "Hand_R": (88, 0, 2),
    }
    sec_shot = _merge(sec_aim, UpperArm_R=(98, -4, 4), Forearm_R=(102, 0, 4), Hand_R=(106, 0, 2))
    bake("Shoot_Execution_Cold", {0: idle_0, 10: sec_aim, 16: sec_aim, 18: sec_shot, 21: sec_aim, 26: sec_aim})

    # Cut_ZipTies_Knife (34f)
    cz_kneel = {
        "Hips": ((-8, 0, 0), (0, 0, -0.36)), "Spine": (-12, 0, 0), "Chest": (-18, 0, 2), "Head": (-14, 0, 0),
        "Thigh_L": (84, 6, 4), "Shin_L": (-4, 0, 0), "Thigh_R": (-8, -6, -4), "Shin_R": (-88, 0, 0),
        "UpperArm_L": (56, 10, -12), "Forearm_L": (88, 2, -20), "Hand_L": (84, 0, -14),
        "UpperArm_R": (58, -10, 12), "Forearm_R": (96, -2, 18), "Hand_R": (90, 0, 12),
    }
    cz_cut = _merge(cz_kneel, Forearm_R=(108, -2, 14), Hand_R=(100, 0, 8))
    bake("Cut_ZipTies_Knife", {0: idle_0, 10: cz_kneel, 16: cz_cut, 22: cz_kneel, 34: idle_0})

    # Support_Carry_Walk (32f, cycle: wounded ally's arm draped over left shoulder)
    scw_a = {
        "Hips": ((-4, -4, 4), (-0.014, 0, -0.02)), "Spine": (-4, -6, -2), "Chest": (-6, -8, -4), "Head": (-2, -2, 12),
        "Thigh_L": (24, 4, 0), "Shin_L": (-10, 0, 0), "Thigh_R": (-14, -4, 0), "Shin_R": (-26, 0, 0),
        "UpperArm_L": (78, 34, -8), "Forearm_L": (118, 12, -24), "Hand_L": (110, 0, -20),
        "UpperArm_R": (14, -12, 4), "Forearm_R": (36, -4, 8),
    }
    scw_b = _merge(scw_a, Hips=((-4, 4, -4), (0.014, 0, -0.04)), Thigh_R=(24, -4, 0), Shin_R=(-10, 0, 0), Thigh_L=(-14, 4, 0), Shin_L=(-26, 0, 0))
    bake("Support_Carry_Walk", {0: scw_a, 16: scw_b, 32: scw_a})

    # Press_Wound_Backseat (45f, cycle: seated in backseat pressing both hands down on wound)
    pwb_0 = {
        "Hips": ((6, 4, -12), (0, -0.04, -0.34)), "Spine": (-16, 6, -18), "Chest": (-28, 8, -24), "Head": (-22, 4, -20),
        "Thigh_L": (84, 6, 0), "Shin_L": (8, 0, 0), "Thigh_R": (84, -6, 0), "Shin_R": (8, 0, 0),
        "UpperArm_L": (62, 10, -28), "Forearm_L": (42, 4, -24), "Hand_L": (18, 0, -20),
        "UpperArm_R": (64, -10, -14), "Forearm_R": (46, -4, -16), "Hand_R": (20, 0, -18),
    }
    pwb_press = _merge(pwb_0, Chest=(-34, 8, -24), UpperArm_L=(68, 10, -28), UpperArm_R=(70, -10, -14))
    bake("Press_Wound_Backseat", {0: pwb_0, 12: pwb_press, 22: pwb_0, 34: pwb_press, 45: pwb_0})

    # ==================================================================
    # 3. EVERYDAY / GTA-6 SWITCH SCENES & PROP DETAILS (18 clips)
    # ==================================================================

    # Sit_Hood_Relaxed (60f, cycle: seated on car hood, hands braced behind, one shin swinging)
    sh_a = sit_hood_base
    sh_b = _merge(sit_hood_base, Chest=(5, -2, 4), Head=(2, 2, -10), Shin_R=(6, 0, 0), Foot_R=(-4, 0, 0))
    bake("Sit_Hood_Relaxed", {0: sh_a, 30: sh_b, 60: sh_a})

    # Lean_Car_Door (60f, cycle: leaning shoulder/hip against car door, arms folded, ankles crossed)
    lcd_a = {
        "Hips": ((6, -8, -4), (0.04, 0, -0.04)), "Spine": (4, -10, -2), "Chest": (4, -12, 2), "Head": (0, 6, 8),
        "Thigh_L": (12, 4, 2), "Shin_L": (-10, 0, 0), "Thigh_R": (18, 6, -6), "Shin_R": (-16, 0, 0),
        "UpperArm_L": (36, 12, -16), "Forearm_L": (74, 0, -64), "Hand_L": (74, 0, -68),
        "UpperArm_R": (32, -12, 16), "Forearm_R": (68, 0, 64), "Hand_R": (68, 0, 68),
    }
    lcd_b = _merge(lcd_a, Chest=(5, -11, 4), Head=(-2, 6, -12))
    bake("Lean_Car_Door", {0: lcd_a, 30: lcd_b, 60: lcd_a})

    # Smoke_Lean (60f, cycle: lean back, bring cigarette to mouth, exhale, lower)
    sm_rest = _merge(lcd_a, UpperArm_R=(28, -14, 8), Forearm_R=(78, -2, 16), Hand_R=(74, 0, 12),
                     UpperArm_L=(6, 8, 0), Forearm_L=(22, 4, -6), Hand_L=(16, 0, -4))
    sm_puff = _merge(sm_rest, Head=(6, 2, -4), UpperArm_R=(66, -18, 14), Forearm_R=(148, -12, 26), Hand_R=(152, -4, 22))
    sm_exh = _merge(sm_rest, Chest=(6, -10, 2), Head=(14, 4, 6), UpperArm_R=(44, -16, 10), Forearm_R=(108, -6, 18))
    bake("Smoke_Lean", {0: sm_rest, 18: sm_puff, 28: sm_puff, 38: sm_exh, 52: sm_rest, 60: sm_rest})

    # Phone_Call (60f, cycle: phone at right ear, left gestures)
    ph_a = {
        "Hips": ((0, 1, 2), (0.006, 0, 0)), "Spine": (-1, 0, 0), "Chest": (-2, -2, 2), "Head": (2, -6, -4),
        "Thigh_L": (4, 3, 2), "Shin_L": (-4, 0, 0), "Thigh_R": (-2, -3, -2), "Shin_R": (-2, 0, 0),
        "UpperArm_R": (64, -22, 16), "Forearm_R": (152, -16, 28), "Hand_R": (156, -8, 22),
        "UpperArm_L": (22, 10, -4), "Forearm_L": (64, 2, -14), "Hand_L": (60, 0, -10),
    }
    ph_b = _merge(ph_a, Hips=((0, -1, -2), (-0.006, 0, 0)), Chest=(-3, -1, -4), Head=(-2, -7, 4),
                  UpperArm_L=(36, 16, -10), Forearm_L=(86, 6, -8), Hand_L=(82, 4, -6))
    bake("Phone_Call", {0: ph_a, 24: ph_b, 44: ph_a, 60: ph_a})

    # Phone_Check_Idle (60f, cycle: looking down scrolling smartphone with both hands)
    pci_a = _merge(idle_0, Chest=(-6, 0, 0), Neck=(-10, 0, 0), Head=(-22, 0, 0),
                   UpperArm_L=(38, 10, -14), Forearm_L=(94, 2, -24), Hand_L=(90, 0, -18),
                   UpperArm_R=(38, -10, 14), Forearm_R=(94, -2, 24), Hand_R=(90, 0, 18))
    pci_b = _merge(pci_a, Hips=((0, -1, -2), (-0.006, 0, 0.004)), Head=(-20, 2, 2), Hand_R=(84, 4, 18))
    bake("Phone_Check_Idle", {0: pci_a, 30: pci_b, 60: pci_a})

    # Phone_Snap_Doc (30f: raise phone two-handed to snap photo of document)
    bake("Phone_Snap_Doc", {
        0: pci_a,
        11: _merge(idle_0, Chest=(-6, 0, 0), Head=(-12, 0, 0),
                   UpperArm_L=(76, 10, -14), Forearm_L=(102, 2, -26), Hand_L=(72, 0, -20),
                   UpperArm_R=(76, -10, 14), Forearm_R=(102, -2, 26), Hand_R=(72, 0, 20)),
        20: _merge(idle_0, Chest=(-6, 0, 0), Head=(-12, 0, 0),
                   UpperArm_L=(76, 10, -14), Forearm_L=(102, 2, -26), Hand_L=(72, 0, -20),
                   UpperArm_R=(76, -10, 14), Forearm_R=(102, -2, 26), Hand_R=(72, 0, 20)),
        30: pci_a,
    })

    # Smash_Phone_Desk (24f: furious slam of phone onto table)
    bake("Smash_Phone_Desk", {
        0: idle_0,
        6: _merge(idle_0, Chest=(6, 0, -8), UpperArm_R=(128, -18, 6), Forearm_R=(146, -6, 12), Hand_R=(142, 0, 8)),
        12: _merge(idle_0, Hips=((-8, 0, 6), (0, 0.03, -0.04)), Spine=(-12, 0, 8), Chest=(-18, 0, 10), Head=(-10, 0, 0),
                   UpperArm_R=(64, -10, 8), Forearm_R=(72, 0, 8), Hand_R=(68, 0, 4)),
        18: _merge(idle_0, Chest=(-14, 0, 6), UpperArm_R=(58, -10, 8), Forearm_R=(68, 0, 8)),
        24: idle_0,
    })

    # Sit_Stir_Coffee (60f, cycle: seated at table, stirs cup then takes a sip)
    sit_tbl = {
        "Hips": ((4, 0, 0), (0, -0.04, -0.38)), "Spine": (-4, 0, 0), "Chest": (-6, 0, 0), "Head": (-8, 0, 0),
        "Thigh_L": (86, 6, 0), "Shin_L": (4, 0, 0), "Thigh_R": (86, -6, 0), "Shin_R": (4, 0, 0),
        "UpperArm_L": (42, 12, -12), "Forearm_L": (88, 2, -20), "Hand_L": (84, 0, -14),
        "UpperArm_R": (46, -12, 12), "Forearm_R": (92, -2, 20), "Hand_R": (88, 0, 14),
    }
    stir_1 = _merge(sit_tbl, UpperArm_R=(48, -14, 8), Forearm_R=(98, 4, 16), Hand_R=(92, 6, 14))
    stir_2 = _merge(sit_tbl, UpperArm_R=(44, -10, 16), Forearm_R=(88, -4, 24), Hand_R=(84, -6, 20))
    sip_up = _merge(sit_tbl, Chest=(-2, 0, 0), Head=(4, 0, 0),
                    UpperArm_R=(66, -14, 14), Forearm_R=(138, -8, 24), Hand_R=(142, 0, 18))
    bake("Sit_Stir_Coffee", {0: sit_tbl, 10: stir_1, 18: stir_2, 26: stir_1, 40: sip_up, 48: sip_up, 60: sit_tbl})

    # Drink_Thermos (40f) & Clink_Mugs (26f)
    bake("Drink_Thermos", {
        0: idle_0,
        14: _merge(idle_0, Chest=(2, 0, 2), Head=(12, 0, -2), UpperArm_R=(74, -14, 16), Forearm_R=(138, -14, 24), Hand_R=(142, 0, 18)),
        26: _merge(idle_0, Chest=(4, 0, 2), Head=(16, 0, -2), UpperArm_R=(78, -14, 16), Forearm_R=(142, -14, 24), Hand_R=(146, 0, 18)),
        40: idle_0,
    })
    bake("Clink_Mugs", {
        0: idle_0,
        10: _merge(idle_0, Chest=(-4, 0, 4), Head=(2, 0, -2), UpperArm_R=(72, -12, 8), Forearm_R=(94, 0, 14), Hand_R=(90, 0, 10)),
        15: _merge(idle_0, Chest=(-2, 0, 4), Head=(-4, 0, -2), UpperArm_R=(74, -12, 6), Forearm_R=(98, 0, 12)),
        26: idle_0,
    })

    # Wipe_Hands_Rag (45f, cycle)
    whr_a = _merge(idle_0, Chest=(-6, 0, 0), Head=(-12, 0, 0),
                   UpperArm_L=(38, 12, -14), Forearm_L=(88, 4, -26), Hand_L=(86, 0, -20),
                   UpperArm_R=(42, -12, 14), Forearm_R=(96, -4, 24), Hand_R=(92, 0, 18))
    whr_b = _merge(whr_a, Forearm_L=(96, 4, -22), Forearm_R=(86, -4, 28))
    bake("Wipe_Hands_Rag", {0: whr_a, 11: whr_b, 22: whr_a, 33: whr_b, 45: whr_a})

    # Wipe_Face_Soot (34f: right forearm clears forehead smoothly without clipping)
    bake("Wipe_Face_Soot", {
        0: idle_0,
        10: _merge(idle_0, Chest=(-2, 0, 4), Head=(4, 4, -6), UpperArm_R=(76, -18, 14), Forearm_R=(142, -12, 26), Hand_R=(138, 0, 22)),
        20: _merge(idle_0, Chest=(-2, 0, -2), Head=(2, -4, 6), UpperArm_R=(82, -12, 22), Forearm_R=(146, -6, 34), Hand_R=(142, 0, 28)),
        34: idle_0,
    })

    # Hold_Paper_Fidget (45f, cycle)
    hpf_a = _merge(pci_a, Head=(-14, 2, 4), UpperArm_L=(42, 12, -14), Forearm_L=(90, 2, -22))
    hpf_b = _merge(hpf_a, Hips=((0, -2, -2), (-0.008, 0, 0.004)), Head=(-16, -2, -6), Hand_R=(86, -6, 18), Hand_L=(86, 6, -18))
    bake("Hold_Paper_Fidget", {0: hpf_a, 22: hpf_b, 45: hpf_a})

    # Slide_Folder_Table (26f)
    bake("Slide_Folder_Table", {
        0: sit_tbl,
        11: _merge(sit_tbl, Spine=(-10, 0, 6), Chest=(-16, 0, 8), UpperArm_R=(76, -10, 10), Forearm_R=(82, 0, 10), Hand_R=(68, 0, 6)),
        26: sit_tbl,
    })

    # Throw_Prop_Dismiss (24f)
    bake("Throw_Prop_Dismiss", {
        0: idle_0,
        6: _merge(idle_0, Chest=(2, 0, -8), UpperArm_R=(26, -14, 14), Forearm_R=(96, -8, 22)),
        14: _merge(idle_0, Chest=(-4, 0, 8), Head=(0, 0, -6), UpperArm_R=(64, -36, -10), Forearm_R=(74, -28, -12), Hand_R=(78, -24, -14)),
        24: idle_0,
    })

    # Kneel_Inspect_Debris (50f: drop to one knee, inspect ashes, pick up cap from ground, stand)
    kid_down = {
        "Hips": ((-12, 0, 0), (0, 0, -0.40)), "Spine": (-18, 0, 4), "Chest": (-26, 0, 6), "Head": (-22, 0, 0),
        "Thigh_L": (84, 6, 4), "Shin_L": (-4, 0, 0), "Thigh_R": (-8, -6, -4), "Shin_R": (-88, 0, 0),
        "UpperArm_R": (72, -10, 6), "Forearm_R": (80, 0, 8), "Hand_R": (64, 0, 4),
        "UpperArm_L": (32, 14, -6), "Forearm_L": (64, 4, -10),
    }
    kid_grab = _merge(kid_down, Spine=(-24, 0, 6), Chest=(-34, 0, 8), Head=(-28, 0, 0),
                      UpperArm_R=(88, -8, 6), Forearm_R=(66, 0, 6), Hand_R=(48, 0, 4))
    kid_rise = _merge(idle_0, Hips=((-4, 0, 0), (0, 0, -0.06)), Chest=(-8, 0, 0), Head=(-10, 0, 0),
                      UpperArm_R=(44, -12, 8), Forearm_R=(88, 0, 14), Hand_R=(82, 0, 10))
    bake("Kneel_Inspect_Debris", {0: idle_0, 12: kid_down, 22: kid_down, 30: kid_grab, 40: kid_rise, 50: idle_0})

    # Makeup_Spy_Snap (45f: Alya checks mirror / fixes hair & lips -> snaps spy photo)
    mk_mir = _merge(idle_0, Head=(4, 4, 8),
                    UpperArm_L=(64, 14, -14), Forearm_L=(128, 6, -24), Hand_L=(122, 0, -18),
                    UpperArm_R=(62, -16, 12), Forearm_R=(144, -8, 22), Hand_R=(140, 0, 18))
    mk_snap = _merge(idle_0, Chest=(-4, 0, 0), Head=(0, 0, 0),
                     UpperArm_L=(76, 10, -14), Forearm_L=(102, 2, -26), Hand_L=(74, 0, -20),
                     UpperArm_R=(76, -10, 14), Forearm_R=(102, -2, 26), Hand_R=(74, 0, 20))
    bake("Makeup_Spy_Snap", {0: idle_0, 11: mk_mir, 22: _merge(mk_mir, Head=(2, -4, 4)), 33: mk_snap, 45: idle_0})

    # Adjust_Collar_Intimate (32f: two hands gently adjusting partner's jacket collar)
    aci_0 = _merge(idle_0, Hips=((-2, 0, 0), (0, 0.02, -0.01)), Chest=(-4, 0, 0), Head=(2, 4, 0),
                   UpperArm_L=(74, 10, -14), Forearm_L=(104, 2, -22), Hand_L=(98, 0, -16),
                   UpperArm_R=(74, -10, 14), Forearm_R=(104, -2, 22), Hand_R=(98, 0, 16))
    aci_1 = _merge(aci_0, UpperArm_L=(78, 12, -12), Forearm_L=(108, 2, -18), UpperArm_R=(78, -12, 12), Forearm_R=(108, -2, 18))
    bake("Adjust_Collar_Intimate", {0: idle_0, 11: aci_0, 21: aci_1, 32: idle_0})

    return recorded


def export_master_rig_glb(arm_obj: bpy.types.Object) -> List[str]:
    """Attach canonical Oleg mesh onto master HumanoidRig and export all 159 NLA animations to GLB."""
    # Build OlegMesh onto a temporary rig, then rebind it cleanly onto master arm_obj
    temp_arm, temp_meshes = build_char_oleg(export=False)
    oleg_mesh = temp_meshes[0]
    for mod in list(oleg_mesh.modifiers):
        if mod.type == "ARMATURE":
            mod.object = arm_obj
    oleg_mesh.parent = arm_obj
    # Scale Oleg mesh vertex positions slightly to match canonical 1.78m HumanoidRig (1.78 / 1.80)
    s_norm = 1.78 / 1.80
    for v in oleg_mesh.data.vertices:
        v.co *= s_norm
    oleg_mesh.data.update()
    bpy.data.objects.remove(temp_arm, do_unlink=True)

    apply_scale_rotation(arm_obj)
    apply_scale_rotation(oleg_mesh)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    oleg_mesh.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    MASTER_GLB_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(MASTER_GLB_PATH),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips_merged_animation_name="",
        export_anim_slide_to_zero=True,
        export_optimize_animation_size=False,
        export_image_format="AUTO",
    )
    print(f"[EXPORTED MASTER GLB] {MASTER_GLB_PATH}")

    # Parse GLB JSON chunk directly to verify every exported animation name!
    raw = MASTER_GLB_PATH.read_bytes()
    magic, version, _length = struct.unpack_from("<III", raw, 0)
    chunk_len, chunk_type = struct.unpack_from("<II", raw, 12)
    assert magic == 0x46546C67 and chunk_type == 0x4E4F534A, "Invalid GLB header"
    gltf = json.loads(raw[20 : 20 + chunk_len].decode("utf-8"))
    anim_names = [a.get("name", "") for a in gltf.get("animations", [])]
    print(f"[GLB VERIFIED] animations in humanoid_rig_master.glb: {len(anim_names)}")
    return anim_names


def generate_final_master_bundle() -> List[str]:
    """Build Pack 1 + Pack 2 + Pack 3 (159 clips), save master_animations.blend, and export humanoid_rig_master.glb."""
    clear_scene()
    setup_scene_units(fps=30)
    arm_obj = create_humanoid_rig("HumanoidRig")

    r1 = build_pack1_animations(arm_obj)
    r2 = build_pack2_animations(arm_obj)
    r3 = build_pack3_animations(arm_obj)
    print(f"[MASTER BANK] Pack1={len(r1)} + Pack2={len(r2)} + Pack3={len(r3)} => Total Actions={len(bpy.data.actions)}, NLA Tracks={len(arm_obj.animation_data.nla_tracks)}")

    MASTER_ANIM_BLEND.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(MASTER_ANIM_BLEND))
    print(f"[SAVED BLEND] {MASTER_ANIM_BLEND}")

    anim_names = export_master_rig_glb(arm_obj)
    return anim_names
