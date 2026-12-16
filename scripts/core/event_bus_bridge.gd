class_name EventBusBridge
extends RefCounted
## Двусторонний мост совместимости между EventBus и legacy-сигналами GameManager.

var _active: Dictionary = {}


func bind(bus: Node, gm: Node) -> void:
	if bus == null or gm == null:
		return
	for s in ["player_died", "omon_deployed"]:
		_bind_0(bus, gm, s)
	for s in [
		"wanted_level_changed", "wanted_blinking_changed", "wanted_traits_changed",
		"player_entered_car", "player_exited_car", "player_arrested",
		"cutscene_started", "cutscene_ended", "wanted_lock_changed",
		"active_hero_changed", "hitmarker_triggered", "speed_changed",
		"game_notification", "show_fps_changed",
	]:
		_bind_1(bus, gm, s)
	for s in [
		"money_changed", "hp_changed", "stamina_changed",
		"interaction_prompt_changed", "shop_ui_requested",
		"drive_by_state_changed", "custom_waypoint_changed",
	]:
		_bind_2(bus, gm, s)
	for s in [
		"wanted_phase_changed", "police_detection_changed", "lockdown_zone_changed",
		"crime_committed", "ammo_changed", "mission_banner_requested",
		"robbery_progress_changed", "arrest_progress_changed",
		"player_damaged", "search_zone_changed",
	]:
		_bind_3(bus, gm, s)
	for s in ["weapon_changed", "mission_objective_changed"]:
		_bind_4(bus, gm, s)
	_bind_chapter_title(bus, gm)


func _bind_0(bus: Node, gm: Node, s: StringName) -> void:
	bus.connect(s, func() -> void:
		if _active.has(s):
			return
		_active[s] = true
		gm.emit_signal(s)
		_active.erase(s)
	)
	gm.connect(s, func() -> void:
		if _active.has(s):
			return
		_active[s] = true
		bus.emit_signal(s)
		_active.erase(s)
	)


func _bind_1(bus: Node, gm: Node, s: StringName) -> void:
	bus.connect(s, func(a: Variant) -> void:
		if _active.has(s):
			return
		_active[s] = true
		gm.emit_signal(s, a)
		_active.erase(s)
	)
	gm.connect(s, func(a: Variant) -> void:
		if _active.has(s):
			return
		_active[s] = true
		bus.emit_signal(s, a)
		_active.erase(s)
	)


func _bind_2(bus: Node, gm: Node, s: StringName) -> void:
	bus.connect(s, func(a: Variant, b: Variant) -> void:
		if _active.has(s):
			return
		_active[s] = true
		gm.emit_signal(s, a, b)
		_active.erase(s)
	)
	gm.connect(s, func(a: Variant, b: Variant) -> void:
		if _active.has(s):
			return
		_active[s] = true
		bus.emit_signal(s, a, b)
		_active.erase(s)
	)


func _bind_3(bus: Node, gm: Node, s: StringName) -> void:
	bus.connect(s, func(a: Variant, b: Variant, c: Variant) -> void:
		if _active.has(s):
			return
		_active[s] = true
		gm.emit_signal(s, a, b, c)
		_active.erase(s)
	)
	gm.connect(s, func(a: Variant, b: Variant, c: Variant) -> void:
		if _active.has(s):
			return
		_active[s] = true
		bus.emit_signal(s, a, b, c)
		_active.erase(s)
	)


func _bind_4(bus: Node, gm: Node, s: StringName) -> void:
	bus.connect(s, func(a: Variant, b: Variant, c: Variant, d: Variant) -> void:
		if _active.has(s):
			return
		_active[s] = true
		gm.emit_signal(s, a, b, c, d)
		_active.erase(s)
	)
	gm.connect(s, func(a: Variant, b: Variant, c: Variant, d: Variant) -> void:
		if _active.has(s):
			return
		_active[s] = true
		bus.emit_signal(s, a, b, c, d)
		_active.erase(s)
	)


func _bind_chapter_title(bus: Node, gm: Node) -> void:
	var s := &"chapter_title_requested"
	bus.connect(s, func(roman: String, subtitle: String, duration: float = 3.2) -> void:
		if _active.has(s):
			return
		_active[s] = true
		gm.emit_signal(s, roman, subtitle, duration)
		_active.erase(s)
	)
	gm.connect(s, func(roman: String, subtitle: String, duration: float = 3.2) -> void:
		if _active.has(s):
			return
		_active[s] = true
		bus.emit_signal(s, roman, subtitle, duration)
		_active.erase(s)
	)
