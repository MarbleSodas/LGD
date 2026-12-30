class_name ProcessorRecipe
extends Resource

@export var input_item: InventoryItem
@export var input_count: int = 1
@export var output_item: InventoryItem
@export var output_count: int = 1
@export var processing_time: float = 3.0
@export var is_locked: bool = false
@export var extra_inputs: Dictionary = {}
@export var station: String = "processor"
@export var required_field_note: String = ""
@export var recipe_id: String = ""

