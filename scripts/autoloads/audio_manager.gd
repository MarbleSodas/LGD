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

const SFX_POOL_SIZE: int = 8

var _music_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _next_sfx_index: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_player = _create_player("MusicPlayer", BUS_MUSIC)
	_ambience_player = _create_player("AmbiencePlayer", BUS_AMBIENCE)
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


## Stop the ambience loop.
func stop_ambience() -> void:
	_stop_loop(_ambience_player)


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
	if not restart and player.stream == stream and player.playing:
		player.volume_db = volume_db
		return
	player.stream = stream
	player.volume_db = volume_db
	player.play()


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
