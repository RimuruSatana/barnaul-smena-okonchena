extends Node
## Материалы мира, окружение/освещение, окклюдеры и тиры качества графики.

var _w: Node3D
var _opt_building_entries: Array[Dictionary] = []
var _opt_prop_meshes: Array[GeometryInstance3D] = []
var _opt_decor_lights: Array[OmniLight3D] = []
var _minimap_interval: float = 0.18


func setup(world: Node3D) -> void:
	_w = world


func make_urban_material(base_col: Color, detail_col: Color, rough: float, detail_scale: float, wet_shine: float) -> Material:
	var sh_path := "res://assets/shaders/urban_stylized.gdshader"
	if ResourceLoader.exists(sh_path):
		var sh := load(sh_path) as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.set_shader_parameter("base_color", base_col)
			sm.set_shader_parameter("detail_color", detail_col)
			sm.set_shader_parameter("base_roughness", rough)
			sm.set_shader_parameter("detail_scale", detail_scale)
			sm.set_shader_parameter("wet_shininess", wet_shine)
			return sm
	var std := StandardMaterial3D.new()
	std.albedo_color = base_col
	std.roughness = rough
	return std


func init_materials() -> Dictionary:
	var mat_asphalt: Material = null
	var asphalt_sh_path := "res://assets/shaders/asphalt_wet.gdshader"
	if ResourceLoader.exists(asphalt_sh_path):
		var ash := load(asphalt_sh_path) as Shader
		if ash != null:
			var amat := ShaderMaterial.new()
			amat.shader = ash
			amat.set_shader_parameter("base_color", Color(0.14, 0.15, 0.17))
			mat_asphalt = amat
	if mat_asphalt == null:
		var fallback_asphalt := StandardMaterial3D.new()
		fallback_asphalt.albedo_color = Color(0.14, 0.15, 0.17)
		fallback_asphalt.roughness = 0.88
		mat_asphalt = fallback_asphalt

	var mat_lane := StandardMaterial3D.new()
	mat_lane.albedo_color = Color(0.90, 0.90, 0.85)
	mat_lane.roughness = 0.62

	var mat_mud := StandardMaterial3D.new()
	mat_mud.albedo_color = Color(0.22, 0.15, 0.09)
	mat_mud.roughness = 0.42

	var mat_water: Material = null
	var water_sh_path := "res://assets/shaders/water_ob.gdshader"
	if ResourceLoader.exists(water_sh_path):
		var wsh := load(water_sh_path) as Shader
		if wsh != null:
			var wmat := ShaderMaterial.new()
			wmat.shader = wsh
			wmat.set_shader_parameter("shallow_color", Color(0.12, 0.34, 0.42))
			wmat.set_shader_parameter("deep_color", Color(0.05, 0.14, 0.22))
			wmat.set_shader_parameter("sky_reflect_color", Color(0.72, 0.78, 0.86))
			mat_water = wmat
	if mat_water == null:
		var fallback_water := StandardMaterial3D.new()
		fallback_water.albedo_color = Color(0.08, 0.24, 0.34, 0.92)
		fallback_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fallback_water.metallic = 0.25
		fallback_water.roughness = 0.14
		mat_water = fallback_water

	return {
		"asphalt": mat_asphalt, "lane": mat_lane,
		"sidewalk": make_urban_material(Color(0.56, 0.55, 0.52), Color(0.46, 0.45, 0.42), 0.86, 1.8, 0.55),
		"grass": make_urban_material(Color(0.24, 0.36, 0.18), Color(0.17, 0.28, 0.12), 0.94, 0.45, 0.18),
		"park_grass": make_urban_material(Color(0.21, 0.42, 0.17), Color(0.14, 0.32, 0.11), 0.90, 0.55, 0.22),
		"concrete": make_urban_material(Color(0.68, 0.67, 0.63), Color(0.56, 0.55, 0.51), 0.84, 1.2, 0.45),
		"stone_pave": make_urban_material(Color(0.54, 0.50, 0.45), Color(0.42, 0.38, 0.34), 0.85, 2.6, 0.62),
		"gravel": make_urban_material(Color(0.42, 0.38, 0.31), Color(0.32, 0.28, 0.22), 0.93, 3.2, 0.25),
		"mud": mat_mud, "water": mat_water,
	}


