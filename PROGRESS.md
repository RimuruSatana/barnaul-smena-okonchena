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

## Этап 4. Транспорт, Трафик и Полиция (`car_base.gd`, `traffic_car.gd`, `police_spawner.gd`) - ГОТОВО
Выполнена полная декомпозиция транспорта, трафика и полицейского ИИ с сохранением всех API, визуала, повреждений и роутинга по `RoadGraph` (каждый скрипт <= 449 строк):
- [scenes/entities/car_base.gd](scenes/entities/car_base.gd) сокращен с 2739 до 447 строк; модули в `scripts/vehicles/`:
  * [scripts/vehicles/vehicle_visual_kit.gd](scripts/vehicles/vehicle_visual_kit.gd) (336 строк) - общий сборщик колёс, покраски (`ShaderMaterial`/`StandardMaterial3D`), тонировки, литья, водителя/экипажа и привязки к `CarBase`
  * [scripts/vehicles/vehicle_audio_rig.gd](scripts/vehicles/vehicle_audio_rig.gd) (277 строк) - 4-слойный синтез мотора, сигнал, сирена ДПС
  * [scripts/vehicles/vehicle_autopilot.gd](scripts/vehicles/vehicle_autopilot.gd) (327 строк) - Pure Pursuit по `RoadGraph`, Drive-By сопровождение напарника
  * [scripts/vehicles/vehicle_effects_rig.gd](scripts/vehicles/vehicle_effects_rig.gd) (324 строки) - частицы дыма/огня, фары, тормоза, двери и мигалка
  * [scripts/vehicles/vehicle_physics_controller.gd](scripts/vehicles/vehicle_physics_controller.gd) (407 строк) - физика колёс, подвеска, тяга/торможение/сцепление, дрифт/anti-roll, автопереворот и следы пробуксовки
  * [scripts/vehicles/vehicle_chase_camera.gd](scripts/vehicles/vehicle_chase_camera.gd) (115 строк) - камера преследования, FPV/назад, обзор мышью
- [scenes/entities/traffic_car.gd](scenes/entities/traffic_car.gd) сокращен с 2015 до 286 строк (плюс отписка сигнала `crime_committed` в `_exit_tree()`, убравшая 2 `ObjectDB` / 1 `resource` leak); модули в `scripts/vehicles/`:
  * [scripts/vehicles/traffic_visual_rig.gd](scripts/vehicles/traffic_visual_rig.gd) (344 строки) - модели трафика, LOD0/LOD1/far, водитель в салоне и пешеход при парковке
  * [scripts/vehicles/traffic_navigation.gd](scripts/vehicles/traffic_navigation.gd) (368 строк) - `RoadGraph` + резервная сетка, повороты, круговые развязки и ресайкл
  * [scripts/vehicles/traffic_physics_driver.gd](scripts/vehicles/traffic_physics_driver.gd) (96 строк) - raycast-подвеска, продольно-боковое трение и вращение колёс
  * [scripts/vehicles/traffic_ai_states.gd](scripts/vehicles/traffic_ai_states.gd) (380 строк) - перекрестки/светофоры, обгон, разъезд, уступка сиренам и паника
- [scripts/police_spawner.gd](scripts/police_spawner.gd) сокращен с 1410 до 449 строк (с отпиской `wanted_level_changed` и завершением рабочих потоков в `_exit_tree()`); модули в `scripts/police/`:
  * [scripts/police/police_route_planner.gd](scripts/police/police_route_planner.gd) (265 строк) - асинхронный/синхронный поиск маршрутов в `RoadGraph` и выбор секторов патруля
  * [scripts/police/police_cordon_service.gd](scripts/police/police_cordon_service.gd) (231 строка) - периметральные кордоны, барьеры, посты ДПС/ОМОН и проверка свободных слотов
  * [scripts/police/police_dispatch_service.gd](scripts/police/police_dispatch_service.gd) (329 строк) - выезд из 5 ОВД и внеэкранных дорожных точек, вертолёт и высадка экипажа
  * [scripts/police/police_detection_service.gd](scripts/police/police_detection_service.gd) (234 строки) - видимость (LOS / стелс-фазы GTA 6), радар патрулей и шкала задержания

