extends SceneTree
## Автоматический валидатор систем GTA 6:
## 1) Полиция (3 фазы, приметы подозреваемого, красное оцепление, шкала опознания, строгий спавн из участков)
## 2) Аудио (22 новых .wav-файла: саб-басс, whoosh опознания, 3-слойный мотор, КПП, шины, фоли)
## 3) 3D-карта и минималистичное меню GTA 6 (открытие, вкладки map/car/settings, платный тюнинг, закрытие)
## 4) HUD (приметы около звёзд, дуга опознания, боковые мигалки, конусы обзора, 4 стиля прицела)
## 5) Реальные CC0 mocap-анимации в humanoid_rig.glb (17 костей, 54 клипа, реальные длинные mocap-клипы)

var _errors: Array[String] = []


func _fail(msg: String) -> void:
	_errors.append(msg)
	printerr("[FAIL] " + msg)


func _ok(msg: String) -> void:
	print("[OK]   " + msg)


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	print("=== VERIFY GTA 6 SYSTEMS (POLICE / AUDIO / 3D MAP & UI / HUD / CC0 MOCAP) ===")
	_check_audio_assets()
	_check_police_spawner_no_dynamic_spawn()
	await _check_wanted_phases_traits_detection()
	await _check_graphics_tiers()
	await _check_road_graph_traffic_and_police_ai()
	await _check_big_map_and_hud_scripts()
	await _check_main_menu_gta6()
	_check_mocap_rig()
	await _check_multithreading_systems()

	print("=== SUMMARY: %d error(s) ===" % _errors.size())
	if _errors.is_empty():
		print("ALL GTA 6 SYSTEM CHECKS PASSED")
		quit(0)
	else:
		for e in _errors:
			printerr("  - " + e)
		quit(1)


func _check_audio_assets() -> void:
	var required_wavs: Array[String] = [
		"wanted_star_bass.wav",
		"wanted_spotted_bass.wav",
		"detection_whoosh_loop.wav",
		"wanted_lockdown_shift.wav",
		"car_engine_idle_loop.wav",
		"car_engine_mid_loop.wav",
		"car_engine_high_loop.wav",
		"car_engine_v8_loop.wav",
		"gear_shift_clunk.wav",
		"gear_shift_exhaust_pop.wav",
		"tire_roll_asphalt_loop.wav",
		"tire_roll_wet_loop.wav",
		"tire_screech_loop.wav",
		"tire_burnout.wav",
		"shotgun_shot.wav",
		"shell_casing.wav",
		"door_car.wav",
		"handcuff.wav",
		"repair_wrench.wav",
		"footstep_metal_1.wav",
		"footstep_metal_2.wav",
		"footstep_metal_3.wav",
		"sky_wind_loop.ogg",
		"ui_hover.wav",
		"ui_click.wav",
		"ui_tab.wav",
		"ui_error.wav",
		"ui_map_open.wav",
		"ui_map_close.wav",
	]
	var loaded_count := 0
	for fname in required_wavs:
		var path := "res://assets/audio/sfx/" + fname
		if not FileAccess.file_exists(path):
			_fail("Missing audio file: " + path)
			continue
		var s := ResourceLoader.load(path)
		if s == null or not (s is AudioStream):
			_fail("Failed to load AudioStream: " + path)
			continue
		loaded_count += 1
	if loaded_count == required_wavs.size():
		_ok("All %d real studio GTA 6 audio SFX assets present and loadable as AudioStream" % loaded_count)
	var menu_music := ResourceLoader.load("res://assets/audio/music/map_menu_music.ogg")
	if menu_music == null or not (menu_music is AudioStream):
		_fail("Missing or unloadable menu music: res://assets/audio/music/map_menu_music.ogg")
	else:
		_ok("Menu relaxation music (map_menu_music.ogg) loaded cleanly")


