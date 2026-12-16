# PROGRESS.md - Этап 0 и рефакторинг архитектуры

## Ограничения задания
- Без удаленного репозитория (`git remote` не настраивать, не пушить)
- Не ломать существующие ассеты, модели, анимации, музыку и карту Барнаула 3.0
- Строго следовать плану [REFACTOR_ARCHITECTURE_PLAN.md](docs/REFACTOR_ARCHITECTURE_PLAN.md): 1 этап за раз, после каждого этапа коммит и прогон тестов
- Все новые/переписанные скрипты не длиннее 300-450 строк
- В отчетах и комментариях: без эмодзи, без длинных и средних тире (только `-`), подтверждать результат реальными командами и их выводом

## План Этапа 0 (Страховка, Git и базовый замер)
- [x] Проверить наличие Git (`2.56.0.windows.4`) и исполняемого файла Godot (`C:\Users\Oyama\Desktop\Godot_v4.8-stable_win64_console.exe`, `4.8.stable.official.6b1d9928d`)
- [x] Настроить `.gitignore` (исключить `.godot/`, `rust/*/target/`, `build/`, `.sfx_download_cache/`, `__pycache__/`, временные файлы)
- [x] Инициализировать локальный Git-репозиторий (`git init -b main`) и сделать базовый коммит `baseline: working barnaul 3.0 before refactor`
- [x] Создать `tools/run_smoke_suite.ps1` для последовательного прогона всех `validate_*` / `verify_*` скриптов
- [x] Прогнать базовый smoke-пакет (12 headless-скриптов) и диагностику утечек (`--verbose`)
- [x] Зафиксировать результаты Этапа 0 в `PROGRESS.md` и закоммитить служебные файлы

## Базовый замер Этапа 0 (до рефакторинга)
Прогон `powershell -ExecutionPolicy Bypass -File tools\run_smoke_suite.ps1` на baseline-коммите `fef42a7`:
- `validate_map_2_0.gd` - PASS (exit=0, 23.8s, 0 errors/warnings; утечка: 1 ресурс `Prologue.mp3`)
- `verify_gta6_systems.gd` - PASS (exit=0, 4.2s, 0 leaks)
- `verify_gta_upgrade.gd` - PASS (exit=0, 2.9s, 0 leaks)
- `verify_cutscenes.gd` - PASS (exit=0, 36.9s, 0 leaks)
- `verify_weapons.gd` - FAIL по `ScriptErr=62` (exit=0, 38.8s, 62 ошибки `Invalid call. Nonexistent function 'get_or_create' in base 'GDScript'` в `scenes/entities/npc_enemy.gd:159`)
- `verify_chapter1_and_safehouse.gd` - PASS (exit=0, 30.7s, 0 leaks)
- `verify_chapter2.gd` - PASS (exit=0, 33.5s, 5 leaked resources)
- `verify_chapter3_and_fixes.gd` - PASS (exit=0, 30.5s, 0 leaks)
- `verify_chapter4_and_fixes.gd` - FAIL (exit=1, 25.8s, 2 ошибки: не сработал подъем раненого напарника `dist=44.71` и выбор цели врагом; утечки: `ObjectDB` + 2..4 ресурса)
- `verify_stage1_foundation.gd` - PASS (exit=0, 20.0s, 2 leaked resources)
- `verify_bugfixes_6.gd` - PASS (exit=0, 30.4s, 0 leaks)
- `verify_vehicle_damage.gd` - FAIL (exit=1, 12.8s, 6 failures: `bumper detached=false` и `failures=6`)

Диагностика утечек (`--verbose`):
- `validate_map_2_0.gd`: `AudioStreamMP3` + `AudioStreamPlaybackMP3` для `Justice - Prologue.mp3` (остается активным в `AudioServer`/`MusicManager` при выходе).
- `verify_chapter4_and_fixes.gd`: `heartbeat_loop.ogg` (`AudioStreamOggVorbis` / `OggPacketSequence`) и `Penthouse (I)/(II).mp3` (`AudioStreamMP3`), висящие аудиопотоки/шины `Music` и `SFX` на выходе.

## Этап 1. Расслоение ядра (`EventBus` + декомпозиция `GameManager.gd`) - ГОТОВО
Создано и подключено:
- [autoload/EventBus.gd](autoload/EventBus.gd) (48 строк) - центральная шина всех 36 игровых сигналов, добавлена в [project.godot](project.godot) перед `GameManager`
- [scripts/core/event_bus_bridge.gd](scripts/core/event_bus_bridge.gd) (139 строк) - двусторонний мост совместимости `EventBus` <-> legacy-сигналы `GameManager`
- [scripts/core/player_stats_service.gd](scripts/core/player_stats_service.gd) (329 строк) - ХП, регенерация, стамина, деньги, профили Олега/Али, оружие и тюнинг
- [scripts/core/wanted_traits_tracker.gd](scripts/core/wanted_traits_tracker.gd) (184 строки) - приметы подозреваемого и шкала опознания GTA 6
- [scripts/core/wanted_service.gd](scripts/core/wanted_service.gd) (425 строк) - 3-фазный розыск, `Mission Wanted Lock`, задержание
- [scripts/core/save_service.gd](scripts/core/save_service.gd) (233 строки) - сохранения `user://savegame.json` и настройки `user://settings.cfg`
- [scripts/core/audio_and_time_service.gd](scripts/core/audio_and_time_service.gd) (136 строк) - аудио-шины, приглушение звука меню, `Engine.time_scale` / kill slow-mo
- [scripts/core/home_car_service.gd](scripts/core/home_car_service.gd) (183 строки) - доставка и эвакуация личной ВАЗ-2109
- [scripts/core/ui_session_service.gd](scripts/core/ui_session_service.gd) (100 строк) - подсказки `[E]`, цели миссии, модалки и метки на карте
- [autoload/GameManager.gd](autoload/GameManager.gd) сокращен с 1536 до 373 строк (совместимый фасад без бизнес-логики)

