extends Node
## Динамическая система погоды, 3D-облаков, осадков, гроз, тумана, ночи и качества графики
## для «Барнаул: Смена окончена».

signal weather_changed(weather_id: String, display_name: String, icon: String)
signal quality_changed(quality_name: String)

const SKY_SHADER_PATH := "res://assets/shaders/volumetric_sky.gdshader"
const CLOUD_SHADER_PATH := "res://assets/shaders/cloud_volume_3d.gdshader"
const RAIN_SHADER_PATH := "res://assets/shaders/rain_streak.gdshader"
const RAIN_AUDIO_PATH := "res://assets/audio/sfx/rain_loop.ogg"
const THUNDER_AUDIO_PATH := "res://assets/audio/sfx/thunder.wav"

const TRANSITION_DURATION := 12.0
const REAL_SECONDS_PER_GAME_DAY := 1200.0 # 20 реальных минут = полные 24 игровых часа
const CLOUD_CLUSTER_COUNT := 26
const CLOUD_AREA_HALF := 820.0
const CLOUD_WRAP_HALF := 880.0

const WEATHER_ORDER: Array[String] = [
	"GOLDEN_SUNSET",
	"SUNNY_DAY",
	"OVERCAST",
	"RAIN",
	"STORM",
	"DENSE_FOG",
	"NIGHT_CLEAR",
]

const QUALITY_ORDER: Array[String] = ["LOW", "MEDIUM", "HIGH", "ULTRA"]

const QUALITY_DISPLAY_NAMES := {
	"LOW": "Низкое",
	"MEDIUM": "Среднее",
	"HIGH": "Высокое",
	"ULTRA": "Ультра",
}

const QUALITY_DESCRIPTIONS := {
	"LOW": "Максимум FPS для слабых ПК и встроек: без теней солнца и 3D-облаков, рендер 68%, облегчённые шейдеры. 100% механик игры сохранены.",
	"MEDIUM": "Сбалансированный пресет (60 FPS на ноутбуках): мягкий FXAA, тени 62 м, рендер 85%, сбалансированная дальность прорисовки.",
	"HIGH": "Высокое качество (рекомендуется): 100% рендер, MSAA 2X + FXAA, каскадные тени 125 м, SSAO, мягкий Bloom и 3D-облака.",
	"ULTRA": "Кинематографичный максимум: 4-каскадные мягкие тени 4K (210 м), отражения SSR на лужах и реке, Volumetric Fog, SSAO, TAA + MSAA 2X.",
}

const WEATHER_PRESETS: Dictionary = {
	"GOLDEN_SUNSET": {
		"name": "Алтайский закат",
		"icon": "🌇",
		"sun_rot_x": -24.0,
		"sun_rot_y": 42.0,
		"sun_color": Color(1.0, 0.78, 0.52),
		"sun_energy": 1.75,
		"ambient_energy": 0.56,
		"sky_top_color": Color(0.16, 0.34, 0.66),
		"sky_horizon_color": Color(0.96, 0.60, 0.34),
		"ground_bottom_color": Color(0.16, 0.13, 0.11),
		"ground_horizon_color": Color(0.76, 0.54, 0.38),
		"cloud_coverage": 0.46,
		"cloud_density": 0.72,
		"cloud_color_lit": Color(1.0, 0.86, 0.66),
		"cloud_color_shadow": Color(0.44, 0.34, 0.42),
		"cloud_rim_color": Color(1.0, 0.72, 0.38),
		"cloud_opacity": 0.88,
		"cloud_speed": 4.2,
		"fog_color": Color(0.86, 0.66, 0.48),
		"fog_density": 0.0014,
		"fog_aerial": 0.42,
		"vol_fog_density": 0.0045,
		"vol_fog_albedo": Color(0.95, 0.76, 0.58),
		"vol_fog_emission": Color(0.18, 0.10, 0.05),
		"wetness": 0.0,
		"rain": 0.0,
		"wind_strength": 0.35,
		"grip": 1.0,
		"night": 0.0,
		"star_intensity": 0.08,
		"haze_strength": 0.48,
		"lightning_rate": 0.0,
	},
	"SUNNY_DAY": {
		"name": "Солнечный день",
		"icon": "☀",
		"sun_rot_x": -52.0,
		"sun_rot_y": 25.0,
		"sun_color": Color(1.0, 0.96, 0.88),
		"sun_energy": 1.95,
		"ambient_energy": 0.68,
		"sky_top_color": Color(0.14, 0.44, 0.86),
		"sky_horizon_color": Color(0.66, 0.84, 0.96),
		"ground_bottom_color": Color(0.20, 0.21, 0.18),
		"ground_horizon_color": Color(0.62, 0.74, 0.82),
		"cloud_coverage": 0.36,
		"cloud_density": 0.68,
		"cloud_color_lit": Color(0.99, 0.99, 1.0),
		"cloud_color_shadow": Color(0.56, 0.64, 0.76),
		"cloud_rim_color": Color(1.0, 0.98, 0.92),
		"cloud_opacity": 0.86,
		"cloud_speed": 3.4,
		"fog_color": Color(0.72, 0.84, 0.94),
		"fog_density": 0.0008,
		"fog_aerial": 0.30,
		"vol_fog_density": 0.0022,
		"vol_fog_albedo": Color(0.84, 0.91, 0.98),
		"vol_fog_emission": Color(0.06, 0.09, 0.12),
		"wetness": 0.0,
		"rain": 0.0,
		"wind_strength": 0.28,
		"grip": 1.0,
		"night": 0.0,
		"star_intensity": 0.0,
		"haze_strength": 0.22,
		"lightning_rate": 0.0,
	},
	"OVERCAST": {
		"name": "Пасмурно",
		"icon": "☁",
		"sun_rot_x": -40.0,
		"sun_rot_y": 32.0,
		"sun_color": Color(0.84, 0.88, 0.93),
		"sun_energy": 0.82,
		"ambient_energy": 0.58,
		"sky_top_color": Color(0.36, 0.41, 0.48),
		"sky_horizon_color": Color(0.62, 0.66, 0.70),
		"ground_bottom_color": Color(0.16, 0.17, 0.18),
		"ground_horizon_color": Color(0.50, 0.53, 0.56),
		"cloud_coverage": 0.72,
		"cloud_density": 0.84,
		"cloud_color_lit": Color(0.78, 0.81, 0.85),
		"cloud_color_shadow": Color(0.40, 0.44, 0.50),
		"cloud_rim_color": Color(0.85, 0.88, 0.92),
		"cloud_opacity": 0.92,
		"cloud_speed": 5.5,
		"fog_color": Color(0.60, 0.64, 0.68),
		"fog_density": 0.0024,
		"fog_aerial": 0.46,
		"vol_fog_density": 0.0060,
		"vol_fog_albedo": Color(0.72, 0.75, 0.79),
		"vol_fog_emission": Color(0.05, 0.06, 0.07),
		"wetness": 0.15,
		"rain": 0.0,
		"wind_strength": 0.50,
		"grip": 0.96,
		"night": 0.05,
		"star_intensity": 0.0,
		"haze_strength": 0.45,
		"lightning_rate": 0.0,
	},
	"RAIN": {
		"name": "Дождь",
		"icon": "🌧",
		"sun_rot_x": -34.0,
		"sun_rot_y": 28.0,
		"sun_color": Color(0.70, 0.78, 0.88),
		"sun_energy": 0.55,
		"ambient_energy": 0.48,
		"sky_top_color": Color(0.20, 0.25, 0.33),
		"sky_horizon_color": Color(0.42, 0.48, 0.54),
		"ground_bottom_color": Color(0.11, 0.12, 0.14),
		"ground_horizon_color": Color(0.34, 0.38, 0.44),
		"cloud_coverage": 0.84,
		"cloud_density": 0.92,
		"cloud_color_lit": Color(0.56, 0.61, 0.68),
		"cloud_color_shadow": Color(0.24, 0.28, 0.34),
		"cloud_rim_color": Color(0.66, 0.72, 0.80),
		"cloud_opacity": 0.95,
		"cloud_speed": 8.5,
		"fog_color": Color(0.44, 0.50, 0.56),
		"fog_density": 0.0044,
		"fog_aerial": 0.58,
		"vol_fog_density": 0.0105,
		"vol_fog_albedo": Color(0.56, 0.62, 0.68),
		"vol_fog_emission": Color(0.03, 0.04, 0.05),
		"wetness": 0.92,
		"rain": 0.75,
		"wind_strength": 0.72,
		"grip": 0.82,
		"night": 0.15,
		"star_intensity": 0.0,
		"haze_strength": 0.65,
		"lightning_rate": 0.0,
	},
	"STORM": {
		"name": "Гроза",
		"icon": "⛈",
		"sun_rot_x": -30.0,
		"sun_rot_y": 20.0,
		"sun_color": Color(0.58, 0.68, 0.82),
		"sun_energy": 0.38,
		"ambient_energy": 0.38,
		"sky_top_color": Color(0.11, 0.14, 0.21),
		"sky_horizon_color": Color(0.26, 0.31, 0.38),
		"ground_bottom_color": Color(0.08, 0.09, 0.11),
		"ground_horizon_color": Color(0.22, 0.25, 0.30),
		"cloud_coverage": 0.92,
		"cloud_density": 0.98,
		"cloud_color_lit": Color(0.38, 0.43, 0.50),
		"cloud_color_shadow": Color(0.14, 0.17, 0.22),
		"cloud_rim_color": Color(0.54, 0.64, 0.78),
		"cloud_opacity": 0.97,
		"cloud_speed": 13.5,
		"fog_color": Color(0.28, 0.33, 0.40),
		"fog_density": 0.0060,
		"fog_aerial": 0.68,
		"vol_fog_density": 0.0145,
		"vol_fog_albedo": Color(0.42, 0.47, 0.54),
		"vol_fog_emission": Color(0.02, 0.03, 0.04),
		"wetness": 1.0,
		"rain": 1.0,
		"wind_strength": 1.0,
		"grip": 0.74,
		"night": 0.28,
		"star_intensity": 0.0,
		"haze_strength": 0.78,
		"lightning_rate": 1.0,
	},
	"DENSE_FOG": {
		"name": "Сибирский туман",
		"icon": "🌫",
		"sun_rot_x": -28.0,
		"sun_rot_y": 50.0,
		"sun_color": Color(0.90, 0.92, 0.94),
		"sun_energy": 0.62,
		"ambient_energy": 0.60,
		"sky_top_color": Color(0.56, 0.62, 0.68),
		"sky_horizon_color": Color(0.80, 0.84, 0.87),
		"ground_bottom_color": Color(0.34, 0.37, 0.40),
		"ground_horizon_color": Color(0.76, 0.80, 0.83),
		"cloud_coverage": 0.64,
		"cloud_density": 0.75,
		"cloud_color_lit": Color(0.84, 0.87, 0.90),
		"cloud_color_shadow": Color(0.58, 0.62, 0.67),
		"cloud_rim_color": Color(0.92, 0.94, 0.96),
		"cloud_opacity": 0.78,
		"cloud_speed": 2.2,
		"fog_color": Color(0.78, 0.82, 0.85),
		"fog_density": 0.011,
		"fog_aerial": 0.85,
		"vol_fog_density": 0.022,
		"vol_fog_albedo": Color(0.86, 0.89, 0.92),
		"vol_fog_emission": Color(0.10, 0.11, 0.12),
		"wetness": 0.45,
		"rain": 0.0,
		"wind_strength": 0.18,
		"grip": 0.92,
		"night": 0.10,
		"star_intensity": 0.0,
		"haze_strength": 0.95,
		"lightning_rate": 0.0,
	},
	"NIGHT_CLEAR": {
		"name": "Ночной Барнаул",
		"icon": "🌙",
		"sun_rot_x": -38.0,
		"sun_rot_y": -48.0,
		"sun_color": Color(0.56, 0.70, 0.96),
		"sun_energy": 0.34,
		"ambient_energy": 0.24,
		"sky_top_color": Color(0.02, 0.04, 0.10),
		"sky_horizon_color": Color(0.07, 0.12, 0.22),
		"ground_bottom_color": Color(0.02, 0.03, 0.05),
		"ground_horizon_color": Color(0.06, 0.09, 0.15),
		"cloud_coverage": 0.34,
		"cloud_density": 0.62,
		"cloud_color_lit": Color(0.28, 0.36, 0.52),
		"cloud_color_shadow": Color(0.07, 0.09, 0.15),
		"cloud_rim_color": Color(0.46, 0.62, 0.88),
		"cloud_opacity": 0.80,
		"cloud_speed": 3.0,
		"fog_color": Color(0.07, 0.11, 0.19),
		"fog_density": 0.0020,
		"fog_aerial": 0.40,
		"vol_fog_density": 0.0055,
		"vol_fog_albedo": Color(0.16, 0.22, 0.34),
		"vol_fog_emission": Color(0.01, 0.02, 0.04),
		"wetness": 0.12,
		"rain": 0.0,
		"wind_strength": 0.24,
		"grip": 0.98,
		"night": 1.0,
		"star_intensity": 0.95,
		"haze_strength": 0.32,
		"lightning_rate": 0.0,
	},
}