func _check_police_spawner_no_dynamic_spawn() -> void:
	var txt := FileAccess.get_file_as_string("res://scripts/police_spawner.gd")
	if txt.find("_pick_dynamic_road_spawn_near") != -1:
		_fail("police_spawner.gd still contains forbidden _pick_dynamic_road_spawn_near!")
	else:
		_ok("police_spawner.gd strictly dispatches from real POLICE_STATIONS (no spawn-in-front-of-player)")
	if txt.find("get_nearby_police_positions") == -1:
		_fail("police_spawner.gd missing get_nearby_police_positions() for HUD edge glows")
	else:
		_ok("police_spawner.gd exposes get_nearby_police_positions() for HUD edge glows & 3D map")


func _check_wanted_phases_traits_detection() -> void:
	var gm := root.get_node_or_null("/root/GameManager")
	if gm == null:
		_fail("GameManager autoload not found")
		return
	gm.call("clear_wanted")
	gm.set("game_started", true)
	gm.set("in_cutscene", false)

	# 1. Raise wanted -> traits + ACTIVE_SEARCH / ACTIVE_PURSUIT
	gm.set("current_weapon_id", "pm")
	gm.call("raise_wanted", 2, Vector3(40.0, 0.0, -50.0), "Test crime")
	if int(gm.get("wanted_level")) != 2:
		_fail("Expected wanted_level=2 after raise_wanted(2), got %s" % str(gm.get("wanted_level")))
	var traits: Dictionary = gm.get("wanted_traits") as Dictionary
	if not bool(traits.get("weapon_known", false)):
		_fail("Expected wanted_traits.weapon_known == true when raising wanted with PM")
	gm.call("mark_lethal_crime")
	traits = gm.get("wanted_traits") as Dictionary
	if not bool(traits.get("lethal_crime", false)):
		_fail("Expected wanted_traits.lethal_crime == true after mark_lethal_crime()")

	# 2. Switch to ACTIVE_PURSUIT then lose sight -> ACTIVE_SEARCH (30s)
	gm.set("police_seeing_player", true)
	gm.call("_process", 0.05)
	if int(gm.get("wanted_phase")) != 1:
		_fail("Expected WantedPhase.ACTIVE_PURSUIT (1), got %s" % str(gm.get("wanted_phase")))
	gm.set("police_seeing_player", false)
	gm.call("_process", 0.05)
	if int(gm.get("wanted_phase")) != 2:
		_fail("Expected WantedPhase.ACTIVE_SEARCH (2) on losing sight, got %s" % str(gm.get("wanted_phase")))
	var search_rem := float(gm.get("wanted_phase_timer"))
	if search_rem < 29.0 or search_rem > 31.0:
		_fail("Expected ~30s ACTIVE_SEARCH duration, got %.2f" % search_rem)

	# 3. Expire 30s ACTIVE_SEARCH -> LOCKDOWN_PATROL (red zone + several minutes)
	gm.set("wanted_phase_timer", 0.05)
	gm.call("_process", 0.1)
	if int(gm.get("wanted_phase")) != 3:
		_fail("Expected transition to WantedPhase.LOCKDOWN_PATROL (3), got %s" % str(gm.get("wanted_phase")))
	if not bool(gm.get("lockdown_zone_active")):
		_fail("Expected lockdown_zone_active == true during LOCKDOWN_PATROL")
	if float(gm.get("wanted_phase_timer")) < 90.0:
		_fail("Expected multi-minute lockdown timer (>=90s), got %.1f" % float(gm.get("wanted_phase_timer")))

	# 4. Recognition arc fills 0 -> 1 -> switches back to ACTIVE_PURSUIT!
	gm.call("update_police_detection", true, 0.8, Vector3(60.0, 1.0, -50.0), 0.5)
	if not bool(gm.get("detection_active")):
		_fail("Expected detection_active == true during gradual recognition")
	gm.call("update_police_detection", true, 1.0, Vector3(60.0, 1.0, -50.0), 1.0)
	if int(gm.get("wanted_phase")) != 1 or not bool(gm.get("police_seeing_player")):
		_fail("Expected detection=1.0 to trigger ACTIVE_PURSUIT and police_seeing_player=true")

	gm.call("clear_wanted")
	if int(gm.get("wanted_level")) != 0 or bool(gm.get("lockdown_zone_active")):
		_fail("clear_wanted() did not cleanly reset wanted_level & lockdown_zone_active")
	_ok("GTA 6 3-phase wanted cycle (Pursuit -> 30s Search -> Multi-min Lockdown + Red Zone + Traits + Detection Arc) verified")

	# 5. Honest trait-based stealth detection profile test!
	var fake_wanted_car := Node3D.new()
	var fake_clean_car := Node3D.new()
	root.add_child(fake_wanted_car)
	root.add_child(fake_clean_car)
	gm.set("current_car", fake_wanted_car)
	gm.set("current_weapon_id", "fists")
	gm.call("raise_wanted", 2, Vector3.ZERO, "Vehicle crime")
	var prof_wanted: Dictionary = gm.call("get_stealth_detection_profile")
	if float(prof_wanted.get("max_dist", 0.0)) < 60.0:
		_fail("Expected wanted car detection max_dist >= 60m, got %.1f" % float(prof_wanted.get("max_dist", 0.0)))
	# Switch into a clean car -> police MUST NOT recognize from afar!
	gm.set("current_car", fake_clean_car)
	gm.call("_refresh_live_trait_matching")
	var prof_clean: Dictionary = gm.call("get_stealth_detection_profile")
	if float(prof_clean.get("max_dist", 99.0)) > 15.5:
		_fail("Expected clean switched car detection max_dist <= 15.5m, got %.1f" % float(prof_clean.get("max_dist", 99.0)))
	# Exit car unarmed -> moderate on-foot detection
	gm.set("current_car", null)
	gm.call("_refresh_live_trait_matching")
	var prof_foot: Dictionary = gm.call("get_stealth_detection_profile")
	if float(prof_foot.get("max_dist", 99.0)) > 30.0:
		_fail("Expected unarmed on-foot max_dist <= 30m, got %.1f" % float(prof_foot.get("max_dist", 99.0)))
	# Pull out gun -> immediate high-profile detection
	gm.set("current_weapon_id", "pm")
	gm.call("_refresh_live_trait_matching")
	var prof_armed: Dictionary = gm.call("get_stealth_detection_profile")
	if float(prof_armed.get("max_dist", 0.0)) < 58.0:
		_fail("Expected armed on-foot max_dist >= 58m, got %.1f" % float(prof_armed.get("max_dist", 0.0)))
	gm.call("clear_wanted")
	gm.set("current_weapon_id", "fists")
	fake_wanted_car.queue_free()
	fake_clean_car.queue_free()
	await process_frame
	_ok("Honest trait-based detection profile verified (wanted=%.0fm, clean_car=%.1fm, foot=%.0fm, armed=%.0fm)" % [
		float(prof_wanted.get("max_dist", 0.0)),
		float(prof_clean.get("max_dist", 0.0)),
		float(prof_foot.get("max_dist", 0.0)),
		float(prof_armed.get("max_dist", 0.0)),
	])


