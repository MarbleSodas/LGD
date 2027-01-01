extends Node

## Central audio service for music, ambience, sound effects, and UI sounds.
##
## Buses are defined in [code]res://default_bus_layout.tres[/code]:
## Master -> Music / Ambience / SFX / UI.
## UI theme sounds are routed to the UI bus via the project setting
## [code]audio/buses/gui_theme_bus[/code].

signal bus_volume_changed(bus_name: StringName, volume_db: float)

const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_AMBIENCE: StringName = &"Ambience"
const BUS_SFX: StringName = &"SFX"
const BUS_UI: StringName = &"UI"
const BUS_NAMES: Array[StringName] = [BUS_MASTER, BUS_MUSIC, BUS_AMBIENCE, BUS_SFX, BUS_UI]

const SFX_POOL_SIZE: int = 12
const DEFAULT_PITCH_VARIANCE: float = 0.05

const SOUND_PATHS: Dictionary = {
	&"ui_click": "res://assets/audio/ui/ui_click.wav",
	&"ui_hover": "res://assets/audio/ui/ui_hover.wav",
	&"ui_disabled": "res://assets/audio/ui/ui_disabled.wav",
	&"ui_panel_open": "res://assets/audio/ui/ui_panel_open.wav",
	&"ui_panel_close": "res://assets/audio/ui/ui_panel_close.wav",
	&"ui_page_turn": "res://assets/audio/ui/ui_page_turn.wav",
	&"harvest_pop": "res://assets/audio/sfx/harvest_pop.wav",
	&"plant_rustle": "res://assets/audio/sfx/plant_rustle.wav",
	&"build_thud": "res://assets/audio/sfx/build_thud.wav",
	&"delete_refund": "res://assets/audio/sfx/delete_refund.wav",
	&"footstep_grass": "res://assets/audio/sfx/footstep_grass.wav",
	&"footstep_wood": "res://assets/audio/sfx/footstep_wood.wav",
	&"dialogue_blip": "res://assets/audio/sfx/dialogue_blip.wav",
	&"quest_complete": "res://assets/audio/sfx/quest_complete.wav",
	&"mouse_deposit": "res://assets/audio/sfx/mouse_deposit.wav",
	&"meadow_breeze": "res://assets/audio/ambience/meadow_breeze.wav",
	&"stream_water": "res://assets/audio/ambience/stream_water.wav",
	&"title_theme": "res://assets/audio/music/title_theme.wav",
	&"meadow_day": "res://assets/audio/music/meadow_day.wav",
	&"cottage_cozy": "res://assets/audio/music/cottage_cozy.wav",
}

var _music_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
var _secondary_ambience_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _next_sfx_index: int = 0
var _sound_cache: Dictionary = {}
var _last_played_msec: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_player = _create_player("MusicPlayer", BUS_MUSIC)
	_ambience_player = _create_player("AmbiencePlayer", BUS_AMBIENCE)
	_secondary_ambience_player = _create_player("SecondaryAmbiencePlayer", BUS_AMBIENCE)
	for i in range(SFX_POOL_SIZE):
		var player := _create_player("SfxPlayer%d" % i, BUS_SFX)
		_sfx_pool.append(player)


