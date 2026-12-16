extends SceneTree
## Live Vulkan Forward+ visual & performance verification for weather, volumetric 3D clouds, and shaders.

const OUT_DIR := "C:/Users/stepa/.gemini/antigravity/brain/27b2158f-c571-462c-ab13-3830dce37d69/scratch"

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	call_deferred("_run")


func _run() -> void:
	print("=== WEATHER & SHADER VISUAL CHECK START ===")
	await _wait_frames(3)

	# 1. Main Menu
	var menu := (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _wait_frames(15)
	await _snap("weather_01_menu.png")
	menu.queue_free()
	await _wait_frames(3)

	# 2. World in Free Roam
	var gm := root.get_node("GameManager")
	var wm := root.get_node("WeatherManager")
	gm.call("reset_new_game", true)
	var world := (load("res://scenes/world/barnaul_world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_frames(20)

	var player: Node3D = gm.get("player_node")
	var car: Node3D = gm.get("player_home_car")
	player.call("enter_car", car)
	car.call("teleport_to", Vector3(-16.0, 0.7, -110.0), 175.0)
	await _wait_frames(16)

	# Sunset (default)
	wm.call("set_weather", "GOLDEN_SUNSET", true)
	await _wait_frames(12)
	await _snap("weather_02_sunset.png")
	_log_perf("GOLDEN_SUNSET")

	# Rain (wet puddles + rain streaks + clouds)
	wm.call("set_weather", "RAIN", true)
	await _wait_frames(18)
	await _snap("weather_03_rain.png")
	_log_perf("RAIN")

	# Storm
	wm.call("set_weather", "STORM", true)
	await _wait_frames(15)
	await _snap("weather_04_storm.png")
	_log_perf("STORM")

	# Dense Fog near Ob River & New Bridge
	car.call("teleport_to", Vector3(245.0, 0.7, 520.0), -110.0)
	wm.call("set_weather", "DENSE_FOG", true)
	await _wait_frames(16)
	await _snap("weather_05_fog.png")
	_log_perf("DENSE_FOG")

	# Night Clear
	car.call("teleport_to", Vector3(-16.0, 0.7, -110.0), 175.0)
	wm.call("set_weather", "NIGHT_CLEAR", true)
	await _wait_frames(16)
	await _snap("weather_06_night.png")
	_log_perf("NIGHT_CLEAR")

	# Clean up world before exit
	world.queue_free()
	await _wait_frames(4)
	print("=== WEATHER & SHADER VISUAL CHECK PASSED ===")
	quit(0)


func _log_perf(tag: String) -> void:
	var fps := Engine.get_frames_per_second()
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	print("PERF [%s]: FPS=%d | DrawCalls=%d | Primitives=%d" % [tag, fps, int(draws), int(prims)])


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _snap(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		var path := OUT_DIR.path_join(filename)
		img.save_png(path)
		print("Saved: ", path)
