# Mixamo / Mocap пайплайн для «Барнаул: Смена окончена»

Сюда (`assets/mocap/`) можно положить любые бесплатные motion-capture анимации (например, с **Mixamo.com**: формат `FBX (.fbx)`, `Without Skin`, `30 FPS`, галочка **In Place**) и одной командой автоматически перенести их на наш 17-костный риг `assets/blender/humanoid_rig.glb` без поломки оружия, IK и 20 кат-сцен.

## Рекомендуемые имена файлов
Положи `.fbx` или `.bvh` файлы с этими именами (можно хоть по одному — заменятся только те клипы, которые ты положил):
- `idle.fbx` — Breathing Idle
- `walk.fbx` — Walking (In Place)
- `walk_bwd.fbx` — Walking Backwards (In Place)
- `strafe_l.fbx` / `strafe_r.fbx` — Walk Strafe Left / Right (In Place)
- `jog.fbx` — Jogging (In Place)
- `run.fbx` — Running (In Place)
- `run_bwd.fbx` — Run Backward (In Place)
- `run_strafe_l.fbx` / `run_strafe_r.fbx` — Run Strafe Left / Right (In Place)
- `sprint.fbx` — Fast Run / Sprint (In Place)
- `sprint_stop_skid.fbx` — Run To Stop
- `turn_180_pivot.fbx` — Running Turn 180
- `jump.fbx` / `fall_loop.fbx` / `land_soft.fbx` / `land_heavy.fbx`
- `punch_combo_1.fbx` / `punch_combo_2.fbx` / `punch_combo_3.fbx`
- `hit_react.fbx` / `death.fbx`
- `car_enter_l.fbx` / `car_exit_l.fbx` / `drive_idle.fbx`

## Команда ретаргетинга
```powershell
& "D:\SteamLibrary\steamapps\common\Blender\blender.exe" -b --python tools/import_mocap_animations.py
```
После этого Godot автоматически подхватит обновлённый `assets/blender/humanoid_rig.glb`.
