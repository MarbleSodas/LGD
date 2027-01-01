class_name HerbariumCatalog
extends RefCounted

## Static catalog entries for Vera's Herbarium across its 3 tabs:
## Field Notes, People, and Pressed Memories.
## Flora, Materials, and Structures are tracked silently in the background
## so existing Pressed Memory unlock requirements stay intact.

const TAB_NOTES: String = "notes"
const TAB_PEOPLE: String = "people"
const TAB_MEMORIES: String = "memories"


static func get_background_discovery_ids() -> Array[String]:
	return [
		# Flora & Fauna
		"flora_dandelion",
		"flora_shroom",
		"flora_tree",
		"flora_mouse_helper",
		"flora_echo_petals",
		# Materials & Crafts
		"mat_dandelion_tuft",
		"mat_shroom",
		"mat_wood",
		"mat_acorn",
		"mat_stone",
		"mat_dandelion_fiber",
		"mat_metal_parts",
		"mat_wish_fertilizer",
		"mat_infusion_tea",
		"mat_wish_block",
		# Structures & Tools
		"struct_mushroom_cottage",
		"struct_cottage_basement",
		"struct_mushroom_mouse_hut",
		"struct_barrel",
		"struct_processor",
		"struct_bucees_store",
		"struct_fabricator",
		"struct_dandelion_seedbed",
		"struct_water_pump",
		"struct_willow_wrench",
		"struct_dandeloon",
	]


