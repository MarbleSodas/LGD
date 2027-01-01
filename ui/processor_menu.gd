extends Control

const SLIDE_DURATION: float = 0.2
const PANEL_WIDTH: float = 230.0
const ROW_NORMAL_BG: Color = Color(0.960784, 0.972549, 0.976471, 0.65) # Palette metal[0] #F5F8F9
const ROW_NORMAL_BORDER: Color = Color(0.580392, 0.658824, 0.701961, 0.9) # Palette metal[3] #94A8B3
const ROW_HOVER_BG: Color = Color(0.862745, 0.901961, 0.917647, 0.95) # Palette metal[1] #DCE6EA
const ROW_HOVER_BORDER: Color = Color(0.431373, 0.501961, 0.54902, 1.0) # Palette metal[4] #6E808C
const ROW_SELECTED_BG: Color = Color(1.0, 0.968627, 0.839216, 0.95) # Palette gold[0] #FFF7D6
const ROW_SELECTED_BORDER: Color = Color(0.898039, 0.682353, 0.396078, 1.0) # Palette gold[3] #E5AE65
const DIMMED_MODULATE: Color = Color(1.0, 1.0, 1.0, 0.4)

@onready var panel: NinePatchRect = $Panel
@onready var close_button: Button = $Panel/MarginContainer/VBoxContainer/Footer/CloseButton
@onready var input_slot_container: Control = $Panel/MarginContainer/VBoxContainer/ProcessingContainer/InputSlotContainer
@onready var output_slot_container: Control = $Panel/MarginContainer/VBoxContainer/ProcessingContainer/OutputSlotContainer
@onready var progress_bar: ProgressBar = $Panel/MarginContainer/VBoxContainer/ProcessingContainer/ProgressBar
@onready var recipe_list: VBoxContainer = $Panel/MarginContainer/VBoxContainer/RecipeListScroll/RecipeList
@onready var processing_container: Control = $Panel/MarginContainer/VBoxContainer/ProcessingContainer

var InventorySlotScene = preload("res://ui/components/inventory_slot.tscn")
var input_inventory: ContainerInventory
var output_inventory: ContainerInventory
var current_building: Node2D = null
var is_open: bool = false
var _tween: Tween
var _game_ui: GameUI
var _inventory_panel: Control = null

# Recipe selection state
var selected_recipe: ProcessorRecipe = null
var _recipe_rows: Dictionary = {}  # ProcessorRecipe -> PanelContainer
var _title_label: Label = null
var _fill_button: Button = null

func _ready() -> void:
	add_to_group("processor_menu")
	_game_ui = get_parent() as GameUI
	_connect_inventory_panel()

	# Initial state: Hidden behind inventory
	var hidden_bounds: Vector2 = _get_hidden_x_bounds()
	panel.offset_left = hidden_bounds.x
	panel.offset_right = hidden_bounds.y
	_sync_vertical_layout()
	visible = false

	close_button.pressed.connect(close)

	_title_label = get_node_or_null("Panel/MarginContainer/VBoxContainer/HeaderPanel/TitleLabel") as Label

	if SkeinManager:
		var recipes_lbl: Node = get_node_or_null("Panel/MarginContainer/VBoxContainer/RecipesLabel")
		if _title_label:
			SkeinManager.bind_text(_title_label, "UI_PROCESSOR_TITLE")
		if recipes_lbl:
			SkeinManager.bind_text(recipes_lbl, "UI_PROCESSOR_RECIPES")
		SkeinManager.bind_text(close_button, "UI_COMMON_CLOSE")

	_ensure_fill_button()

func _exit_tree() -> void:
	if is_instance_valid(_inventory_panel) and _inventory_panel.has_signal("layout_changed"):
		if _inventory_panel.layout_changed.is_connected(_sync_vertical_layout):
			_inventory_panel.layout_changed.disconnect(_sync_vertical_layout)

func _process(_delta: float) -> void:
	if is_open and is_instance_valid(current_building):
		if current_building.has_method("get_processing_progress"):
			progress_bar.value = current_building.get_processing_progress() * 100.0

