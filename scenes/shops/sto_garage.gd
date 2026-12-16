class_name StoGarage
extends Node3D
## СТО «На Коленке» — заезд авто или вход пешком для тюнинга, ремонта и перекраски.

signal sto_opened(garage_name: String, car: Node3D)

@export var garage_name: String = "СТО «На Коленке»"

var _player_inside: bool = false
var _car_inside: Node3D = null
var _prompt_active: bool = false
var _prompt_id: String = ""
var _talking_active: bool = false
var _talk_timer: float = 0.0

@onready var _trigger: Area3D = $TriggerArea
@onready var _mechanic: Node3D = $Mechanic


func _ready() -> void:
	_prompt_id = "shop_%d" % get_instance_id()
	if not is_in_group("sto_garages"):
		add_to_group("sto_garages")
	_trigger.collision_layer = 16
	_trigger.collision_mask = 2 | 4
	_trigger.body_entered.connect(_on_body_entered)
	_trigger.body_exited.connect(_on_body_exited)
	set_process(false)


func _exit_tree() -> void:
	_reset_talking()
	if _prompt_id != "":
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)


func _input(event: InputEvent) -> void:
	if GameManager.in_cutscene or GameManager.ui_modal_open or GameManager.hp <= 0.0:
		return
	if not _can_interact():
		return
	if event.is_action_pressed("interact"):
		var target_car := _resolve_target_car()
		if is_instance_valid(_mechanic) and _mechanic.has_method("set_talking"):
			_mechanic.call("set_talking", true)
		_talking_active = true
		_talk_timer = 2.5
		var vm := get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_bark"):
			vm.call("play_bark", "kolya_sto", global_position)
		GameManager.shop_ui_requested.emit("sto", {
			"garage": self,
			"garage_name": garage_name,
			"car": target_car,
		})
		sto_opened.emit(garage_name, target_car)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _talking_active:
		if GameManager.ui_modal_open:
			_talk_timer = 0.0
		else:
			if _talk_timer > 0.0:
				_talk_timer = maxf(0.0, _talk_timer - delta)
			if _talk_timer <= 0.0:
				_reset_talking()

	if GameManager.in_cutscene or GameManager.ui_modal_open or GameManager.hp <= 0.0:
		_set_prompt("", false)
		return
	if _can_interact():
		_set_prompt("[E] %s — Тюнинг, ремонт и перекраска (500 ₽)" % garage_name, true)
	else:
		_set_prompt("", false)
		if not _player_inside and not is_instance_valid(_car_inside) and not _talking_active:
			set_process(false)


func _can_interact() -> bool:
	if is_instance_valid(_car_inside) and GameManager.current_car == _car_inside:
		return true
	if _player_inside and GameManager.current_car == null:
		return true
	return false


func _resolve_target_car() -> Node3D:
	if is_instance_valid(GameManager.current_car):
		return GameManager.current_car
	if is_instance_valid(_car_inside):
		return _car_inside
	if is_instance_valid(GameManager.player_home_car):
		return GameManager.player_home_car
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node is Node3D and (node as Node3D).global_position.distance_to(global_position) < 16.0:
			return node as Node3D
	return null


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		_player_inside = true
		set_process(true)
	elif body.is_in_group("vehicles"):
		_car_inside = body as Node3D
		set_process(true)


func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		_player_inside = false
	elif body == _car_inside:
		_car_inside = null
	if not _can_interact():
		_reset_talking()
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)


func _reset_talking() -> void:
	if not _talking_active:
		return
	_talking_active = false
	_talk_timer = 0.0
	if is_instance_valid(_mechanic) and _mechanic.has_method("set_talking"):
		_mechanic.call("set_talking", false)


func _set_prompt(text: String, vis: bool) -> void:
	if _prompt_id == "":
		_prompt_id = "shop_%d" % get_instance_id()
	if vis:
		_prompt_active = true
		GameManager.set_interaction_prompt(_prompt_id, text, true, 10)
	elif _prompt_active:
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)