Проверка Этапа 4:
- Прямые проверки после финальной правки: `validate_map_2_0.gd` (`EXIT_MAP=0`, `0 CRITICAL ERRORS, 0 WARNINGS`, без утечек ObjectDB/Resource после отписки сигнала в `traffic_car.gd`), `verify_gta6_systems.gd` (PASS, `0 error(s)`, 0 leaks), `verify_gta_upgrade.gd` (PASS, `errors=0`, 0 leaks), `verify_stage1_foundation.gd` (`EXIT_S1=0`, errors=0), `verify_bugfixes_6.gd` (`EXIT_BF6=0`, errors=0), `verify_chapter4_and_fixes.gd` (`script_err=0` после правки безопасной проверки `_active_heli` в `police_detection_service.gd`, две прежние плавающие проверки напарника из baseline сохранились), `verify_cutscenes.gd` / `verify_chapter1_and_safehouse.gd` / `verify_chapter2.gd` / `verify_chapter3_and_fixes.gd` - PASS (`script_err=0`). В `verify_weapons.gd` сохранилась только исходная ошибка из baseline (`npc_enemy.gd:159`), при этом `WEAPONS SUMMARY: errors=0`; в `verify_vehicle_damage.gd` - только те же 6 исходных провалов (`bumper detached=false`) при прохождении всех проверок колёс/подвески/петель/урона/трафика.

## Этап 5. Производительность мира, рендер и утечки (`barnaul_world.gd` + `_process` + ObjectDB) - ГОТОВО
Выполнены декомпозиция мира, оптимизация фоновых циклов и чистка утечек/багов (все файлы этапа <= 375 строк):
- [scenes/world/barnaul_world.gd](scenes/world/barnaul_world.gd) сокращен с 1866 до 375 строк с сохранением всех API и коллбэков генераторов карты; модули в `scripts/world/`:
  * [scripts/world/world_render_optimizer.gd](scripts/world/world_render_optimizer.gd) (275 строк) - материалы мира, `WorldEnvironment`/`SunLight`, окклюдеры и тиры графики `LOW`/`MEDIUM`/`HIGH`/`ULTRA`
  * [scripts/world/world_geometry_builder.gd](scripts/world/world_geometry_builder.gd) (204 строки) - батчинг `WorldGeometry` в `MultiMesh`, установка GLB-зданий и автоколлизии
  * [scripts/world/world_navigation_builder.gd](scripts/world/world_navigation_builder.gd) (118 строк) - 3x3 тайловая асинхронная запечка `NavigationRegion3D`
  * [scripts/world/world_traffic_spawner.gd](scripts/world/world_traffic_spawner.gd) (212 строк) - `TrafficLightController` и покадровый спавн трафика/пешеходов (автоматически выключает `barnaul_world._process` после опустошения очередей)
  * [scripts/world/world_interactables.gd](scripts/world/world_interactables.gd) (285 строк) - магазины/СТО/ограбления/ларьки, вертолетные площадки, Колледж сыроделия (`_CheeseEasterEggArea` включается только при входе игрока) и подача авто
  * [scripts/world/world_flow_controller.gd](scripts/world/world_flow_controller.gd) (297 строк) - пролет/входная камера `activate_from_menu_flyover`/`exit_to_main_menu_smooth`, спавн и возрождение игрока, спасатель на воде