func open(p_input_inventory: ContainerInventory, p_output_inventory: ContainerInventory, building: Node2D) -> void:
	input_inventory = p_input_inventory
	output_inventory = p_output_inventory
	current_building = building

	# Sync selected recipe from building
	if current_building and "selected_recipe" in current_building:
		selected_recipe = current_building.selected_recipe
	else:
		selected_recipe = null

	_update_header_title()
	_setup_slots()
	_refresh_recipe_list()
	_update_processing_area_state()

	# Ensure Inventory Panel is open first so its vertical offset matches ClockHUD
	var inventory_panel: Node = _get_inventory_panel()
	if inventory_panel and inventory_panel.has_method("open"):
		if not inventory_panel.is_open:
			inventory_panel.open()

	_connect_inventory_panel()
	_sync_vertical_layout()
	var hidden_bounds: Vector2 = _get_hidden_x_bounds()
	if not visible:
		panel.offset_left = hidden_bounds.x
		panel.offset_right = hidden_bounds.y

	visible = true
	is_open = true

	if _game_ui:
		_game_ui.set_modal_presentation(true, SLIDE_DURATION * 0.5)
	else:
		push_warning("ProcessorMenu: GameUI was not found; movement will not lock.")

	# Animate slide out to the left of InventoryPanel
	if _tween: _tween.kill()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT)
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_parallel(true)

	var overlap_offset: float = 4.0
	var target_right: float = hidden_bounds.x + overlap_offset
	var target_left: float = target_right - PANEL_WIDTH

	_tween.tween_property(panel, "offset_left", target_left, SLIDE_DURATION)
	_tween.tween_property(panel, "offset_right", target_right, SLIDE_DURATION)

func close() -> void:
	if not is_open: return

	var building: Node2D = current_building
	is_open = false
	current_building = null

	if is_instance_valid(building) and building.has_method("on_ui_closed"):
		building.on_ui_closed()

	if _game_ui:
		_game_ui.set_modal_presentation(false, SLIDE_DURATION * 0.5)

	# Return held item if any
	if Inventory and Inventory.is_holding_item():
		Inventory.return_held_item()

	# Close Inventory Panel along with the processor menu
	var inventory_panel: Node = _get_inventory_panel()
	if inventory_panel and inventory_panel.has_method("close"):
		inventory_panel.close()

	if _tween: _tween.kill()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_IN)
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_parallel(true)

	var hidden_bounds: Vector2 = _get_hidden_x_bounds()
	_tween.tween_property(panel, "offset_left", hidden_bounds.x, SLIDE_DURATION)
	_tween.tween_property(panel, "offset_right", hidden_bounds.y, SLIDE_DURATION)
	_tween.tween_callback(func(): visible = false)

func _connect_inventory_panel() -> void:
	if is_instance_valid(_inventory_panel):
		return
	var inv: Control = _get_inventory_panel() as Control
	if not inv:
		return
	_inventory_panel = inv
	if _inventory_panel.has_signal("layout_changed") and not _inventory_panel.layout_changed.is_connected(_sync_vertical_layout):
		_inventory_panel.layout_changed.connect(_sync_vertical_layout)

func _get_hidden_x_bounds() -> Vector2:
	var inv: Node = _get_inventory_panel()
	if inv and inv.has_method("get_open_left_offset") and inv.has_method("get_open_right_offset"):
		return Vector2(float(inv.call("get_open_left_offset")), float(inv.call("get_open_right_offset")))
	return Vector2(-PANEL_WIDTH, 0.0)

func _sync_vertical_layout() -> void:
	if not panel:
		return
	var inv: Node = _get_inventory_panel()
	if inv and inv.has_method("get_panel_top_offset") and inv.has_method("get_panel_bottom_offset"):
		panel.offset_top = float(inv.call("get_panel_top_offset"))
		panel.offset_bottom = float(inv.call("get_panel_bottom_offset"))

func _get_inventory_panel() -> Node:
	var inventory_panel: Node = get_tree().get_first_node_in_group("inventory_panel")
	if not inventory_panel and get_parent():
		inventory_panel = get_parent().get_node_or_null("InventoryPanel")
	return inventory_panel

func _setup_slots() -> void:
	# clear existing
	for child in input_slot_container.get_children():
		child.queue_free()
	for child in output_slot_container.get_children():
		child.queue_free()

	if input_inventory:
		var slot = InventorySlotScene.instantiate()
		slot.slot_index = 0
		slot.target_inventory = input_inventory
		input_slot_container.add_child(slot)

	if output_inventory:
		var slot = InventorySlotScene.instantiate()
		slot.slot_index = 0
		slot.target_inventory = output_inventory
		slot.enable_insertion = false
		output_slot_container.add_child(slot)

func _ensure_fill_button() -> void:
	var footer: HBoxContainer = get_node_or_null("Panel/MarginContainer/VBoxContainer/Footer") as HBoxContainer
	if footer == null or _fill_button != null:
		return
	_fill_button = Button.new()
	_fill_button.name = "FillFromStorageButton"
	_fill_button.text = "Fill"
	_fill_button.pressed.connect(_on_fill_pressed)
	footer.add_child(_fill_button)
	footer.move_child(_fill_button, 0)