# Публичное состояние
var current_weather_id: String = "GOLDEN_SUNSET"
var time_of_day_hours: float = 18.6 # 0.0 .. 24.0 (живые 24ч часы, 20 мин = сутки)
var time_cycle_enabled: bool = true
var weather_grip_multiplier: float = 1.0
var current_wetness: float = 0.0
var current_rain: float = 0.0
var current_night_factor: float = 0.0
var rain_intensity: float:
	get:
		return current_rain
var night_factor: float:
	get:
		return current_night_factor
var graphics_quality: String = "MEDIUM"

# Текущее интерполированное состояние (для плавных 12-секундных переходов)
var _cur: Dictionary = {}
var _from_state: Dictionary = {}
var _target_state: Dictionary = {}
var _transition_elapsed: float = TRANSITION_DURATION
var _transition_duration: float = TRANSITION_DURATION
var _auto_cycle_timer: float = 140.0

# Привязанные узлы мира
var _world: Node3D = null
var _env_node: WorldEnvironment = null
var _env: Environment = null
var _sun_light: DirectionalLight3D = null
var _sky_shader_mat: ShaderMaterial = null
var _sky_procedural_mat: ProceduralSkyMaterial = null

# 3D-облачный купол (MultiMeshInstance3D — 1 draw call)
var _cloud_canopy: Node3D = null
var _cloud_mm_inst: MultiMeshInstance3D = null
var _cloud_shader_mat: ShaderMaterial = null
var _cloud_fallback_mat: StandardMaterial3D = null
var _cloud_clusters: Array[Dictionary] = []
var _cloud_time: float = 0.0
var _cloud_total_lobes: int = 0
var _cloud_task_id: int = -1
var _cloud_mutex := Mutex.new()
var _cloud_ready_buf: PackedFloat32Array = PackedFloat32Array()
var _cloud_buf_ready: bool = false
var _cloud_pending_dt: float = 0.0
var cloud_mt_jobs: int = 0
var last_cloud_worker_thread_id: int = 0
var _cloud_lobe_cluster_idx: PackedInt32Array = PackedInt32Array()
var _cloud_lobe_offsets: PackedVector3Array = PackedVector3Array()
var _cloud_lobe_scales: PackedVector3Array = PackedVector3Array()
var _cloud_lobe_rot_y: PackedFloat32Array = PackedFloat32Array()
var _cloud_lobe_phase_norm: PackedFloat32Array = PackedFloat32Array()
var _cloud_cluster_pos: PackedVector3Array = PackedVector3Array()
var _cloud_cluster_speed_mul: PackedFloat32Array = PackedFloat32Array()
var _cloud_cluster_bob_phase: PackedFloat32Array = PackedFloat32Array()
var _cloud_cluster_threshold: PackedFloat32Array = PackedFloat32Array()
var _native_engine: RefCounted = null


func _ensure_native() -> RefCounted:
	if _native_engine == null and ClassDB.class_exists("BarnaulNativeEngine"):
		_native_engine = ClassDB.instantiate("BarnaulNativeEngine") as RefCounted
	return _native_engine

# 3D-система дождя и брызг
var _rain_root: Node3D = null
var _rain_particles: GPUParticles3D = null
var _rain_process_mat: ParticleProcessMaterial = null
var _rain_shader_mat: ShaderMaterial = null
var _rain_fallback_mat: StandardMaterial3D = null
var _splash_particles: GPUParticles3D = null
var _splash_process_mat: ParticleProcessMaterial = null
var _ground_height_cache: float = 0.0
var _ground_ray_timer: float = 0.0
var _world_sync_accum: float = 0.0

# Гроза и молнии
var _lightning_cooldown: float = 8.0
var _lightning_flash: float = 0.0
var _lightning_pulse_timer: float = 0.0
var _lightning_second_flash_pending: bool = false
var _lightning_second_flash_delay: float = 0.0

# Аудио дождя и грома
var _rain_player: AudioStreamPlayer = null
var _thunder_player: AudioStreamPlayer = null
var _rain_stream: AudioStream = null
var _thunder_stream: AudioStream = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cur = WEATHER_PRESETS[current_weather_id].duplicate(true)
	_from_state = _cur.duplicate(true)
	_target_state = _cur.duplicate(true)
	_sync_public_vars()
	_setup_audio_players()
	_reset_auto_cycle_timer()
	_push_global_shader_params()


func _setup_audio_players() -> void:
	_rain_player = AudioStreamPlayer.new()
	_rain_player.name = "RainLoopPlayer"
	_rain_player.bus = "Ambience" if AudioServer.get_bus_index("Ambience") != -1 else "Master"
	_rain_player.volume_db = -80.0
	_rain_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	_rain_player.finished.connect(_on_rain_player_finished)
	add_child(_rain_player)

	_thunder_player = AudioStreamPlayer.new()
	_thunder_player.name = "ThunderPlayer"
	_thunder_player.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	_thunder_player.volume_db = -2.0
	_thunder_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_thunder_player)

	_rain_stream = _load_audio_wav(RAIN_AUDIO_PATH, true)
	_thunder_stream = _load_audio_wav(THUNDER_AUDIO_PATH, false)


