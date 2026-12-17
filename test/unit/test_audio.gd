extends GutTest

## Tests for the audio bus layout, AudioManager helpers, and UI theme sounds.

const THEME_PATH := "res://themes/sproutlands_ui_theme.tres"
const CLICK_PATH := "res://assets/audio/ui/ui_click.wav"


func after_each() -> void:
	for bus_name in AudioManager.BUS_NAMES:
		var index := AudioServer.get_bus_index(bus_name)
		if index >= 0:
			AudioServer.set_bus_mute(index, false)
			AudioServer.set_bus_volume_db(index, 0.0)
	if AudioManager:
		AudioManager.stop_music()
		AudioManager.stop_ambience()


func test_bus_layout_has_expected_buses() -> void:
	for bus_name in AudioManager.BUS_NAMES:
		assert_gte(AudioServer.get_bus_index(bus_name), 0, "Missing audio bus %s" % bus_name)
	for bus_name in [AudioManager.BUS_MUSIC, AudioManager.BUS_AMBIENCE, AudioManager.BUS_SFX, AudioManager.BUS_UI]:
		var index := AudioServer.get_bus_index(bus_name)
		assert_eq(AudioServer.get_bus_send(index), "Master", "%s should send to Master" % bus_name)


func test_gui_theme_bus_project_setting() -> void:
	var value: String = str(ProjectSettings.get_setting("audio/buses/gui_theme_bus"))
	assert_eq(value, "UI")


func test_theme_defines_button_sound_hooks() -> void:
	var theme := load(THEME_PATH) as Theme
	assert_not_null(theme)
	for sound_name in ["pressed_sound", "hover_sound", "focus_sound", "pressed_disabled_sound"]:
		assert_true(theme.has_sound(sound_name, "Button"), "Theme missing Button/%s" % sound_name)
		assert_not_null(theme.get_sound(sound_name, "Button"))


func test_set_and_get_bus_volume() -> void:
	watch_signals(AudioManager)
	AudioManager.set_bus_volume_linear("SFX", 0.5)
	assert_almost_eq(AudioManager.get_bus_volume_linear("SFX"), 0.5, 0.001)
	assert_signal_emitted(AudioManager, "bus_volume_changed")
	AudioManager.set_bus_volume_linear("SFX", 0.0)
	assert_true(AudioManager.is_bus_muted("SFX"))
	assert_eq(AudioManager.get_bus_volume_linear("SFX"), 0.0)
	AudioManager.set_bus_muted("SFX", false)
	assert_false(AudioManager.is_bus_muted("SFX"))


func test_play_sfx_routes_to_buses() -> void:
	var click := load(CLICK_PATH) as AudioStream
	assert_not_null(click)
	assert_null(AudioManager.play_sfx(null))
	var sfx_player := AudioManager.play_sfx(click, -3.0, 1.2)
	assert_not_null(sfx_player)
	assert_eq(sfx_player.bus, "SFX")
	assert_almost_eq(sfx_player.volume_db, -3.0, 0.001)
	assert_almost_eq(sfx_player.pitch_scale, 1.2, 0.001)
	var ui_player := AudioManager.play_ui(click)
	assert_not_null(ui_player)
	assert_eq(ui_player.bus, "UI")


func test_music_and_ambience_playback_controls() -> void:
	var click := load(CLICK_PATH) as AudioStream
	assert_false(AudioManager.is_music_playing())
	AudioManager.play_music(click)
	assert_true(AudioManager.is_music_playing())
	AudioManager.stop_music()
	assert_false(AudioManager.is_music_playing())
	AudioManager.play_music(null)
	assert_false(AudioManager.is_music_playing())
	assert_false(AudioManager.is_ambience_playing())
	AudioManager.play_ambience(click)
	assert_true(AudioManager.is_ambience_playing())
	AudioManager.stop_ambience()
	assert_false(AudioManager.is_ambience_playing())