- Оптимизация `_process` в магазинах и погоде:
  * В [robbery_zone.gd](scenes/shops/robbery_zone.gd), [sto_garage.gd](scenes/shops/sto_garage.gd), [weapon_shop.gd](scenes/shops/weapon_shop.gd), [food_kiosk.gd](scenes/shops/food_kiosk.gd) выключен `_process` в простое (`set_process(false)` когда игрок/машина вне зоны и таймеры обнулены).
  * В [WeatherManager.gd](autoload/WeatherManager.gd) прорежен спокойный цикл обновления шейдеров/света мира до 10 Гц (`0.10 с`, без пропуска при переходах и молниях), и добавлена корректная остановка плееров в `_exit_tree()`.
- Исправлены ошибки этапа:
  * В [scripts/tactical_ai_coordinator.gd](scripts/tactical_ai_coordinator.gd) прямое обращение к автозагрузке `GameManager` заменено на `tree.root.get_node_or_null("GameManager")` (убрало 62 скриптовые ошибки компиляции/вызова в `verify_weapons.gd` - теперь 0 ошибок).
  * В [scripts/police/police_detection_service.gd](scripts/police/police_detection_service.gd) защищено чтение `_sp._active_heli` от освобожденных ссылок (`script_err=0` в `verify_chapter4_and_fixes.gd`).

Проверка Этапа 5:
- `tools/run_smoke_suite.ps1 -Quick` (до выделения `world_geometry_builder.gd`): все 9 тестов (`validate_map_2_0.gd`, `verify_gta6_systems.gd`, `verify_gta_upgrade.gd`, `verify_cutscenes.gd`, `verify_weapons.gd`, `verify_chapter1_and_safehouse.gd`, `verify_chapter2.gd`, `verify_chapter3_and_fixes.gd`, `verify_chapter4_and_fixes.gd`) - **PASS (exit=0, ScriptErr=0 на всех 9 тестах)**. `verify_weapons.gd`, `verify_chapter1`, `verify_chapter2`, `verify_chapter4` - `0 obj_leak / 0 res_leak / 0 errors`.
- `verify_stage1_foundation.gd` (`EXIT_S1=0`, errors=0) и `verify_bugfixes_6.gd` (`EXIT_BF6=0`, errors=0).
- После финального разделения `world_geometry_builder.gd`: `validate_map_2_0.gd` -> `EXIT_MAP=0`, `0 CRITICAL ERRORS, 0 WARNINGS`, 0 утечек.

## Этап 6. Унификация Сюжета и Кат-сцен (`MissionManager.gd`, `CutsceneManager.gd`) - ГОТОВО
Выполнена полная декомпозиция менеджера миссий и режиссера кат-сцен (все файлы этапа <= 406 строк):
- [autoload/MissionManager.gd](autoload/MissionManager.gd) сокращен с 2120 до 320 строк: удален затененный легаси-код миссий 1-8/старой кампании, оставлена единая маршрутизация через `chapter1_missions.gd`..`chapter4_missions.gd` и каталог 40 миссий + отписка сигналов в `_exit_tree()`:
  * [scripts/missions/mission_catalog.gd](scripts/missions/mission_catalog.gd) (71 строка) - `TOTAL_CHAPTERS`, `MISSION_TITLES`, `STORY_40_CATALOG`
  * [scripts/missions/mission_beacon_service.gd](scripts/missions/mission_beacon_service.gd) (193 строки) - 3D GPS-маяк миссии, розовый сюжетный маяк и проверка подхода игрока