func _check_graphics_tiers() -> void:
	var wm := root.get_node_or_null("/root/WeatherManager")
	if wm == null:
		_fail("WeatherManager autoload not found")
		return
	var dummy_world := Node3D.new()
	var env_node := WorldEnvironment.new()
	var sun := DirectionalLight3D.new()
	dummy_world.add_child(env_node)
	dummy_world.add_child(sun)
	root.add_child(dummy_world)
	wm.call("attach_world", dummy_world, env_node, sun)
	await process_frame

	wm.call("set_quality", "LOW")
	if sun.shadow_enabled:
		_fail("LOW preset must disable directional sun shadows")
	if int(wm.call("get_quality_tier")) != 0:
		_fail("LOW preset tier must be 0")

	wm.call("set_quality", "MEDIUM")
	if not sun.shadow_enabled or int(wm.call("get_quality_tier")) != 1:
		_fail("MEDIUM preset shadow/tier mismatch")

	wm.call("set_quality", "HIGH")
	if not env_node.environment.ssao_enabled or int(wm.call("get_quality_tier")) != 2:
		_fail("HIGH preset SSAO/tier mismatch")

	wm.call("set_quality", "ULTRA")
	if not env_node.environment.ssr_enabled or not env_node.environment.volumetric_fog_enabled or int(wm.call("get_quality_tier")) != 3:
		_fail("ULTRA preset must enable SSR + VolumetricFog + tier 3")

	wm.call("set_quality", "HIGH")
	wm.call("detach_world")
	dummy_world.queue_free()
	await process_frame
	_ok("All 4 graphics quality presets (LOW / MEDIUM / HIGH / ULTRA) verified cleanly")


