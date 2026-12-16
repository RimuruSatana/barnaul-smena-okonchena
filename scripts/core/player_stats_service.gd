class_name PlayerStatsService
extends Node
## Сервис состояния игрока: деньги, ХП, стамина, оружие, тюнинг и профили героев.

enum WeaponSlot { MELEE = 1, PISTOL = 2, SHOTGUN = 3, RIFLE = 4 }

const HP_REGEN_DELAY: float = 3.0
const HP_REGEN_RATE: float = 10.0

const WEAPON_DATA := {
	"fists": {
		"name": "Кулаки",
		"slot": 1,
		"damage": 32.0,
		"fire_rate": 0.45,
		"range": 2.4,
		"clip_size": 0,
		"pellets": 1,
		"spread": 0.0,
		"recoil": 0.01,
		"auto": false,
		"price": 0,
		"ammo_price": 0,
		"ammo_pack": 0,
	},
	"pm": {
		"name": "Пистолет ПМ",
		"slot": 2,
		"class": "pistol",
		"scene": "res://scenes/weapons/weapon_pm.tscn",
		"damage": 38.0,
		"fire_rate": 0.26,
		"reload_time": 1.35,
		"reload_empty_time": 1.50,
		"range": 75.0,
		"clip_size": 8,
		"pellets": 1,
		"spread": 0.012,
		"recoil": 0.035,
		"auto": false,
		"price": 1000,
		"ammo_price": 250,
		"ammo_pack": 24,
	},
	"shotgun": {
		"name": "Обрез БМ-16",
		"slot": 3,
		"class": "shotgun",
		"scene": "res://scenes/weapons/weapon_shotgun.tscn",
		"damage": 24.0,
		"fire_rate": 0.85,
		"reload_time": 1.55,
		"reload_empty_time": 1.90,
		"range": 38.0,
		"clip_size": 2,
		"pellets": 7,
		"spread": 0.085,
		"recoil": 0.11,
		"auto": false,
		"price": 3200,
		"ammo_price": 400,
		"ammo_pack": 12,
	},
	"aksu": {
		"name": "АКС-74У",
		"slot": 4,
		"class": "rifle",
		"scene": "res://scenes/weapons/weapon_aksu.tscn",
		"damage": 28.0,
		"fire_rate": 0.105,
		"reload_time": 1.65,
		"reload_empty_time": 1.85,
		"range": 95.0,
		"clip_size": 30,
		"pellets": 1,
		"spread": 0.025,
		"recoil": 0.028,
		"auto": true,
		"price": 6500,
		"ammo_price": 600,
		"ammo_pack": 60,
	},
}

const CAR_COLORS := [
	{"name": "Белый (завод)", "color": Color(0.88, 0.88, 0.86)},
	{"name": "Вишнёвый металлик", "color": Color(0.55, 0.08, 0.12)},
	{"name": "Чёрный бумер", "color": Color(0.09, 0.09, 0.11)},
	{"name": "Баклажан", "color": Color(0.28, 0.10, 0.30)},
	{"name": "Синий космос", "color": Color(0.10, 0.25, 0.58)},
	{"name": "Такси жёлтый", "color": Color(0.92, 0.72, 0.10)},
	{"name": "Хаки Алтай", "color": Color(0.22, 0.34, 0.20)},
]

var money: int = 500
var hp: float = 100.0
var max_hp: float = 100.0
var _time_since_damage: float = 99.0
var stamina: float = 100.0
var max_stamina: float = 100.0
var speed_buff_timer: float = 0.0
var god_mode: bool = false

var active_hero_id: String = "oleg"
var partner_node: Node3D = null
var hero_switch_locked: bool = false
var is_drive_by_active: bool = false

var current_weapon_id: String = "fists"
var owned_weapons: Dictionary = {
	"fists": {"owned": true, "clip": 0, "reserve": 0},
	"pm": {"owned": false, "clip": 8, "reserve": 24},
	"shotgun": {"owned": false, "clip": 2, "reserve": 12},
	"aksu": {"owned": false, "clip": 30, "reserve": 60},
}
var unlocked_shop_weapons: Array[String] = ["pm"]