func _load_audio_wav(path: String, make_loop: bool) -> AudioStream:
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = ResourceLoader.load(path) as AudioStream
	if stream == null and FileAccess.file_exists(path):
		if path.ends_with(".ogg"):
			stream = AudioStreamOggVorbis.load_from_file(path)
		else:
			stream = AudioStreamWAV.load_from_file(path)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = make_loop
		return stream
	if stream is AudioStreamWAV:
		var wav := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		if make_loop:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var channels := 2 if wav.stereo else 1
			wav.loop_end = int(wav.data.size() / maxi(1, bytes_per_sample * channels))
		else:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		return wav
	return stream


func _on_rain_player_finished() -> void:
	if is_instance_valid(_world) and current_rain > 0.05 and _rain_stream != null:
		_rain_player.stream = _rain_stream
		_rain_player.play()


func _get_game_manager() -> Node:
	return get_node_or_null("/root/GameManager")


func _is_ui_modal_open() -> bool:
	var gm := _get_game_manager()
	return gm != null and bool(gm.get("ui_modal_open"))


func _is_active_gameplay() -> bool:
	var gm := _get_game_manager()
	if gm == null:
		return false
	return bool(gm.get("game_started")) and not bool(gm.get("in_cutscene")) and not bool(gm.get("ui_modal_open"))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return
	if key_ev.keycode == KEY_F6:
		if is_instance_valid(_world) and not _is_ui_modal_open():
			next_weather()
			get_viewport().set_input_as_handled()
	elif key_ev.keycode == KEY_F7:
		if not _is_ui_modal_open():
			cycle_graphics_quality()
			get_viewport().set_input_as_handled()


func attach_world(world: Node3D, env_node: WorldEnvironment, sun_light: DirectionalLight3D) -> void:
	detach_world()
	if not is_instance_valid(world):
		return

	_world = world
	_env_node = env_node
	_sun_light = sun_light

	if not _world.tree_exiting.is_connected(_on_world_exiting):
		_world.tree_exiting.connect(_on_world_exiting, CONNECT_ONE_SHOT)

	_configure_environment()
	_spawn_cloud_canopy()
	_spawn_rain_system()
	apply_graphics_quality()
	_apply_state_to_world()
	_reset_auto_cycle_timer()


func detach_world() -> void:
	_wait_cloud_worker()
	if is_instance_valid(_cloud_canopy):
		_cloud_canopy.queue_free()
	if is_instance_valid(_rain_root):
		_rain_root.queue_free()
	_cloud_canopy = null
	_cloud_mm_inst = null
	_cloud_shader_mat = null
	_cloud_fallback_mat = null
	_cloud_clusters.clear()
	_cloud_total_lobes = 0
	_cloud_lobe_cluster_idx.clear()
	_cloud_lobe_offsets.clear()
	_cloud_lobe_scales.clear()
	_cloud_lobe_rot_y.clear()
	_cloud_lobe_phase_norm.clear()
	_cloud_cluster_pos.clear()
	_cloud_cluster_speed_mul.clear()
	_cloud_cluster_bob_phase.clear()
	_cloud_cluster_threshold.clear()
	_cloud_ready_buf.clear()
	_cloud_buf_ready = false
	_cloud_pending_dt = 0.0
	_rain_root = null
	_rain_particles = null
	_rain_process_mat = null
	_rain_shader_mat = null
	_rain_fallback_mat = null
	_splash_particles = null
	_splash_process_mat = null
	_sky_shader_mat = null
	_sky_procedural_mat = null
	_env = null
	_env_node = null
	_sun_light = null
	_world = null
	_lightning_flash = 0.0
	_lightning_second_flash_pending = false
	if is_instance_valid(_rain_player) and _rain_player.playing:
		_rain_player.stop()
	if is_instance_valid(_thunder_player) and _thunder_player.playing:
		_thunder_player.stop()


func _on_world_exiting() -> void:
	detach_world()


func _exit_tree() -> void:
	_wait_cloud_worker()
	if is_instance_valid(_rain_player) and _rain_player.playing:
		_rain_player.stop()
	if is_instance_valid(_thunder_player) and _thunder_player.playing:
		_thunder_player.stop()


func _wait_cloud_worker() -> void:
	if _cloud_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_cloud_task_id)
		_cloud_task_id = -1


func set_weather(weather_id: String, instant: bool = false) -> void:
	if not WEATHER_PRESETS.has(weather_id):
		push_warning("WeatherManager: unknown weather preset '%s'" % weather_id)
		return
	current_weather_id = weather_id
	_from_state = _cur.duplicate(true)
	_target_state = WEATHER_PRESETS[weather_id].duplicate(true)
	_transition_duration = TRANSITION_DURATION
	if instant:
		_transition_elapsed = _transition_duration
		_cur = _target_state.duplicate(true)
		_sync_public_vars()
		_push_global_shader_params()
		_apply_state_to_world()
	else:
		_transition_elapsed = 0.0
	# При явном выборе «Ночь / День / Закат» мягко подводим часы суток под выбранный пресет
	if weather_id == "NIGHT_CLEAR":
		time_of_day_hours = 23.0
	elif weather_id == "SUNNY_DAY":
		time_of_day_hours = 13.0
	elif weather_id == "GOLDEN_SUNSET":
		time_of_day_hours = 18.8
	_reset_auto_cycle_timer()
	weather_changed.emit(current_weather_id, get_weather_name(), get_weather_icon())


func set_time_of_day(hours: float) -> void:
	time_of_day_hours = fposmod(hours, 24.0)
	_sync_public_vars()
	_push_global_shader_params()
	if is_instance_valid(_world):
		_apply_state_to_world()


func get_formatted_time() -> String:
	var total_mins := int(floor(fposmod(time_of_day_hours, 24.0) * 60.0))
	return "%02d:%02d" % [int(total_mins / 60) % 24, total_mins % 60]


func get_time_period_name() -> String:
	var h := fposmod(time_of_day_hours, 24.0)
	if h >= 5.5 and h < 9.5:
		return "Утро"
	elif h >= 9.5 and h < 17.5:
		return "День"
	elif h >= 17.5 and h < 20.5:
		return "Закат"
	return "Ночь"


func _compute_day_cycle_factors() -> Dictionary:
	## Непрерывная физически приятная кривая 24-часового цикла по time_of_day_hours (0..24):
	## 05:30-08:00 рассвет, 08:00-17:30 день, 17:30-20:30 алтайский закат, 20:30-05:30 звёздная ночь.
	var h := fposmod(time_of_day_hours, 24.0)
	# Солнечная дуга: пик в 13:00 (h=13 -> sin=1), восход ~06:00, закат ~20:00
	var sun_phase := (h - 6.0) / 14.0 # 0 в 06:00, 0.5 в 13:00, 1.0 в 20:00
	var day_elev := sin(clampf(sun_phase, 0.0, 1.0) * PI) if (h >= 5.5 and h <= 20.5) else 0.0
	var twilight_dawn := 1.0 - clampf(absf(h - 6.3) / 1.5, 0.0, 1.0)
	var twilight_dusk := 1.0 - clampf(absf(h - 19.3) / 1.6, 0.0, 1.0)
	var golden_w := maxf(twilight_dawn, twilight_dusk)
	var night_w := clampf(1.0 - smoothstep(0.05, 0.34, day_elev) - golden_w * 0.45, 0.0, 1.0)
	if h < 4.8 or h > 21.2:
		night_w = 1.0
		golden_w = 0.0
	var day_w := clampf(1.0 - night_w - golden_w * 0.65, 0.0, 1.0)

	# Угол солнца / луны
	var sun_rot_x := lerpf(-12.0, -56.0, day_elev) if night_w < 0.75 else -38.0
	var sun_rot_y := lerpf(-78.0, 78.0, clampf(sun_phase, 0.0, 1.0)) if night_w < 0.75 else -45.0

	# Базовые цвета неба, горизонта, солнца и тумана для ясных суток
	var c_day_top := Color(0.14, 0.44, 0.86)
	var c_day_hor := Color(0.66, 0.84, 0.96)
	var c_gold_top := Color(0.16, 0.32, 0.62)
	var c_gold_hor := Color(0.96, 0.58, 0.32)
	var c_night_top := Color(0.02, 0.04, 0.10)
	var c_night_hor := Color(0.07, 0.12, 0.22)

	var sky_top := c_day_top.lerp(c_gold_top, golden_w).lerp(c_night_top, night_w)
	var sky_hor := c_day_hor.lerp(c_gold_hor, golden_w).lerp(c_night_hor, night_w)
	var sun_col := Color(1.0, 0.96, 0.88).lerp(Color(1.0, 0.72, 0.44), golden_w).lerp(Color(0.56, 0.70, 0.96), night_w)
	var sun_energy := lerpf(1.92, 0.34, night_w) * lerpf(1.0, 0.84, golden_w * 0.6)
	var amb_energy := lerpf(0.68, 0.24, night_w) * lerpf(1.0, 0.86, golden_w * 0.5)
	var fog_col := Color(0.72, 0.84, 0.94).lerp(Color(0.86, 0.64, 0.46), golden_w).lerp(Color(0.07, 0.11, 0.19), night_w)
	var cloud_lit := Color(0.99, 0.99, 1.0).lerp(Color(1.0, 0.82, 0.60), golden_w).lerp(Color(0.24, 0.32, 0.48), night_w)
	var cloud_sh := Color(0.56, 0.64, 0.76).lerp(Color(0.42, 0.32, 0.40), golden_w).lerp(Color(0.06, 0.08, 0.14), night_w)
	var stars := smoothstep(0.55, 0.95, night_w) * 0.95

	return {
		"sun_rot_x": sun_rot_x,
		"sun_rot_y": sun_rot_y,
		"sky_top": sky_top,
		"sky_hor": sky_hor,
		"sun_col": sun_col,
		"sun_energy": sun_energy,
		"amb_energy": amb_energy,
		"fog_col": fog_col,
		"cloud_lit": cloud_lit,
		"cloud_sh": cloud_sh,
		"night": night_w,
		"stars": stars,
		"day_w": day_w,
	}