func _on_fill_pressed() -> void:
	if not is_instance_valid(current_building):
		return
	if current_building.has_method("try_fill_input_from_storage"):
		var filled: bool = bool(current_building.try_fill_input_from_storage())
		if filled:
			_refresh_recipe_list()
			_update_processing_area_state()

func _update_header_title() -> void:
	if _title_label == null:
		return
	var is_fab: bool = is_instance_valid(current_building) and str(current_building.get("station_type")) == "fabricator"
	if is_fab:
		_title_label.text = "Fabricator"
	elif SkeinManager != null:
		_title_label.text = SkeinManager.get_ui_text("UI_PROCESSOR_TITLE", "Processor")
	else:
		_title_label.text = "Processor"

func _get_item_count(item_id: String) -> int:
	if item_id.is_empty():
		return 0
	if ProgressionManager != null and ProgressionManager.is_stuart_available():
		return ProgressionManager.get_combined_item_count(item_id)
	if Inventory != null:
		return Inventory.count_item(item_id)
	return 0

func _is_recipe_unlocked(recipe: ProcessorRecipe) -> bool:
	if is_instance_valid(current_building) and current_building.has_method("is_recipe_unlocked"):
		return bool(current_building.is_recipe_unlocked(recipe))
	if not recipe.required_field_note.is_empty():
		return ProgressionManager != null and ProgressionManager.collected_field_notes.has(recipe.required_field_note)
	return not recipe.is_locked or Registries.is_recipe_unlocked(recipe.resource_path)

func _can_craft_recipe(recipe: ProcessorRecipe) -> bool:
	if recipe == null or recipe.input_item == null:
		return false
	if _get_item_count(recipe.input_item.id) < recipe.input_count:
		return false
	for item_id_variant in recipe.extra_inputs:
		var item_id: String = str(item_id_variant)
		var needed: int = int(recipe.extra_inputs[item_id_variant])
		if needed > 0 and _get_item_count(item_id) < needed:
			return false
	return true

func _refresh_recipe_list() -> void:
	for child in recipe_list.get_children():
		child.queue_free()
	_recipe_rows.clear()

	if not is_instance_valid(current_building) or not "recipes" in current_building:
		return

	# Filter and Sort recipes
	# 1. Available (Player + STUART storage has ingredients) -> Top
	# 2. Unavailable -> Bottom
	# 3. Locked -> Hidden

	var visible_recipes: Array[ProcessorRecipe] = []
	for r in current_building.recipes:
		if _is_recipe_unlocked(r):
			visible_recipes.append(r)

	visible_recipes.sort_custom(func(a: ProcessorRecipe, b: ProcessorRecipe) -> bool:
		var a_avail: bool = _can_craft_recipe(a)
		var b_avail: bool = _can_craft_recipe(b)
		if a_avail and not b_avail:
			return true
		if not a_avail and b_avail:
			return false
		return false
	)

	for recipe in visible_recipes:
		var row_panel: PanelContainer = _create_recipe_row(recipe)
		recipe_list.add_child(row_panel)
		_recipe_rows[recipe] = row_panel