var car_tuning: Dictionary = {
	"color_index": 0,
	"engine_level": 0,
	"armor_level": 0,
	"tire_mode": "city",
	"spoiler": false,
	"tint": false,
	"alloys": false,
}

var _gm: Node = null


func setup(gm: Node) -> void:
	_gm = gm


func tick(delta: float, game_started: bool, in_cutscene: bool, ui_modal_open: bool) -> void:
	if speed_buff_timer > 0.0:
		speed_buff_timer = maxf(0.0, speed_buff_timer - delta)
	if game_started and not in_cutscene and not ui_modal_open and hp > 0.0:
		_time_since_damage += delta
		if _time_since_damage >= HP_REGEN_DELAY and hp < max_hp:
			hp = minf(max_hp, hp + HP_REGEN_RATE * delta)
			EventBus.hp_changed.emit(hp, max_hp)


func reset_for_new_game(start_free_roam: bool) -> void:
	money = 500 if not start_free_roam else 5000
	hp = 100.0
	max_hp = 100.0
	_time_since_damage = 99.0
	stamina = 100.0
	speed_buff_timer = 0.0
	god_mode = false
	active_hero_id = "oleg"
	partner_node = null
	hero_switch_locked = false
	is_drive_by_active = false
	current_weapon_id = "fists"
	owned_weapons = {
		"fists": {"owned": true, "clip": 0, "reserve": 0},
		"pm": {"owned": start_free_roam, "clip": 8, "reserve": 40},
		"shotgun": {"owned": start_free_roam, "clip": 2, "reserve": 18},
		"aksu": {"owned": start_free_roam, "clip": 30, "reserve": 90},
	}
	if start_free_roam:
		unlocked_shop_weapons.assign(["pm", "shotgun", "aksu"])
	else:
		unlocked_shop_weapons.assign(["pm"])
	car_tuning = {
		"color_index": 0,
		"engine_level": 0,
		"armor_level": 0,
		"tire_mode": "city",
		"spoiler": false,
		"tint": false,
		"alloys": false,
	}


func get_hero_profile(hero_id: String = "") -> Dictionary:
	var hid := hero_id if hero_id != "" else active_hero_id
	if hid == "alya":
		return {
			"id": "alya",
			"name": "Алина «Аля» Громова",
			"short_name": "Аля",
			"perk_name": "Форсаж и взлом",
			"model_path": "res://assets/blender/characters/char_alya.glb",
			"recoil_mult": 1.0,
			"drive_by_spread_mult": 0.55,
			"hack_speed_mult": 1.45,
			"drift_control_bonus": 1.28,
			"melee_damage_mult": 0.90,
		}
	return {
		"id": "oleg",
		"name": "Олег Соколов",
		"short_name": "Олег",
		"perk_name": "Стальной хват",
		"model_path": "res://assets/blender/characters/char_oleg.glb",
		"recoil_mult": 0.72,
		"drive_by_spread_mult": 0.90,
		"hack_speed_mult": 1.0,
		"drift_control_bonus": 1.0,
		"melee_damage_mult": 1.35,
	}


func emit_stats_hud() -> void:
	EventBus.money_changed.emit(money, 0)
	EventBus.hp_changed.emit(hp, max_hp)
	EventBus.stamina_changed.emit(stamina, max_stamina)
	var w: Dictionary = owned_weapons.get(current_weapon_id, {"clip": 0, "reserve": 0})
	var slot: int = WEAPON_DATA[current_weapon_id]["slot"]
	EventBus.weapon_changed.emit(slot, current_weapon_id, w["clip"], w["reserve"])


func add_money(amount: int) -> void:
	money = maxi(0, money + amount)
	EventBus.money_changed.emit(money, amount)


func spend_money(amount: int) -> bool:
	if money < amount:
		return false
	money -= amount
	EventBus.money_changed.emit(money, -amount)
	return true


