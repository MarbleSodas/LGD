class_name SpriteFramesFactory
extends RefCounted

## Adds a fixed-cell horizontal sprite strip as a named animation.
static func add_horizontal_strip(
	library: SpriteFrames,
	animation_name: StringName,
	texture: Texture2D,
	frame_size: Vector2i,
	frame_count: int,
	fps: float,
	loop_mode: SpriteFrames.LoopMode = SpriteFrames.LOOP_LINEAR,
	frame_durations: Array[float] = [],
) -> void:
	if library == null or texture == null:
		push_error("SpriteFramesFactory requires a library and texture")
		return
	if frame_count <= 0 or frame_size.x <= 0 or frame_size.y <= 0:
		push_error("SpriteFramesFactory received an invalid frame contract")
		return
	if texture.get_width() < frame_size.x * frame_count or texture.get_height() < frame_size.y:
		push_error(
			"Sprite strip %s does not contain %d frames of %s"
			% [texture.resource_path, frame_count, frame_size]
		)
		return
	if library.has_animation(animation_name):
		library.remove_animation(animation_name)
	library.add_animation(animation_name)
	library.set_animation_speed(animation_name, fps)
	library.set_animation_loop_mode(animation_name, loop_mode)
	for index in range(frame_count):
		var frame := AtlasTexture.new()
		frame.atlas = texture
		frame.region = Rect2(
			index * frame_size.x,
			0,
			frame_size.x,
			frame_size.y,
		)
		var duration := frame_durations[index] if index < frame_durations.size() else 1.0
		library.add_frame(animation_name, frame, duration)


static func create_library() -> SpriteFrames:
	var library := SpriteFrames.new()
	if library.has_animation(&"default"):
		library.remove_animation(&"default")
	return library
