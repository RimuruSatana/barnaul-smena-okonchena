"""Pack 2 (33 animations: vehicles, Drive-By, heist/hacking, tactical actions) at 30 FPS.

Appends Pack 2 alongside Pack 1 (75 + 33 = 108 clips total) onto HumanoidRig
and saves assets/blender/master_animations.blend.
"""
from typing import Dict

import bpy

from blender_anim_pack1 import MASTER_ANIM_BLEND, _merge, build_pack1_animations
from blender_common import clear_scene
from blender_rig_helpers import create_humanoid_rig, make_action, setup_scene_units


def build_pack2_animations(arm_obj: bpy.types.Object) -> Dict[str, tuple]:
    """Bake all 33 Pack-2 animations onto arm_obj and return expected frame ranges."""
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

    # ==================================================================
    # 1. VEHICLE ENTRY/EXIT, DRIVING, TRAM & DRIVE-BY (21 clips)
    # ==================================================================

    drv_a = {
        "Hips": ((8, 0, 0), (0, -0.05, -0.36)), "Spine": (6, 0, 0), "Chest": (4, 0, 0), "Head": (0, 0, 2),
        "Thigh_L": (86, 6, 0), "Shin_L": (8, 0, 0), "Foot_L": (-8, 0, 0),
        "Thigh_R": (86, -6, 0), "Shin_R": (8, 0, 0), "Foot_R": (-8, 0, 0),
        "UpperArm_L": (56, 8, -10), "Forearm_L": (82, 0, -14), "Hand_L": (84, 0, -10),
        "UpperArm_R": (56, -8, 10), "Forearm_R": (82, 0, 14), "Hand_R": (84, 0, 10),
    }
    drv_b = _merge(
        drv_a,
        Chest=(4, 1, -2), Head=(1, 0, -3),
        UpperArm_L=(60, 8, -5), Forearm_L=(85, 0, -10),
        UpperArm_R=(52, -8, 15), Forearm_R=(79, 0, 18),
    )
    bake("Drive_Idle", {0: drv_a, 30: drv_b, 60: drv_a})

    # Drive_OneHand (60f: left hand high on wheel, right hand resting on gearshift)
    drv1_a = _merge(
        drv_a,
        Chest=(6, -2, -4), Head=(1, -2, 4),
        UpperArm_L=(68, 6, -14), Forearm_L=(98, 0, -22), Hand_L=(94, 0, -16),
        UpperArm_R=(34, -12, 6), Forearm_R=(64, -4, 14), Hand_R=(52, 0, 10),
    )
    drv1_b = _merge(drv1_a, Chest=(7, -1, -2), UpperArm_L=(70, 8, -10), Forearm_R=(68, -4, 10))
    bake("Drive_OneHand", {0: drv1_a, 30: drv1_b, 60: drv1_a})

    # Drive_Intense_Grit (45f: leaned toward steering wheel, tight grip, high speed)
    drvi_a = _merge(
        drv_a,
        Spine=(-8, 0, 0), Chest=(-14, 0, 0), Neck=(-4, 0, 0), Head=(-2, 0, 0),
        UpperArm_L=(52, 12, -14), Forearm_L=(94, 0, -24), Hand_L=(92, 0, -18),
        UpperArm_R=(52, -12, 14), Forearm_R=(94, 0, 24), Hand_R=(92, 0, 18),
    )
    drvi_b = _merge(drvi_a, Chest=(-15, 2, -3), UpperArm_L=(55, 12, -10), UpperArm_R=(49, -12, 18))
    bake("Drive_Intense_Grit", {0: drvi_a, 22: drvi_b, 45: drvi_a})

    # Drive_Talk_Gesture (60f: left hand on wheel, head turns right toward passenger, right gestures)
    drvt_a = _merge(
        drv1_a,
        Chest=(4, 0, -10), Neck=(0, 0, -14), Head=(0, -2, -28),
        UpperArm_R=(46, -14, -10), Forearm_R=(88, -6, -12), Hand_R=(84, 0, -10),
    )
    drvt_b = _merge(drvt_a, Chest=(5, -2, -14), Head=(3, 2, -36), UpperArm_R=(54, -18, -16), Forearm_R=(102, -4, -18))
    bake("Drive_Talk_Gesture", {0: drvt_a, 30: drvt_b, 60: drvt_a})

    # Car_Enter_L (28f) & Car_Exit_L (26f)
    ce_l_grab = {
        "Hips": ((-4, -2, -16), (0, 0.02, -0.02)), "Spine": (-6, -2, -12), "Chest": (-8, -2, -16), "Head": (-2, 0, 10),
        "Thigh_L": (10, 4, 4), "Shin_L": (-12, 0, 0), "Thigh_R": (-4, -4, -4), "Shin_R": (-10, 0, 0),
        "UpperArm_L": (68, 18, -12), "Forearm_L": (86, 10, -10), "Hand_L": (80, 0, -6),
        "UpperArm_R": (14, -8, 6), "Forearm_R": (36, -4, 6),
    }
    ce_l_duck = {
        "Hips": ((-18, -6, -8), (0.04, 0.04, -0.18)), "Spine": (-22, -4, -6), "Chest": (-26, -4, -6), "Head": (-14, -4, 6),
        "Thigh_R": (72, -18, -12), "Shin_R": (-28, 0, 0), "Foot_R": (-10, 0, 0),
        "Thigh_L": (24, 6, 4), "Shin_L": (-32, 0, 0), "Foot_L": (6, 0, 0),
        "UpperArm_L": (54, 24, -14), "Forearm_L": (76, 12, -12),
        "UpperArm_R": (44, -14, 10), "Forearm_R": (78, -6, 12),
    }
    ce_l_sit = _merge(drv_a, Hips=((4, 0, 0), (0, 0, -0.32)), UpperArm_L=(58, 18, -8), Forearm_L=(84, 6, -12))
    bake("Car_Enter_L", {0: idle_0, 8: ce_l_grab, 18: ce_l_duck, 28: ce_l_sit})
    bake("Car_Exit_L", {0: ce_l_sit, 9: ce_l_duck, 18: ce_l_grab, 26: idle_0})

    # Car_Enter_R (28f) & Car_Exit_R (26f) - mirrored passenger entry/exit
    ce_r_grab = {
        "Hips": ((-4, 2, 16), (0, 0.02, -0.02)), "Spine": (-6, 2, 12), "Chest": (-8, 2, 16), "Head": (-2, 0, -10),
        "Thigh_R": (10, -4, -4), "Shin_R": (-12, 0, 0), "Thigh_L": (-4, 4, 4), "Shin_L": (-10, 0, 0),
        "UpperArm_R": (68, -18, 12), "Forearm_R": (86, -10, 10), "Hand_R": (80, 0, 6),
        "UpperArm_L": (14, 8, -6), "Forearm_L": (36, 4, -6),
    }
    ce_r_duck = {
        "Hips": ((-18, 6, 8), (-0.04, 0.04, -0.18)), "Spine": (-22, 4, 6), "Chest": (-26, 4, 6), "Head": (-14, 4, -6),
        "Thigh_L": (72, 18, 12), "Shin_L": (-28, 0, 0), "Foot_L": (-10, 0, 0),
        "Thigh_R": (24, -6, -4), "Shin_R": (-32, 0, 0), "Foot_R": (6, 0, 0),
        "UpperArm_R": (54, -24, 14), "Forearm_R": (76, -12, 12),
        "UpperArm_L": (44, 14, -10), "Forearm_L": (78, 6, -12),
    }
    pass_0 = {
        "Hips": ((8, 0, 0), (0, -0.05, -0.36)), "Spine": (4, 0, 0), "Chest": (2, 0, -2), "Head": (0, 0, -4),
        "Thigh_L": (86, 6, 0), "Shin_L": (8, 0, 0), "Foot_L": (-8, 0, 0),
        "Thigh_R": (86, -6, 0), "Shin_R": (8, 0, 0), "Foot_R": (-8, 0, 0),
        "UpperArm_L": (24, 10, -6), "Forearm_L": (56, 2, -18), "Hand_L": (46, 0, -12),
        "UpperArm_R": (24, -10, 6), "Forearm_R": (58, -2, 18), "Hand_R": (48, 0, 12),
    }
    ce_r_sit = _merge(pass_0, Hips=((4, 0, 0), (0, 0, -0.32)))
    bake("Car_Enter_R", {0: idle_0, 8: ce_r_grab, 18: ce_r_duck, 28: ce_r_sit})
    bake("Car_Exit_R", {0: ce_r_sit, 9: ce_r_duck, 18: ce_r_grab, 26: idle_0})

    # Vault_Hood_Enter_Car (32f: hip slide vault over hood -> drop into passenger seat, action scene with Alya!)
    vh_plant = {
        "Hips": ((-14, 4, -12), (0, 0.04, -0.08)), "Spine": (-18, 4, -14), "Chest": (-24, 4, -16), "Head": (0, 0, 10),
        "UpperArm_L": (58, 16, -6), "Forearm_L": (64, 8, -4), "Hand_L": (20, 0, 0),
        "UpperArm_R": (16, -24, 10), "Forearm_R": (56, -10, 12),
        "Thigh_L": (48, 8, 4), "Shin_L": (-46, 0, 0), "Thigh_R": (12, -10, -4), "Shin_R": (-54, 0, 0),
    }
    vh_slide = {
        "Hips": ((-18, 28, -22), (0.06, 0.08, 0.22)), "Spine": (-20, 20, -15), "Chest": (-22, 12, -10), "Head": (-8, 4, 8),
        "UpperArm_L": (48, 22, 0), "Forearm_L": (56, 12, 0), "Hand_L": (20, 0, 0),
        "UpperArm_R": (-8, -26, 12), "Forearm_R": (26, -18, 12),
        "Thigh_L": (34, 42, 16), "Shin_L": (-56, 0, 0), "Thigh_R": (22, 32, 12), "Shin_R": (-48, 0, 0),
    }
    vh_drop = {
        "Hips": ((4, 8, 6), (0.02, -0.02, -0.26)), "Spine": (-8, 4, 4), "Chest": (-12, 2, 2), "Head": (-6, 0, 0),
        "Thigh_L": (78, 8, 4), "Shin_L": (-10, 0, 0), "Thigh_R": (74, -8, -4), "Shin_R": (-10, 0, 0),
        "UpperArm_L": (34, 18, -10), "Forearm_L": (76, 6, -14), "UpperArm_R": (36, -18, 10), "Forearm_R": (78, -6, 14),
    }
    bake("Vault_Hood_Enter_Car", {0: idle_0, 7: vh_plant, 16: vh_slide, 25: vh_drop, 32: pass_0})

    # Car_Hotwire (45f, cycle: seated driver hunched down working under steering column)
    hw_0 = _merge(
        drv_a,
        Hips=((4, 0, 0), (0, -0.04, -0.36)), Spine=(-18, 0, 0), Chest=(-28, 0, 2), Neck=(-14, 0, 0), Head=(-22, 0, 2),
        UpperArm_L=(38, 10, -14), Forearm_L=(74, 4, -22), Hand_L=(68, 0, -16),
        UpperArm_R=(42, -10, 14), Forearm_R=(78, -4, 22), Hand_R=(72, 0, 16),
    )
    hw_1 = _merge(hw_0, Chest=(-26, 2, -4), UpperArm_L=(44, 10, -10), Forearm_L=(86, 4, -18), UpperArm_R=(36, -10, 18), Forearm_R=(70, -4, 26))
    hw_2 = _merge(hw_0, Chest=(-29, -2, 6), UpperArm_L=(34, 10, -18), Forearm_L=(68, 4, -26), UpperArm_R=(46, -10, 10), Forearm_R=(88, -4, 18))
    bake("Car_Hotwire", {0: hw_0, 15: hw_1, 30: hw_2, 45: hw_0})

    # Pick_Car_Lock (45f, cycle: standing sideways near door, picking lock + looking around)
    pl_0 = {
        "Hips": ((-4, 2, 10), (0, 0, -0.04)), "Spine": (-8, 2, 14), "Chest": (-12, 2, 18), "Neck": (0, 0, -12), "Head": (-2, 0, -24),
        "Thigh_L": (14, 6, 4), "Shin_L": (-16, 0, 0), "Thigh_R": (-4, -6, -4), "Shin_R": (-14, 0, 0),
        "UpperArm_R": (46, -10, 12), "Forearm_R": (88, -2, 20), "Hand_R": (82, 0, 14),
        "UpperArm_L": (42, 10, -10), "Forearm_L": (84, 2, -18), "Hand_L": (78, 0, -12),
    }
    pl_look = _merge(pl_0, Head=(4, 0, 36), Forearm_R=(92, -4, 16), Forearm_L=(80, 4, -20))
    bake("Pick_Car_Lock", {0: pl_0, 15: pl_look, 30: _merge(pl_0, Head=(-4, 0, -32), Forearm_R=(84, 0, 24)), 45: pl_0})

    # Car_Passenger_Idle (60f, cycle)
    pass_1 = _merge(pass_0, Chest=(3, 1, 2), Head=(2, 2, -14), UpperArm_R=(26, -12, 6))
    bake("Car_Passenger_Idle", {0: pass_0, 30: pass_1, 60: pass_0})

    # Car_Passenger_LeanOut_Aim (36f: KEY DRIVE-BY SWITCH! Hips stay planted on seat, zero Hips twist;
    # Spine -> Chest -> Neck -> Head progress monotonically right-rearward out +X window with both arms aiming)
    lean_aim = {
        "Hips": ((6, 4, -8), (0.06, -0.04, -0.34)),   # planted on seat, NO pelvic twist!
        "Spine": (4, 12, -26),
        "Chest": (2, 22, -52),
        "Neck": (2, 16, -74),
        "Head": (0, 8, -98),
        "Thigh_L": (84, 6, 0), "Shin_L": (8, 0, 0), "Foot_L": (-8, 0, 0),
        "Thigh_R": (84, -6, -4), "Shin_R": (8, 0, 0), "Foot_R": (-8, 0, 0),
        # rx=+86 swings arm forward, rz=-105 yaws it cleanly out +X (right window, slightly rearward)
        "UpperArm_R": (86, 0, -105), "Forearm_R": (88, 0, -105), "Hand_R": (88, 0, -105),
        "UpperArm_L": (82, 0, -78), "Forearm_L": (88, 0, -116), "Hand_L": (88, 0, -105),
    }
    lean_aim_hold = _merge(
        lean_aim,
        Chest=(3, 23, -52),
        UpperArm_R=(87.5, 0, -105),
        UpperArm_L=(83.5, 0, -78),
    )
    bake("Car_Passenger_LeanOut_Aim", {0: pass_0, 14: lean_aim, 25: lean_aim_hold, 36: lean_aim})

    # Car_Passenger_LeanOut_Fire (12f: recoil kick from lean_aim pose)
    lean_kick = _merge(
        lean_aim,
        Chest=(6, 18, -48),
        Head=(4, 6, -96),
        UpperArm_R=(102, 0, -105), Forearm_R=(108, 0, -105), Hand_R=(112, 0, -105),
        UpperArm_L=(94, 0, -78), Forearm_L=(102, 0, -116),
    )
    bake("Car_Passenger_LeanOut_Fire", {0: lean_aim, 3: lean_kick, 8: lean_aim_hold, 12: lean_aim})

    # Car_Passenger_Duck (20f: sharp duck down toward knees under gunfire)
    duck_low = _merge(
        pass_0,
        Hips=((0, 0, 0), (0, -0.04, -0.36)),
        Spine=(-28, 0, 0), Chest=(-48, 0, 0), Neck=(-24, 0, 0), Head=(-38, 0, 6),
        UpperArm_L=(62, 16, -18), Forearm_L=(124, 4, -26),
        UpperArm_R=(62, -16, 18), Forearm_R=(124, -4, 26),
    )
    bake("Car_Passenger_Duck", {0: pass_0, 7: duck_low, 14: duck_low, 20: pass_0})

    # Truck_Back_Aim_Fire (45f, cycle: kneeling on one knee at Gazelle rear tailgate firing rearward)
    trk_0 = {
        "Hips": ((-6, 0, -12), (0, 0, -0.38)), "Spine": (-8, 0, 8), "Chest": (-10, 0, 18), "Head": (-2, -4, 0),
        "Thigh_L": (84, 6, 4), "Shin_L": (-4, 0, 0), "Foot_L": (-4, 0, 0),
        "Thigh_R": (-8, -6, -6), "Shin_R": (-88, 0, 0), "Foot_R": (-16, 0, 0),
        "UpperArm_R": (56, -18, 12), "Forearm_R": (96, 0, 22), "Hand_R": (90, 0, 10),
        "UpperArm_L": (64, 12, -22), "Forearm_L": (86, 0, -34), "Hand_L": (86, 0, -22),
    }
    trk_fire = _merge(trk_0, Chest=(-4, 0, 18), UpperArm_R=(66, -18, 12), Forearm_R=(106, 0, 22), UpperArm_L=(72, 12, -22))
    bake("Truck_Back_Aim_Fire", {0: trk_0, 10: trk_fire, 18: trk_0, 30: trk_fire, 45: trk_0})

    # Sit_Tram_Window (60f, cycle)
    st_a = {
        "Hips": ((6, 0, 0), (0, -0.04, -0.38)), "Spine": (4, -1, 2), "Chest": (2, -2, 6), "Neck": (0, 0, 12), "Head": (-2, -2, 28),
        "Thigh_L": (88, 6, 4), "Shin_L": (2, 0, 0), "Foot_L": (-2, 0, 0),
        "Thigh_R": (88, -6, -4), "Shin_R": (4, 0, 0), "Foot_R": (-2, 0, 0),
        "UpperArm_L": (34, 24, -6), "Forearm_L": (78, 12, -20), "Hand_L": (72, 0, -14),
        "UpperArm_R": (24, -8, 10), "Forearm_R": (62, -4, 22), "Hand_R": (56, 0, 18),
    }
    st_b = _merge(st_a, Spine=(5, 1, 3), Chest=(3, 1, 8), Head=(0, 1, 34), UpperArm_L=(36, 24, -6))
    st_c = _merge(st_a, Spine=(3, -2, 1), Chest=(1, -3, 4), Head=(-3, -3, 22))
    bake("Sit_Tram_Window", {0: st_a, 20: st_b, 40: st_c, 60: st_a})

    # Car_Crash_Stagger_Exit (38f: stumbling out holding shoulder -> straightening up)
    bake("Car_Crash_Stagger_Exit", {
        0: ce_l_sit,
        11: {"Hips": ((-14, 8, -10), (0.04, 0.04, -0.16)), "Spine": (-18, 8, -6), "Chest": (-22, 10, 4), "Head": (-14, 4, 8),
             "Thigh_L": (42, 6, 4), "Shin_L": (-40, 0, 0), "Thigh_R": (18, -8, -4), "Shin_R": (-34, 0, 0),
             "UpperArm_R": (32, -16, 12), "Forearm_R": (118, -10, 34), "Hand_R": (112, 0, 26),
             "UpperArm_L": (18, 22, 0), "Forearm_L": (36, 10, 0)},
        24: {"Hips": ((-6, 4, 4), (-0.03, 0.02, -0.05)), "Spine": (-8, 4, 2), "Chest": (-10, 4, 6), "Head": (-4, 0, 4),
             "Thigh_L": (14, 4, 2), "Shin_L": (-14, 0, 0), "Thigh_R": (-6, -4, -2), "Shin_R": (-12, 0, 0),
             "UpperArm_R": (26, -14, 10), "Forearm_R": (106, -8, 30), "UpperArm_L": (12, 14, 0), "Forearm_L": (24, 4, 0)},
        38: idle_0,
    })

    # Dive_Through_Glass_Sync (30f: launch head/shoulder forward-up -> mid-air dive -> tuck landing roll)
    bake("Dive_Through_Glass_Sync", {
        0: {"Hips": ((-10, 0, 0), (0, -0.03, -0.16)), "Spine": (-16, 0, 0), "Chest": (-20, 0, 0),
            "Thigh_L": (40, 4, 0), "Shin_L": (-36, 0, 0), "Thigh_R": (36, -4, 0), "Shin_R": (-34, 0, 0),
            "UpperArm_L": (-28, 12, 0), "Forearm_L": (12, 0, 0), "UpperArm_R": (-28, -12, 0), "Forearm_R": (12, 0, 0)},
        9: {"Hips": ((-56, 6, 8), (0, 0.14, 0.24)), "Spine": (-58, 6, 10), "Chest": (-60, 6, 12), "Head": (-24, 0, -10),
            "Thigh_L": (-32, 4, 0), "Shin_L": (-46, 0, 0), "Thigh_R": (-42, -4, 0), "Shin_R": (-54, 0, 0),
            "UpperArm_L": (64, 14, -18), "Forearm_L": (124, 0, -28), "UpperArm_R": (56, -14, 18), "Forearm_R": (118, 0, 28)},
        19: {"Hips": ((-74, 4, 4), (0, 0.10, -0.34)), "Spine": (-82, 4, 4), "Chest": (-88, 4, 4), "Head": (-62, 0, 0),
             "Thigh_L": (36, 6, 0), "Shin_L": (-86, 0, 0), "Thigh_R": (28, -6, 0), "Shin_R": (-82, 0, 0),
             "UpperArm_L": (54, 18, -14), "Forearm_L": (112, 6, -18), "UpperArm_R": (54, -18, 14), "Forearm_R": (112, -6, 18)},
        30: {"Hips": ((-12, 0, 0), (0, 0, -0.22)), "Spine": (-18, 0, 0), "Chest": (-22, 0, 0),
             "Thigh_L": (52, 6, 0), "Shin_L": (-50, 0, 0), "Thigh_R": (44, -6, 0), "Shin_R": (-48, 0, 0),
             "UpperArm_L": (24, 14, -6), "Forearm_L": (68, 4, -10), "UpperArm_R": (24, -14, 6), "Forearm_R": (68, -4, 10)},
    })

    # Grab_OhShit_Handle (30f: passenger presses into seat & grabs overhead handle with right hand)
    oh_0 = _merge(
        pass_0,
        Hips=((10, -4, 0), (-0.02, -0.06, -0.36)), Spine=(10, -6, 0), Chest=(12, -8, -4), Head=(6, -6, -6),
        UpperArm_R=(138, -26, 8), Forearm_R=(152, -12, 14), Hand_R=(156, 0, 10),
        UpperArm_L=(36, 18, -12), Forearm_L=(88, 4, -22),
    )
    oh_1 = _merge(oh_0, Chest=(14, -12, -6), UpperArm_R=(142, -28, 8))
    bake("Grab_OhShit_Handle", {0: pass_0, 8: oh_0, 18: oh_1, 30: pass_0})

    # Stomp_Gas (18f: right foot stomps gas pedal down, body presses back slightly)
    bake("Stomp_Gas", {
        0: drv_a,
        6: _merge(drv_a, Chest=(10, 0, 0), Head=(4, 0, 0), Thigh_R=(74, -6, 0), Shin_R=(24, 0, 0), Foot_R=(-28, 0, 0)),
        12: _merge(drv_a, Chest=(8, 0, 0), Thigh_R=(78, -6, 0), Shin_R=(18, 0, 0), Foot_R=(-22, 0, 0)),
        18: drv_a,
    })

    # ==================================================================
    # 2. ROBBERY, HACKING & TACTICAL ACTIONS (12 clips)
    # ==================================================================

    # Robbery_Crack (45f, cycle)
    rc_a = {
        "Hips": ((-14, 0, 0), (0, 0, -0.08)), "Spine": (-20, 0, -3), "Chest": (-26, 0, -4), "Head": (-16, 0, 2),
        "Thigh_L": (22, 4, 0), "Shin_L": (-22, 0, 0), "Thigh_R": (20, -4, 0), "Shin_R": (-20, 0, 0),
        "UpperArm_L": (42, 10, -14), "Forearm_L": (86, 0, -24),
        "UpperArm_R": (46, -10, 14), "Forearm_R": (88, 0, 24),
    }
    rc_b = _merge(rc_a, Chest=(-24, 2, 6), Head=(-10, 0, -34), Forearm_L=(98, 4, -14), Forearm_R=(74, -4, 16))
    rc_c = _merge(rc_a, Chest=(-27, -2, -6), Head=(-18, 0, 14), Forearm_L=(78, -2, -22), Forearm_R=(98, 2, 22))
    bake("Robbery_Crack", {0: rc_a, 15: rc_b, 30: rc_c, 45: rc_a})

    # Hack_Panel_Kneel (45f, cycle: kneeling on right knee, working wall electrical panel with screwdriver/USB)
    hk_0 = {
        "Hips": ((-6, 0, 0), (0, 0, -0.38)), "Spine": (-8, 0, 0), "Chest": (-10, 0, 2), "Head": (-4, 0, 0),
        "Thigh_L": (84, 6, 4), "Shin_L": (-4, 0, 0), "Foot_L": (-4, 0, 0),
        "Thigh_R": (-8, -6, -4), "Shin_R": (-88, 0, 0), "Foot_R": (-16, 0, 0),
        "UpperArm_R": (64, -10, 8), "Forearm_R": (104, -2, 16), "Hand_R": (98, 0, 10),
        "UpperArm_L": (54, 10, -12), "Forearm_L": (92, 2, -18), "Hand_L": (88, 0, -12),
    }
    hk_1 = _merge(hk_0, Chest=(-11, 2, -2), UpperArm_R=(68, -12, 4), Forearm_R=(112, 2, 12), Hand_R=(104, 14, 10))
    bake("Hack_Panel_Kneel", {0: hk_0, 15: hk_1, 30: _merge(hk_0, Forearm_R=(98, -6, 20), Hand_R=(92, -12, 12)), 45: hk_0})

    # Laptop_Type_Fast (45f, cycle)
    lt_0 = {
        "Hips": ((-4, 0, 0), (0, 0, -0.02)), "Spine": (-8, 0, 0), "Chest": (-12, 0, 0), "Head": (-18, 0, 0),
        "UpperArm_L": (36, 10, -12), "Forearm_L": (86, 0, -20), "Hand_L": (82, 0, -14),
        "UpperArm_R": (36, -10, 12), "Forearm_R": (86, 0, 20), "Hand_R": (82, 0, 14),
    }
    lt_1 = _merge(lt_0, Forearm_L=(92, 0, -16), Hand_L=(88, 0, -10), Forearm_R=(80, 0, 24), Hand_R=(76, 0, 18))
    lt_2 = _merge(lt_0, Forearm_L=(80, 0, -24), Hand_L=(76, 0, -18), Forearm_R=(92, 0, 16), Hand_R=(88, 0, 10))
    bake("Laptop_Type_Fast", {0: lt_0, 8: lt_1, 16: lt_2, 24: lt_1, 32: lt_2, 45: lt_0})

    # Pry_Crate_Crowbar (36f) & Crowbar_Pry_Trunk (36f)
    pry_in = {
        "Hips": ((-12, 0, -4), (0, 0.04, -0.10)), "Spine": (-18, 0, -4), "Chest": (-24, 0, -6), "Head": (-14, 0, 2),
        "Thigh_L": (26, 6, 4), "Shin_L": (-26, 0, 0), "Thigh_R": (10, -6, -4), "Shin_R": (-18, 0, 0),
        "UpperArm_R": (66, -12, 10), "Forearm_R": (82, 0, 18), "Hand_R": (76, 0, 12),
        "UpperArm_L": (60, 12, -14), "Forearm_L": (80, 0, -22), "Hand_L": (76, 0, -16),
    }
    pry_pull = {
        "Hips": ((12, 0, 6), (0, -0.08, -0.06)), "Spine": (10, 0, 8), "Chest": (14, 0, 12), "Head": (6, 0, -4),
        "Thigh_L": (18, 6, 4), "Shin_L": (-16, 0, 0), "Thigh_R": (-14, -6, -4), "Shin_R": (-24, 0, 0),
        "UpperArm_R": (46, -16, 12), "Forearm_R": (104, 0, 18), "Hand_R": (96, 0, 12),
        "UpperArm_L": (42, 16, -12), "Forearm_L": (100, 0, -18), "Hand_L": (92, 0, -12),
    }
    bake("Pry_Crate_Crowbar", {0: idle_0, 10: pry_in, 22: pry_pull, 30: pry_pull, 36: idle_0})
    bake("Crowbar_Pry_Trunk", {
        0: idle_0,
        10: _merge(pry_in, Spine=(-12, 0, -4), Chest=(-16, 0, -6), UpperArm_R=(78, -12, 10), UpperArm_L=(74, 12, -14)),
        22: _merge(pry_pull, Chest=(16, 0, 10), UpperArm_R=(92, -16, 12), UpperArm_L=(88, 16, -12)),
        36: idle_0,
    })

    # Grab_Briefcase (20f)
    bake("Grab_Briefcase", {
        0: idle_0,
        9: {"Hips": ((-16, 0, 4), (0, 0.04, -0.22)), "Spine": (-24, 0, 6), "Chest": (-32, 0, 8), "Head": (-14, 0, -4),
            "Thigh_L": (42, 6, 4), "Shin_L": (-40, 0, 0), "Thigh_R": (28, -6, -4), "Shin_R": (-34, 0, 0),
            "UpperArm_R": (64, -10, 4), "Forearm_R": (68, 0, 4), "Hand_R": (44, 0, 0),
            "UpperArm_L": (-10, 14, 0), "Forearm_L": (16, 4, 0)},
        20: _merge(idle_0, UpperArm_R=(8, -10, 0), Forearm_R=(14, 0, 0), Hand_R=(4, 0, 0)),
    })

    # Carry_Heavy_Box (32f, cycle) & Put_Down_Heavy (24f)
    chb_0 = {
        "Hips": ((2, -3, 5), (-0.012, 0, -0.02)), "Spine": (4, 1, -2), "Chest": (6, 1, -4), "Head": (-2, 0, 2),
        "Thigh_L": (24, 4, 0), "Shin_L": (-10, 0, 0), "Thigh_R": (-16, -4, 0), "Shin_R": (-28, 0, 0),
        "UpperArm_L": (34, 14, -8), "Forearm_L": (86, 4, -22), "Hand_L": (84, 0, -18),
        "UpperArm_R": (34, -14, 8), "Forearm_R": (86, -4, 22), "Hand_R": (84, 0, 18),
    }
    chb_1 = _merge(chb_0, Hips=((2, 3, -5), (0.012, 0, -0.02)), Spine=(4, -1, 2), Chest=(6, -1, 4),
                   Thigh_R=(24, -4, 0), Shin_R=(-10, 0, 0), Thigh_L=(-16, 4, 0), Shin_L=(-28, 0, 0))
    bake("Carry_Heavy_Box", {0: chb_0, 8: _merge(chb_0, Hips=((2, 0, 0), (0, 0, 0.01))), 16: chb_1, 24: _merge(chb_1, Hips=((2, 0, 0), (0, 0, 0.01))), 32: chb_0})

    bake("Put_Down_Heavy", {
        0: chb_0,
        12: {"Hips": ((-20, 0, 0), (0, -0.02, -0.40)), "Spine": (-26, 0, 0), "Chest": (-32, 0, 0), "Head": (-14, 0, 0),
             "Thigh_L": (78, 8, 0), "Shin_L": (-74, 0, 0), "Thigh_R": (72, -8, 0), "Shin_R": (-70, 0, 0),
             "UpperArm_L": (54, 14, -10), "Forearm_L": (72, 4, -18), "UpperArm_R": (54, -14, 10), "Forearm_R": (72, -4, 18)},
        24: idle_0,
    })

    # Pack_Gear_Trunk (40f: waist-level trunk loading)
    bake("Pack_Gear_Trunk", {
        0: idle_0,
        10: _merge(chb_0, Hips=((-8, 0, 0), (0, 0.02, -0.06)), Spine=(-10, 0, 0), Chest=(-12, 0, 0)),
        22: {"Hips": ((-10, 0, 0), (0, 0.06, -0.08)), "Spine": (-16, 0, 0), "Chest": (-22, 0, 0), "Head": (-12, 0, 0),
             "UpperArm_L": (74, 12, -10), "Forearm_L": (84, 2, -16), "UpperArm_R": (74, -12, 10), "Forearm_R": (84, -2, 16)},
        32: _merge(idle_0, Chest=(-6, 0, 0), UpperArm_L=(28, 10, -4), UpperArm_R=(28, -10, 4)),
        40: idle_0,
    })

    # Detonate_Remote_C4 (26f: plant forward -> step back -> thumb press remote)
    bake("Detonate_Remote_C4", {
        0: idle_0,
        7: {"Hips": ((-12, 0, 0), (0, 0.04, -0.14)), "Spine": (-16, 0, 0), "Chest": (-20, 0, 0),
            "UpperArm_R": (72, -10, 6), "Forearm_R": (80, 0, 8), "UpperArm_L": (-10, 12, 0), "Forearm_L": (18, 0, 0)},
        15: _merge(idle_0, Hips=((4, 0, -6), (0, -0.06, -0.02)), Chest=(2, 0, -4),
                   UpperArm_R=(44, -12, 10), Forearm_R=(96, -2, 18), Hand_R=(92, 0, 12)),
        20: _merge(idle_0, Hips=((4, 0, -6), (0, -0.06, -0.02)), Chest=(2, 0, -4),
                   UpperArm_R=(44, -12, 10), Forearm_R=(102, -2, 18), Hand_R=(84, 10, 12)),
        26: idle_0,
    })

    # Weld_Sparks_Visor (45f, cycle: nod down to drop welding visor, hold torch steadily forward)
    wld_0 = {
        "Hips": ((-4, 0, -8), (0, 0, -0.03)), "Spine": (-8, 0, 6), "Chest": (-12, 0, 12), "Head": (-14, 0, 0),
        "Thigh_L": (16, 4, 4), "Shin_L": (-12, 0, 0), "Thigh_R": (-8, -4, -4), "Shin_R": (-16, 0, 0),
        "UpperArm_R": (64, -12, 10), "Forearm_R": (88, 0, 18), "Hand_R": (84, 0, 12),
        "UpperArm_L": (46, 14, -14), "Forearm_L": (92, 4, -22), "Hand_L": (86, 0, -16),
    }
    wld_nod = _merge(wld_0, Head=(-26, 0, 0))
    bake("Weld_Sparks_Visor", {0: wld_0, 8: wld_nod, 18: wld_0, 32: _merge(wld_0, Chest=(-12, 0, 15), UpperArm_R=(66, -12, 6)), 45: wld_0})

    # Binoculars_Scan (45f, cycle: holding binoculars up to eyes, scanning left <-> right)
    bin_0 = {
        "Hips": ((0, 0, 0), (0, 0, 0)), "Spine": (-2, 0, 0), "Chest": (-2, 0, 0), "Head": (4, 0, 0),
        "UpperArm_L": (76, 12, -16), "Forearm_L": (148, 2, -26), "Hand_L": (146, 0, -18),
        "UpperArm_R": (76, -12, 16), "Forearm_R": (148, -2, 26), "Hand_R": (146, 0, 18),
    }
    bin_l = _merge(bin_0, Chest=(-2, 0, 14), Neck=(2, 0, 18), Head=(4, 0, 26),
                   UpperArm_L=(76, 12, 6), Forearm_L=(148, 2, -4), UpperArm_R=(76, -12, 34), Forearm_R=(148, -2, 42))
    bin_r = _merge(bin_0, Chest=(-2, 0, -14), Neck=(2, 0, -18), Head=(4, 0, -26),
                   UpperArm_L=(76, 12, -34), Forearm_L=(148, 2, -42), UpperArm_R=(76, -12, -6), Forearm_R=(148, -2, 4))
    bake("Binoculars_Scan", {0: bin_0, 14: bin_l, 30: bin_r, 45: bin_0})

    return recorded


def generate_master_all_animations(save_blend: bool = True) -> bpy.types.Object:
    clear_scene()
    setup_scene_units(fps=30)
    arm_obj = create_humanoid_rig("HumanoidRig")
    r1 = build_pack1_animations(arm_obj)
    r2 = build_pack2_animations(arm_obj)
    print(f"[MASTER ANIMATIONS] Pack1={len(r1)} + Pack2={len(r2)} => Total Actions={len(bpy.data.actions)}, NLA Tracks={len(arm_obj.animation_data.nla_tracks)}")

    if save_blend:
        MASTER_ANIM_BLEND.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=str(MASTER_ANIM_BLEND))
        print(f"[SAVED] {MASTER_ANIM_BLEND}")
    return arm_obj