func setup_environment() -> void:
	var env_node := _w.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node == null:
		env_node = WorldEnvironment.new()
		env_node.name = "WorldEnvironment"
		var env := Environment.new()
		var sky := Sky.new()
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.24, 0.45, 0.74)
		sky_mat.sky_horizon_color = Color(0.88, 0.72, 0.55)
		sky_mat.ground_bottom_color = Color(0.18, 0.16, 0.14)
		sky_mat.ground_horizon_color = Color(0.75, 0.64, 0.52)
		sky_mat.sun_angle_max = 28.0
		sky.sky_material = sky_mat
		env.sky = sky
		env.background_mode = Environment.BG_SKY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.55
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.fog_enabled = true
		env.fog_light_color = Color(0.80, 0.74, 0.68)
		env.fog_density = 0.00075
		env.fog_aerial_perspective = 0.35
		env_node.environment = env
		_w.add_child(env_node)

	var sun := _w.get_node_or_null("SunLight") as DirectionalLight3D
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.name = "SunLight"
		sun.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
		sun.light_color = Color(1.0, 0.88, 0.72)
		sun.light_energy = 1.65
		sun.shadow_enabled = true
		_w.add_child(sun)

	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 135.0
	sun.directional_shadow_fade_start = 0.80
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.2

	var wm := _w.get_node_or_null("/root/WeatherManager")
	if wm != null and wm.has_method("attach_world"):
		wm.call("attach_world", _w, env_node, sun)


func apply_world_render_optimizations() -> void:
	_opt_building_entries.clear()
	_opt_prop_meshes.clear()
	_opt_decor_lights.clear()

	var chunk_batcher: BarnaulChunkBatcher = _w._chunk_batcher
	var world_geom: Node3D = _w._world_geom
	var props_root: Node3D = _w._props_root
	var buildings_root: Node3D = _w._buildings_root

	for entry in chunk_batcher.opt_building_entries:
		_opt_building_entries.append(entry)
	for pm in chunk_batcher.opt_prop_meshes:
		_opt_prop_meshes.append(pm)

	if is_instance_valid(world_geom):
		for mi in world_geom.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if is_instance_valid(props_root):
		for mi in props_root.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_opt_prop_meshes.append(m)

	if is_instance_valid(buildings_root):
		for mi in buildings_root.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var is_small := m.mesh != null and m.mesh.get_aabb().size.length() < 4.5
			var is_landmark := false
			var is_cheese := false
			var p: Node = m
			while p != null and p != buildings_root:
				var nm := p.name
				if "Cheese" in nm or "College" in nm:
					is_cheese = true
				if ("DomPodShpilem" in nm) or ("Barnaulmash" in nm) or ("TSUM" in nm) or ("Rechnoy" in nm) or ("Lenta" in nm) or ("CargoTerminal" in nm) or ("MallGalaxy" in nm) or ("Nagorny" in nm) or ("Airport" in nm):
					is_landmark = true
					break
				p = p.get_parent()
			_opt_building_entries.append({"mesh": m, "landmark": is_landmark, "small": is_small, "cheese": is_cheese, "lod": -1})
			if is_small:
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	for lnode in _w.find_children("*", "OmniLight3D", true, false):
		var ol := lnode as OmniLight3D
		if ol != null and not ol.is_in_group("gameplay_light"):
			ol.distance_fade_enabled = true
			ol.distance_fade_begin = 58.0
			ol.distance_fade_length = 24.0
			_opt_decor_lights.append(ol)

	build_building_occluders()
	var wm := _w.get_node_or_null("/root/WeatherManager")
	var q := str(wm.get("graphics_quality")) if wm != null else "HIGH"
	apply_graphics_quality_tier(q)


func build_building_occluders() -> void:
	var buildings_root: Node3D = _w._buildings_root
	var occluders_root: Node3D = _w._occluders_root
	var chunk_batcher: BarnaulChunkBatcher = _w._chunk_batcher
	var bounds_map: Dictionary = _w._building_world_bounds
	if not is_instance_valid(buildings_root) or not is_instance_valid(occluders_root):
		return
	for bnode in buildings_root.get_children():
		if not (bnode is Node3D) or bnode is MultiMeshInstance3D or bnode is StaticBody3D:
			continue
		var bn := bnode as Node3D
		var nm := bn.name
		if ("Cheese" in nm) or ("College" in nm) or ("STO" in nm) or ("Arch" in nm):
			continue
		var bid := bn.get_instance_id()
		if not bounds_map.has(bid):
			continue
		chunk_batcher.add_occluder_box(bounds_map[bid] as AABB)
	chunk_batcher.flush_occluders(occluders_root)


