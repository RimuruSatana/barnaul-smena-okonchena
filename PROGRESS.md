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

## Следующий шаг
- Этап 1: ввести `autoload/EventBus.gd` и расслоить `autoload/GameManager.gd` на фасад + сервисы в `scripts/core/`.