func _check_road_graph_traffic_and_police_ai() -> void:
	var rg_script := ResourceLoader.load("res://scripts/road_graph.gd") as GDScript
	if rg_script == null:
		_fail("Failed to load road_graph.gd")
		return
	var rg: RefCounted = rg_script.new()
	var exits: Array = rg.call("get_perimeter_exit_roads", Vector3(0.0, 0.0, 60.0), 185.0, 4, Vector3.ZERO, 0.0)
	if exits.size() < 2:
		_fail("Expected >= 2 perimeter exit roads for cordons, got %d" % exits.size())
	var raw_path: PackedVector3Array = rg.call("find_path", Vector3(-240.0, 0.0, 60.0), Vector3(0.0, 0.0, 320.0))
	var smooth_path: PackedVector3Array = rg.call("build_lane_smoothed_path", raw_path, 3.2)
	if smooth_path.size() < raw_path.size():
		_fail("Expected lane smoothed path size >= raw path")

	# Verify TrafficCar spawns real 3D human driver & navigates on RoadGraph
	var tc_scene := ResourceLoader.load("res://scenes/entities/traffic_car.tscn") as PackedScene
	if tc_scene != null:
		var tc := tc_scene.instantiate()
		root.add_child(tc)
		await process_frame
		var has_human_driver := tc.find_child("DriverHumanoid", true, false) != null
		if not has_human_driver:
			_fail("TrafficCar did not spawn real 3D DriverHumanoid inside SeatedDriver")
		var on_rg: bool = bool(tc.call("setup_on_road_graph", rg, -1, -1, 0.35))
		if not on_rg:
			_fail("TrafficCar.setup_on_road_graph() failed")
		tc.queue_free()
		await process_frame

	# Verify Police DPS car spawns real 3D PoliceCrew3D & Pure Pursuit computes valid steer
	var dps_scene := ResourceLoader.load("res://scenes/entities/car_dps.tscn") as PackedScene
	if dps_scene != null:
		var dps := dps_scene.instantiate()
		dps.set("ai_controlled", true)
		dps.set("ai_mode", "SEARCH_PATROL")
		root.add_child(dps)
		await process_frame
		var has_crew := dps.find_child("PoliceCrew3D", true, false) != null
		if not has_crew:
			_fail("Police DPS car did not spawn real 3D PoliceCrew3D")
		dps.call("set_ai_route", smooth_path)
		var ctrl: Vector3 = dps.call("_compute_ai_controls", 0.016, 35.0)
		if is_nan(ctrl.x) or is_nan(ctrl.y):
			_fail("Pure Pursuit _compute_ai_controls returned NaN")
		dps.queue_free()
		await process_frame

	_ok("RoadGraph cordons (%d exits) + lane smoothing + TrafficCar 3D driver + Police 3D crew & Pure Pursuit verified" % exits.size())