func apply_graphics_quality_tier(quality: String) -> void:
	var q := quality.to_upper()
	var lod0_dist := 520.0; var lod1_dist := 1350.0; var lm_dist := 1750.0
	var small_dist := 320.0; var prop_dist := 380.0
	var shadow_proxy_on := true
	var bld_shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var lights_enabled := true; var light_fade_begin := 72.0; var shadow_dist := 125.0; var cam_far := 1500.0
	_minimap_interval = 0.16

	match q:
		"LOW":
			lod0_dist = 240.0; lod1_dist = 700.0; lm_dist = 950.0; small_dist = 150.0; prop_dist = 190.0
			shadow_proxy_on = false; bld_shadows = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lights_enabled = false; light_fade_begin = 35.0; shadow_dist = 0.0; cam_far = 820.0; _minimap_interval = 0.36
		"MEDIUM":
			lod0_dist = 380.0; lod1_dist = 1050.0; lm_dist = 1350.0; small_dist = 240.0; prop_dist = 290.0
			shadow_proxy_on = true; bld_shadows = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			lights_enabled = true; light_fade_begin = 54.0; shadow_dist = 70.0; cam_far = 1150.0; _minimap_interval = 0.22
		"ULTRA":
			lod0_dist = 680.0; lod1_dist = 1700.0; lm_dist = 2200.0; small_dist = 420.0; prop_dist = 500.0
			shadow_proxy_on = true; bld_shadows = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			lights_enabled = true; light_fade_begin = 105.0; shadow_dist = 200.0; cam_far = 1900.0; _minimap_interval = 0.12

	for entry in _opt_building_entries:
		var gi := entry.get("mesh") as GeometryInstance3D
		if not is_instance_valid(gi): continue
		var lod := int(entry.get("lod", -1)); var is_lm := bool(entry.get("landmark", false))
		var is_small := bool(entry.get("small", false)); var is_cheese := bool(entry.get("cheese", false))
		if lod == 0:
			gi.visible = true; gi.visibility_range_begin = 0.0; gi.visibility_range_end = small_dist if is_small else lod0_dist
			gi.visibility_range_end_margin = 18.0; gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif lod == 1:
			gi.visible = true; gi.visibility_range_begin = maxf(0.0, lod0_dist - 18.0); gi.visibility_range_begin_margin = 18.0
			gi.visibility_range_end = lod1_dist; gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif lod == 2:
			gi.visible = shadow_proxy_on; gi.visibility_range_begin = 0.0; gi.visibility_range_end = shadow_dist + 40.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		elif is_cheese:
			gi.visibility_range_begin = 0.0; gi.visibility_range_end = minf(lod0_dist, 340.0)
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_small else bld_shadows
		elif is_small:
			gi.visibility_range_begin = 0.0; gi.visibility_range_end = small_dist; gi.visibility_range_end_margin = 14.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif is_lm:
			gi.visibility_range_begin = 0.0; gi.visibility_range_end = lm_dist; gi.cast_shadow = bld_shadows
		else:
			gi.visibility_range_begin = 0.0; gi.visibility_range_end = lod0_dist; gi.cast_shadow = bld_shadows

	for pm in _opt_prop_meshes:
		if is_instance_valid(pm):
			pm.visibility_range_end = prop_dist; pm.visibility_range_end_margin = 20.0

	for ol in _opt_decor_lights:
		if is_instance_valid(ol):
			ol.visible = lights_enabled; ol.distance_fade_begin = light_fade_begin; ol.distance_fade_length = light_fade_begin * 0.40

	if not bool(_w.menu_flyover_mode) and not GameManager.ui_modal_open:
		var vp := _w.get_viewport()
		if vp != null:
			var cam := vp.get_camera_3d()
			if is_instance_valid(cam): cam.far = cam_far
