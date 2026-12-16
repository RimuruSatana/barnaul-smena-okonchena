class_name WeaponShop
extends Node3D
## Лавка Валерчика — продажа ПМ, Обреза БМ-16, АКС-74У и боеприпасов.

@export var shop_name: String = "Лавка Валерчика (Гараж №14)"

var _player_inside: bool = false
var _prompt_active: bool = false
var _prompt_id: String = ""
var _talking_active: bool = false
var _talk_timer: float = 0.0

@onready var _trigger: Area3D = $TriggerArea
@onready var _valerchik: Node3D = $Valerchik


func _ready() -> void:
	_prompt_id = "shop_%d" % get_instance_id()
	if not is_in_group("weapon_shops"):
		add_to_group("weapon_shops")
	_trigger.collision_layer = 16
	_trigger.collision_mask = 2
	_trigger.body_entered.connect(_on_body_entered)
	_trigger.body_exited.connect(_on_body_exited)
	set_process(false)


func _exit_tree() -> void:
	_reset_talking()
	if _prompt_id != "":
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)


func _input(event: InputEvent) -> void:
	if not _player_inside or GameManager.in_cutscene or GameManager.ui_modal_open or GameManager.current_car != null:
		return
	if event.is_action_pressed("interact"):
		if is_instance_valid(_valerchik) and _valerchik.has_method("set_talking"):
			_valerchik.call("set_talking", true)
		_talking_active = true
		_talk_timer = 2.5
		var vm := get_node_or_null("/root/VoiceManager")
		if vm != null and vm.has_method("play_bark"):
			vm.call("play_bark", "valerchik_1", global_position)
		GameManager.shop_ui_requested.emit("weapon", {
			"shop": self,
			"shop_name": shop_name,
		})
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

	if _player_inside and GameManager.current_car == null and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		_set_prompt("[E] %s — Купить оружие и патроны" % shop_name, true)
	else:
		_set_prompt("", false)
		if not _player_inside and not _talking_active:
			set_process(false)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		_player_inside = true
		set_process(true)


func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		_player_inside = false
		_reset_talking()
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)


func _reset_talking() -> void:
	if not _talking_active:
		return
	_talking_active = false
	_talk_timer = 0.0
	if is_instance_valid(_valerchik) and _valerchik.has_method("set_talking"):
		_valerchik.call("set_talking", false)


func _set_prompt(text: String, vis: bool) -> void:
	if _prompt_id == "":
		_prompt_id = "shop_%d" % get_instance_id()
	if vis:
		_prompt_active = true
		GameManager.set_interaction_prompt(_prompt_id, text, true, 10)
	elif _prompt_active:
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)