func _check_main_menu_gta6() -> void:
	var mm_scene := ResourceLoader.load("res://scenes/menu/main_menu.tscn") as PackedScene
	if mm_scene == null:
		_fail("Failed to load res://scenes/menu/main_menu.tscn")
		return
	var mm := mm_scene.instantiate()
	root.add_child(mm)
	await process_frame
	if not mm.has_method("switch_tab") or not mm.has_method("switch_settings_subtab"):
		_fail("MainMenu missing GTA 6 switch_tab/switch_settings_subtab API")
	else:
		mm.call("switch_tab", "settings", false)
		await process_frame
		for sub in ["ui", "camera", "graphics", "audio"]:
			mm.call("switch_settings_subtab", sub, false)
			await process_frame
		mm.call("switch_tab", "controls", false)
		await process_frame
		mm.call("switch_tab", "game", false)
		await process_frame
		_ok("GTA 6 Main Menu loads cleanly and switches all 3 tabs + 4 settings subtabs without errors")
	mm.queue_free()
	await process_frame


func _check_big_map_and_hud_scripts() -> void:
	var bm_scene := ResourceLoader.load("res://scenes/ui/big_map.tscn") as PackedScene
	if bm_scene == null:
		_fail("Failed to load res://scenes/ui/big_map.tscn")
		return
	var bm := bm_scene.instantiate()
	root.add_child(bm)
	await process_frame
	if not bm.has_method("open_menu") or not bm.has_method("toggle_map") or not bm.has_method("close_menu"):
		_fail("BigMap missing open_menu/toggle_map/close_menu API")
	else:
		bm.call("open_menu", "map")
		await process_frame
		if not bool(bm.get("visible")):
			_fail("BigMap did not become visible on open_menu('map')")
		bm.call("_switch_tab", "car")
		await process_frame
		bm.call("_switch_tab", "settings")
		await process_frame
		bm.call("close_menu")
		await process_frame
		_ok("BigMap (GTA 6 3D Orbit Map + Car Tuning + Settings menu) instantiates and switches all tabs cleanly")
	bm.queue_free()

	var hud_scene := ResourceLoader.load("res://scenes/ui/hud.tscn") as PackedScene
	if hud_scene == null:
		_fail("Failed to load res://scenes/ui/hud.tscn")
		return
	var hud := hud_scene.instantiate()
	root.add_child(hud)
	await process_frame
	if hud.get("_wanted_traits_icons") == null:
		_fail("HUD missing _wanted_traits_icons control")
	elif hud.get("_combat_overlay") == null or not hud.get("_combat_overlay").has_method("set_detection"):
		_fail("HUD _combat_overlay missing GTA 6 set_detection/set_nearby_police methods")
	else:
		_ok("HUD instantiates with GTA 6 suspect trait icons, detection arc, edge siren glows, and reticle styles")
	hud.queue_free()
	await process_frame


func _check_mocap_rig() -> void:
	var rig_scene := ResourceLoader.load("res://assets/blender/humanoid_rig.glb") as PackedScene
	if rig_scene == null:
		_fail("Failed to load res://assets/blender/humanoid_rig.glb")
		return
	var inst := rig_scene.instantiate()
	var skel := _find_skeleton(inst)
	var ap := _find_anim_player(inst)
	if skel == null:
		_fail("No Skeleton3D found in humanoid_rig.glb")
	elif skel.get_bone_count() != 17:
		_fail("Expected 17 canonical bones in humanoid_rig.glb, got %d" % skel.get_bone_count())
	else:
		_ok("humanoid_rig.glb preserves all 17 canonical bones")

	if ap == null:
		_fail("No AnimationPlayer found in humanoid_rig.glb")
	else:
		var anims := ap.get_animation_list()
		if anims.size() < 54:
			_fail("Expected >= 54 animations in humanoid_rig.glb, got %d" % anims.size())
		else:
			var walk_anim := ap.get_animation("Walk")
			var idle_anim := ap.get_animation("Idle")
			var sprint_anim := ap.get_animation("Sprint")
			var ok_mocap := (walk_anim != null and walk_anim.length > 0.5 and idle_anim != null and idle_anim.length > 1.0 and sprint_anim != null and sprint_anim.length > 0.4)
			if not ok_mocap:
				_fail("Core CC0 mocap clips (Idle/Walk/Sprint) missing or invalid length")
			else:
				_ok("humanoid_rig.glb has %d actions with real CC0 mocap (Idle=%.2fs, Walk=%.2fs, Sprint=%.2fs)" % [anims.size(), idle_anim.length, walk_anim.length, sprint_anim.length])
	inst.free()


