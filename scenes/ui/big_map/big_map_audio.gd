extends Node
## Атмосферное аудио меню [M]: небесный ветер + спокойная музыка на шине MenuAudio.

const MENU_MUSIC_PATH := "res://assets/audio/music/map_menu_music.ogg"
const SKY_WIND_PATH := "res://assets/audio/sfx/sky_wind_loop.ogg"

var _music_player: AudioStreamPlayer = null
var _sky_player: AudioStreamPlayer = null
var _resume_sec: float = 0.0
var _fade_tween: Tween = null


func _exit_tree() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()


func setup() -> void:
	GameManager.ensure_audio_buses()
	_sky_player = AudioStreamPlayer.new()
	_sky_player.name = "MenuSkyWindPlayer"
	_sky_player.bus = "MenuAudio"
	_sky_player.volume_db = -50.0
	_sky_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_sky_player)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MenuRelaxMusicPlayer"
	_music_player.bus = "MenuAudio"
	_music_player.volume_db = -50.0
	_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music_player)


func _load_loop_ogg(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var s := ResourceLoader.load(path) as AudioStream
	if s is AudioStreamOggVorbis:
		var dup := (s as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		dup.loop = true
		return dup
	return s


func fade_ambience(entering: bool, is_still_open_check: Callable) -> void:
	if not is_instance_valid(_sky_player) or not is_instance_valid(_music_player):
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if entering:
		if _sky_player.stream == null: _sky_player.stream = _load_loop_ogg(SKY_WIND_PATH)
		if _music_player.stream == null: _music_player.stream = _load_loop_ogg(MENU_MUSIC_PATH)
		if _sky_player.stream != null and not _sky_player.playing:
			_sky_player.volume_db = -46.0
			_sky_player.play()
		if _music_player.stream != null and not _music_player.playing:
			_music_player.volume_db = -48.0
			var dur := _music_player.stream.get_length()
			_music_player.play(fmod(_resume_sec, maxf(1.0, dur)) if dur > 2.0 else 0.0)
		_fade_tween = create_tween().set_parallel(true)
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.tween_property(_sky_player, "volume_db", -14.5, 0.90).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_fade_tween.tween_property(_music_player, "volume_db", -7.5, 1.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_fade_tween = create_tween().set_parallel(true)
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.tween_property(_sky_player, "volume_db", -52.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_fade_tween.tween_property(_music_player, "volume_db", -52.0, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_fade_tween.chain().tween_callback(func() -> void:
			if not bool(is_still_open_check.call()):
				if is_instance_valid(_music_player) and _music_player.playing:
					_resume_sec = _music_player.get_playback_position()
					_music_player.stop()
				if is_instance_valid(_sky_player) and _sky_player.playing:
					_sky_player.stop()
		)
