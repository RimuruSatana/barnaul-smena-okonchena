class_name FoodKiosk
extends Node3D
## Ларек с едой («Грильница №0» — шаурма 200₽ фулл HP, «Ярче-Темнее» — кофе/энергетик 120₽ +35HP + бафф 45с).

@export_enum("shawarma", "coffee") var kiosk_type: String = "shawarma"
@export var shop_name: String = "Грильница №0"
@export var price: int = 200
@export var heal_amount: float = 100.0
@export var buff_duration: float = 0.0

var _player_inside: bool = false
var _prompt_active: bool = false
var _cooldown: float = 0.0
var _prompt_id: String = ""
var _talk_timer: float = 0.0

@onready var _trigger: Area3D = $TriggerArea
@onready var _vendor: Node3D = $Vendor


func _ready() -> void:
	_prompt_id = "shop_%d" % get_instance_id()
	if not is_in_group("food_kiosks"):
		add_to_group("food_kiosks")
	_trigger.collision_layer = 16
	_trigger.collision_mask = 2
	_trigger.body_entered.connect(_on_body_entered)
	_trigger.body_exited.connect(_on_body_exited)
	set_process(false)


func _exit_tree() -> void:
	if _prompt_id != "":
		_prompt_active = false
		GameManager.set_interaction_prompt(_prompt_id, "", false, 10)


func _input(event: InputEvent) -> void:
	if not _player_inside or GameManager.in_cutscene or GameManager.ui_modal_open or GameManager.current_car != null:
		return
	if _cooldown > 0.0:
		return
	if event.is_action_pressed("interact"):
		_buy_food()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)

	if _talk_timer > 0.0:
		_talk_timer = maxf(0.0, _talk_timer - delta)
		if _talk_timer == 0.0 and is_instance_valid(_vendor) and _vendor.has_method("set_talking"):
			_vendor.call("set_talking", false)

	if _player_inside and GameManager.current_car == null and not GameManager.in_cutscene and not GameManager.ui_modal_open:
		var heal_i := int(roundf(heal_amount))
		var buff_i := int(roundf(buff_duration))
		var item_label := ""
		if kiosk_type == "shawarma":
			item_label = "Шаурма — %d ₽ (+%d HP)" % [price, heal_i]
		elif buff_i > 0:
			item_label = "Кофе/Энергетик — %d ₽ (+%d HP и бодрость %dс)" % [price, heal_i, buff_i]
		else:
			item_label = "Кофе/Энергетик — %d ₽ (+%d HP)" % [price, heal_i]
		_set_prompt("[E] %s: %s" % [shop_name, item_label], true)
	else:
		_set_prompt("", false)
		if not _player_inside and _cooldown <= 0.0 and _talk_timer <= 0.0:
			set_process(false)


func _buy_food() -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if not GameManager.spend_money(price):
		if vm != null and vm.has_method("play_ui_sfx"):
			vm.call("play_ui_sfx", "ui_error")
		GameManager.notify("Не хватает денег! Нужно %d ₽" % price)
		return

	_cooldown = 1.2
	GameManager.heal_player(heal_amount)
	if buff_duration > 0.0:
		GameManager.speed_buff_timer = maxf(GameManager.speed_buff_timer, buff_duration)
		GameManager.set_stamina(GameManager.max_stamina)

	if is_instance_valid(GameManager.player_node) and GameManager.player_node.has_method("play_action_anim"):
		GameManager.player_node.call("play_action_anim", "Eat_Drink", 1.5)
	if is_instance_valid(_vendor) and _vendor.has_method("set_talking"):
		_vendor.call("set_talking", true)
		_talk_timer = 2.0

	if vm != null:
		if vm.has_method("play_sfx"):
			vm.call("play_sfx", "eat_drink")
		if vm.has_method("play_bark"):
			vm.call("play_bark", "oleg_eat", global_position)

	var heal_i := int(roundf(heal_amount))
	var buff_i := int(roundf(buff_duration))
	if kiosk_type == "shawarma":
		GameManager.notify("Шаурма из «%s» зашла как родная! +%d HP (HP: %d)" % [shop_name, heal_i, int(GameManager.hp)])
	elif buff_i > 0:
		GameManager.notify("Бодрость на %dс! Бесконечная выносливость и +%d HP" % [buff_i, heal_i])
	else:
		GameManager.notify("Напиток из «%s»! +%d HP (HP: %d)" % [shop_name, heal_i, int(GameManager.hp)])


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		_player_inside = true
		set_process(true)


func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		_player_inside = false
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
