class_name WantedTraitsTracker
extends RefCounted
## Учет примет подозреваемого (машина, оружие, летальность) и шкала опознания GTA 6.

const PlayerStatsService := preload("res://scripts/core/player_stats_service.gd")

var wanted_traits: Dictionary = _default_traits()
var detection_active: bool = false
var detection_progress: float = 0.0
var detection_source_pos: Vector3 = Vector3.ZERO
var _last_det_emit_prog: float = -1.0
var _last_det_emit_active: bool = false
var _notified_clean_car_id: int = 0


static func _default_traits() -> Dictionary:
	return {
		"vehicle_known": false,
		"vehicle_id": "",
		"vehicle_name": "",
		"vehicle_color": Color(0.86, 0.86, 0.84),
		"vehicle_instance_id": 0,
		"vehicle_matched": false,
		"weapon_known": false,
		"weapon_class": "",
		"weapon_visible_now": false,
		"lethal_crime": false,
	}


func reset_traits() -> void:
	wanted_traits = _default_traits()
	_notified_clean_car_id = 0
	EventBus.wanted_traits_changed.emit(wanted_traits.duplicate())


func reset_detection(gm: Node) -> void:
	detection_active = false
	detection_progress = 0.0
	detection_source_pos = Vector3.ZERO
	_last_det_emit_prog = -1.0
	_last_det_emit_active = false
	EventBus.police_detection_changed.emit(false, 0.0, Vector3.ZERO)
	if gm != null:
		var vm := gm.get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("set_detection_whoosh"):
			vm.call("set_detection_whoosh", false, 0.0)


func capture_suspect_traits(current_car: Node3D, current_weapon_id: String) -> void:
	var changed := false
	if is_instance_valid(current_car):
		var cid := current_car.get_instance_id()
		var car_col := Color(0.86, 0.86, 0.84)
		var dpc: Variant = current_car.get("default_paint_color")
		if dpc is Color:
			car_col = dpc
		var cname := str(current_car.get("display_name"))
		var car_type := str(current_car.get("car_id"))
		if not bool(wanted_traits["vehicle_known"]) or int(wanted_traits["vehicle_instance_id"]) != cid:
			wanted_traits["vehicle_known"] = true
			wanted_traits["vehicle_id"] = car_type
			wanted_traits["vehicle_name"] = cname
			wanted_traits["vehicle_color"] = car_col
			wanted_traits["vehicle_instance_id"] = cid
			wanted_traits["vehicle_matched"] = true
			changed = true
	if current_weapon_id != "fists" and current_weapon_id != "" and not is_instance_valid(current_car):
		var wclass := str(PlayerStatsService.WEAPON_DATA.get(current_weapon_id, {}).get("class", "pistol"))
		if not bool(wanted_traits["weapon_known"]) or str(wanted_traits["weapon_class"]) != wclass:
			wanted_traits["weapon_known"] = true
			wanted_traits["weapon_class"] = wclass
			wanted_traits["weapon_visible_now"] = true
			changed = true
	if changed:
		EventBus.wanted_traits_changed.emit(wanted_traits.duplicate())


func mark_lethal_crime() -> bool:
	if bool(wanted_traits.get("lethal_crime", false)):
		return false
	wanted_traits["lethal_crime"] = true
	EventBus.wanted_traits_changed.emit(wanted_traits.duplicate())
	return true


func clear_vehicle_trait(wanted_level: int) -> void:
	if bool(wanted_traits.get("vehicle_known", false)):
		wanted_traits["vehicle_known"] = false
		wanted_traits["vehicle_matched"] = false
		wanted_traits["vehicle_instance_id"] = 0
		EventBus.wanted_traits_changed.emit(wanted_traits.duplicate())
		if wanted_level > 0:
			EventBus.game_notification.emit("Машина перекрашена — ориентировка на транспорт сброшена!")


func refresh_live_matching(current_car: Node3D, current_weapon_id: String, wanted_level: int, is_pursuit: bool) -> void:
	var v_match := false
	var v_known := bool(wanted_traits.get("vehicle_known", false))
	if v_known and is_instance_valid(current_car):
		v_match = (current_car.get_instance_id() == int(wanted_traits.get("vehicle_instance_id", -1)))
		if not v_match and wanted_level > 0 and not is_pursuit:
			var cid := current_car.get_instance_id()
			if cid != _notified_clean_car_id:
				_notified_clean_car_id = cid
				EventBus.game_notification.emit("Вы сменили транспорт — полиция ищет старую машину!")
	elif not is_instance_valid(current_car):
		_notified_clean_car_id = 0
	var w_vis := (current_weapon_id != "fists" and current_weapon_id != "" and not is_instance_valid(current_car))
	if v_match != bool(wanted_traits.get("vehicle_matched", false)) or w_vis != bool(wanted_traits.get("weapon_visible_now", false)):
		wanted_traits["vehicle_matched"] = v_match
		wanted_traits["weapon_visible_now"] = w_vis
		EventBus.wanted_traits_changed.emit(wanted_traits.duplicate())


func get_stealth_detection_profile(current_car: Node3D) -> Dictionary:
	var v_known := bool(wanted_traits.get("vehicle_known", false))
	var v_matched := bool(wanted_traits.get("vehicle_matched", false))
	var w_vis := bool(wanted_traits.get("weapon_visible_now", false))
	var lethal := bool(wanted_traits.get("lethal_crime", false))
	var in_car := is_instance_valid(current_car)

	var max_dist := 26.0
	var cone_dot := 0.42
	var near_360 := 6.0
	var fill_rate := 0.44
	var tag := "ON_FOOT_UNARMED"

	if v_matched:
		max_dist = 66.0
		cone_dot = 0.22
		near_360 = 18.0
		fill_rate = 1.05
		tag = "WANTED_CAR"
	elif w_vis:
		max_dist = 60.0
		cone_dot = 0.25
		near_360 = 16.0
		fill_rate = 1.12
		tag = "ARMED"
	elif in_car and (not v_matched):
		max_dist = 13.5 if v_known else 16.5
		cone_dot = 0.46
		near_360 = 6.5
		fill_rate = 0.34 if v_known else 0.40
		tag = "CLEAN_CAR"

	if lethal:
		max_dist = minf(max_dist * 1.16, 15.0 if tag == "CLEAN_CAR" else 76.0)
		fill_rate *= 1.18

	return {
		"max_dist": max_dist,
		"cone_dot": cone_dot,
		"near_360_dist": near_360,
		"fill_rate": fill_rate,
		"high_profile": (tag == "WANTED_CAR" or tag == "ARMED"),
		"tag": tag,
	}


func step_detection(gm: Node, spotting: bool, fill_rate: float, source_pos: Vector3, delta: float) -> bool:
	## Возвращает true, если шкала опознания заполнилась до 100% и игрок обнаружен.
	if spotting:
		detection_active = true
		detection_source_pos = source_pos
		detection_progress = clampf(detection_progress + maxf(0.15, fill_rate) * delta, 0.0, 1.0)
		if detection_progress >= 1.0:
			reset_detection(gm)
			return true
	else:
		detection_progress = maxf(0.0, detection_progress - 0.55 * delta)
		detection_active = detection_progress > 0.005

	if gm != null:
		var vm := gm.get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("set_detection_whoosh"):
			vm.call("set_detection_whoosh", detection_active, detection_progress)

	if detection_active != _last_det_emit_active or absf(detection_progress - _last_det_emit_prog) >= 0.015:
		_last_det_emit_active = detection_active
		_last_det_emit_prog = detection_progress
		EventBus.police_detection_changed.emit(detection_active, detection_progress, detection_source_pos)
	return false
