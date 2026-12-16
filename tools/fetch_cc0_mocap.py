"""Download CC0 real motion-capture humanoid .glb clips from Mesh2Motion (CC0 art/animations).

Source: https://github.com/Mesh2Motion/mesh2motion-app (static/assets/human/animations/)
All downloaded files are stored in assets/mocap/ for retargeting onto assets/blender/humanoid_rig.glb.
"""
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MOCAP_DIR = ROOT / "assets" / "mocap"
BASE_URL = "https://raw.githubusercontent.com/Mesh2Motion/mesh2motion-app/main/static/assets/human/animations"

# local filename stem (matches import_mocap_animations.py) -> remote filename in Mesh2Motion
CLIPS = {
    # Locomotion (idle / walk / jog / run / sprint / strafe / turns / jumps / crouch)
    "idle": "idle-subtle.glb",
    "walk": "walk.glb",
    "walk_bwd": "walk-backwards.glb",
    "strafe_l": "strafe-left.glb",
    "strafe_r": "strafe-right.glb",
    "jog": "jog.glb",
    "run": "jog.glb",
    "sprint": "sprint.glb",
    "turn_180_pivot": "turn-left-180.glb",
    "jump": "jump-start.glb",
    "fall_loop": "jump-air.glb",
    "land_soft": "jump-land.glb",
    "land_heavy": "land-three-point.glb",
    "crouch_idle": "crouch-idle.glb",
    "crouch_walk": "crouch-walk.glb",
    # Melee & combat reactions
    "punch_combo_1": "punch-jab.glb",
    "punch_combo_2": "punch-cross.glb",
    "punch_combo_3": "melee-hook.glb",
    "hit_react": "hit-chest.glb",
    "death": "death-a.glb",
    # Driving & sitting
    "drive_idle": "driving.glb",
    "sit_tram_window": "sitting-idle.glb",
    # Weapon locomotion & handling (upper body still refined by WeaponPoseModifier IK!)
    "pistol_idle": "pistol-idle.glb",
    "pistol_aim": "pistol-idle-aim.glb",
    "pistol_shoot": "pistol-shoot.glb",
    "pistol_reload": "pistol-reload.glb",
    "pistol_walk": "pistol-walk.glb",
    "rifle_idle": "rifle-idle.glb",
    "rifle_fire": "rifle-fire.glb",
    "rifle_reload": "rifle-reload.glb",
    "rifle_walk": "rifle-walk.glb",
    "rifle_run": "rifle-run.glb",
    # NPC / Ambient / Panic
    "panic_flee": "sprint.glb",
    "talk_idle": "idle-talking.glb",
    "phone_talk": "idle-talkingphone.glb",
}


def main() -> None:
    MOCAP_DIR.mkdir(parents=True, exist_ok=True)
    ok = 0
    for local_stem, remote_name in CLIPS.items():
        dst = MOCAP_DIR / f"{local_stem}.glb"
        if dst.exists() and dst.stat().st_size > 4096:
            print(f"[FETCH] Cached: {dst.name} ({dst.stat().st_size // 1024} KB)")
            ok += 1
            continue
        url = f"{BASE_URL}/{remote_name}"
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "BarnaulGameMocapFetcher/1.0"})
            with urllib.request.urlopen(req, timeout=25) as resp:
                data = resp.read()
            dst.write_bytes(data)
            print(f"[FETCH] Downloaded: {remote_name} -> {dst.name} ({len(data) // 1024} KB)")
            ok += 1
        except Exception as exc:
            print(f"[FETCH] FAILED {remote_name}: {exc}")
    print(f"[FETCH] Done: {ok}/{len(CLIPS)} CC0 mocap clips ready in {MOCAP_DIR}")


if __name__ == "__main__":
    main()