func next_weather() -> void:
	var idx := WEATHER_ORDER.find(current_weather_id)
	var next_idx := (idx + 1) % WEATHER_ORDER.size()
	var next_id := WEATHER_ORDER[next_idx]
	set_weather(next_id, false)
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("notify"):
		gm.call("notify", "Погода: %s %s" % [get_weather_icon(), get_weather_name()])


func get_quality_tier() -> int:
	match graphics_quality:
		"LOW":
			return 0
		"MEDIUM":
			return 1
		"ULTRA":
			return 3
		_:
			return 2


func set_quality(quality_id: String, emit_notify: bool = false) -> void:
	var q := quality_id.to_upper()
	if not (q in QUALITY_ORDER):
		q = "HIGH"
	graphics_quality = q
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		gm.set("graphics_quality", graphics_quality)
	apply_graphics_quality()
	quality_changed.emit(get_quality_name())
	if emit_notify and gm != null and gm.has_method("notify"):
		gm.call("notify", "Графика: %s" % get_quality_name())


func cycle_graphics_quality() -> void:
	var idx := QUALITY_ORDER.find(graphics_quality)
	if idx < 0:
		idx = 2
	var next_idx := (idx + 1) % QUALITY_ORDER.size()
	set_quality(QUALITY_ORDER[next_idx], true)
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("save_settings"):
		gm.call("save_settings")


func get_quality_description(quality_id: String = "") -> String:
	var q := graphics_quality if quality_id == "" else quality_id.to_upper()
	return str(QUALITY_DESCRIPTIONS.get(q, ""))


