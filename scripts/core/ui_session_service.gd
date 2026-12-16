class_name UiSessionService
extends RefCounted
## Подсказки взаимодействия [E], уведомления, модальный курсор, цели миссии и пользовательские метки.

var _active_prompts: Dictionary = {}
var _last_prompt_text: String = ""
var _last_prompt_visible: bool = false


func reset_for_new_game(gm: Node) -> void:
	gm.set("current_objective_title", "")
	gm.set("current_objective_desc", "")
	gm.set("current_target_pos", Vector3.ZERO)
	gm.set("has_mission_target", false)
	gm.set("custom_waypoint_pos", Vector3.ZERO)
	gm.set("has_custom_waypoint", false)
	EventBus.custom_waypoint_changed.emit(false, Vector3.ZERO)
	_active_prompts.clear()
	_last_prompt_text = ""
	_last_prompt_visible = false
	EventBus.interaction_prompt_changed.emit("", false)


func set_interaction_prompt(source_id: String, text: String, visible: bool, priority: int = 0) -> void:
	if visible and text != "":
		_active_prompts[source_id] = {"text": text, "priority": priority}
	else:
		_active_prompts.erase(source_id)
	_refresh_interaction_prompt()


func clear_interaction_prompts() -> void:
	if _active_prompts.is_empty() and not _last_prompt_visible and _last_prompt_text == "":
		return
	_active_prompts.clear()
	_refresh_interaction_prompt()


func has_active_prompt_above(priority: int) -> bool:
	for entry in _active_prompts.values():
		if int(entry.get("priority", 0)) > priority:
			return true
	return false


func _refresh_interaction_prompt() -> void:
	var best_text := ""
	var best_vis := false
	var best_prio := -2147483648
	for entry_var in _active_prompts.values():
		var entry: Dictionary = entry_var
		var text := str(entry.get("text", ""))
		if text == "":
			continue
		var prio := int(entry.get("priority", 0))
		if not best_vis or prio > best_prio or (prio == best_prio and text > best_text):
			best_prio = prio
			best_text = text
			best_vis = true
	if best_text != _last_prompt_text or best_vis != _last_prompt_visible:
		_last_prompt_text = best_text
		_last_prompt_visible = best_vis
		EventBus.interaction_prompt_changed.emit(best_text, best_vis)


func set_mission_objective(gm: Node, title: String, desc: String, target_pos: Vector3 = Vector3.ZERO, has_target: bool = false) -> void:
	gm.set("current_objective_title", title)
	gm.set("current_objective_desc", desc)
	gm.set("current_target_pos", target_pos)
	gm.set("has_mission_target", has_target)
	EventBus.mission_objective_changed.emit(title, desc, target_pos, has_target)


func set_ui_modal(gm: Node, open: bool) -> void:
	gm.set("ui_modal_open", open)
	if open:
		clear_interaction_prompts()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif bool(gm.get("game_started")) and not bool(gm.get("in_cutscene")):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_custom_waypoint(gm: Node, pos: Vector3) -> void:
	gm.set("custom_waypoint_pos", pos)
	gm.set("has_custom_waypoint", true)
	EventBus.custom_waypoint_changed.emit(true, pos)
	var vm := gm.get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_ui_sfx"):
		vm.call("play_ui_sfx", "ui_click", -4.0)


func clear_custom_waypoint(gm: Node) -> void:
	var had := bool(gm.get("has_custom_waypoint"))
	gm.set("has_custom_waypoint", false)
	gm.set("custom_waypoint_pos", Vector3.ZERO)
	EventBus.custom_waypoint_changed.emit(false, Vector3.ZERO)
	if had:
		var vm := gm.get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_ui_sfx"):
			vm.call("play_ui_sfx", "ui_click", -5.0)
