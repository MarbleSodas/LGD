class_name QuestResource
extends Resource

## Data container for a quest.
## Defines the quest details, objectives, and rewards.

@export var id: String = ""
@export var sort_order: int = 0
@export var title: String = ""
@export_multiline var description: String = ""

## Dictionary of required items to deposit and their counts.
## Format: { "item_id": quantity }
## Example: { "dandelion_tuft": 10 }
@export var required_items: Dictionary = {}

## Dictionary of required placed buildings in the world.
## Format: { "buildable_id": quantity }
## Example: { "mushroom_house": 1 }
@export var required_buildings: Dictionary = {}

## Dictionary of rewards.
## Format: { "item_id": quantity }
@export var rewards: Dictionary = {}

@export var npc_id: String = ""
@export var unlock_conditions: Array[QuestCondition] = []
@export_enum("AND", "OR") var condition_operator: String = "AND"
@export var start_dialogue_id: String = ""
@export var reward_dialogue_id: String = ""
## If true, finishing this quest's reward dialogue automatically activates and
## starts the next unlocked quest offered by the same NPC.
@export var auto_chain_next_quest: bool = false

## Buildable IDs unlocked when this quest is activated (or completed).
@export var start_unlock_buildables: Array[String] = []
## Buildable IDs unlocked when this quest is completed.
@export var unlock_buildables: Array[String] = []
## Full res:// paths of processor recipes unlocked when this quest is completed.
@export var unlock_recipes: Array[String] = []
## GameState story flags set to true when this quest is completed.
@export var completion_flags: Array[String] = []

func are_conditions_met() -> bool:
	if unlock_conditions.is_empty():
		return true
		
	if condition_operator == "AND":
		for condition in unlock_conditions:
			if not condition.is_met():
				return false
		return true
	else: # OR
		for condition in unlock_conditions:
			if condition.is_met():
				return true
		return false