func _create_player(node_name: String, bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = _resolve_bus(bus)
	add_child(player)
	return player


# ------------------------------------------------------------------------------
# One-shot playback
# ------------------------------------------------------------------------------

## Play a one-shot sound effect from the pooled SFX players.
func play_sfx(
	stream: AudioStream,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0,
	bus: StringName = BUS_SFX
) -> AudioStreamPlayer:
	if stream == null:
		return null
	var player := _get_sfx_player()
	player.stream = stream
	player.bus = _resolve_bus(bus)
	player.volume_db = volume_db
	player.pitch_scale = maxf(pitch_scale, 0.01)
	player.play()
	return player


## Play a one-shot UI sound on the UI bus.
func play_ui(stream: AudioStream, volume_db: float = 0.0, pitch_scale: float = 1.0) -> AudioStreamPlayer:
	return play_sfx(stream, volume_db, pitch_scale, BUS_UI)


## Resolve and cache a registered sound by logical ID.
func get_sound(sound_id: StringName) -> AudioStream:
	if _sound_cache.has(sound_id):
		return _sound_cache[sound_id] as AudioStream
	var path: String = str(SOUND_PATHS.get(sound_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var stream: AudioStream = load(path) as AudioStream
	if stream != null:
		_sound_cache[sound_id] = stream
	return stream


## Play a registered SFX with optional pitch variance (default +/- 0.05) and cooldown.
func play_named_sfx(
	sound_id: StringName,
	volume_db: float = 0.0,
	pitch_variance: float = DEFAULT_PITCH_VARIANCE,
	min_interval_sec: float = 0.0,
	bus: StringName = BUS_SFX
) -> AudioStreamPlayer:
	if min_interval_sec > 0.0:
		var now_msec: int = Time.get_ticks_msec()
		var prev_msec: int = int(_last_played_msec.get(sound_id, -1000000))
		if float(now_msec - prev_msec) < min_interval_sec * 1000.0:
			return null
		_last_played_msec[sound_id] = now_msec

	var stream: AudioStream = get_sound(sound_id)
	if stream == null:
		return null

	var pitch: float = 1.0
	if pitch_variance > 0.0:
		pitch = randf_range(1.0 - pitch_variance, 1.0 + pitch_variance)
	return play_sfx(stream, volume_db, pitch, bus)


## Play a registered UI sound on the UI bus with subtle pitch variance.
func play_named_ui(
	sound_id: StringName,
	volume_db: float = -2.0,
	pitch_variance: float = 0.03,
	min_interval_sec: float = 0.0
) -> AudioStreamPlayer:
	return play_named_sfx(sound_id, volume_db, pitch_variance, min_interval_sec, BUS_UI)


## Play a registered music loop on the Music bus.
func play_named_music(sound_id: StringName, volume_db: float = -10.0, restart: bool = false) -> void:
	var stream: AudioStream = get_sound(sound_id)
	if stream == null:
		return
	play_music(stream, volume_db, restart)


## Play a registered ambience loop on the Ambience bus.
func play_named_ambience(sound_id: StringName, volume_db: float = -12.0, restart: bool = false) -> void:
	var stream: AudioStream = get_sound(sound_id)
	if stream == null:
		return
	play_ambience(stream, volume_db, restart)


## Blend a secondary ambience layer (e.g. stream proximity) by a 0..1 linear level.
func set_secondary_ambience(sound_id: StringName, linear_level: float, max_volume_db: float = -10.0) -> void:
	if _secondary_ambience_player == null:
		return
	var level: float = clampf(linear_level, 0.0, 1.0)
	if level <= 0.01:
		if _secondary_ambience_player.playing:
			_secondary_ambience_player.stop()
		return
	var stream: AudioStream = get_sound(sound_id)
	if stream == null:
		return
	var target_db: float = max_volume_db + linear_to_db(level)
	_play_loop(_secondary_ambience_player, stream, target_db, false)


## Stop the secondary ambience layer.
func stop_secondary_ambience() -> void:
	_stop_loop(_secondary_ambience_player)


func _get_sfx_player() -> AudioStreamPlayer:
	for player in _sfx_pool:
		if not player.playing:
			return player
	if _sfx_pool.is_empty():
		return _create_player("SfxPlayerExtra", BUS_SFX)
	var player := _sfx_pool[_next_sfx_index]
	_next_sfx_index = (_next_sfx_index + 1) % _sfx_pool.size()
	return player


# ------------------------------------------------------------------------------
# Music and ambience
# ------------------------------------------------------------------------------

## Start (or resume) a music loop on the Music bus.
func play_music(stream: AudioStream, volume_db: float = 0.0, restart: bool = true) -> void:
	if stream == null:
		return
	_play_loop(_music_player, stream, volume_db, restart)


## Stop the music loop.
func stop_music() -> void:
	_stop_loop(_music_player)


## Start (or resume) an ambience loop on the Ambience bus.
func play_ambience(stream: AudioStream, volume_db: float = 0.0, restart: bool = true) -> void:
	if stream == null:
		return
	_play_loop(_ambience_player, stream, volume_db, restart)


## Stop the ambience loop (and any secondary proximity ambience).
func stop_ambience() -> void:
	_stop_loop(_ambience_player)
	_stop_loop(_secondary_ambience_player)


func is_music_playing() -> bool:
	return _music_player != null and _music_player.playing


func is_ambience_playing() -> bool:
	return _ambience_player != null and _ambience_player.playing


func _play_loop(
	player: AudioStreamPlayer,
	stream: AudioStream,
	volume_db: float,
	restart: bool
) -> void:
	_ensure_stream_loops(stream)
	if not restart and player.stream == stream and player.playing:
		player.volume_db = volume_db
		return
	player.stream = stream
	player.volume_db = volume_db
	player.play()


func _ensure_stream_loops(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED and not wav.data.is_empty():
			var bytes_per_sample: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var channels: int = 2 if wav.stereo else 1
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = wav.data.size() / (bytes_per_sample * channels)


func _stop_loop(player: AudioStreamPlayer) -> void:
	if player == null:
		return
	player.stop()
	player.stream = null


# ------------------------------------------------------------------------------
# Bus volume helpers
# ------------------------------------------------------------------------------

func get_bus_index(bus: StringName) -> int:
	return AudioServer.get_bus_index(bus)


func set_bus_volume_linear(bus: StringName, linear_volume: float) -> void:
	var index := get_bus_index(bus)
	if index < 0:
		push_warning("AudioManager: Unknown audio bus '%s'." % bus)
		return
	var clamped := clampf(linear_volume, 0.0, 1.0)
	if clamped <= 0.0:
		AudioServer.set_bus_mute(index, true)
	else:
		AudioServer.set_bus_mute(index, false)
		AudioServer.set_bus_volume_db(index, linear_to_db(clamped))
	bus_volume_changed.emit(bus, AudioServer.get_bus_volume_db(index))


func get_bus_volume_linear(bus: StringName) -> float:
	var index := get_bus_index(bus)
	if index < 0 or AudioServer.is_bus_mute(index):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(index))


func set_bus_volume_db(bus: StringName, volume_db: float) -> void:
	var index := get_bus_index(bus)
	if index < 0:
		push_warning("AudioManager: Unknown audio bus '%s'." % bus)
		return
	AudioServer.set_bus_volume_db(index, volume_db)
	bus_volume_changed.emit(bus, volume_db)


func set_bus_muted(bus: StringName, muted: bool) -> void:
	var index := get_bus_index(bus)
	if index < 0:
		push_warning("AudioManager: Unknown audio bus '%s'." % bus)
		return
	AudioServer.set_bus_mute(index, muted)


func is_bus_muted(bus: StringName) -> bool:
	var index := get_bus_index(bus)
	if index < 0:
		return false
	return AudioServer.is_bus_mute(index)


func _resolve_bus(bus: StringName) -> StringName:
	if get_bus_index(bus) >= 0:
		return bus
	return BUS_MASTER
