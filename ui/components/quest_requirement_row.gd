extends PanelContainer

## Read-only quest requirement row. Displays progress and emits an explicit
## deposit request; it never binds to or manipulates player inventory slots.

signal deposit_requested(item_id: String, amount: int)

@onready var icon_rect: TextureRect = %ItemIcon
@onready var name_label: Label = %NameLabel
@onready var progress_label: Label = %ProgressLabel
@onready var deposit_button: Button = %DepositButton

var item_id: String = ""
var _deposited: int = 0
var _required: int = 0
var _available: int = 0


func _ready() -> void:
	deposit_button.pressed.connect(_on_deposit_pressed)


func setup(item: InventoryItem, deposited: int, required: int, available: int) -> void:
	item_id = item.id if item else ""
	_deposited = deposited
	_required = required
	_available = available

	if item:
		name_label.text = item.display_name if item.display_name != "" else item.id
		icon_rect.texture = item.icon
		icon_rect.visible = item.icon != null
	else:
		name_label.text = item_id
		icon_rect.texture = null
		icon_rect.visible = false

	progress_label.text = "%d / %d" % [_deposited, _required]
	if _deposited >= _required and _required > 0:
		progress_label.add_theme_color_override("font_color", Color(0.321569, 0.478431, 0.337255, 1.0)) # Palette meadow[4] #527A56
	else:
		progress_label.add_theme_color_override("font_color", Color(0.4, 0.317647, 0.27451, 1.0)) # Palette ink[1] #665146

	var remaining: int = maxi(0, _required - _deposited)
	var deposit_amount: int = mini(_available, remaining)
	deposit_button.disabled = deposit_amount <= 0
	if deposit_amount > 0:
		deposit_button.text = "Deposit (%d)" % deposit_amount
	else:
		deposit_button.text = "Deposit"


func _on_deposit_pressed() -> void:
	var remaining: int = maxi(0, _required - _deposited)
	var amount: int = mini(_available, remaining)
	if amount > 0:
		deposit_requested.emit(item_id, amount)
