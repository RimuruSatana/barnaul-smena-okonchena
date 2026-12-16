# Карта проекта: Барнаул: Смена окончена

- **Стек:** Godot 4.7.2 (GDScript, Forward Plus, 3D), нативный Rust GDExtension (`rust/barnaul_native/` → `addons/barnaul_native/bin/barnaul_native.dll`, `godot 0.5.6` + `rayon 1.12.0`), ассеты Blender (`.glb`), Python-скрипты генерации ассетов и аудио.
- **Точки входа:**
  - `project.godot` — конфиг, Autoload-синглтоны, слои физики (1–6), управление, Occlusion Culling (512 лучей/поток), многопоточный spatial cull (`>=256`), multi-threaded Navigation/WorkerThreadPool, `thread_model=1` (Safe) и `graphics_quality_tier` (0..3).
  - `scenes/menu/main_menu.tscn` (`main_menu.gd`) — минималистичное Главное меню в стиле GTA 6 (`ИГРА | НАСТРОЙКИ | УПРАВЛЕНИЕ`), кнопка «ТЕСТ-РЕЖИМ (F9)», отложенная подгрузка фонового города и бесшовный промоушен готового мира (`activate_from_menu_flyover()`).
  - `scenes/world/barnaul_world.tscn` (`barnaul_world.gd`) — открытый 3D-мир Барнаула 3.0 (**~3.6×3.2 км**, `X ∈ [-1850, +1850]`, `Z ∈ [-1600, +1600]`, 5 официальных районов: Ленинский, Октябрьский, Железнодорожный, Индустриальный, Центральный).
- **Команды:**
  - Запуск игры: `Запустить_игру.bat` (`Godot_v4.7.2-stable_win64.exe --path .`)
  - Валидация карты 3.0: `godot --headless --path . --script tools/validate_map_2_0.gd`
  - Валидация систем: `tools/verify_stage1_foundation.gd`, `tools/verify_bugfixes_6.gd`, `tools/verify_chapter1_and_safehouse.gd`, `tools/verify_chapter2.gd`, `tools/verify_chapter3_and_fixes.gd`, `tools/verify_chapter4_and_fixes.gd`, `tools/verify_weapons.gd`, `tools/verify_cutscenes.gd`, `tools/verify_gta_upgrade.gd`, `tools/verify_gta6_systems.gd`
  - Сборка нативного Rust GDExtension: `cargo build --release` в `rust/barnaul_native/` → копирование `barnaul_native.dll` в `addons/barnaul_native/bin/`
  - Генерация новых 3D-ассетов 3.0 в Blender MCP: `tools/blender_barnaul_3_0_assets.py`
  - Загрузка SFX / CC0 mocap: `python tools/fetch_real_sfx.py`, `python tools/fetch_cc0_mocap.py`

## Структура
- `autoload/` — глобальные менеджеры (Autoload):
  - `GameManager.gd` — состояние игрока, `Mission Wanted Lock` (`set_mission_wanted_lock` / `set_mission_wanted`), `god_mode`, активный герой (`oleg`/`alya`), `is_drive_by_active`, розыск GTA 6 (0–4★, 3 фазы), сохранения (`user://savegame.json`), шина сигналов.
  - `CharacterSwitchManager.gd` — переключение героев Олег ↔ Аля (`X`, 1.6 с GTA 6 перелёт / 0.62 с короткий облёт), Drive-By Switch (окно седана / задний борт Газели), 1-клик демо-полигон Drive-By.
  - `MissionManager.gd` / `CutsceneManager.gd` — миссии с `Mission Wanted Lock`, каталог 40 миссий, открытый переход между миссиями по розовому `StoryMissionBeacon` без принудительных телепортов, бесшовные Entry/Exit переходы кат-сцен, розовые неоновые титры глав GTA 6 с 0.35x slow-mo (`cs_ch1_intro..cs_ch5_intro`), все 17 моделей + 12 пропсов + 158 анимаций.
  - `DevDebugMenu` (`scenes/ui/dev_debug_menu.gd`) — меню тестирования по `F9` (40 миссий, 5 глав, свич героев, Drive-By, спавн транспорта, телепорт по POI, розыск, время, погода, 158 анимаций, 51 трек GTA 6).
  - `WeatherManager.gd` — 7 пресетов погоды, 24ч цикл времени суток, 3D-облака через `WorkerThreadPool`, 4 пресета графики (`LOW`..`ULTRA`).
  - `VoiceManager.gd`, `MusicManager.gd` (51 трек Justice GTA 6 в `assets/audio/music/`, LPF + 4 вариации + синхронные слои розыска `precinct_1..3`), `RadioManager.gd`.
- `scripts/world/` — ядро генерации карты Барнаула 3.0:
  - `barnaul_map_layout.gd` (`BarnaulMapLayout`) — единый источник геометрии карты 3.6×3.2 км: границы города, Обь и Правый берег, 22 магистрали, 26 улиц, 3 кольца, 6 парков, 6 ОВД и 30+ POI (без Ж/Д и трамваев; вместо вокзала — `cargo_terminal`).
  - `barnaul_world_constants.gd` (`BarnaulWorldConstants`) — пути ко всем 36+ зданиям и 27+ пропсам `.glb`, таблица габаритов `get_building_footprint()`.
  - `barnaul_road_builder.gd` (`BarnaulRoadBuilder`) — процедурные `SurfaceTool`-ленты дорог без наложений, тротуары/разделители/разметка, Обь и Новый мост, придорожные заборы `build_roadside_fences` с коллайдерами `RoadFenceCol_*`.
  - `barnaul_chunk_batcher.gd` (`BarnaulChunkBatcher`) — 120×120 м чанк-батчинг зданий (`LOD0` + `LOD1` процедурный оконный шейдер `building_lod1.gdshader` + `ShadowProxy` 12-три `SHADOWS_ONLY`), 240×240 м чанки пропсов со склейкой мульти-мешей и `PropCol_*` только у дорог, единый `AllBuildingsOccluder` (`ArrayOccluder3D`).
  - `barnaul_block_generator.gd` (`BarnaulBlockGenerator`) — POI, 6 парков вне дорог, Ленточный бор, **55** дворов с автоматическим выбором свободного заезда к дороге + асфальтовые съезды `DrivewaysMesh`, аллеи деревьев и **42 834** безопасных пропсов, Zero-Void застройка.
