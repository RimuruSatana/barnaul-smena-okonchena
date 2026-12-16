extends SceneTree
## End-to-End integration & visual screenshot verification in real Godot 4.7 Forward+ rendering.

const OUT_DIR := "C:/Users/stepa/.gemini/antigravity/brain/27b2158f-c571-462c-ab13-3830dce37d69/scratch"

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	call_deferred("_run_checks")


func _run_checks() -> void:
	print("=== E2E VISUAL & INTEGRATION CHECK START ===")
	await process_frame
	await process_frame

	# 1. Load MainMenu as main scene
	var menu_packed := load("res://scenes/menu/main_menu.tscn") as PackedScene
	assert(menu_packed != null, "Failed to load main_menu.tscn")
	var menu := menu_packed.instantiate()
	root.add_child(menu)
	await _wait_frames(12)
	await _snap("shot_01_menu.png")
	menu.queue_free()
	await _wait_frames(3)

	# 2. Start Story Campaign in BarnaulWorld
	var gm := root.get_node("GameManager")
	var cm := root.get_node("CutsceneManager")
	var mm := root.get_node("MissionManager")
	var vm := root.get_node("VoiceManager")
	var rm := root.get_node("RadioManager")
	assert(gm != null and cm != null and mm != null and vm != null and rm != null, "Autoload missing")

	print("Radio stations loaded: ", rm.get("stations").size())
	print("Voice subtitles loaded: ", vm.get("subtitles").size())

	gm.call("reset_new_game", false)
	var world_packed := load("res://scenes/world/barnaul_world.tscn") as PackedScene
	assert(world_packed != null, "Failed to load barnaul_world.tscn")
	var world := world_packed.instantiate()
	root.add_child(world)
	await _wait_frames(18)

	# Should now be inside Cutscene 1A!
	await _snap("shot_02_cutscene1a.png")

	# 3. Skip Cutscene 1A -> enter Oleg gameplay at Barnaulmash
	cm.call("skip_cutscene")
	await _wait_frames(10)
	await _snap("shot_03_oleg_spawn.png")

	# Verify Oleg & his VAZ-2109
	var player: Node3D = gm.get("player_node")
	var car: Node3D = gm.get("player_home_car")
	assert(is_instance_valid(player), "Player missing!")
	assert(is_instance_valid(car), "Home car missing!")
	print("Player pos: ", player.global_position, " Car pos: ", car.global_position)

	# Test entering car, playing radio, driving to Ploshchad Oktyabrya (Dom pod Shpilem)
	player.call("enter_car", car)
	await _wait_frames(8)
	assert(gm.get("current_car") == car, "Player failed to enter car!")
	car.call("teleport_to", Vector3(-18.0, 0.7, -145.0), 25.0)
	if car is RigidBody3D:
		(car as RigidBody3D).linear_velocity = Vector3(0.0, 0.0, -14.0)
	await _wait_frames(18)
	await _snap("shot_04_ploshchad_oktyabrya.png")

	# 4. Open Big Map (M)
	var big_map := world.get_node_or_null("BigMap")
	if big_map != null:
		big_map.call("toggle_map")
		await _wait_frames(6)
		await _snap("shot_05_big_map.png")
		big_map.call("toggle_map")
		await _wait_frames(3)

	# 5. Open STO Tuning Modal and test painting + engine upgrade
	gm.call("add_money", 5000)
	gm.call("raise_wanted", 2, car.global_position, "Тест")
	gm.emit_signal("shop_ui_requested", "sto", {"car": car, "garage_name": "СТО «На Коленке» №1"})
	await _wait_frames(6)
	await _snap("shot_06_sto_modal.png")

	# Close modal cleanly
	var hud := world.get_node_or_null("HUD")
	if hud != null and hud.has_method("_close_modals"):
		hud.call("_close_modals")
	await _wait_frames(4)

	# Verify shooting / weapon equip on foot
	player.call("force_exit_car")
	await _wait_frames(4)
	gm.call("grant_weapon", "aksu", 60)
	await _wait_frames(4)
	await _snap("shot_07_oleg_aksu.png")

	# 6. Check Nagorny Park & New Bridge view
	player.call("enter_car", car)
	car.call("teleport_to", Vector3(240.0, 0.7, 520.0), -110.0)
	await _wait_frames(18)
	await _snap("shot_08_nagorny_bridge.png")

	print("=== E2E VISUAL & INTEGRATION CHECK PASSED ===")
	quit(0)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _snap(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		var path := OUT_DIR.path_join(filename)
		img.save_png(path)
		print("Saved screenshot: ", path)
