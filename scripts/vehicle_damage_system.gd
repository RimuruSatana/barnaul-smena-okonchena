extends RefCounted

# Sheet metal stays in the car's local space until the mount tears.
# Imported meshes are shared. Only struck panels get an instance-specific mesh.
var model: Node3D
var shell: MeshInstance3D
var panels: Array[MeshInstance3D] = []
var originals := {}
var strain := {}
var debris: Array[WeakRef] = []


func _init(root: Node3D) -> void:
	model = root
	shell = model.get_node_or_null("Body")
	for node in model.get_children():
		if node is MeshInstance3D and (node == shell or node.name == "Hood" or
				node.name.begins_with("Door_") or node.name.begins_with("Trunk") or
				node.name.begins_with("Bumper_")):
			panels.append(node)
			originals[node] = node.mesh


func restore() -> void:
	for panel in panels:
		panel.mesh = originals[panel]
		panel.show()
	strain.clear()
	for ref in debris:
		var fragment := ref.get_ref() as RigidBody3D
		if is_instance_valid(fragment):
			fragment.queue_free()
	debris.clear()


func transfer_to(other) -> void:
	# Hijacking replaces the traffic node with a VehicleBody3D of the same model.
	for panel in panels:
		var target := other.model.get_node_or_null(NodePath(panel.name)) as MeshInstance3D
		if target != null:
			target.mesh = panel.mesh
			target.visible = panel.visible
			other.strain[target] = strain.get(panel, 0.0)
	other.debris.assign(debris)
	debris.clear()


func hit(amount: float, source: Vector3, direction: Vector3, velocity: Vector3) -> void:
	if shell == null or amount < 0.5:
		return
	var box := shell.get_aabb()
	var p := model.to_local(source)
	var axis := (model.global_basis.inverse() * direction).normalized()
	if axis.is_zero_approx():
		axis = (box.get_center() - p).normalized()
	# Direct contacts already supply a world-space point. For distant sources
	# project along the incoming ray, with a fallback for off-center blasts.
	var point := p.clamp(box.position, box.end)
	if p.distance_to(point) > .3:
		var crossing: Variant = box.intersects_ray(p, axis)
		if crossing != null:
			point = crossing
		else:
			point = box.intersects_ray(p, box.get_center() - p)
	var strength := clampf(amount / 60.0, .04, 1.0)
	var radius := .45 + .85 * sqrt(strength)
	for panel in panels:
		if not panel.visible:
			continue
		var inv := panel.transform.affine_inverse()
		var local := inv * point
		var bounds := panel.get_aabb()
		var distance := local.distance_to(local.clamp(bounds.position, bounds.end))
		if distance >= radius:
			continue
		_dent(panel, local, inv.basis * axis, radius, .34 * strength)
		if panel == shell:
			continue
		var limit := 32.0 if panel.name.begins_with("Bumper") else 62.0
		var load_factor := maxf(0.0, 1.0 - distance / (radius * .72))
		strain[panel] = float(strain.get(panel, 0.0)) + amount * load_factor
		if strain[panel] >= limit:
			_detach(panel, velocity, 2.8 + strength * 2.0)


func burst(velocity: Vector3) -> void:
	for panel in panels:
		if panel != shell and panel.visible:
			_detach(panel, velocity, 5.5)


func _dent(panel: MeshInstance3D, center: Vector3, axis: Vector3, radius: float, depth: float) -> void:
	var mesh := panel.mesh
	var result := ArrayMesh.new()
	var changed := false
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var original: PackedVector3Array = originals[panel].surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		var inv_r2 := 1.0 / (radius * radius)
		for j in pts.size():
			var offset := pts[j] - center
			var weight := 1.0 - offset.length_squared() * inv_r2
			if weight <= 0.0:
				continue
			# Compact quadratic falloff, with the same displacement on adjoining
			# surfaces. Transform normals by the inverse transpose of the bend.
			var shift := axis * depth * weight * weight
			pts[j] = original[j] + (pts[j] + shift - original[j]).limit_length(.52)
			var grad := offset * (-4.0 * depth * weight * inv_r2)
			var n := normals[j]
			normals[j] = (n - grad * n.dot(axis) / maxf(.2, 1.0 + grad.dot(axis))).normalized()
			changed = true
		arrays[Mesh.ARRAY_VERTEX] = pts
		arrays[Mesh.ARRAY_NORMAL] = normals
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(i, mesh.surface_get_material(i))
		result.surface_set_name(i, mesh.surface_get_name(i))
	if changed:
		panel.mesh = result


func _detach(panel: MeshInstance3D, velocity: Vector3, impulse: float) -> void:
	var parent := model.get_tree().current_scene
	if parent == null:
		parent = model.get_tree().root
	var bounds := panel.get_aabb()
	var center := bounds.get_center()
	var piece := RigidBody3D.new()
	piece.name = "Debris_" + panel.name
	piece.mass = 12.0 if panel.name.begins_with("Bumper") else 25.0
	piece.collision_layer = 0
	piece.collision_mask = 1
	piece.continuous_cd = true
	var pose := panel.global_transform.translated_local(center)
	piece.transform = (parent.global_transform.affine_inverse() * pose) if parent is Node3D else pose
	var visual := panel.duplicate(0) as MeshInstance3D
	visual.transform = Transform3D(Basis.IDENTITY, -center)
	piece.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = bounds.size.max(Vector3.ONE * .055)
	collision.shape = shape
	piece.add_child(collision)
	var outward := (pose.origin - model.to_global(shell.get_aabb().get_center())).normalized()
	piece.linear_velocity = velocity + (outward + Vector3.UP * .72) * impulse
	piece.angular_velocity = Vector3(outward.z, .55, -outward.x) * impulse
	panel.hide()
	# Collision signals may run while the physics server is flushing queries.
	parent.add_child.call_deferred(piece)
	debris.append(weakref(piece))
	model.get_tree().create_timer(12.0).timeout.connect(piece.queue_free)

