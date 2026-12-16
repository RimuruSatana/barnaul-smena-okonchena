class_name BreakableProp
extends Area3D
## Лёгкий разрушаемый/сбиваемый уличный объект (знак, афишная тумба, клумба, столбик):
## при наезде машины эффектно отлетает с вращением, искрами и звуком металла/удара,
## не останавливая автомобиль как бетонная стена, и восстанавливается через 45с.

@export var hit_sfx: String = "car_impact_light"
@export var surface_type: String = "metal"
@export var respawn_sec: float = 45.0

var _is_broken: bool = false
var _vel: Vector3 = Vector3.ZERO
var _ang_vel: Vector3 = Vector3.ZERO
var _fly_timer: float = 0.0
var _respawn_timer: float = 0.0
var _orig_pos: Vector3 = Vector3.ZERO
var _orig_rot: Vector3 = Vector3.ZERO
var _visual_holder: Node3D = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4 # Vehicle layer
	monitoring = true
	monitorable = false
	_orig_pos = position
	_orig_rot = rotation
	body_entered.connect(_on_body_entered)
	set_physics_process(false)


func set_visual_holder(holder: Node3D) -> void:
	_visual_holder = holder


func _on_body_entered(body: Node) -> void:
	if _is_broken:
		return
	var speed := 0.0
	var impact_dir := Vector3.FORWARD
	if body is TrafficCar:
		var tc := body as TrafficCar
		speed = maxf(tc.linear_velocity.length(), tc.current_speed)
		impact_dir = -tc.global_transform.basis.z
	elif body is RigidBody3D:
		var rb := body as RigidBody3D
		speed = rb.linear_velocity.length()
		if speed > 0.5:
			impact_dir = rb.linear_velocity.normalized()
	elif body.get_parent() is TrafficCar:
		var tc := body.get_parent() as TrafficCar
		speed = tc.current_speed
		impact_dir = -tc.global_transform.basis.z
	elif body is Node3D:
		speed = 8.0
		impact_dir = (global_position - (body as Node3D).global_position).normalized()

	if speed < 3.2:
		return

	_is_broken = true
	monitoring = false
	impact_dir.y = 0.0
	if impact_dir.length_squared() < 0.01:
		impact_dir = Vector3.FORWARD
	else:
		impact_dir = impact_dir.normalized()

	var launch_spd := clampf(speed * 1.15, 7.0, 22.0)
	_vel = impact_dir * launch_spd + Vector3(randf_range(-2.2, 2.2), clampf(speed * 0.45, 3.8, 8.5), randf_range(-2.2, 2.2))
	_ang_vel = Vector3(randf_range(-7.5, 7.5), randf_range(-5.5, 5.5), randf_range(-7.5, 7.5))
	_fly_timer = 1.65
	_respawn_timer = respawn_sec
	set_physics_process(true)

	# Искры и звук удара
	var vfx := VfxManager.get_or_create(get_tree())
	if vfx != null:
		vfx.spawn_impact(global_position + Vector3(0.0, 0.85, 0.0), -impact_dir, surface_type)
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_sfx_3d"):
		vm.call("play_sfx_3d", hit_sfx, global_position, -3.5, randf_range(0.88, 1.18))


func _physics_process(delta: float) -> void:
	if _fly_timer > 0.0:
		_fly_timer -= delta
		_vel.y -= 19.6 * delta
		position += _vel * delta
		rotation += _ang_vel * delta
		if position.y < 0.12:
			position.y = 0.12
			_vel.y = absf(_vel.y) * 0.25
			_vel.x *= 0.65
			_vel.z *= 0.65
			_ang_vel *= 0.60
	else:
		if is_instance_valid(_visual_holder):
			_visual_holder.visible = false
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			var p := GameManager.player_node
			if not is_instance_valid(p) or p.global_position.distance_to(global_position) > 55.0:
				_reset_prop()


func _reset_prop() -> void:
	_is_broken = false
	position = _orig_pos
	rotation = _orig_rot
	if is_instance_valid(_visual_holder):
		_visual_holder.visible = true
	monitoring = true
	set_physics_process(false)
