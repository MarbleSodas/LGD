extends PanelContainer

## Read-only quest requirement row displaying live progress from the player's
## inventory or placed buildings.

@onready var icon_rect: TextureRect = %ItemIcon
@onready var name_label: Label = %NameLabel
@onready var progress_label: Label = %ProgressLabel

var item_id: String = ""
var _current: int = 0
var _required: int = 0


func setup(item: InventoryItem, current_count: int, required: int) -> void:
	item_id = item.id if item else ""
	_current = current_count
	_required = required

	if item:
		name_label.text = item.display_name if item.display_name != "" else item.id
		icon_rect.texture = item.icon
		icon_rect.visible = item.icon != null
	else:
		name_label.text = item_id
		icon_rect.texture = null
		icon_rect.visible = false

	progress_label.text = "%d / %d" % [mini(_current, _required), _required]
	if _current >= _required and _required > 0:
		progress_label.add_theme_color_override("font_color", Color(0.321569, 0.478431, 0.337255, 1.0)) # Palette meadow[4] #527A56
	else:
		progress_label.add_theme_color_override("font_color", Color(0.4, 0.317647, 0.27451, 1.0)) # Palette ink[1] #665146


func setup_building(buildable: BuildableItem, built_count: int, required: int) -> void:
	item_id = buildable.id if buildable else ""
	_current = built_count
	_required = required

	if buildable:
		var label_name: String = buildable.display_name if buildable.display_name != "" else buildable.id
		name_label.text = "Build %s" % label_name
		icon_rect.texture = buildable.icon
		icon_rect.visible = buildable.icon != null
	else:
		name_label.text = "Build %s" % item_id
		icon_rect.texture = null
		icon_rect.visible = false

	progress_label.text = "%d / %d" % [mini(built_count, required), required]
	if built_count >= required and required > 0:
		progress_label.add_theme_color_override("font_color", Color(0.321569, 0.478431, 0.337255, 1.0))
	else:
		progress_label.add_theme_color_override("font_color", Color(0.4, 0.317647, 0.27451, 1.0))