static func get_entries() -> Array[Dictionary]:
	return [
		# ---- TAB 1: FIELD NOTES ----
		{
			"id": "note_bob",
			"tab": TAB_NOTES,
			"title": "Blueprint: BOB",
			"subtitle": "Field Note • Automated Harvester",
			"icon_path": "res://assets/placeholders/field_note.png",
			"description": (
				"A coffee-ringed scratch sheet Bucee seems to have left behind during development: "
				+ "rough specs for 'BOB (Breaker of Buildings),' an unfinished plot-clearing bot "
				+ "with '// TODO: clean up before opening' scribbled in the margin."
			),
			"hint": "Found out in the Outer Wilderness—looks like a dev note Bucee forgot to clean up.",
			"source": "Bring to the Tinkerer to build off Bucee's rough concept and unlock the BOB Harvester.",
			"links": ["npc_bucee", "npc_kevin"],
		},
		{
			"id": "note_stuart",
			"tab": TAB_NOTES,
			"title": "Blueprint: STUART",
			"subtitle": "Field Note • Helper Logistics",
			"icon_path": "res://assets/placeholders/field_note.png",
			"description": (
				"Folded graph paper with a hasty flowchart titled 'STUART (Storage That's "
				+ "Universally Available, Right There)' and a crossed-out '// WIP - remove debug notes' "
				+ "scribble—looks like Bucee dropped it while putting the meadow together."
			),
			"hint": "Found out in the meadow—looks like another leftover dev sketch Bucee forgot to tidy up.",
			"source": "Bring to the Tinkerer to turn Bucee's rough routing idea into STUART universal storage.",
			"links": ["npc_bucee", "npc_kevin"],
		},
		{
			"id": "note_proc_fiber_bulk",
			"tab": TAB_NOTES,
			"title": "Braided Fiber Shortcut",
			"subtitle": "Field Note • Alternate Processor Recipe",
			"icon_path": "res://assets/placeholders/field_note.png",
			"description": (
				"A margin doodle scribbled on a stray test sheet Bucee forgot to clear out during "
				+ "development—shows a looser braid that saves two Dandelion Tufts per spool "
				+ "of Dandelion Fiber and finishes quicker, too."
			),
			"hint": "Check around Bucee's lumber pile and the western meadow.",
			"source": "Unlocks Processor Recipe: 8 Dandelion Tufts -> 1 Dandelion Fiber (4s).",
			"links": ["npc_bucee"],
		},
		{
			"id": "note_proc_metal_efficient",
			"tab": TAB_NOTES,
			"title": "Hot-Press Scrap Smelting",
			"subtitle": "Field Note • Alternate Processor Recipe",
			"icon_path": "res://assets/placeholders/field_note.png",
			"description": (
				"A crisp tuning note in Bucee's tidy block letters, accidentally left behind from "
				+ "early balance tests: pre-warming Scrap Ore with a single piece of Wood cuts raw ore use in half."
			),
			"hint": "Found near mossy granite outcrops past the stream.",
			"source": "Unlocks Processor Recipe: 1 Scrap Ore + 1 Wood -> 1 Metal Parts (8s).",
			"links": ["npc_bucee"],
		},
		{
			"id": "note_proc_fertilizer_rich",
			"tab": TAB_NOTES,
			"title": "Mycelial Compost Ratio",
			"subtitle": "Field Note • Alternate Processor Recipe",
			"icon_path": "res://assets/placeholders/field_note.png",
			"description": (
				"Soil stains mark the corners of a forgotten ratio sheet from Bucee's early tests. "
				+ "Mixing fewer Tufts with a single Shroom stretches every batch into four pouches of Wish Fertilizer."
			),
			"hint": "Look beneath the shaded oaks near the eastern clearing.",
			"source": "Unlocks Processor Recipe: 35 Dandelion Tufts + 1 Shroom -> 4 Wish Fertilizer (8s).",
			"links": ["npc_bucee", "npc_glider"],
		},
		{
			"id": "note_dads_devlog",
			"tab": TAB_NOTES,
			"title": "Dad's Devlog",
			"subtitle": "Field Note • Warm Side-Note",
			"icon_path": "res://assets/placeholders/dads_note.png",
			"description": (
				"A cream sticky note accidentally left behind during development, complete with a "
				+ "tiny keyboard doodle: \"Kept refactoring until the meadow felt gentle enough for a nap. "
				+ "If you find the duck, tell it hi for me.\""
			),
			"hint": "Discoverable around the meadow after Bucee opens shop.",
			"source": "Part of the Dad's Devlog side arc.",
			"links": ["npc_bucee"],
		},
		{
			"id": "note_tide_echoes",
			"tab": TAB_NOTES,
			"title": "Messages in the Tide",
			"subtitle": "Field Note • Shoreline Keepsake",
			"icon_path": "res://assets/placeholders/tide_bottle.png",
			"description": (
				"Softly curled slips of paper washed up in glowing shore bottles. The ink smells "
				+ "faintly of lavender soap, rain on glass, and familiar voices far away."
			),
			"hint": "Walk along the outer eastern shoreline to spot a glowing bottle.",
			"source": "Unlocks the Shoreline Echo keepsake display in the Mushroom Cottage.",
			"links": [],
		},

		# ---- TAB 2: PEOPLE & SCHEDULES ----
		{
			"id": "npc_glider",
			"tab": TAB_PEOPLE,
			"title": "Glider",
			"subtitle": "Guide & Caretaker • Birthday: Summer 15",
			"icon_path": "res://resources/ui/glider_portrait.tres",
			"description": (
				"Warm, gentle, and endlessly patient. Glider greets Vera in the meadow, teaches her "
				+ "how to grow wishes, and gifts her this very Herbarium once the Mushroom Cottage stands."
			),
			"hint": "Speak with Glider in the Sanctuary Meadow.",
			"source": "Mon–Sat: 6:00 AM – 6:00 PM (Unavailable Sundays). Keepsake: Nurse's Thermos.",
			"links": [],
		},
		{
			"id": "npc_bucee",
			"tab": TAB_PEOPLE,
			"title": "Bucee",
			"subtitle": "Beaver Shopkeeper • Birthday: Spring 17",
			"description": (
				"A cheerful beaver with a knack for tidy systems, daily stock rotations, and "
				+ "developer-style scratch notes he accidentally left scattered across the island "
				+ "during development. Later switches to commuting by bike and metro."
			),
			"hint": "Arrives in the meadow after you complete Q5: The Processor.",
			"source": (
				"Weekdays: 2:00 PM – 6:00 PM (3:00 PM – 6:00 PM after Car Sale); "
				+ "Weekends / Holidays / Spring 17: 7:00 AM – 5:00 PM. "
				+ "Keepsake: Refactor Patch (+15% Processor speed)."
			),
			"links": [],
		},
		{
			"id": "npc_kevin",
			"tab": TAB_PEOPLE,
			"title": "The Tinkerer",
			"subtitle": "Basement Tinkerer • Cottage Basement",
			"description": (
				"A quiet, almost translucent elder working six steps beneath the Mushroom Cottage—"
				+ "a basement neither Glider nor Bucee even knows exists. Soft-spoken and endlessly "
				+ "patient, he loves building off stray notes and sketches you bring down to his workshop."
			),
			"hint": "Read the folded note inside the Mushroom Cottage; the basement opens on Day 11.",
			"source": "Cottage Basement Workshop (Day 11+).",
			"links": [],
		},
		{
			"id": "npc_elias",
			"tab": TAB_PEOPLE,
			"title": "Elias",
			"subtitle": "Little Brother • Arrives: First Hallow's Eve",
			"description": (
				"The meadow's first human visitor—Vera's newborn younger brother, arriving on the "
				+ "first Hallow's Eve. Grows over time in Elias's Playground with Protection Battler and Companion Chess."
			),
			"hint": "Arrives at the first Hallow's Eve event after Glider & Bucee's 1-day absence.",
			"source": "Elias's Playground (All Day). Keepsake: Paper Crown (Bonus Sibling EXP).",
			"links": [],
		},
		{
			"id": "npc_barnaby",
			"tab": TAB_PEOPLE,
			"title": "Barnaby",
			"subtitle": "Mouse Union Representative • Acorn-Capped Mouse",
			"description": "An unusually organized Mouse Helper wearing a tiny acorn cap who advocates for Mouse Hats, Mouse Scarves, and cozy rest breaks.",
			"hint": "Appears once 5 or more Mushroom Mouse Huts are built.",
			"source": "Sanctuary Meadow (5+ Mushroom Mouse Huts).",
			"links": [],
		},

		# ---- TAB 3: PRESSED MEMORY ENTRIES ----
		# Cleared so new Pressed Memories can be drafted here.
		# Template:
		# {
		# 	"id": "mem_01",
		# 	"tab": TAB_MEMORIES,
		# 	"title": "1. Memory Title",
		# 	"subtitle": "Chapter: Theme • Reward: ...",
		# 	"description": "Memory Echo: ...",
		# 	"hint": "How to unlock this memory.",
		# 	"source": "Chapter Reward: ...",
		# 	"required_entries": [],
		# 	"required_flags": [],
		# 	"reward_slots": 0,
		# 	"reward_label": "",
		# 	"reward_flag": "",
		# 	"reward_buildable": "",
		# 	"links": [],
		# },
	]
