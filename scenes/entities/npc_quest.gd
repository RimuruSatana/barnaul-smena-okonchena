class_name NpcQuest
extends NpcBase
## Квестовый / сюжетный NPC (Семёныч, Дядя Коля, Валерчик, Кассиры).

@export var npc_id: String = "semyonych"
@export var display_name: String = "Семёныч"
@export var default_anim: String = "Idle"
@export var can_cower_on_aim: bool = false

var _hands_up: bool = false
var _talking: bool = false
var _override_anim: String = ""


func _resolve_character_model_id() -> String:
	if character_model_id != "":
		return character_model_id
	match npc_id:
		"oleg", "alya", "kolya", "valerchik", "semyonych", "marina", "khrom", "shchukin_uniform", "shchukin_suit", "dps", "omon", "bandit", "guard", "cashier", "civilian_m", "civilian_f":
			return npc_id
		"silicon", "silikon", "kremniy":
			return "silikon"
		"shchukin":
			return "shchukin_uniform"
		"vendor":
			return "cashier"
		_:
			return "civilian_m"


func _on_npc_ready() -> void:
	if not is_in_group("quest_npcs"):
		add_to_group("quest_npcs")
	match npc_id:
		"semyonych":
			jacket_color = Color(0.16, 0.28, 0.48) # синяя заводская куртка
			pants_color = Color(0.14, 0.15, 0.18)
			shirt_color = Color(0.72, 0.74, 0.76)
			shoes_color = Color(0.14, 0.12, 0.10)
			hair_color = Color(0.48, 0.48, 0.50)
			hat_style = "cap"
			accessory_style = "none"
		"kolya":
			jacket_color = Color(0.28, 0.31, 0.24) # оливково-серая жилетка/куртка механика
			pants_color = Color(0.16, 0.17, 0.16)
			shirt_color = Color(0.56, 0.54, 0.48)
			shoes_color = Color(0.13, 0.11, 0.09)
			hair_color = Color(0.34, 0.30, 0.26)
			hat_style = "none"
			accessory_style = "glasses"
		"valerchik":
			jacket_color = Color(0.10, 0.10, 0.12) # чёрная кожаная куртка
			pants_color = Color(0.12, 0.13, 0.16)
			shirt_color = Color(0.14, 0.14, 0.16) # тёмная водолазка
			shoes_color = Color(0.09, 0.09, 0.10)
			hair_color = Color(0.14, 0.11, 0.09)
			hat_style = "none"
			accessory_style = "none"
		"silicon", "kremniy":
			jacket_color = Color(0.17, 0.18, 0.21) # дорогое угольно-серое пальто
			pants_color = Color(0.11, 0.12, 0.14)
			shirt_color = Color(0.88, 0.89, 0.91)
			shoes_color = Color(0.08, 0.08, 0.09)
			hair_color = Color(0.22, 0.22, 0.24)
			hat_style = "none"
			accessory_style = "glasses"
		"cashier":
			jacket_color = Color(0.75, 0.22, 0.18)
			pants_color = Color(0.15, 0.15, 0.18)
			shirt_color = Color(0.90, 0.90, 0.90)
			shoes_color = Color(0.12, 0.12, 0.13)
			accessory_style = "none"
			can_cower_on_aim = true
		"vendor":
			jacket_color = Color(0.24, 0.54, 0.36)
			pants_color = Color(0.16, 0.18, 0.22)
			shirt_color = Color(0.84, 0.86, 0.82)
			shoes_color = Color(0.14, 0.13, 0.12)
			accessory_style = "none"
			can_cower_on_aim = false

	if not _using_blender_character_glb:
		for child in _get_all_descendants(_visual_root):
			if child is MeshInstance3D:
				apply_appearance_to_mesh(child as MeshInstance3D)
		_attach_hat()
		_attach_accessory()


func _npc_physics(delta: float) -> void:
	stop_moving(delta)

	var player := get_tree().get_first_node_in_group("player") as Node3D
	if is_instance_valid(player):
		var dist := global_position.distance_to(player.global_position)
		if dist < 8.0:
			face_direction(player.global_position - global_position, delta)
		if can_cower_on_aim and dist < 10.0 and Input.is_action_pressed("aim") and GameManager.current_weapon_id != "fists":
			_hands_up = true

	if _hands_up:
		play_anim("Hands_Up")
	elif _talking:
		play_anim("Talk_Gesture")
	elif _override_anim != "":
		play_anim(_override_anim)
	else:
		play_anim(default_anim)


func set_hands_up(active: bool) -> void:
	_hands_up = active


func set_talking(active: bool) -> void:
	_talking = active


func play_quest_anim(anim_name: String) -> void:
	_override_anim = anim_name


func take_damage(_amount: float, _from_pos: Vector3 = Vector3.ZERO, _hit_dir: Vector3 = Vector3.ZERO) -> bool:
	# Сюжетные и кассиры не погибают случайно, а поднимают руки
	_hands_up = true
	if can_cower_on_aim:
		GameManager.raise_wanted(1, global_position, "Угроза кассиру")
	return false