- `scenes/` — сцены и сущности:
  - `world/barnaul_world.gd` — оркестратор карты 3.0 (`is_point_in_any_building()` и `get_clear_surface_pos()` для выноса меток из зданий) + `world/safehouse_apartment.gd` (`SafehouseApartment`, `Y=-90`, `int_oleg_apartment.glb`) + `world/seven_basement.gd` (`SevenBasement`, подземный бар и хранилище под «Семёркой» `Y=-125` на базе `assets/blender/int_seven_basement.glb` с открываемой дверью `VaultDoor`).
  - `entities/` — `player` (Олег/Аля, Drive-By окно/кузов, 158 анимаций), `partner_ai.gd` (полноценный напарник с ХП `hp`/`max_hp`, падением/подъёмом, регенерацией, 3-лучевым обходом препятствий, LoS-прицеливанием и сценками `SAFEHOUSE_LIFE`), `npc_enemy.gd` (способны атаковать напарника), машины (`car_base` с `DRIVE_BY_ESCORT` и 6 сцен `car_*.tscn`), `traffic_car` (`RigidBody3D` с откатным разворотом), `police_helicopter`, NPC (`npc_base`/`npc_police`/`npc_enemy`/`npc_quest`/`npc_pedestrian` на всех 17 моделях Blender).
  - `weapons/` (`weapon_pm`, `weapon_shotgun`, `weapon_aksu`), `shops/` (`sto_garage`, `weapon_shop`, `food_kiosk`, `robbery_zone`), `ui/` (`hud.gd` с полоской ХП напарника, `big_map.gd`, `weapon_wheel.gd`, `dev_debug_menu.gd`).
- `scripts/` — `character_asset_loader.gd` (17 персонажей + 12 пропсов + 158 анимаций без `Sit_Tram_Window`), `missions/chapter1_missions.gd` (Глава I: миссии 1–8), `missions/chapter2_missions.gd` (Глава II «Горячий асфальт»: миссии 9–16 + чартерный джет `assets/blender/veh_charter_plane.glb`), `missions/chapter3_missions.gd` (Глава III «Чёрный трафик»: миссии 17–24), `missions/chapter4_missions.gd` (Глава IV «Осада центра»: миссии 25–32), `road_graph.gd`, `city_population_manager.gd`, `police_spawner.gd`, `humanoid_anim_controller.gd`, `weapon_pose_modifier.gd`, `tactical_ai_coordinator.gd`, `vfx_manager.gd`.
- `rust/barnaul_native/` и `addons/barnaul_native/` — Rust GDExtension (`BarnaulNativeEngine` с `solve_population_step`, `solve_traffic_steering_batch`, `pack_prop_multimesh_buffer`, `pack_lod_box_buffer`; `BarnaulRoadGraphNative` с `build_from_arrays_3d`; `BarnaulRectGridNative` с `set_world_bounds` и `reserve_segment`).
- `assets/` и `tools/` — 3D `.glb` (в т.ч. 10 новых моделей 3.0: `bld_panel12_modern`, `bld_panel5_brick`, `bld_railway_station`, `bld_mall_galaxy`, `bld_school_kindergarten`, `bld_industrial_chimney_plant`, `bld_house_cottage`, `bld_airport_terminal`, `prop_courtyard_sports`, `prop_rail_crossing`), `humanoid_rig.glb` (54 клипа), эталонный риг `assets/blender/master_rig_base.blend` (`HumanoidRig`, 17 костей, `tools/blender_rig_helpers.py`), мастер-банк анимаций `assets/blender/master_animations.blend` и финальный риг-экспорт `assets/blender/humanoid_rig_master.glb` (`tools/blender_anim_pack1.py` + `tools/blender_anim_pack2.py` + `tools/blender_anim_pack3.py`, 159 клипов @ 30 FPS), 12 пропсов кат-сцен в `assets/blender/props/` (`tools/blender_cutscene_props.py`), 6 сюжетных героев + 11 антагонистов/NPC в `assets/blender/characters/` (`tools/blender_characters.py`, `tools/blender_characters_cast.py`), аудио и валидаторы.

## Важные соглашения и заметки
- План полного перезапуска сюжета (40 миссий / 5 глав в стиле GTA 6, свич Олег ↔ Аля, музыка из `музыка/`, вырезание Ж/Д и общественного транспорта, полигон `F9`, доработка ИИ и инвентарь 159 анимаций): `docs/story_plan_40_missions.md`.
- Мастер-план поэтапного воссоздания игры с нуля в новом проекте с фотореализмом и Blender MCP: `docs/REMAKE_MASTER_PLAN.md`.
- Все 3D-модели собираются скриптами Blender из `tools/` в `assets/blender/`.
- Слои физики: 1=World, 2=Player, 3=Vehicle, 4=NPC, 5=Interactable, 6=ProjectileHit.
- При изменениях карты всегда прогоняй `tools/validate_map_2_0.gd`, `tools/verify_gta6_systems.gd` и `tools/verify_gta_upgrade.gd`.