func _create_recipe_row(recipe: ProcessorRecipe) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	row_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	# Create a stylebox matching the metal processor theme
	var style := StyleBoxFlat.new()
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	_apply_recipe_row_style(style, "selected" if recipe == selected_recipe else "normal")
	row_panel.add_theme_stylebox_override("panel", style)

	var row_vbox := VBoxContainer.new()
	row_vbox.add_theme_constant_override("separation", 2)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)

	var avail: bool = _can_craft_recipe(recipe)

	# Input icon
	var input_tex := TextureRect.new()
	if recipe.input_item and recipe.input_item.icon:
		input_tex.texture = recipe.input_item.icon
	input_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	input_tex.custom_minimum_size = Vector2(24, 24)
	input_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	input_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not avail:
		input_tex.modulate = Color(1, 1, 1, 0.5)
	row.add_child(input_tex)

	# Arrow label
	var arrow := Label.new()
	arrow.text = "%d →" % recipe.input_count
	if not avail:
		arrow.modulate = Color(1, 1, 1, 0.5)
	row.add_child(arrow)

	# Output icon
	var output_tex := TextureRect.new()
	if recipe.output_item and recipe.output_item.icon:
		output_tex.texture = recipe.output_item.icon
	output_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	output_tex.custom_minimum_size = Vector2(24, 24)
	output_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	output_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not avail:
		output_tex.modulate = Color(1, 1, 1, 0.5)
	row.add_child(output_tex)

	# Output count (if > 1)
	if recipe.output_count > 1:
		var out_count := Label.new()
		out_count.text = "x%d" % recipe.output_count
		if not avail:
			out_count.modulate = Color(1, 1, 1, 0.5)
		row.add_child(out_count)

	row_vbox.add_child(row)

	# Extra ingredients row (for multi-ingredient recipes)
	if not recipe.extra_inputs.is_empty():
		var extras_row := HBoxContainer.new()
		extras_row.alignment = BoxContainer.ALIGNMENT_CENTER
		extras_row.add_theme_constant_override("separation", 4)
		for item_id_variant in recipe.extra_inputs:
			var extra_id: String = str(item_id_variant)
			var needed: int = int(recipe.extra_inputs[item_id_variant])
			var have: int = _get_item_count(extra_id)
			var extra_item: InventoryItem = Registries.get_item(extra_id) if Registries != null else null
			var extra_tex := TextureRect.new()
			if extra_item != null and extra_item.icon != null:
				extra_tex.texture = extra_item.icon
			extra_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			extra_tex.custom_minimum_size = Vector2(14, 14)
			extra_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			extra_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			extra_tex.modulate = Color.WHITE if have >= needed else Color(1, 0.65, 0.65, 0.7)
			extras_row.add_child(extra_tex)
			var extra_lbl := Label.new()
			extra_lbl.text = "%d" % needed
			extra_lbl.add_theme_font_size_override("font_size", 10)
			extra_lbl.modulate = Color(0.95, 1.0, 0.9, 1.0) if have >= needed else Color(1.0, 0.65, 0.65, 0.85)
			extras_row.add_child(extra_lbl)
		row_vbox.add_child(extras_row)

	row_panel.add_child(row_vbox)

	# Connect click handler
	row_panel.gui_input.connect(_on_recipe_row_input.bind(recipe, row_panel))
	row_panel.mouse_entered.connect(_on_recipe_row_hover.bind(recipe, row_panel, true))
	row_panel.mouse_exited.connect(_on_recipe_row_hover.bind(recipe, row_panel, false))

	return row_panel

func _apply_recipe_row_style(style: StyleBoxFlat, state: String) -> void:
	match state:
		"selected":
			style.bg_color = ROW_SELECTED_BG
			style.border_color = ROW_SELECTED_BORDER
		"hover":
			style.bg_color = ROW_HOVER_BG
			style.border_color = ROW_HOVER_BORDER
		_:
			style.bg_color = ROW_NORMAL_BG
			style.border_color = ROW_NORMAL_BORDER

func _on_recipe_row_input(event: InputEvent, recipe: ProcessorRecipe, _row_panel: PanelContainer) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_select_recipe(recipe)

func _on_recipe_row_hover(recipe: ProcessorRecipe, row_panel: PanelContainer, entered: bool) -> void:
	if recipe == selected_recipe:
		return  # Don't change hover for selected
	var style: StyleBoxFlat = row_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if style:
		_apply_recipe_row_style(style, "hover" if entered else "normal")

func _select_recipe(recipe: ProcessorRecipe) -> void:
	if selected_recipe == recipe:
		return

	# Update old row style
	if selected_recipe in _recipe_rows:
		var old_panel: PanelContainer = _recipe_rows[selected_recipe]
		var old_style: StyleBoxFlat = old_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if old_style:
			_apply_recipe_row_style(old_style, "normal")

	selected_recipe = recipe

	# Update new row style
	if recipe in _recipe_rows:
		var new_panel: PanelContainer = _recipe_rows[recipe]
		var new_style: StyleBoxFlat = new_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if new_style:
			_apply_recipe_row_style(new_style, "selected")

	# Sync to building
	if current_building and current_building.has_method("set_selected_recipe"):
		current_building.set_selected_recipe(recipe)

	_update_processing_area_state()

func _update_processing_area_state() -> void:
	# Dim or undim the processing area based on recipe selection
	if processing_container:
		processing_container.modulate = Color.WHITE if selected_recipe else DIMMED_MODULATE
	if _fill_button != null:
		var can_fill: bool = false
		if selected_recipe != null and selected_recipe.input_item != null:
			can_fill = _get_item_count(selected_recipe.input_item.id) > 0
		_fill_button.disabled = not can_fill
		var stuart_on: bool = ProgressionManager != null and ProgressionManager.is_stuart_available()
		_fill_button.text = "STUART Fill" if stuart_on else "Fill"

func _input(event: InputEvent) -> void:
	if not is_open:
		return

	if event.is_action_pressed("toggle_inventory"):
		close()
		get_viewport().set_input_as_handled()