- [autoload/CutsceneManager.gd](autoload/CutsceneManager.gd) сокращен с 2275 до 406 строк (`set_process(false)` в простое, отчистка в `_exit_tree()`, сохранена синхронизация `_chapter_title_active` с [autoload/MusicManager.gd](autoload/MusicManager.gd)):
  * [scripts/cutscenes/cutscene_chapter_title_ui.gd](scripts/cutscenes/cutscene_chapter_title_ui.gd) (135 строк) - неоновый титр глав GTA 6
  * [scripts/cutscenes/cutscene_camera_controller.gd](scripts/cutscenes/cutscene_camera_controller.gd) (236 строк) - Entry/Exit swoop, sub_shots, дыхание камеры и raycast-защита `resolve_safe_camera_pos`
  * [scripts/cutscenes/cutscene_actor_director.gd](scripts/cutscenes/cutscene_actor_director.gd) (372 строки) - подход Олега, спавн NPC-актеров, жесты и живой взгляд
  * [scripts/cutscenes/cutscene_zone_and_props.gd](scripts/cutscenes/cutscene_zone_and_props.gd) (168 строк) - изоляция зоны кат-сцены и спавн/привязка 3D-пропсов к костям
  * [scripts/cutscenes/cutscene_chapter_intros.gd](scripts/cutscenes/cutscene_chapter_intros.gd) (159 строк) - вступительные кат-сцены глав I-V (`CHAPTER_INTROS`)
  * [scripts/cutscenes/finale_bridge_cutscene.gd](scripts/cutscenes/finale_bridge_cutscene.gd) (373 строки) - постановочный финал `cs_8b` на Новом мосту через Обь

## Этап 7. Финальная верификация и контроль - ЗАВЕРШЕНО
1. Аудит размера всех 79 новых и переписанных скриптов Этапов 1-6:
   - `TOTAL_REFACTORED_SCRIPTS=79`, `MAX_LINES=449` (ни одного скрипта длиннее 450 строк).
2. Итоговый прогон headless-проверок после финальной правки:
   - `validate_map_2_0.gd` - PASS (exit=0, 28s, `script_err=0`, `0 CRITICAL ERRORS, 0 WARNINGS`, 2 ObjLeak / 1 ResLeak)
   - `verify_gta6_systems.gd` - PASS (exit=0, 4.4s, `script_err=0`, `SUMMARY: 0 error(s)`, 2 ObjLeak / 1 ResLeak)
   - `verify_gta_upgrade.gd` - PASS (exit=0, 3.1s, `script_err=0`, `0 ObjLeak / 0 ResLeak`)
   - `verify_cutscenes.gd` - PASS (exit=0, 39.3s, `script_err=0`, `0 ObjLeak / 0 ResLeak`)
   - `verify_weapons.gd` - PASS (exit=0, 31s, `script_err=0`, `0 ObjLeak / 0 ResLeak` - исправлены все 62 исходные скриптовые ошибки из baseline)
   - `verify_chapter1_and_safehouse.gd` - PASS (exit=0, 26.8s, `script_err=0`, `0 ObjLeak / 0 ResLeak`)
   - `verify_chapter2.gd` - PASS (exit=0, 28.3s, `script_err=0`, `0 ObjLeak / 0 ResLeak`)
   - `verify_chapter3_and_fixes.gd` - PASS (exit=0, 29.4s, `script_err=0`, `0 ObjLeak / 0 ResLeak`)
   - `verify_stage1_foundation.gd` - PASS (`EXIT_S1=0`, `errors=0`, 0 leaks)
   - `verify_bugfixes_6.gd` - PASS (`EXIT_BF6=0`, `errors=0`, 0 leaks)
   - `verify_chapter4_and_fixes.gd` - FAIL (`exit=1`, `script_err=0`, 8 ObjLeak / 4 ResLeak; те же 2 прежние нестабильные проверки напарника из baseline: `dist=39.50` и выбор цели врагом; все 8 миссий Главы IV, точки на карте и `SevenBasement` PASS)
   - `verify_vehicle_damage.gd` (в предыдущем прогоне до финальной 1-строчной правки `MusicManager`/`cutscene_actor_director`) - FAIL (`EXIT_DMG=1`, те же 6 исходных провалов `bumper detached=false` из baseline)
3. Не выполнено в headless-среде (требуется ручной запуск с GPU и экраном):
   - Живой замер FPS/frametime до и после рефакторинга и ручной игровой прогон в окне.