func apply_graphics_quality() -> void:
	var vp := get_viewport()
	var tier := get_quality_tier()
	var rain_count := 600
	var splash_count := 150
	var shadow_enabled := true
	var shadow_dist := 125.0
	var shadow_mode := DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var shadow_blend := false
	var shadow_atlas_sz := 2048
	var shadow_filter := RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
	var ssao_on := true
	var ssao_rad := 1.15
	var ssao_int := 1.15
	var ssr_on := false
	var glow_on := true
	var glow_int := 0.36
	var glow_str := 0.72
	var glow_blm := 0.14
	var vol_fog_on := false
	var clouds_3d_on := true
	var adj_on := false
	var adj_contrast := 1.0
	var adj_sat := 1.0
	var msaa_mode := Viewport.MSAA_2X
	var ss_aa_mode := Viewport.SCREEN_SPACE_AA_FXAA
	var use_taa := false
	var render_scale := 1.0

	match graphics_quality:
		"LOW":
			render_scale = 0.68
			msaa_mode = Viewport.MSAA_DISABLED
			ss_aa_mode = Viewport.SCREEN_SPACE_AA_DISABLED
			use_taa = false
			shadow_enabled = false
			shadow_dist = 0.0
			shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			shadow_atlas_sz = 512
			shadow_filter = RenderingServer.SHADOW_QUALITY_HARD
			ssao_on = false
			ssr_on = false
			glow_on = false
			vol_fog_on = false
			clouds_3d_on = false
			adj_on = false
			rain_count = 90
			splash_count = 0
		"MEDIUM":
			render_scale = 0.85
			msaa_mode = Viewport.MSAA_DISABLED
			ss_aa_mode = Viewport.SCREEN_SPACE_AA_FXAA
			use_taa = false
			shadow_enabled = true
			shadow_dist = 62.0
			shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			shadow_atlas_sz = 1024
			shadow_filter = RenderingServer.SHADOW_QUALITY_HARD
			ssao_on = false
			ssr_on = false
			glow_on = false
			vol_fog_on = false
			clouds_3d_on = false
			adj_on = false
			rain_count = 260
			splash_count = 50
		"ULTRA":
			render_scale = 1.0
			msaa_mode = Viewport.MSAA_2X
			ss_aa_mode = Viewport.SCREEN_SPACE_AA_FXAA
			use_taa = true
			shadow_enabled = true
			shadow_dist = 210.0
			shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			shadow_blend = true
			shadow_atlas_sz = 4096
			shadow_filter = RenderingServer.SHADOW_QUALITY_SOFT_HIGH
			ssao_on = true
			ssao_rad = 1.45
			ssao_int = 1.45
			ssr_on = true
			glow_on = true
			glow_int = 0.44
			glow_str = 0.80
			glow_blm = 0.18
			vol_fog_on = true
			clouds_3d_on = true
			adj_on = true
			adj_contrast = 1.08
			adj_sat = 1.10
			rain_count = 1000
			splash_count = 260
		_:
			# HIGH
			render_scale = 1.0
			msaa_mode = Viewport.MSAA_2X
			ss_aa_mode = Viewport.SCREEN_SPACE_AA_FXAA
			use_taa = false
			shadow_enabled = true
			shadow_dist = 125.0
			shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			shadow_blend = false
			shadow_atlas_sz = 2048
			shadow_filter = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
			ssao_on = true
			ssao_rad = 1.10
			ssao_int = 1.15
			ssr_on = false
			glow_on = true
			glow_int = 0.36
			glow_str = 0.72
			glow_blm = 0.14
			vol_fog_on = false
			clouds_3d_on = true
			adj_on = true
			adj_contrast = 1.04
			adj_sat = 1.05
			rain_count = 600
			splash_count = 150

	RenderingServer.global_shader_parameter_set("graphics_quality_tier", tier)
	if DisplayServer.get_name() != "headless":
		RenderingServer.directional_shadow_atlas_set_size(shadow_atlas_sz, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(shadow_filter)

	if vp != null:
		vp.msaa_3d = msaa_mode
		vp.screen_space_aa = ss_aa_mode
		vp.use_taa = use_taa
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = render_scale

	if is_instance_valid(_env):
		_env.ssao_enabled = ssao_on
		_env.ssao_radius = ssao_rad
		_env.ssao_intensity = ssao_int
		_env.ssr_enabled = ssr_on
		if ssr_on:
			_env.ssr_max_steps = 32
			_env.ssr_fade_in = 0.15
			_env.ssr_fade_out = 1.8
			_env.ssr_depth_tolerance = 0.25
		_env.glow_enabled = glow_on
		_env.glow_intensity = glow_int
		_env.glow_strength = glow_str
		_env.glow_bloom = glow_blm
		_env.volumetric_fog_enabled = vol_fog_on
		if vol_fog_on:
			_env.volumetric_fog_length = 185.0
			_env.volumetric_fog_temporal_reprojection_enabled = true
			_env.volumetric_fog_temporal_reprojection_amount = 0.92
			_env.volumetric_fog_detail_spread = 1.5
		_env.adjustment_enabled = adj_on
		_env.adjustment_brightness = 1.01 if adj_on else 1.0
		_env.adjustment_contrast = adj_contrast
		_env.adjustment_saturation = adj_sat
		_env.fog_enabled = true

	if is_instance_valid(_sun_light):
		_sun_light.shadow_enabled = shadow_enabled
		_sun_light.directional_shadow_max_distance = maxf(shadow_dist, 16.0)
		_sun_light.directional_shadow_mode = shadow_mode
		_sun_light.directional_shadow_blend_splits = shadow_blend

	if is_instance_valid(_cloud_canopy):
		_cloud_canopy.visible = clouds_3d_on

	if is_instance_valid(_rain_particles):
		if _rain_particles.amount != rain_count:
			_rain_particles.amount = rain_count

	if is_instance_valid(_splash_particles):
		if splash_count <= 0:
			_splash_particles.emitting = false
			_splash_particles.visible = false
		else:
			_splash_particles.visible = true
			if _splash_particles.amount != splash_count:
				_splash_particles.amount = splash_count

	if is_instance_valid(_world) and _world.has_method("apply_graphics_quality_tier"):
		_world.call("apply_graphics_quality_tier", graphics_quality)


func is_raining() -> bool:
	return current_rain > 0.25


func is_headlights_recommended() -> bool:
	return current_night_factor > 0.42 or current_rain > 0.25 or current_weather_id in ["RAIN", "STORM", "DENSE_FOG", "NIGHT_CLEAR"]


func get_weather_name() -> String:
	return str(WEATHER_PRESETS.get(current_weather_id, {}).get("name", current_weather_id))


func get_weather_icon() -> String:
	return str(WEATHER_PRESETS.get(current_weather_id, {}).get("icon", "☀"))


func get_quality_name() -> String:
	return str(QUALITY_DISPLAY_NAMES.get(graphics_quality, graphics_quality))


# ==============================================================================
# НАСТРОЙКА ОКРУЖЕНИЯ, 3D-ОБЛАКОВ И ДОЖДЯ
# ==============================================================================
func _configure_environment() -> void:
	if not is_instance_valid(_env_node):
		return
	if _env_node.environment == null:
		_env_node.environment = Environment.new()
	_env = _env_node.environment

	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	if ResourceLoader.exists(SKY_SHADER_PATH):
		var sky_shader := load(SKY_SHADER_PATH) as Shader
		if sky_shader != null:
			_sky_shader_mat = ShaderMaterial.new()
			_sky_shader_mat.shader = sky_shader
			sky.sky_material = _sky_shader_mat
	if _sky_shader_mat == null:
		_sky_procedural_mat = ProceduralSkyMaterial.new()
		_sky_procedural_mat.sun_angle_max = 26.0
		sky.sky_material = _sky_procedural_mat

	_env.sky = sky
	_env.background_mode = Environment.BG_SKY
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_sky_contribution = 0.85

	# ACES Tonemapping
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.02
	_env.tonemap_white = 6.0

	# Мягкий Glow / Bloom
	_env.glow_enabled = true
	_env.glow_intensity = 0.36
	_env.glow_strength = 0.72
	_env.glow_bloom = 0.14
	_env.glow_hdr_threshold = 1.08
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# SSAO (выключен по умолчанию для стабильных 60 FPS на iGPU, включается только на HIGH)
	_env.ssao_enabled = false
	_env.ssao_radius = 1.25
	_env.ssao_intensity = 1.35
	_env.ssao_power = 1.5

	# Лёгкий атмосферный туман (без тяжёлого Volumetric Fog, убивающего встройки!)
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.fog_sun_scatter = 0.35
	_env.volumetric_fog_enabled = false
	_env.volumetric_fog_length = 260.0
	_env.volumetric_fog_anisotropy = 0.55
	_env.volumetric_fog_detail_spread = 1.4
	_env.volumetric_fog_sky_affect = 0.35


func _spawn_cloud_canopy() -> void:
	if not is_instance_valid(_world):
		return

	_cloud_canopy = Node3D.new()
	_cloud_canopy.name = "VolumetricCloudCanopy"
	_world.add_child(_cloud_canopy)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260742

	_cloud_clusters.clear()
	_cloud_total_lobes = 0

	# 26 органических 3D-облачных кластеров по 4–6 перекрывающихся эллипсоидов
	var grid_cols := 6
	var grid_rows := 5
	var cell_w := (CLOUD_AREA_HALF * 2.0) / float(grid_cols)
	var cell_d := (CLOUD_AREA_HALF * 2.0) / float(grid_rows)

	for i in range(CLOUD_CLUSTER_COUNT):
		var gx := i % grid_cols
		var gz := int(i / grid_cols) % grid_rows
		var cx := -CLOUD_AREA_HALF + (float(gx) + 0.5) * cell_w + rng.randf_range(-cell_w * 0.38, cell_w * 0.38)
		var cz := -CLOUD_AREA_HALF + (float(gz) + 0.5) * cell_d + rng.randf_range(-cell_d * 0.38, cell_d * 0.38)
		var cy := rng.randf_range(185.0, 245.0)
		var base_scale := rng.randf_range(1.05, 1.75)
		var lobe_count := rng.randi_range(4, 6)
		var lobes: Array[Dictionary] = []

		for l in range(lobe_count):
			var angle := (float(l) / float(lobe_count)) * TAU + rng.randf_range(-0.4, 0.4)
			var is_core := (l == 0)
			var radial := 0.0 if is_core else rng.randf_range(16.0, 42.0) * base_scale
			var offset := Vector3(
				cos(angle) * radial,
				rng.randf_range(3.0, 11.0) * base_scale if is_core else rng.randf_range(-4.5, 6.5) * base_scale,
				sin(angle) * radial
			)
			var radius_xz := rng.randf_range(30.0, 50.0) * base_scale if is_core else rng.randf_range(18.0, 36.0) * base_scale
			var radius_y := rng.randf_range(11.0, 18.0) * base_scale if is_core else rng.randf_range(7.5, 14.0) * base_scale
			var rot_y := rng.randf_range(0.0, TAU)
			lobes.append({
				"offset": offset,
				"scale": Vector3(radius_xz, radius_y, radius_xz * rng.randf_range(0.75, 1.22)),
				"rot_y": rot_y,
				"phase": rng.randf_range(0.0, TAU),
			})

		_cloud_clusters.append({
			"pos": Vector3(cx, cy, cz),
			"speed_mul": rng.randf_range(0.78, 1.26),
			"bob_phase": rng.randf_range(0.0, TAU),
			"lobes": lobes,
			"threshold": float(i) / float(CLOUD_CLUSTER_COUNT),
		})
		_cloud_total_lobes += lobe_count

	_wait_cloud_worker()
	_cloud_lobe_cluster_idx.clear()
	_cloud_lobe_offsets.clear()
	_cloud_lobe_scales.clear()
	_cloud_lobe_rot_y.clear()
	_cloud_lobe_phase_norm.clear()
	_cloud_cluster_pos.resize(_cloud_clusters.size())
	_cloud_cluster_speed_mul.resize(_cloud_clusters.size())
	_cloud_cluster_bob_phase.resize(_cloud_clusters.size())
	_cloud_cluster_threshold.resize(_cloud_clusters.size())
	for ci in range(_cloud_clusters.size()):
		var cl: Dictionary = _cloud_clusters[ci]
		_cloud_cluster_pos[ci] = cl["pos"] as Vector3
		_cloud_cluster_speed_mul[ci] = float(cl["speed_mul"])
		_cloud_cluster_bob_phase[ci] = float(cl["bob_phase"])
		_cloud_cluster_threshold[ci] = float(cl["threshold"])
		var cl_lobes: Array = cl["lobes"]
		for lb_v in cl_lobes:
			var lb: Dictionary = lb_v
			_cloud_lobe_cluster_idx.append(ci)
			_cloud_lobe_offsets.append(lb["offset"] as Vector3)
			_cloud_lobe_scales.append(lb["scale"] as Vector3)
			_cloud_lobe_rot_y.append(float(lb["rot_y"]))
			_cloud_lobe_phase_norm.append(float(lb["phase"]) / TAU)
	_cloud_ready_buf = PackedFloat32Array()
	_cloud_ready_buf.resize(_cloud_total_lobes * 16)
	_cloud_buf_ready = false
	_cloud_pending_dt = 0.0

	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 8

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = sphere
	mm.instance_count = _cloud_total_lobes

	_cloud_mm_inst = MultiMeshInstance3D.new()
	_cloud_mm_inst.name = "CloudClustersMultiMesh"
	_cloud_mm_inst.multimesh = mm
	_cloud_mm_inst.layers = 2
	_cloud_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud_mm_inst.custom_aabb = AABB(Vector3(-1200.0, 110.0, -1200.0), Vector3(2400.0, 260.0, 2400.0))

	if ResourceLoader.exists(CLOUD_SHADER_PATH):
		var c_shader := load(CLOUD_SHADER_PATH) as Shader
		if c_shader != null:
			_cloud_shader_mat = ShaderMaterial.new()
			_cloud_shader_mat.shader = c_shader
			_cloud_mm_inst.material_override = _cloud_shader_mat

	if _cloud_shader_mat == null:
		_cloud_fallback_mat = StandardMaterial3D.new()
		_cloud_fallback_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_cloud_fallback_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		_cloud_fallback_mat.roughness = 1.0
		_cloud_fallback_mat.metallic = 0.0
		_cloud_fallback_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_cloud_fallback_mat.albedo_color = Color(0.95, 0.92, 0.88, 0.72)
		_cloud_mm_inst.material_override = _cloud_fallback_mat

	_cloud_canopy.add_child(_cloud_mm_inst)
	var init_coverage := clampf(float(_cur.get("cloud_coverage", 0.46)), 0.15, 1.0)
	_cloud_ready_buf = _compute_cloud_buffer(_cloud_cluster_pos, _cloud_time, init_coverage)
	if _cloud_ready_buf.size() == _cloud_total_lobes * 16 and _cloud_total_lobes > 0:
		mm.set_buffer(_cloud_ready_buf)


func _spawn_rain_system() -> void:
	if not is_instance_valid(_world):
		return

	_rain_root = Node3D.new()
	_rain_root.name = "RainParticleSystem"
	_world.add_child(_rain_root)

	# 1. Струи дождя (GPUParticles3D)
	_rain_particles = GPUParticles3D.new()
	_rain_particles.name = "RainStreaks"
	_rain_particles.amount = 900
	_rain_particles.lifetime = 0.95
	_rain_particles.preprocess = 0.6
	_rain_particles.emitting = false
	_rain_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_particles.visibility_aabb = AABB(Vector3(-32.0, -28.0, -32.0), Vector3(64.0, 48.0, 64.0))

	_rain_process_mat = ParticleProcessMaterial.new()
	_rain_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_process_mat.emission_box_extents = Vector3(22.0, 5.0, 22.0)
	_rain_process_mat.direction = Vector3(0.18, -1.0, 0.10).normalized()
	_rain_process_mat.spread = 3.5
	_rain_process_mat.initial_velocity_min = 24.0
	_rain_process_mat.initial_velocity_max = 31.0
	_rain_process_mat.gravity = Vector3(1.8, -12.0, 0.8)
	_rain_process_mat.scale_min = 0.85
	_rain_process_mat.scale_max = 1.25
	_rain_particles.process_material = _rain_process_mat

	var streak_mesh := QuadMesh.new()
	streak_mesh.size = Vector2(0.032, 0.82)
	if ResourceLoader.exists(RAIN_SHADER_PATH):
		var r_shader := load(RAIN_SHADER_PATH) as Shader
		if r_shader != null:
			_rain_shader_mat = ShaderMaterial.new()
			_rain_shader_mat.shader = r_shader
			streak_mesh.material = _rain_shader_mat
	if _rain_shader_mat == null:
		_rain_fallback_mat = StandardMaterial3D.new()
		_rain_fallback_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_rain_fallback_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_rain_fallback_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		_rain_fallback_mat.albedo_color = Color(0.76, 0.84, 0.94, 0.34)
		_rain_fallback_mat.no_depth_test = false
		_rain_fallback_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		streak_mesh.material = _rain_fallback_mat

	_rain_particles.draw_pass_1 = streak_mesh
	_rain_particles.layers = 2
	_rain_particles.position = Vector3(0.0, 14.0, 0.0)
	_rain_root.add_child(_rain_particles)

	# 2. Брызги капель на земле (GPUParticles3D с мягким круговым шейдером)
	_splash_particles = GPUParticles3D.new()
	_splash_particles.name = "RainSplashes"
	_splash_particles.amount = 220
	_splash_particles.lifetime = 0.24
	_splash_particles.emitting = false
	_splash_particles.layers = 2
	_splash_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash_particles.visibility_aabb = AABB(Vector3(-24.0, -4.0, -24.0), Vector3(48.0, 8.0, 48.0))

	_splash_process_mat = ParticleProcessMaterial.new()
	_splash_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_splash_process_mat.emission_box_extents = Vector3(14.0, 0.12, 14.0)
	_splash_process_mat.direction = Vector3(0.0, 1.0, 0.0)
	_splash_process_mat.spread = 35.0
	_splash_process_mat.initial_velocity_min = 0.4
	_splash_process_mat.initial_velocity_max = 1.0
	_splash_process_mat.gravity = Vector3(0.0, -6.5, 0.0)
	_splash_process_mat.scale_min = 0.7
	_splash_process_mat.scale_max = 1.35
	_splash_particles.process_material = _splash_process_mat

	var splash_mesh := QuadMesh.new()
	splash_mesh.size = Vector2(0.14, 0.14)
	if ResourceLoader.exists("res://assets/shaders/rain_splash.gdshader"):
		var sp_shader := load("res://assets/shaders/rain_splash.gdshader") as Shader
		if sp_shader != null:
			var sp_mat := ShaderMaterial.new()
			sp_mat.shader = sp_shader
			splash_mesh.material = sp_mat
	if splash_mesh.material == null:
		var splash_mat := StandardMaterial3D.new()
		splash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		splash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		splash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		splash_mat.albedo_color = Color(0.82, 0.89, 0.96, 0.22)
		splash_mesh.material = splash_mat

	_splash_particles.draw_pass_1 = splash_mesh
	_rain_root.add_child(_splash_particles)


# ==============================================================================
# ГЛАВНЫЙ ЦИКЛ ОБНОВЛЕНИЯ
# ==============================================================================
func _process(delta: float) -> void:
	if delta <= 0.0:
		return

	# 1. Плавная 12-секундная интерполяция между пресетами
	if _transition_elapsed < _transition_duration:
		_transition_elapsed = minf(_transition_duration, _transition_elapsed + delta)
		var t := clampf(_transition_elapsed / maxf(0.001, _transition_duration), 0.0, 1.0)
		var smooth_t := t * t * (3.0 - 2.0 * t)
		_interpolate_state(smooth_t)
		_sync_public_vars()
		_push_global_shader_params()

	if not is_instance_valid(_world):
		return

	# 2. Живые 24-часовые игровые сутки (20 реальных минут = 24 игровых часа) и авто-смена погоды
	if _is_active_gameplay():
		if time_cycle_enabled:
			time_of_day_hours = fposmod(time_of_day_hours + (24.0 / REAL_SECONDS_PER_GAME_DAY) * delta, 24.0)
			_sync_public_vars()
			_push_global_shader_params()
		_auto_cycle_timer -= delta
		if _auto_cycle_timer <= 0.0:
			_pick_next_auto_weather()

	# 3. Гроза и вспышки молний
	_update_lightning(delta)

	# 4. Применение состояния к миру, небу, свету, облакам, дождю и аудио
	var high_freq := (_transition_elapsed < _transition_duration) or _lightning_flash > 0.0
	_world_sync_accum += delta
	if high_freq or _world_sync_accum >= 0.10:
		_world_sync_accum = 0.0
		_apply_state_to_world()
		_push_global_shader_params()
	_update_cloud_canopy(delta)
	_update_rain_follow(delta)
	_update_rain_audio(delta)


func _interpolate_state(t: float) -> void:
	for key in _target_state.keys():
		var a: Variant = _from_state.get(key)
		var b: Variant = _target_state.get(key)
		if a is float and b is float:
			_cur[key] = lerpf(a as float, b as float, t)
		elif a is Color and b is Color:
			_cur[key] = (a as Color).lerp(b as Color, t)
		else:
			_cur[key] = b


func _sync_public_vars() -> void:
	current_wetness = clampf(float(_cur.get("wetness", 0.0)), 0.0, 1.0)
	current_rain = clampf(float(_cur.get("rain", 0.0)), 0.0, 1.0)
	var cyc := _compute_day_cycle_factors()
	current_night_factor = clampf(maxf(float(cyc["night"]), float(_cur.get("night", 0.0)) * 0.35), 0.0, 1.0)
	weather_grip_multiplier = clampf(float(_cur.get("grip", 1.0)), 0.5, 1.0)


func _push_global_shader_params() -> void:
	RenderingServer.global_shader_parameter_set("weather_wetness", current_wetness)
	RenderingServer.global_shader_parameter_set("weather_rain", current_rain)
	RenderingServer.global_shader_parameter_set("weather_wind_strength", float(_cur.get("wind_strength", 0.35)))
	RenderingServer.global_shader_parameter_set("weather_night_factor", current_night_factor)
	RenderingServer.global_shader_parameter_set("graphics_quality_tier", get_quality_tier())


func _reset_auto_cycle_timer() -> void:
	_auto_cycle_timer = randf_range(120.0, 160.0)


func _pick_next_auto_weather() -> void:
	# Авто-смена меняет именно погодные условия (ясно/пасмурно/дождь/гроза/туман), а время суток течёт само по часам!
	var weather_only: Array[String] = ["SUNNY_DAY", "OVERCAST", "RAIN", "STORM", "DENSE_FOG"]
	var candidates: Array[String] = []
	for wid in weather_only:
		if wid != current_weather_id:
			candidates.append(wid)
	if candidates.is_empty():
		_reset_auto_cycle_timer()
		return
	var chosen := candidates[randi() % candidates.size()]
	current_weather_id = chosen
	_from_state = _cur.duplicate(true)
	_target_state = WEATHER_PRESETS[chosen].duplicate(true)
	_transition_duration = TRANSITION_DURATION
	_transition_elapsed = 0.0
	_reset_auto_cycle_timer()
	weather_changed.emit(current_weather_id, get_weather_name(), get_weather_icon())


func _update_lightning(delta: float) -> void:
	var rate := float(_cur.get("lightning_rate", 0.0))
	if _lightning_flash > 0.0:
		_lightning_flash = maxf(0.0, _lightning_flash - delta * 3.8)

	if _lightning_second_flash_pending:
		_lightning_second_flash_delay -= delta
		if _lightning_second_flash_delay <= 0.0:
			_lightning_second_flash_pending = false
			_lightning_flash = maxf(_lightning_flash, 0.78)

	if rate < 0.25 or _is_ui_modal_open():
		return

	_lightning_cooldown -= delta
	if _lightning_cooldown <= 0.0:
		_trigger_lightning_strike()
		_lightning_cooldown = randf_range(6.5, 15.5)


func _trigger_lightning_strike() -> void:
	_lightning_flash = 1.0
	if randf() < 0.65:
		_lightning_second_flash_pending = true
		_lightning_second_flash_delay = randf_range(0.10, 0.22)

	var thunder_delay := randf_range(0.6, 1.6)
	get_tree().create_timer(thunder_delay, false).timeout.connect(_play_thunder_clap)


func _play_thunder_clap() -> void:
	if not is_instance_valid(_world) or not is_instance_valid(_thunder_player):
		return
	if float(_cur.get("lightning_rate", 0.0)) < 0.15:
		return
	if _thunder_stream == null:
		_thunder_stream = _load_audio_wav(THUNDER_AUDIO_PATH, false)
	if _thunder_stream == null:
		return
	_thunder_player.stream = _thunder_stream
	_thunder_player.pitch_scale = randf_range(0.86, 1.12)
	_thunder_player.volume_db = randf_range(-3.5, -0.5)
	_thunder_player.play()


func _apply_state_to_world() -> void:
	var flash := _lightning_flash
	var cyc := _compute_day_cycle_factors()
	# Степень пасмурности/непогоды, накладываемая поверх реального времени суток
	var weather_overcast := clampf(current_rain * 0.72 + float(_cur.get("haze_strength", 0.35)) * 0.38, 0.0, 0.85)
	var sun_dim := lerpf(1.0, 0.28, weather_overcast)

	# 1. Солнце / Луна (строго по реальным 24-часовым часам time_of_day_hours!)
	var sun_dir := Vector3(0.35, 0.32, -0.88).normalized()
	if is_instance_valid(_sun_light):
		var rot_x := float(cyc["sun_rot_x"])
		var rot_y := float(cyc["sun_rot_y"])
		_sun_light.rotation_degrees = Vector3(rot_x, rot_y, 0.0)
		var base_sun_color := (cyc["sun_col"] as Color).lerp(_cur.get("sun_color", Color.WHITE) as Color, weather_overcast * 0.55)
		_sun_light.light_color = base_sun_color.lerp(Color(0.86, 0.93, 1.0), flash * 0.85)
		_sun_light.light_energy = float(cyc["sun_energy"]) * sun_dim + flash * 2.2
		sun_dir = _sun_light.global_transform.basis.z.normalized()

	# 2. Environment (туман, ambient, объёмный туман)
	var sky_top_final := (cyc["sky_top"] as Color).lerp(_cur.get("sky_top_color", Color(0.25, 0.3, 0.38)) as Color, weather_overcast * 0.65)
	var sky_hor_final := (cyc["sky_hor"] as Color).lerp(_cur.get("sky_horizon_color", Color(0.5, 0.55, 0.6)) as Color, weather_overcast * 0.65)
	var fog_col_final := (cyc["fog_col"] as Color).lerp(_cur.get("fog_color", Color(0.6, 0.65, 0.7)) as Color, weather_overcast * 0.60)
	var cloud_lit_final := (cyc["cloud_lit"] as Color).lerp(_cur.get("cloud_color_lit", Color.WHITE) as Color, weather_overcast * 0.60)
	var cloud_sh_final := (cyc["cloud_sh"] as Color).lerp(_cur.get("cloud_color_shadow", Color(0.35, 0.4, 0.45)) as Color, weather_overcast * 0.60)
	var stars_final := float(cyc["stars"]) * (1.0 - clampf(weather_overcast * 1.15, 0.0, 1.0))

	if is_instance_valid(_env):
		_env.ambient_light_energy = float(cyc["amb_energy"]) * lerpf(1.0, 0.72, weather_overcast) + flash * 0.55
		_env.fog_light_color = fog_col_final.lerp(Color(0.82, 0.90, 1.0), flash * 0.45)
		var base_fog := float(_cur.get("fog_density", 0.0014))
		_env.fog_density = base_fog * 1.45 if graphics_quality == "LOW" else base_fog
		_env.fog_aerial_perspective = float(_cur.get("fog_aerial", 0.4))
		_env.volumetric_fog_density = float(_cur.get("vol_fog_density", 0.0045))
		_env.volumetric_fog_albedo = fog_col_final.lightened(0.12)
		_env.volumetric_fog_emission = _cur.get("vol_fog_emission", Color(0.05, 0.05, 0.05)) as Color

	# 3. Небо (volumetric_sky.gdshader или fallback ProceduralSkyMaterial)
	if is_instance_valid(_sky_shader_mat):
		_sky_shader_mat.set_shader_parameter("sky_top_color", sky_top_final)
		_sky_shader_mat.set_shader_parameter("sky_horizon_color", sky_hor_final)
		_sky_shader_mat.set_shader_parameter("ground_bottom_color", (cyc["sky_top"] as Color).darkened(0.65))
		_sky_shader_mat.set_shader_parameter("ground_horizon_color", fog_col_final.darkened(0.12))
		_sky_shader_mat.set_shader_parameter("sun_color", cyc["sun_col"])
		_sky_shader_mat.set_shader_parameter("sun_dir", sun_dir)
		_sky_shader_mat.set_shader_parameter("cloud_coverage", float(_cur.get("cloud_coverage", 0.46)))
		_sky_shader_mat.set_shader_parameter("cloud_density", float(_cur.get("cloud_density", 0.95)))
		_sky_shader_mat.set_shader_parameter("cloud_bright_color", cloud_lit_final)
		_sky_shader_mat.set_shader_parameter("cloud_shadow_color", cloud_sh_final)
		_sky_shader_mat.set_shader_parameter("cloud_speed", clampf(float(_cur.get("cloud_speed", 4.0)) * 0.085, 0.1, 2.5))
		_sky_shader_mat.set_shader_parameter("star_intensity", stars_final)
		_sky_shader_mat.set_shader_parameter("haze_strength", float(_cur.get("haze_strength", 0.4)))
		_sky_shader_mat.set_shader_parameter("lightning_flash", flash)
	elif is_instance_valid(_sky_procedural_mat):
		_sky_procedural_mat.sky_top_color = sky_top_final
		_sky_procedural_mat.sky_horizon_color = sky_hor_final
		_sky_procedural_mat.ground_bottom_color = sky_top_final.darkened(0.65)
		_sky_procedural_mat.ground_horizon_color = fog_col_final.darkened(0.12)

	# 4. Материал 3D-облаков (cloud_volume_3d.gdshader)
	if is_instance_valid(_cloud_shader_mat):
		_cloud_shader_mat.set_shader_parameter("bright_color", cloud_lit_final)
		_cloud_shader_mat.set_shader_parameter("shadow_color", cloud_sh_final)
		_cloud_shader_mat.set_shader_parameter("sun_dir", sun_dir)
		_cloud_shader_mat.set_shader_parameter("cloud_opacity", float(_cur.get("cloud_opacity", 0.88)))
		_cloud_shader_mat.set_shader_parameter("lightning_flash", flash)
	elif is_instance_valid(_cloud_fallback_mat):
		var c_flash := cloud_lit_final.lerp(Color(0.92, 0.96, 1.0), flash * 0.75)
		c_flash.a = clampf(float(_cur.get("cloud_opacity", 0.85)) * 0.78, 0.2, 0.95)
		_cloud_fallback_mat.albedo_color = c_flash

	# 5. Материал дождя (rain_streak.gdshader)
	if is_instance_valid(_rain_shader_mat):
		_rain_shader_mat.set_shader_parameter("streak_opacity", clampf(current_rain * 0.52, 0.0, 0.65))
		_rain_shader_mat.set_shader_parameter("streak_color", Color(0.74, 0.83, 0.95).lerp(Color(0.95, 0.98, 1.0), flash * 0.6))
	elif is_instance_valid(_rain_fallback_mat):
		var rc := Color(0.76, 0.84, 0.94, clampf(current_rain * 0.42, 0.0, 0.48))
		_rain_fallback_mat.albedo_color = rc


func _update_cloud_canopy(delta: float) -> void:
	if not is_instance_valid(_cloud_canopy) or not _cloud_canopy.visible:
		return
	if not is_instance_valid(_cloud_mm_inst) or _cloud_mm_inst.multimesh == null or _cloud_total_lobes <= 0:
		return

	var mm := _cloud_mm_inst.multimesh
	_cloud_time += delta
	_cloud_pending_dt += delta

	# 1. Забираем готовый буфер с фонового потока без блокировки главного потока
	if _cloud_task_id != -1:
		if not WorkerThreadPool.is_task_completed(_cloud_task_id):
			return
		WorkerThreadPool.wait_for_task_completion(_cloud_task_id)
		_cloud_task_id = -1

	_cloud_mutex.lock()
	if _cloud_buf_ready and _cloud_ready_buf.size() == _cloud_total_lobes * 16:
		mm.set_buffer(_cloud_ready_buf)
		_cloud_buf_ready = false
	_cloud_mutex.unlock()

	# 2. Обновляем позиции 26 кластеров и отдаём расчёт всех матриц/буфера в WorkerThreadPool
	var step_dt := _cloud_pending_dt
	_cloud_pending_dt = 0.0
	var speed := float(_cur.get("cloud_speed", 4.2))
	var coverage := clampf(float(_cur.get("cloud_coverage", 0.46)), 0.15, 1.0)
	var wind_dir := Vector3(0.88, 0.0, 0.47).normalized()
	for ci in range(_cloud_cluster_pos.size()):
		var pos := _cloud_cluster_pos[ci] + wind_dir * (speed * _cloud_cluster_speed_mul[ci] * step_dt)
		if pos.x > CLOUD_WRAP_HALF:
			pos.x -= CLOUD_WRAP_HALF * 2.0
		elif pos.x < -CLOUD_WRAP_HALF:
			pos.x += CLOUD_WRAP_HALF * 2.0
		if pos.z > CLOUD_WRAP_HALF:
			pos.z -= CLOUD_WRAP_HALF * 2.0
		elif pos.z < -CLOUD_WRAP_HALF:
			pos.z += CLOUD_WRAP_HALF * 2.0
		_cloud_cluster_pos[ci] = pos

	var snap: Dictionary = {
		"cluster_pos": _cloud_cluster_pos.duplicate(),
		"cloud_time": _cloud_time,
		"coverage": coverage,
	}
	_cloud_task_id = WorkerThreadPool.add_task(_build_cloud_buffer_worker.bind(snap), false, "WeatherCloudMultiMesh")


func _compute_cloud_buffer(cluster_pos: PackedVector3Array, cloud_time: float, coverage: float) -> PackedFloat32Array:
	var native := _ensure_native()
	if native != null:
		return native.call(
			"pack_cloud_buffer",
			cluster_pos,
			_cloud_cluster_threshold,
			_cloud_cluster_bob_phase,
			_cloud_lobe_cluster_idx,
			_cloud_lobe_offsets,
			_cloud_lobe_scales,
			_cloud_lobe_rot_y,
			_cloud_lobe_phase_norm,
			cloud_time,
			coverage
		) as PackedFloat32Array

	var n_clusters := cluster_pos.size()
	var vis_scales := PackedFloat32Array()
	var bobs := PackedFloat32Array()
	vis_scales.resize(n_clusters)
	bobs.resize(n_clusters)
	for ci in range(n_clusters):
		var thresh := _cloud_cluster_threshold[ci]
		vis_scales[ci] = clampf((coverage - thresh * 0.55) / 0.45, 0.35, 1.25)
		bobs[ci] = sin(cloud_time * 0.22 + _cloud_cluster_bob_phase[ci]) * 1.4

	var total := _cloud_lobe_cluster_idx.size()
	var out_buf := PackedFloat32Array()
	out_buf.resize(total * 16)
	for i in range(total):
		var ci := _cloud_lobe_cluster_idx[i]
		var vis_scale := vis_scales[ci]
		var pos := cluster_pos[ci]
		var lobe_offset := _cloud_lobe_offsets[i] * vis_scale
		var lobe_scale := _cloud_lobe_scales[i] * vis_scale
		var b := Basis(Vector3.UP, _cloud_lobe_rot_y[i]).scaled(lobe_scale)
		var ox := pos.x + lobe_offset.x
		var oy := pos.y + lobe_offset.y + bobs[ci]
		var oz := pos.z + lobe_offset.z
		var base := i * 16
		# Row 0 (Transform3D basis row X + origin.x)
		out_buf[base + 0] = b.x.x
		out_buf[base + 1] = b.y.x
		out_buf[base + 2] = b.z.x
		out_buf[base + 3] = ox
		# Row 1 (Transform3D basis row Y + origin.y)
		out_buf[base + 4] = b.x.y
		out_buf[base + 5] = b.y.y
		out_buf[base + 6] = b.z.y
		out_buf[base + 7] = oy
		# Row 2 (Transform3D basis row Z + origin.z)
		out_buf[base + 8] = b.x.z
		out_buf[base + 9] = b.y.z
		out_buf[base + 10] = b.z.z
		out_buf[base + 11] = oz
		# Custom data (RGBA float)
		out_buf[base + 12] = _cloud_lobe_phase_norm[i]
		out_buf[base + 13] = vis_scale
		out_buf[base + 14] = 0.0
		out_buf[base + 15] = 1.0
	return out_buf


func _build_cloud_buffer_worker(snap: Dictionary) -> void:
	var cluster_pos: PackedVector3Array = snap.get("cluster_pos", PackedVector3Array())
	var cloud_time: float = float(snap.get("cloud_time", 0.0))
	var coverage: float = float(snap.get("coverage", 0.46))
	var buf := _compute_cloud_buffer(cluster_pos, cloud_time, coverage)
	_cloud_mutex.lock()
	_cloud_ready_buf = buf
	_cloud_buf_ready = true
	cloud_mt_jobs += 1
	last_cloud_worker_thread_id = OS.get_thread_caller_id()
	_cloud_mutex.unlock()


func run_sync_cloud_pass_for_test() -> bool:
	if _cloud_total_lobes <= 0 or _cloud_cluster_pos.is_empty():
		return false
	_wait_cloud_worker()
	var coverage := clampf(float(_cur.get("cloud_coverage", 0.46)), 0.15, 1.0)
	var snap: Dictionary = {
		"cluster_pos": _cloud_cluster_pos.duplicate(),
		"cloud_time": _cloud_time + 0.016,
		"coverage": coverage,
	}
	var tid := WorkerThreadPool.add_task(_build_cloud_buffer_worker.bind(snap), false, "WeatherCloudTest")
	WorkerThreadPool.wait_for_task_completion(tid)
	if is_instance_valid(_cloud_mm_inst) and _cloud_mm_inst.multimesh != null:
		_cloud_mutex.lock()
		if _cloud_buf_ready and _cloud_ready_buf.size() == _cloud_total_lobes * 16:
			_cloud_mm_inst.multimesh.set_buffer(_cloud_ready_buf)
			_cloud_buf_ready = false
		_cloud_mutex.unlock()
	return true


func _update_rain_follow(delta: float) -> void:
	if not is_instance_valid(_rain_root) or not is_instance_valid(_rain_particles):
		return

	var rain_active := current_rain > 0.05
	if _rain_particles.emitting != rain_active:
		_rain_particles.emitting = rain_active
	if is_instance_valid(_splash_particles):
		var splash_active := rain_active and graphics_quality != "LOW"
		if _splash_particles.emitting != splash_active:
			_splash_particles.emitting = splash_active

	if not rain_active:
		return

	var ratio := clampf(current_rain, 0.08, 1.0)
	_rain_particles.amount_ratio = ratio
	if is_instance_valid(_splash_particles):
		_splash_particles.amount_ratio = ratio

	# Наклон дождя по ветру
	if _rain_process_mat != null:
		var wind := float(_cur.get("wind_strength", 0.5))
		var slant_x := 0.12 + wind * 0.24
		var slant_z := 0.06 + wind * 0.14
		_rain_process_mat.direction = Vector3(slant_x, -1.0, slant_z).normalized()
		_rain_process_mat.gravity = Vector3(slant_x * 14.0, -14.0, slant_z * 14.0)

	# Слежение за активной камерой игрока (нулевая стоимость для всего мира)
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_instance_valid(cam):
		return

	var forward := -cam.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() > 0.001:
		forward = forward.normalized()
	var center := cam.global_position + forward * 6.0
	_rain_root.global_position = Vector3(center.x, cam.global_position.y, center.z)

	# Подгоняем высоту брызг под уровень земли под игроком (раз в 0.25с)
	_ground_ray_timer -= delta
	if _ground_ray_timer <= 0.0:
		_ground_ray_timer = 0.25
		_ground_height_cache = _sample_ground_y(center)

	if is_instance_valid(_splash_particles):
		_splash_particles.global_position = Vector3(center.x, _ground_height_cache + 0.12, center.z)


func _sample_ground_y(pos: Vector3) -> float:
	var gm := _get_game_manager()
	var pnode: Variant = gm.get("player_node") if gm != null else null
	if pnode is Node3D and is_instance_valid(pnode):
		var py := (pnode as Node3D).global_position.y
		var w3d := _world.get_world_3d()
		if w3d != null and w3d.direct_space_state != null:
			var query := PhysicsRayQueryParameters3D.create(
				Vector3(pos.x, py + 12.0, pos.z),
				Vector3(pos.x, py - 24.0, pos.z),
				1
			)
			var hit := w3d.direct_space_state.intersect_ray(query)
			if not hit.is_empty():
				return (hit["position"] as Vector3).y
		return py
	return 0.0


func _update_rain_audio(delta: float) -> void:
	if not is_instance_valid(_rain_player):
		return

	var target_active := current_rain > 0.04 and not _is_ui_modal_open()
	if target_active:
		if _rain_stream == null:
			_rain_stream = _load_audio_wav(RAIN_AUDIO_PATH, true)
		if _rain_stream != null and not _rain_player.playing:
			_rain_player.stream = _rain_stream
			_rain_player.play()
		# От мягкого дождя (-17 dB) до сильного ливня/грозы (-7.5 dB)
		var target_db := lerpf(-22.0, -7.5, clampf(current_rain, 0.0, 1.0))
		_rain_player.volume_db = lerpf(_rain_player.volume_db, target_db, clampf(delta * 2.5, 0.0, 1.0))
	else:
		if _rain_player.playing:
			_rain_player.volume_db = lerpf(_rain_player.volume_db, -55.0, clampf(delta * 3.5, 0.0, 1.0))
			if _rain_player.volume_db <= -48.0:
				_rain_player.stop()