Проверка Этапа 1:
- `tools/run_smoke_suite.ps1 -Quick` (после финальной правки): `validate_map_2_0.gd`, `verify_gta6_systems.gd`, `verify_gta_upgrade.gd`, `verify_cutscenes.gd`, `verify_chapter1_and_safehouse.gd`, `verify_chapter2.gd`, `verify_chapter3_and_fixes.gd`, `verify_chapter4_and_fixes.gd` - PASS (exit=0). В `verify_weapons.gd` сохранилась только исходная ошибка из baseline (`npc_enemy.gd:159`, `TacticalAICoordinator.get_or_create`), все проверки оружия пройдены.
- `verify_stage1_foundation.gd` и `verify_bugfixes_6.gd` - PASS (exit=0, errors=0).

## Этап 2. Декомпозиция UI (`hud.gd`, `big_map.gd`, `main_menu.gd`) - ГОТОВО
Разделены монолиты интерфейса с сохранением 100% API, привязок сцен и визуала (каждый скрипт <= 421 строки):
- [scenes/ui/hud.gd](scenes/ui/hud.gd) сокращен с 3819 до 421 строки; модули в `scenes/ui/widgets/` (`hud_style_helper.gd` 145, `minimap_canvas.gd` 330, `waypoint_overlay.gd` 107, `combat_feedback_overlay.gd` 269, `minimap_widget.gd` 413, `wanted_hud_widget.gd` 252, `combat_hud_widget.gd` 243, `vehicle_hud_widget.gd` 87, `notification_widget.gd` 324, `cutscene_overlay_widget.gd` 367) и `scenes/ui/modals/` (`sto_modal.gd` 246, `weapon_shop_modal.gd` 132, `pause_modal.gd` 257).
- [scenes/ui/big_map.gd](scenes/ui/big_map.gd) сокращен с 1864 до 394 строк; модули в `scenes/ui/big_map/` (`big_map_style.gd` 112, `big_map_camera.gd` 193, `big_map_markers.gd` 356, `big_map_car_tab.gd` 271, `big_map_settings_tab.gd` 407, `big_map_audio.gd` 77).
- [scenes/menu/main_menu.gd](scenes/menu/main_menu.gd) сокращен с 1514 до 389 строк; модули в `scenes/menu/` (`menu_style.gd` 39, `menu_flyover_controller.gd` 307, `menu_game_tab.gd` 233, `menu_settings_tab.gd` 394, `menu_controls_tab.gd` 92).

Проверка Этапа 2 (после финальной правки):
- `tools/run_smoke_suite.ps1 -Quick`: `validate_map_2_0.gd` (PASS, exit=0, script_err=0), `verify_gta6_systems.gd` (PASS, exit=0, 0 errors, HUD/BigMap/MainMenu OK, на выходе 2 ObjectDB + 1 resource leak), `verify_gta_upgrade.gd` (PASS, exit=0, 0 leaks), `verify_cutscenes.gd` (PASS, exit=0, 0 leaks), `verify_chapter1_and_safehouse.gd` (PASS, exit=0, 0 leaks), `verify_chapter2.gd` (PASS, exit=0, 0 leaks), `verify_chapter3_and_fixes.gd` (PASS, exit=0, 0 leaks). В `verify_weapons.gd` сохраняется только исходная ошибка из baseline (`npc_enemy.gd:159`, `TacticalAICoordinator.get_or_create`), остальные проверки оружия пройдены (`WEAPONS SUMMARY: errors=0`). В прогоне smoke-набора `verify_chapter4_and_fixes.gd` словил плавающую проверку AI/дистанции (2 ошибки: `dist=22.43` и выбор цели), но при повторном прямом запуске прошел (`EXIT_CH4=0`, `ALL CHAPTER IV + BUGFIXES TESTS PASSED`).
- Прямые прогоны: `verify_stage1_foundation.gd` (PASS, `EXIT_S1=0`, errors=0), `verify_bugfixes_6.gd` (PASS, `EXIT_BF6=0`, errors=0), `verify_chapter4_and_fixes.gd` (PASS, `EXIT_CH4=0`), `verify_gta6_systems.gd` (PASS, `EXIT_GTA6=0`, `SUMMARY: 0 error(s)`).

