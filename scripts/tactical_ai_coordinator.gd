class_name TacticalAICoordinator
extends Node
## Координатор тактического ИИ отрядов (полиция / враги):
##  - бронирует точки укрытий, чтобы бойцы не толпились за одним углом;
##  - раздаёт динамические роли (PUSHER / FLANKER_L / FLANKER_R / SUPPRESSOR);
##  - обеспечивает общую радиосвязь отряда (shared Last Known Position).

const COVER_RESERVE_RADIUS_SQ: float = 2.6 * 2.6
const INTEL_EXPIRE_SEC: float = 6.5

# unit_id (int) -> {"pos": Vector3, "faction": String, "time": float}
var _reserved_covers: Dictionary = {}
# faction (String) -> {"pos": Vector3, "vel": Vector3, "time": float}
var _shared_intel: Dictionary = {}
# faction (String) -> Dictionary { unit_id -> String role }
var _squad_roles: Dictionary = {}
var _recent_explosions: Array[Dictionary] = [] # [{"pos": Vector3, "radius": float, "time": float}]
var _role_refresh_timer: float = 0.0
var _clock: float = 0.0


static func get_or_create(tree: SceneTree) -> TacticalAICoordinator:
	if tree == null:
		return null
	var existing := tree.get_first_node_in_group("tactical_coordinator") as TacticalAICoordinator
	if is_instance_valid(existing):
		return existing
	var coord := TacticalAICoordinator.new()
	coord.name = "TacticalAICoordinator"
	var parent: Node = tree.current_scene if tree.current_scene != null else tree.root
	parent.add_child(coord)
	return coord


func _ready() -> void:
	if not is_in_group("tactical_coordinator"):
		add_to_group("tactical_coordinator")


func _process(delta: float) -> void:
	_clock += delta
	_role_refresh_timer -= delta
	if _role_refresh_timer <= 0.0:
		_role_refresh_timer = 1.25
		_prune_stale_covers()
		_refresh_squad_roles("police")
		_refresh_squad_roles("enemies")


func reserve_cover(unit_id: int, pos: Vector3, faction: String) -> void:
	_reserved_covers[unit_id] = {
		"pos": pos,
		"faction": faction,
		"time": _clock,
	}


func release_cover(unit_id: int) -> void:
	_reserved_covers.erase(unit_id)


func is_cover_taken(pos: Vector3, ignore_unit_id: int = 0) -> bool:
	for uid in _reserved_covers.keys():
		if int(uid) == ignore_unit_id:
			continue
		var entry: Dictionary = _reserved_covers[uid]
		var cpos: Vector3 = entry["pos"]
		if cpos.distance_squared_to(pos) < COVER_RESERVE_RADIUS_SQ:
			return true
	return false


func report_sighting(faction: String, target_pos: Vector3, target_vel: Vector3 = Vector3.ZERO) -> void:
	_shared_intel[faction] = {
		"pos": target_pos,
		"vel": target_vel,
		"time": _clock,
	}


func get_shared_intel(faction: String) -> Dictionary:
	if not _shared_intel.has(faction):
		return {}
	var data: Dictionary = _shared_intel[faction]
	if (_clock - float(data["time"])) > INTEL_EXPIRE_SEC:
		return {}
	return data


func report_explosion(pos: Vector3, radius: float = 16.0) -> void:
	_recent_explosions.append({"pos": pos, "radius": radius, "time": _clock})
	if _recent_explosions.size() > 8:
		_recent_explosions.pop_front()


func get_nearby_explosion(unit_pos: Vector3, max_age: float = 2.4) -> Vector3:
	for i in range(_recent_explosions.size() - 1, -1, -1):
		var ex: Dictionary = _recent_explosions[i]
		if (_clock - float(ex["time"])) > max_age:
			continue
		var ep: Vector3 = ex["pos"]
		var r: float = float(ex["radius"])
		if unit_pos.distance_squared_to(ep) <= r * r:
			return ep
	return Vector3.ZERO


func get_unit_role(unit_id: int, faction: String) -> String:
	if _squad_roles.has(faction):
		var map: Dictionary = _squad_roles[faction]
		if map.has(unit_id):
			return str(map[unit_id])
	# Детерминированный фолбэк до первого обновления ролей
	var m := posmod(unit_id, 4)
	match m:
		0: return "PUSHER"
		1: return "FLANKER_L"
		2: return "FLANKER_R"
		_: return "SUPPRESSOR"


func get_flank_bias_for_role(role: String) -> float:
	match role:
		"FLANKER_L": return -1.0
		"FLANKER_R": return 1.0
		_: return 0.0


func get_stats() -> Dictionary:
	return {
		"reserved_covers": _reserved_covers.size(),
		"factions_tracked": _squad_roles.size(),
	}


func _prune_stale_covers() -> void:
	var to_del: Array[int] = []
	for uid in _reserved_covers.keys():
		var inst := instance_from_id(int(uid))
		if inst == null or not is_instance_valid(inst) or (_clock - float(_reserved_covers[uid]["time"])) > 18.0:
			to_del.append(int(uid))
	for uid in to_del:
		_reserved_covers.erase(uid)


func _refresh_squad_roles(group_name: String) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var focus := Vector3.ZERO
	var gm := tree.root.get_node_or_null("GameManager")
	if gm != null:
		var ccar: Variant = gm.get("current_car")
		var pnode: Variant = gm.get("player_node")
		if is_instance_valid(ccar):
			focus = (ccar as Node3D).global_position
		elif is_instance_valid(pnode):
			focus = (pnode as Node3D).global_position

	var units: Array[Dictionary] = []
	for n in tree.get_nodes_in_group(group_name):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		if bool(n.get("is_dead")):
			continue
		var d_sq := (n as Node3D).global_position.distance_squared_to(focus)
		if d_sq > 65.0 * 65.0:
			continue
		units.append({"id": n.get_instance_id(), "dist_sq": d_sq, "node": n})

	units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)

	var roles: Dictionary = {}
	var pattern: Array[String] = ["PUSHER", "FLANKER_L", "FLANKER_R", "SUPPRESSOR"]
	for i in range(units.size()):
		var u: Dictionary = units[i]
		var uid := int(u["id"])
		var role := pattern[i % pattern.size()]
		var node_ref: Node = u["node"]
		var weap := str(node_ref.get("equipped_weapon"))
		if weap == "shotgun":
			role = "ASSAULT_SHOTGUN"
		elif weap == "aksu" and i >= 2:
			role = "SUPPRESSOR_RIFLE"
		# ОМОН и рукопашники предпочитают давить / фланговать
		if str(node_ref.get("unit_type")) == "omon" and i < 2:
			role = "PUSHER" if i == 0 else "FLANKER_L"
		roles[uid] = role
	_squad_roles[group_name] = roles