func set_hp(new_hp: float) -> void:
	var prev := hp
	hp = clampf(new_hp, 0.0, max_hp)
	if hp < prev - 0.01:
		_time_since_damage = 0.0
	EventBus.hp_changed.emit(hp, max_hp)
	if prev > 0.0 and hp <= 0.0:
		EventBus.player_died.emit()


func heal_player(amount: float) -> void:
	set_hp(hp + amount)


func damage_player(amount: float, source_pos: Vector3 = Vector3.ZERO) -> void:
	var in_cutscene := bool(_gm.get("in_cutscene")) if _gm != null else false
	if god_mode or in_cutscene or hp <= 0.0 or amount <= 0.0:
		return
	EventBus.player_damaged.emit(amount, source_pos, source_pos != Vector3.ZERO)
	set_hp(hp - amount)


func set_stamina(val: float) -> void:
	stamina = clampf(val, 0.0, max_stamina)
	EventBus.stamina_changed.emit(stamina, max_stamina)


func give_all_weapons_and_armor() -> void:
	max_hp = 150.0
	hp = max_hp
	stamina = max_stamina
	EventBus.hp_changed.emit(hp, max_hp)
	EventBus.stamina_changed.emit(stamina, max_stamina)
	var loadout := {
		"pm": {"clip": 8, "reserve": 120},
		"shotgun": {"clip": 2, "reserve": 64},
		"aksu": {"clip": 30, "reserve": 300},
	}
	for wid in loadout.keys():
		owned_weapons[wid] = {
			"owned": true,
			"clip": loadout[wid]["clip"],
			"reserve": loadout[wid]["reserve"],
		}
		if wid not in unlocked_shop_weapons:
			unlocked_shop_weapons.append(wid)
	select_weapon_by_slot(4)
	if _gm != null and _gm.has_method("emit_all_hud"):
		_gm.call("emit_all_hud")


func select_weapon_by_slot(slot: int) -> bool:
	for wid in WEAPON_DATA.keys():
		if WEAPON_DATA[wid]["slot"] == slot and owned_weapons.get(wid, {}).get("owned", false):
			current_weapon_id = wid
			var w: Dictionary = owned_weapons[wid]
			EventBus.weapon_changed.emit(slot, wid, w["clip"], w["reserve"])
			return true
	return false


func select_weapon(wid: String) -> bool:
	if not WEAPON_DATA.has(wid):
		return false
	return select_weapon_by_slot(int(WEAPON_DATA[wid]["slot"]))


func grant_weapon(wid: String, extra_ammo: int = 0) -> void:
	if not owned_weapons.has(wid):
		return
	owned_weapons[wid]["owned"] = true
	if extra_ammo > 0:
		owned_weapons[wid]["reserve"] += extra_ammo
	if wid not in unlocked_shop_weapons:
		unlocked_shop_weapons.append(wid)
	select_weapon_by_slot(WEAPON_DATA[wid]["slot"])


func unlock_free_roam_loadout() -> void:
	if _gm != null:
		_gm.set("free_roam_mode", true)
	money = maxi(money, 5000)
	var free_roam_ammo := {
		"pm": 40,
		"shotgun": 18,
		"aksu": 90,
	}
	if owned_weapons.has("fists"):
		owned_weapons["fists"]["owned"] = true
	for wid in ["pm", "shotgun", "aksu"]:
		if owned_weapons.has(wid):
			owned_weapons[wid]["owned"] = true
			if int(owned_weapons[wid].get("reserve", 0)) <= 0:
				owned_weapons[wid]["reserve"] = free_roam_ammo[wid]
			if int(owned_weapons[wid].get("clip", 0)) <= 0:
				owned_weapons[wid]["clip"] = int(WEAPON_DATA[wid]["clip_size"])
		if wid not in unlocked_shop_weapons:
			unlocked_shop_weapons.append(wid)
	if _gm != null and _gm.has_method("emit_all_hud"):
		_gm.call("emit_all_hud")