## Этап 3. Декомпозиция игрока (`scenes/entities/player.gd`) - ГОТОВО
[scenes/entities/player.gd](scenes/entities/player.gd) сокращен с 2274 до 389 строк, все подмодули вынесены в `scripts/player/` (каждый <= 444 строк) с сохранением всех внешних методов и свойств (`_yaw`, `_pitch`, `_shoot_anim_timer`, `sprint_cam_intensity`, `is_in_car`, `is_drive_by_passenger`, `current_car`, `current_hero_id`, `cutscene_actor_driven`):
- [scripts/player/player_rig_builder.gd](scripts/player/player_rig_builder.gd) (324 строки) - персонажи Олега/Али, fallback-модель, навешивание 3D-оружия и анимации
- [scripts/player/player_camera_rig.gd](scripts/player/player_camera_rig.gd) (270 строк) - плечевая камера GTA 6, пружины инерции и отдачи, head-bob, обход стен, камера Drive-By
- [scripts/player/player_locomotion.gd](scripts/player/player_locomotion.gd) (444 строки) - движение, спринт, инерция разворота/остановки, звуки шагов, анимации
- [scripts/player/player_cover_and_surface.gd](scripts/player/player_cover_and_surface.gd) (106 строк) - укрытия на [C] и определение типа поверхности
- [scripts/player/player_combat.gd](scripts/player/player_combat.gd) (399 строк) - стрельба, ближний бой 1-3 комбо, перезарядка, слоты и live-crosshair
- [scripts/player/player_vehicle_seat.gd](scripts/player/player_vehicle_seat.gd) (434 строки) - посадка/выход/угон авто, режим водителя и пассажира Drive-By
- Дополнительно исправлен баг `Trying to cast a freed object` в [scripts/core/wanted_service.gd](scripts/core/wanted_service.gd) (432 строки): добавлена проверка `is_instance_valid` до приведения типов (`_get_node3d`), что убрало 12 скриптовых ошибок при перезапусках сцен в главах 2 и 3.

Проверка Этапа 3 (после финальной правки):
- Прямые прогоны: `verify_stage1_foundation.gd` (`EXIT_S1=0`, errors=0), `verify_bugfixes_6.gd` (`EXIT_BF6=0`, errors=0), `verify_cutscenes.gd` (`EXIT_CS=0`, errors=0).
- `tools/run_smoke_suite.ps1 -Quick`: `validate_map_2_0.gd`, `verify_gta6_systems.gd`, `verify_gta_upgrade.gd`, `verify_cutscenes.gd`, `verify_chapter1_and_safehouse.gd`, `verify_chapter2.gd`, `verify_chapter3_and_fixes.gd` - PASS (exit=0, script_err=0). В `verify_weapons.gd` сохранилась только исходная ошибка из baseline (`npc_enemy.gd:159`), при этом `WEAPONS SUMMARY: errors=0`. В `verify_chapter4_and_fixes.gd` сохранилась только исходная нестабильная проверка напарника из baseline (`dist=30.32` / `394.24` и выбор цели врагом).

## Этап 4. Транспорт, Трафик и Полиция (`car_base.gd`, `traffic_car.gd`, `police_spawner.gd`) - В РАБОТЕ
Ограничения этапа:
- Все новые модули в `scripts/vehicles/` / `scripts/police/` и обновленные `car_base.gd`, `traffic_car.gd`, `police_spawner.gd` не длиннее 300-450 строк
- Убрать дублирование сборки визуала/колёс/света/водителя между `car_base.gd` и `traffic_car.gd` через общий `scripts/vehicles/vehicle_visual_kit.gd`
- Сохранить совместимость внешних вызовов и хуков (`_cam_yaw`, `get_driver_seat_transform`, `get_passenger_seat_transform`, `open_driver_door`, `set_player_driving`, `apply_tuning`, `teleport_to`, `set_siren`, `convert_to_drivable_car`, `get_nearby_police_positions`, `get_active_roadblocks`)

Модули этапа:
- [ ] `scripts/vehicles/vehicle_visual_kit.gd` - единый загрузчик авто, покраски, колёс, света, стёкол, сидящего водителя/экипажа
- [ ] `scripts/vehicles/vehicle_audio_rig.gd` - 4-слойный синтез мотора, сигнал, сирена ДПС (с оптимизацией по дистанции)
- [ ] `scripts/vehicles/vehicle_autopilot.gd` - Pure Pursuit по `RoadGraph`, Drive-By маршрут напарника
- [ ] `scripts/vehicles/vehicle_physics_controller.gd` - подвеска, anti-roll, сцепление, переворот и следы колёс
- [ ] `scenes/entities/car_base.gd` и `scenes/entities/traffic_car.gd` - тонкие координаторы (<= 450 строк)
- [ ] `scripts/police_spawner.gd` разделить на `scripts/police/police_dispatch_service.gd`, `scripts/police/police_detection_service.gd` и легкий координатор (<= 450 строк)
