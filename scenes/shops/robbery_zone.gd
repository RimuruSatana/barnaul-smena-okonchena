class_name RobberyZone
extends Node3D
## Интерактивная касса магазина — удержание [E] для ограбления, реакция кассира и розыск.

signal robbery_started(shop_name: String)
signal robbery_completed(shop_name: String, reward: int)

@export var shop_name: String = "Мария-Два"
@export var reward_cash: int = 2500
@export var wanted_stars: int = 2
@export var robbery_duration: float = 6.0
@export var cooldown_duration: float = 120.0

var _player_inside: bool = false
var _is_robbing: bool = false
var _progress: float = 0.0
var _cooldown_left: float = 0.0
var _anim_tick: float = 0.0
var _prompt_active: bool = false
var _prompt_id: String = ""
var _hands_up_timer: float = 0.0

@onready var _trigger: Area3D = $TriggerArea
@onready var _cashier: Node3D = $Cashier


func _ready() -> void:
	_prompt_id = "shop_%d" % get_instance_id()
	if not is_in_group("robbery_zones"):
		add_to_group("robbery_zones")
	_trigger.collision_layer = 16
	_trigger.collision_mask = 2
	var col := _trigger.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col != null and col.shape is CylinderShape3D:
		var cyl := (col.shape as CylinderShape3D).duplicate() as CylinderShape3D
		cyl.radius = maxf(cyl.radius, 4.5)
		col.shape = cyl
	_trigger.body_entered.connect(_on_body_entered)
	_trigger.body_exited.connect(_on_body_exited)
	set_process(false)


func _exit_tree() -> void:
	if _prompt_id != "":
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)


func reset_cooldown() -> void:
	_cooldown_left = 0.0
	_is_robbing = false
	_progress = 0.0
	_hands_up_timer = 0.0
	if is_instance_valid(_cashier) and _cashier.has_method("set_hands_up"):
		_cashier.call("set_hands_up", false)


func _process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(0.0, _cooldown_left - delta)

	if _hands_up_timer > 0.0:
		_hands_up_timer = maxf(0.0, _hands_up_timer - delta)
		if _hands_up_timer == 0.0 and is_instance_valid(_cashier) and _cashier.has_method("set_hands_up"):
			_cashier.call("set_hands_up", false)

	if not _player_inside:
		if _is_robbing:
			_cancel_robbery()
		if _cooldown_left <= 0.0 and _hands_up_timer <= 0.0:
			set_process(false)
		return

	if GameManager.in_cutscene or GameManager.ui_modal_open or GameManager.current_car != null or GameManager.hp <= 0.0 or GameManager.mission_combat_blocks_robbery:
		if _is_robbing:
			_cancel_robbery()
		_set_prompt("", false)
		return

	if _cooldown_left > 0.0:
		_set_prompt("Касса «%s» пуста (перезарядка %dс)" % [shop_name, int(ceilf(_cooldown_left))], true)
		return

	if Input.is_action_pressed("interact"):
		if not _is_robbing:
			_start_robbery()
		_progress += delta / maxf(1.0, robbery_duration)
		_anim_tick -= delta
		if _anim_tick <= 0.0:
			_anim_tick = 1.1
			if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("play_action_anim"):
				GameManager.player_node.call("play_action_anim", "Robbery_Crack", 1.1)

		GameManager.robbery_progress_changed.emit(true, clampf(_progress, 0.0, 1.0), "Ограбление: %s" % shop_name)
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)

		if _progress >= 1.0:
			_complete_robbery()
	else:
		if _is_robbing:
			_cancel_robbery()
		_set_prompt("Удерживайте [E] чтобы ограбить кассу («%s»)" % shop_name, true)


func _start_robbery() -> void:
	_is_robbing = true
	_progress = 0.0
	_anim_tick = 0.0
	_hands_up_timer = 0.0
	if is_instance_valid(_cashier) and _cashier.has_method("set_hands_up"):
		_cashier.call("set_hands_up", true)
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_bark"):
		vm.call("play_bark", "cashier_1", global_position)
	robbery_started.emit(shop_name)


func _cancel_robbery() -> void:
	_is_robbing = false
	_progress = 0.0
	_hands_up_timer = 0.0
	if is_instance_valid(_cashier) and _cashier.has_method("set_hands_up"):
		_cashier.call("set_hands_up", false)
	GameManager.robbery_progress_changed.emit(false, 0.0, "")


func _complete_robbery() -> void:
	_is_robbing = false
	_progress = 0.0
	_cooldown_left = cooldown_duration
	_hands_up_timer = 4.0
	GameManager.robbery_progress_changed.emit(false, 1.0, "")
	GameManager.add_money(reward_cash)
	GameManager.raise_wanted(wanted_stars, global_position, "Ограбление: " + shop_name)

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx"):
		vm.call("play_sfx", "cash_register")
	GameManager.notify("Касса взята: +%d ₽ (%s)" % [reward_cash, shop_name])

	var mm := get_node_or_null("/root/MissionManager")
	if mm != null and mm.has_method("notify_robbery_completed"):
		mm.call("notify_robbery_completed", shop_name, global_position)

	robbery_completed.emit(shop_name, reward_cash)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		_player_inside = true
		set_process(true)


func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		_player_inside = false
		if _is_robbing:
			_cancel_robbery()
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)


func _set_prompt(text: String, vis: bool) -> void:
	if _prompt_id == "":
		_prompt_id = "shop_%d" % get_instance_id()
	if vis:
		_prompt_active = true
		GameManager.set_interaction_prompt(_prompt_id, text, true, 10)
	elif _prompt_active:
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)
