extends SceneTree

# Run with Godot --headless --max-fps 60 --script tools/verify_vehicle_damage.gd
var failures = 0
var world = Node3D.new()


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func solid(pos: Vector3, size: Vector3) -> void:
	var body = StaticBody3D.new()
	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	body.position = pos
	world.add_child(body)


func run() -> void:
	root.add_child(world)
	current_scene = world
	solid(Vector3(0, -.5, 0), Vector3(180, 1, 120))
	solid(Vector3(0, 2, 17), Vector3(180, 4, 1))
	var cars: Array = []
	for id in ["2109", "sedan", "dps", "suv", "gazelle", "omon"]:
		var car = load("res://scenes/entities/car_" + id + ".tscn").instantiate()
		car.ai_controlled = false
		car.is_player_home_car = false
		car.position = Vector3(-50 + cars.size() * 20, .2, 0)
		world.add_child(car)
		cars.append(car)
		var model = car._model_root
		var shell = car._damage.shell
		var bounds = shell.get_aabb()
		check(car._wheels.size() == 4, id + " wheels")
		for wheel in car._wheels:
			var hub = model.get_node("Hub_" + str(wheel.name).right(2)) as Node3D
			check(absf(absf(wheel.position.x) - absf(hub.position.x)) < .001 and
				absf(wheel.position.z + hub.position.z) < .001 and
				absf(hub.position.y - wheel.wheel_radius) < .001, id + " axle alignment")
		for panel in car._damage.panels:
			check(panel.visible and bounds.grow(.025).intersects(panel.transform * panel.get_aabb()), id + " " + panel.name)
			check(panel.transform.basis.is_equal_approx(Basis.IDENTITY), id + " rest orientation")
			var paint = car._find_surface_index(panel, "paint", -1)
			if paint >= 0:
				check(panel.get_active_material(paint) == shell.get_active_material(0), id + " paint " + panel.name)
		if car.has_siren:
			check(car._red_lamp.position.length() < .6 and car._blue_lamp.position.length() < .6, id + " lightbar")
		car.open_driver_door(true)
	for tick in 95:
		await physics_frame
		if tick == 24:
			for car in cars:
				check(car._door_fl.rotation.y < -.9, car.car_id + " hinge opening")
	for car in cars:
		check(absf(car._door_fl.rotation.y) < .001, car.car_id + " hinge closing")
		check(car._any_wheel_in_contact(), car.car_id + " suspension")
		check(car.hp == car.max_hp, car.car_id + " spawn damage")
		car.linear_velocity = Vector3(0, 0, 32)
	for tick in 66:
		await physics_frame
		if tick == 14:
			for car in cars:
				check(car.global_position.z > 3 and car.hp == car.max_hp, car.car_id + " driving")
				check(absf(car._front_wheels[0].get_rpm()) > 1, car.car_id + " wheel rotation")
	for car in cars:
		var id = car.car_id
		var damage = car._damage
		var model = damage.model
		var bumper = model.get_node("Bumper_F") as MeshInstance3D
		print(id, " wall z=", snappedf(car.position.z,.01), " hp loss=", car.max_hp - car.hp, " bumper detached=", not bumper.visible)
		check(car.position.z < 16.5 and car.hp < car.max_hp, id + " wall impact")
		check(damage.shell.mesh != damage.originals[damage.shell], id + " deformation")
		check(not bumper.visible, id + " bumper release")
		check(model.get_node("Bumper_R").mesh == damage.originals[model.get_node("Bumper_R")], id + " rear intact")
		car.repair_and_restore()
		car.freeze = true
		car.rotation.y = .83
		var door = car._door_fl as MeshInstance3D
		var origin = door.to_global(door.get_aabb().get_center())
		var inward = model.global_basis.x
		var source = door.mesh
		var verts: PackedVector3Array = source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var twin = load(car.veh_model_path).instantiate() as Node3D
		car.take_damage(24, origin, inward)
		check(door.mesh != source and door.visible, id + " partial dent")
		check(door.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] != verts, id + " dent depth")
		check(twin.get_node("Door_FL").mesh == source and source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == verts, id + " shared mesh untouched")
		twin.free()
		car.take_damage(46, origin, inward)
		check(not door.visible, id + " door release")
		await physics_frame
		var piece = damage.debris.back().get_ref() as RigidBody3D
		check(piece.is_inside_tree() and piece.position.distance_to(origin) < .6, id + " debris pose")
		var pos = piece.position
		for i in 6:
			await physics_frame
		check(pos.distance_to(piece.position) > .05, id + " debris motion")
		car.take_damage(car.max_hp)
		await physics_frame
		check(car.is_destroyed and damage.debris.size() == damage.panels.size()-1, id + " destruction")
		car.repair_and_restore()
		await physics_frame
		check(not is_instance_valid(piece), id + " debris cleanup")
		for panel in damage.panels:
			check(panel.visible and panel.mesh == damage.originals[panel], id + " repair " + panel.name)
	# Angled side impact between two independent VehicleBody3Ds.
	var striking = cars[0]
	var target = cars[1]
	striking.transform = Transform3D(Basis.IDENTITY, Vector3(0, .15, -28))
	target.transform = Transform3D(Basis(Vector3.UP, PI/2), Vector3(0, .15, -12))
	for car in [striking, target]:
		car.freeze = false
		car.sleeping = false
	for i in 80:
		await physics_frame
	striking.linear_velocity = Vector3(0, 0, 26)
	for i in 54:
		await physics_frame
	check(striking.hp < striking.max_hp and target.hp < target.max_hp, "vehicle collision")
	check(striking._damage.shell.mesh != striking._damage.originals[striking._damage.shell], "front impact")
	var struck_door = target._model_root.get_node("Door_FL")
	check(struck_door.mesh != target._damage.originals[struck_door], "side impact")
	print("Vehicle collision hp loss ", striking.max_hp-striking.hp, " / ", target.max_hp-target.hp)
	seed(2934)
	var tested := {}
	for i in 48:
		var traffic = load("res://scenes/entities/traffic_car.tscn").instantiate()
		world.add_child(traffic)
		var id = traffic._model_key
		if tested.has(id):
			traffic.queue_free()
			continue
		tested[id] = true
		var damage = traffic._damage
		check(traffic._wheels.size() == 4, id + " traffic wheels")
		check(damage.model.get_node("SteeringWheel").visible, id + " steering wheel")
		check(damage.shell.get_active_material(0) is ShaderMaterial, id + " traffic paint")
		var initial_pos = traffic.position
		traffic.current_speed = 8.0
		for tick in 10:
			await physics_frame
		check(traffic.position.distance_to(initial_pos) > .1, id + " traffic motion")
		var door = damage.model.get_node("Door_FL")
		traffic.take_damage(68, door.to_global(door.get_aabb().get_center()), damage.model.global_basis.x)
		check(not door.visible, id + " traffic door")
		traffic._has_driver_inside = false
		var car = traffic.convert_to_drivable_car()
		check(car != null and not car._door_fl.visible and car.hp < car.max_hp, id + " damage transfer")
		check(door.visible and door.mesh == damage.originals[door], id + " recycle")
		await physics_frame
		car.repair_and_restore()
		car.queue_free()
		traffic.queue_free()
		if tested.size() == 4:
			break
	check(tested.size() == 4, "traffic coverage")
	print("Traffic checked ", tested.keys())
	for i in 200:
		await physics_frame
	print("VEHICLE CHECK failures=", failures)
	quit(1 if failures else 0)