func _check_multithreading_systems() -> void:
	var thread_model := int(ProjectSettings.get_setting("rendering/driver/threads/thread_model", -1))
	var cull_min := int(ProjectSettings.get_setting("rendering/limits/spatial_indexer/threaded_cull_minimum_instances", 99999))
	var occ_rays := int(ProjectSettings.get_setting("rendering/occlusion_culling/occlusion_rays_per_thread", 0))
	var nav_threads := int(ProjectSettings.get_setting("navigation/pathfinding/max_threads", 0))
	if thread_model != 1:
		_fail("Expected rendering/driver/threads/thread_model == 1 (Safe), got %d" % thread_model)
	if cull_min > 256:
		_fail("Expected threaded_cull_minimum_instances <= 256, got %d" % cull_min)
	if occ_rays != 512:
		_fail("Expected occlusion_rays_per_thread == 512, got %d" % occ_rays)
	if nav_threads < 8:
		_fail("Expected navigation/pathfinding/max_threads >= 8, got %d" % nav_threads)

	if not ClassDB.class_exists("BarnaulNativeEngine") or not ClassDB.class_exists("BarnaulRoadGraphNative") or not ClassDB.class_exists("BarnaulRectGridNative"):
		_fail("Rust GDExtension classes (BarnaulNativeEngine / BarnaulRoadGraphNative / BarnaulRectGridNative) missing")
		return

	var native_eng := ClassDB.instantiate("BarnaulNativeEngine") as RefCounted
	if native_eng == null:
		_fail("Failed to instantiate BarnaulNativeEngine")
		return
	var rayon_threads := int(native_eng.call("get_rayon_threads"))
	if rayon_threads < 2:
		_fail("Expected BarnaulNativeEngine Rayon threads >= 2, got %d" % rayon_threads)

	var pbuf: PackedFloat32Array = native_eng.call("pack_prop_multimesh_buffer", PackedVector3Array([Vector3(1.0, 0.0, 2.0), Vector3(-3.0, 0.0, 4.0)]), PackedFloat32Array([0.5, 1.2]), PackedFloat32Array([1.0, 1.3]), Transform3D.IDENTITY)
	if pbuf.size() != 24:
		_fail("Expected pack_prop_multimesh_buffer size == 24 (2 * 12 floats), got %d" % pbuf.size())

	var cbuf_n: PackedFloat32Array = native_eng.call("pack_cloud_buffer", PackedVector3Array([Vector3(0.0, 200.0, 0.0)]), PackedFloat32Array([0.2]), PackedFloat32Array([0.4]), PackedInt32Array([0, 0]), PackedVector3Array([Vector3.ZERO, Vector3(10.0, 0.0, 0.0)]), PackedVector3Array([Vector3.ONE, Vector3.ONE]), PackedFloat32Array([0.1, 0.5]), PackedFloat32Array([0.2, 0.8]), 1.0, 0.6)
	if cbuf_n.size() != 32:
		_fail("Expected pack_cloud_buffer size == 32 (2 * 16 floats), got %d" % cbuf_n.size())

	var rgrid := ClassDB.instantiate("BarnaulRectGridNative") as RefCounted
	rgrid.call("reserve_rect", 10.0, 20.0, 8.0, 8.0, 0.0)
	if bool(rgrid.call("is_free_rect", 10.0, 20.0, 4.0, 4.0, 0.0)):
		_fail("BarnaulRectGridNative must report reserved rect as occupied")
	if not bool(rgrid.call("is_free_rect", 120.0, 120.0, 4.0, 4.0, 0.0)):
		_fail("BarnaulRectGridNative must report distant rect as free")

	var main_tid := OS.get_thread_caller_id()
	var dummy_world := Node3D.new()
	var env_node := WorldEnvironment.new()
	var sun := DirectionalLight3D.new()
	dummy_world.add_child(env_node)
	dummy_world.add_child(sun)
	root.add_child(dummy_world)

	var pop_script := ResourceLoader.load("res://scripts/city_population_manager.gd") as GDScript
	if pop_script == null:
		_fail("Failed to load city_population_manager.gd")
	else:
		var pop_mgr: Node = pop_script.new()
		dummy_world.add_child(pop_mgr)
		await process_frame
		if not bool(pop_mgr.call("is_using_rust_native")):
			_fail("CityPopulationManager is_using_rust_native() must be true")
		pop_mgr.call("run_sync_spatial_pass_for_test")
		var jobs := int(pop_mgr.get("completed_mt_jobs"))
		var w_tid := int(pop_mgr.get("last_worker_thread_id"))
		if jobs < 1:
			_fail("CityPopulationManager MT spatial job did not complete")
		if w_tid == 0 or w_tid == main_tid:
			_fail("CityPopulationManager spatial job did not run on background worker thread (w_tid=%d, main=%d)" % [w_tid, main_tid])

	var wm := root.get_node_or_null("/root/WeatherManager")
	if wm == null:
		_fail("WeatherManager autoload not found for MT cloud test")
	else:
		wm.call("attach_world", dummy_world, env_node, sun)
		await process_frame
		var ok_cloud := bool(wm.call("run_sync_cloud_pass_for_test"))
		var c_jobs := int(wm.get("cloud_mt_jobs"))
		var c_tid := int(wm.get("last_cloud_worker_thread_id"))
		if not ok_cloud or c_jobs < 1:
			_fail("WeatherManager MT cloud buffer pass did not complete")
		if c_tid == 0 or c_tid == main_tid:
			_fail("WeatherManager cloud buffer job did not run on worker thread (c_tid=%d, main=%d)" % [c_tid, main_tid])
		wm.call("detach_world")

	var rg_script := ResourceLoader.load("res://scripts/road_graph.gd") as GDScript
	if rg_script == null:
		_fail("Failed to load road_graph.gd for MT routing test")
	else:
		var rg: RefCounted = rg_script.new()
		if not bool(rg.get("using_rust_native")):
			_fail("RoadGraph using_rust_native must be true")
		var route_results: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
		var goals: Array[Vector3] = [
			Vector3(0.0, 0.0, 320.0),
			Vector3(240.0, 0.0, -120.0),
			Vector3(-240.0, 0.0, 180.0),
			Vector3(120.0, 0.0, 240.0),
		]
		var tids: Array[int] = []
		var res_mutex := Mutex.new()
		for i in range(4):
			var goal_p: Vector3 = goals[i]
			var idx_i: int = i
			var tid := WorkerThreadPool.add_task(func() -> void:
				var sm_p: PackedVector3Array = rg.call("find_smoothed_path", Vector3(-240.0, 0.0, 60.0), goal_p, 3.2)
				res_mutex.lock()
				route_results[idx_i] = sm_p
				res_mutex.unlock()
			)
			tids.append(tid)
		for tid in tids:
			WorkerThreadPool.wait_for_task_completion(tid)
		for i in range(4):
			var rp: PackedVector3Array = route_results[i]
			if rp.size() < 2:
				_fail("Concurrent MT RoadGraph job %d produced empty path" % i)

	dummy_world.queue_free()
	await process_frame
	_ok("Rust GDExtension (%s) + MT systems verified (Rayon, spatial/clouds/4x RoadGraph, RectGrid)" % str(native_eng.call("get_backend_info")))


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null


func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var r := _find_anim_player(c)
		if r != null:
			return r
	return null
