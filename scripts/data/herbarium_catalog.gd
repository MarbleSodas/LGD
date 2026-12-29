class_name HerbariumCatalog
extends RefCounted

## Static catalog entries for Vera's Herbarium across all 5 tabs.

const TAB_FLORA: String = "flora"
const TAB_MATERIALS: String = "materials"
const TAB_STRUCTURES: String = "structures"
const TAB_PEOPLE: String = "people"
const TAB_MEMORIES: String = "memories"


static func get_entries() -> Array[Dictionary]:
	return [
		# ---- TAB 1: FLORA & FAUNA ----
		{
			"id": "flora_dandelion",
			"tab": TAB_FLORA,
			"title": "Dandelion",
			"subtitle": "Flora • Wild Wish Crop",
			"buildable_id": "dandelion",
			"description": (
				"A sunny meadow flower whose soft tufts carry wishes on the breeze. "
				+ "Wild Dandelions always give their full yield—no wind can steal them away."
			),
			"hint": "Plant or harvest a Dandelion in the Sanctuary Meadow.",
			"source": "Inner Base Sanctuary (0–150 tile ring); regrows naturally after harvest.",
			"links": ["mat_dandelion_tuft", "struct_dandelion_seedbed", "mem_01"],
		},
		{
			"id": "flora_shroom",
			"tab": TAB_FLORA,
			"title": "Wild Shroom",
			"subtitle": "Flora • Cozy Fungus",
			"buildable_id": "mushroom_plant",
			"description": (
				"Plump, warm-capped meadow fungi prized by Mouse Helpers for building cozy huts "
				+ "and brewing rich garden fertilizer."
			),
			"hint": "Forage or plant Shrooms in the meadow.",
			"source": "Sanctuary Meadow & shaded groves; regrows cleanly after harvesting.",
			"links": ["mat_shroom", "struct_mushroom_mouse_hut", "struct_mushroom_cottage"],
		},
		{
			"id": "flora_tree",
			"tab": TAB_FLORA,
			"title": "Meadow Oak Tree",
			"subtitle": "Flora • Timber & Acorns",
			"buildable_id": "tree",
			"description": (
				"Sturdy shade trees that grow from Acorns (30 seconds per stage) and provide "
				+ "reliable Wood for Barrels, cottages, and workshops."
			),
			"hint": "Plant an Acorn or harvest Wood from a mature tree.",
			"source": "Grown from Acorns; mature trees yield 3 Wood.",
			"links": ["mat_acorn", "mat_wood", "struct_barrel"],
		},
		{
			"id": "flora_mouse_helper",
			"tab": TAB_FLORA,
			"title": "Mouse Helper",
			"subtitle": "Fauna • Generalist Companion",
			"icon_path": "res://assets/objects/buildings/Rat.png",
			"description": (
				"An earnest, all-purpose helper who harvests crops, gathers timber and stone, "
				+ "feeds Processors, and hauls goods into Barrels before resting in a Mushroom Mouse Hut."
			),
			"hint": "Build a Mushroom Mouse Hut (50 Shrooms) to invite your first helper.",
			"source": "Lives in Mushroom Mouse Huts; upgrades apply globally to all helpers.",
			"links": ["struct_mushroom_mouse_hut", "struct_barrel", "npc_barnaby"],
		},
		{
			"id": "flora_echo_petals",
			"tab": TAB_FLORA,
			"title": "Echo Petals",
			"subtitle": "Flora • Rare Phenomenon",
			"description": (
				"Luminous petals that drift on Summer Firefly Evenings and along the quiet "
				+ "eastern shoreline, carrying faint warmth from beyond the dream."
			),
			"hint": "Rumored to drift on Summer evenings and near the eastern shore.",
			"source": "Summer Firefly Evenings & Eastern Shoreline.",
			"links": ["mem_07"],
		},

		# ---- TAB 2: MATERIALS & CRAFTS ----
		{
			"id": "mat_dandelion_tuft",
			"tab": TAB_MATERIALS,
			"title": "Dandelion Tuft",
			"subtitle": "Material • Wish Currency",
			"item_id": "dandelion_tuft",
			"description": (
				"A weightless puff of golden wishes. The heart of Vera's meadow—used to build, "
				+ "trade, and fuel every grand contraption."
			),
			"hint": "Harvest a Dandelion or accept Glider's welcome gift.",
			"source": "Harvested from Dandelions and Dandelion Seedbeds.",
			"links": ["flora_dandelion", "struct_processor", "mat_dandelion_fiber", "mat_wish_block"],
		},
		{
			"id": "mat_shroom",
			"tab": TAB_MATERIALS,
			"title": "Shroom",
			"subtitle": "Material • Fungal Resource",
			"item_id": "shroom",
			"description": (
				"A freshly picked Shroom with a spongy cap—essential for constructing Mushroom "
				+ "Mouse Huts, the Mushroom Cottage, and Wish Fertilizer."
			),
			"hint": "Harvest Wild Shrooms or complete Q1: Getting Started.",
			"source": "Harvested from Wild Shrooms.",
			"links": ["flora_shroom", "struct_mushroom_mouse_hut", "struct_mushroom_cottage", "mat_wish_fertilizer"],
		},
		{
			"id": "mat_wood",
			"tab": TAB_MATERIALS,
			"title": "Wood",
			"subtitle": "Material • Timber",
			"item_id": "wood",
			"description": "Clean-grained meadow timber cut from mature trees. Forms the backbone of Barrels, cottages, and workshops.",
			"hint": "Chop a mature Meadow Oak Tree.",
			"source": "Mature Trees (3 Wood per tree); can be transmuted into Acorns in a Processor.",
			"links": ["flora_tree", "mat_acorn", "struct_barrel", "struct_mushroom_cottage", "struct_processor"],
		},
		{
			"id": "mat_acorn",
			"tab": TAB_MATERIALS,
			"title": "Acorn",
			"subtitle": "Material • Tree Seed",
			"item_id": "acorn",
			"description": "A glossy little nut that sprouts into a full Meadow Oak Tree—or brews into a nutty mug of Dandelion Infusion Tea.",
			"hint": "Receive Acorns from Glider or refine Wood in a Processor.",
			"source": "Trees (2× during Autumn Acorn Harvest) and Processor recipes.",
			"links": ["flora_tree", "mat_wood", "mat_infusion_tea"],
		},
		{
			"id": "mat_stone",
			"tab": TAB_MATERIALS,
			"title": "Stone",
			"subtitle": "Material • Mineral",
			"item_id": "stone",
			"description": "Solid meadow stone quarried from outcrops and boulders. Needed for Processors, Fabricators, and sturdy foundations.",
			"hint": "Mine a Stone Deposit in the meadow.",
			"source": "Stone Deposits, Mossy Granite (150–400 ring), and Geodes (400+ ring).",
			"links": ["struct_processor", "struct_fabricator", "mat_metal_parts"],
		},
		{
			"id": "mat_dandelion_fiber",
			"tab": TAB_MATERIALS,
			"title": "Dandelion Fiber",
			"subtitle": "Crafted • Processor (10 Tufts → 1)",
			"description": "Silky, resilient thread spun from Dandelion Tufts. Used to weave Water Pumps, Fungal Aqueducts, and cozy Mouse Helper gear.",
			"hint": "Crafted in a Processor from 10 Dandelion Tufts.",
			"source": "Processor: 10 Dandelion Tufts (5s).",
			"links": ["mat_dandelion_tuft", "struct_processor", "struct_water_pump"],
		},
		{
			"id": "mat_metal_parts",
			"tab": TAB_MATERIALS,
			"title": "Metal Parts",
			"subtitle": "Crafted • Processor / Fabricator",
			"description": "Sturdy brackets and gears smelted from Scrap Ore and Wood. Essential for the Willow Wrench and the Dandeloon.",
			"hint": "Refine Scrap Ore from Mossy Granite in the 150–400 tile ring.",
			"source": "Processor / Fabricator: 2 Scrap Ore + 1 Wood (10s).",
			"links": ["mat_stone", "struct_willow_wrench", "struct_dandeloon"],
		},
		{
			"id": "mat_wish_fertilizer",
			"tab": TAB_MATERIALS,
			"title": "Wish Fertilizer",
			"subtitle": "Crafted • Processor (Tier I)",
			"description": (
				"A shimmering fungal compost that triples Dandelion Seedbed yield for a full day. "
				+ "Mouse Helpers can apply it automatically once upgraded."
			),
			"hint": "Crafted in a Processor from 50 Dandelion Tufts + 2 Shrooms.",
			"source": "Processor: 50 Dandelion Tufts + 2 Shrooms → 3 Wish Fertilizer (10s).",
			"links": ["mat_dandelion_tuft", "mat_shroom", "struct_dandelion_seedbed"],
		},
		{
			"id": "mat_infusion_tea",
			"tab": TAB_MATERIALS,
			"title": "Dandelion Infusion Tea",
			"subtitle": "Consumable • Fabricator",
			"description": "A warm, golden mug that grants +50% movement speed and 2× manual pickup radius for a full day (lasts 2× longer in Winter).",
			"hint": "Brewed in a Fabricator from 20 Dandelion Tufts, 1 Shroom, and 1 Acorn.",
			"source": "Fabricator: 20 Dandelion Tufts + 1 Shroom + 1 Acorn (20s).",
			"links": ["mat_dandelion_tuft", "mat_shroom", "mat_acorn", "struct_fabricator"],
		},
		{
			"id": "mat_wish_block",
			"tab": TAB_MATERIALS,
			"title": "Wish Block",
			"subtitle": "Crafted • Processor Compression",
			"description": "A thousand Dandelion Tufts pressed into a neat, glowing golden cube for bulk storage and grand construction.",
			"hint": "Compress 1,000 Dandelion Tufts inside a Processor.",
			"source": "Processor: 1,000 Dandelion Tufts → 1 Wish Block (15s).",
			"links": ["mat_dandelion_tuft", "struct_processor", "struct_dandeloon"],
		},

		# ---- TAB 3: STRUCTURES & TOOLS ----
		{
			"id": "struct_mushroom_cottage",
			"tab": TAB_STRUCTURES,
			"title": "Mushroom Cottage",
			"subtitle": "Structure • Home Base (5×3)",
			"buildable_id": "cozy_cottage",
			"description": (
				"Vera and Glider's warm woodland home. Houses the wall calendar, outdoor taskboard, "
				+ "a cozy bed for manual saves, and the interior door leading 6 steps down to the Cottage Basement."
			),
			"hint": "Build the Mushroom Cottage (30 Wood, 20 Shrooms, 100 Dandelion Tufts) for Glider's Q4 quest.",
			"source": "Build Cost: 30 Wood, 20 Shrooms, 100 Dandelion Tufts (Max 1 per world).",
			"links": ["mat_wood", "mat_shroom", "npc_glider", "struct_cottage_basement"],
		},
		{
			"id": "struct_cottage_basement",
			"tab": TAB_STRUCTURES,
			"title": "Cottage Basement",
			"subtitle": "Workshop • 6 Steps Down",
			"description": "A snug underground workshop beneath the Mushroom Cottage where the Tinkerer works on player augments and global Mouse Helper upgrades.",
			"hint": "Step through the interior basement door inside the Mushroom Cottage.",
			"source": "Accessed inside the Mushroom Cottage (6 steps down).",
			"links": ["struct_mushroom_cottage", "npc_kevin"],
		},
		{
			"id": "struct_mushroom_mouse_hut",
			"tab": TAB_STRUCTURES,
			"title": "Mushroom Mouse Hut",
			"subtitle": "Structure • Helper Housing",
			"buildable_id": "mushroom_house",
			"description": "A cozy red-capped miniature home that invites a Mouse Helper to live and work in your meadow.",
			"hint": "Build a Mushroom Mouse Hut using 50 Shrooms.",
			"source": "Build Cost: 50 Shrooms.",
			"links": ["mat_shroom", "flora_mouse_helper", "struct_barrel"],
		},
		{
			"id": "struct_barrel",
			"tab": TAB_STRUCTURES,
			"title": "Barrel",
			"subtitle": "Structure • Storage Container",
			"buildable_id": "barrel",
			"description": "A sturdy oak storage barrel accessible by both Vera and her Mouse Helpers for organizing harvests and materials.",
			"hint": "Build a Barrel using 20 Wood.",
			"source": "Build Cost: 20 Wood.",
			"links": ["mat_wood", "flora_mouse_helper"],
		},
		{
			"id": "struct_processor",
			"tab": TAB_STRUCTURES,
			"title": "Processor",
			"subtitle": "Structure • Refining Station",
			"buildable_id": "processor",
			"description": "A humming workshop station that transmutes raw materials and refines Dandelion Tufts into Fiber, Fertilizer, and Wish Blocks.",
			"hint": "Unlocked after completing Q4: The Mushroom Cottage.",
			"source": "Build Cost: 40 Wood, 10 Stone, 200 Dandelion Tufts.",
			"links": ["mat_wood", "mat_stone", "mat_dandelion_tuft", "npc_bucee"],
		},
		{
			"id": "struct_bucees_store",
			"tab": TAB_STRUCTURES,
			"title": "Bucee's Store",
			"subtitle": "Structure • Daily Shop (6 Slots)",
			"description": (
				"Bucee's cozy neighborhood supply shop featuring 6 deterministic daily stock slots—"
				+ "materials, cozy decor, rare seasonal goods, and milestone items like the Bicycle."
			),
			"hint": "Build Bucee's Store after Bucee arrives in the meadow.",
			"source": "Build Cost: 100 Wood, 40 Stone, 1,000 Dandelion Tufts, 200 Shrooms.",
			"links": ["npc_bucee"],
		},
		{
			"id": "struct_fabricator",
			"tab": TAB_STRUCTURES,
			"title": "Fabricator",
			"subtitle": "Structure • Advanced Crafting",
			"description": "An advanced crafting bench for brewing Dandelion Infusion Tea, forging the Willow Wrench, and assembling late-game parts.",
			"hint": "Unlocked in Phase 3 after Bucee's Store is running.",
			"source": "Build Cost: 100 Wood, 20 Stone, 600 Dandelion Tufts, 20 Acorns.",
			"links": ["mat_infusion_tea", "struct_willow_wrench"],
		},
		{
			"id": "struct_dandelion_seedbed",
			"tab": TAB_STRUCTURES,
			"title": "Dandelion Seedbed",
			"subtitle": "Agriculture • 2×2 Upgradeable Plot",
			"description": (
				"A neat 2×2 garden bed that doubles growth speed and upgrades through Sprout Cluster "
				+ "(2×), Deep-Root Network (5×), and Golden Canopy (10× / 20× hydrated)."
			),
			"hint": "Earned via Herbarium Chapter 1 or Bucee's 'Out Beyond the Stream' quest.",
			"source": "Build Cost: 15 Wood, 50 Dandelion Tufts.",
			"links": ["flora_dandelion", "mat_wish_fertilizer", "struct_water_pump"],
		},
		{
			"id": "struct_water_pump",
			"tab": TAB_STRUCTURES,
			"title": "Water Pump & Fungal Aqueduct",
			"subtitle": "Hydration • Simple Binary Flow",
			"description": (
				"Place a Water Pump beside any stream, pond, or river and link Fungal Aqueducts up "
				+ "to 30 tiles underground to keep Tier III Seedbeds continuously hydrated."
			),
			"hint": "Unlocked as you expand toward the western stream and pond clusters.",
			"source": "Pump: 20 Wood, 10 Stone, 5 Dandelion Fiber. Aqueduct: 2 Fiber/segment.",
			"links": ["mat_dandelion_fiber", "struct_dandelion_seedbed", "struct_willow_wrench"],
		},
		{
			"id": "struct_willow_wrench",
			"tab": TAB_STRUCTURES,
			"title": "Willow Wrench",
			"subtitle": "Tool • Subsurface Overlay",
			"description": "A handcrafted wrench that toggles the underground Fungal Aqueduct overlay and snaps pipe routes cleanly beneath the grass.",
			"hint": "Crafted in the Fabricator once Metal Parts are available.",
			"source": "Fabricator: 15 Wood, 5 Dandelion Fiber, 2 Metal Parts (30s).",
			"links": ["mat_dandelion_fiber", "mat_metal_parts", "struct_water_pump"],
		},
		{
			"id": "struct_dandeloon",
			"tab": TAB_STRUCTURES,
			"title": "Dandeloon",
			"subtitle": "Monument • Endgame Wish",
			"description": "The ultimate golden wish monument rising above the meadow—built from a billion wishes and every craft learned along the way.",
			"hint": "Blueprint revealed after mastering the Mycelial Web.",
			"source": "1,000 Wood, 40 Stone, 1,000,000,000 Dandelion Tufts, 4 Shrooms, 20 Metal Parts.",
			"links": ["mat_wish_block", "mat_metal_parts", "mem_10"],
		},

		# ---- TAB 4: PEOPLE & SCHEDULES ----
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
			"links": ["struct_mushroom_cottage", "mem_01", "mem_02"],
		},
		{
			"id": "npc_bucee",
			"tab": TAB_PEOPLE,
			"title": "Bucee",
			"subtitle": "Beaver Shopkeeper • Birthday: Spring 17",
			"description": (
				"A cheerful beaver with a knack for tidy systems, daily stock rotations, and concise "
				+ "developer-style notes tucked across the island. Later switches to commuting by bike and metro."
			),
			"hint": "Arrives in the meadow after you complete Q5: The Processor.",
			"source": (
				"Weekdays: 2:00 PM – 6:00 PM (3:00 PM – 6:00 PM after Car Sale); "
				+ "Weekends / Holidays / Spring 17: 7:00 AM – 5:00 PM. "
				+ "Keepsake: Refactor Patch (+15% Processor speed)."
			),
			"links": ["struct_bucees_store", "struct_processor", "mem_03", "mem_04"],
		},
		{
			"id": "npc_kevin",
			"tab": TAB_PEOPLE,
			"title": "The Tinkerer",
			"subtitle": "Basement Tinkerer • Cottage Basement",
			"description": (
				"The resident inventor working six steps beneath the Mushroom Cottage. Crafts global "
				+ "Mouse Helper upgrades, Spore-Pouch Logistics, and player augments."
			),
			"hint": "Descend six steps through the interior door in the Mushroom Cottage.",
			"source": "Cottage Basement Workshop.",
			"links": ["struct_cottage_basement", "flora_mouse_helper"],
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
			"links": ["mem_08", "mem_09"],
		},
		{
			"id": "npc_barnaby",
			"tab": TAB_PEOPLE,
			"title": "Barnaby",
			"subtitle": "Mouse Union Representative • Acorn-Capped Mouse",
			"description": "An unusually organized Mouse Helper wearing a tiny acorn cap who advocates for Mouse Hats, Mouse Scarves, and cozy rest breaks.",
			"hint": "Appears once 5 or more Mushroom Mouse Huts are built.",
			"source": "Sanctuary Meadow (5+ Mushroom Mouse Huts).",
			"links": ["flora_mouse_helper", "struct_mushroom_mouse_hut"],
		},

		# ---- TAB 5: PRESSED MEMORY ENTRIES (GDD §3.6) ----
		{
			"id": "mem_01",
			"tab": TAB_MEMORIES,
			"title": "1. Blowing on a Wish",
			"subtitle": "Chapter: Sanctuary Meadow • Reward: +2 Inventory Slots",
			"description": (
				"Memory Echo: \"Blow gently, sweetie—don't rush it.\" A warm breeze in a sunlit "
				+ "park, and Mom steadying a dandelion stem in Vera's hand."
			),
			"hint": "Discover Dandelion, Wild Shroom, Meadow Oak Tree, and Mushroom Cottage.",
			"source": "Chapter Reward: +2 Inventory Slots & Dandelion Seedbed blueprint.",
			"required_entries": ["flora_dandelion", "flora_shroom", "flora_tree", "struct_mushroom_cottage"],
			"required_flags": [],
			"reward_slots": 2,
			"reward_label": "+2 Inventory Slots",
			"links": ["flora_dandelion", "struct_mushroom_cottage"],
		},
		{
			"id": "mem_02",
			"tab": TAB_MEMORIES,
			"title": "2. Warm Tea & Bandages",
			"subtitle": "Chapter: Cozy Remedies • Reward: +2 Inventory Slots",
			"description": (
				"Memory Echo: The clean scent of lavender soap, a smoothed quilt tucked around "
				+ "Vera's shoulders, and Glider humming softly while measuring out warm tea."
			),
			"hint": "Discover Glider, Mouse Helper, Mushroom Mouse Hut, and Barrel.",
			"source": "Chapter Reward: +2 Inventory Slots & Mouse Helper Auto-Fertilize.",
			"required_entries": ["npc_glider", "flora_mouse_helper", "struct_mushroom_mouse_hut", "struct_barrel"],
			"required_flags": [],
			"reward_slots": 2,
			"reward_label": "+2 Inventory Slots",
			"links": ["npc_glider", "flora_mouse_helper"],
		},
		{
			"id": "mem_03",
			"tab": TAB_MEMORIES,
			"title": "3. Click-Clack Keyboard",
			"subtitle": "Chapter: Workshop Basics • Reward: +2 Inventory Slots",
			"description": "Memory Echo: Soft, rhythmic typing from a laptop beside the chair—Dad working late in a quiet room so he doesn't have to leave.",
			"hint": "Discover Processor, Stone, and welcome Bucee to the meadow.",
			"source": "Chapter Reward: +2 Inventory Slots & Dandelion Fiber recipe.",
			"required_entries": ["struct_processor", "mat_stone", "npc_bucee"],
			"required_flags": ["bucee_arrived"],
			"reward_slots": 2,
			"reward_label": "+2 Inventory Slots",
			"links": ["npc_bucee", "struct_processor"],
		},
		{
			"id": "mem_04",
			"tab": TAB_MEMORIES,
			"title": "4. Two Wheels in the Driveway",
			"subtitle": "Chapter: Mid-Game Ring • Reward: +4 Inventory Slots",
			"description": "Memory Echo: Dad jogging beside Vera's wobbly bicycle, promising he'll trade his car for two wheels too once the weather turns crisp.",
			"hint": "Discover Bucee's Store and experience Bucee's Car Sale.",
			"source": "Chapter Reward: +4 Inventory Slots & Metal Parts recipe.",
			"required_entries": ["struct_bucees_store"],
			"required_flags": ["bucee_car_sold"],
			"reward_slots": 4,
			"reward_label": "+4 Inventory Slots",
			"links": ["npc_bucee", "struct_bucees_store"],
		},
		{
			"id": "mem_05",
			"tab": TAB_MEMORIES,
			"title": "5. Rain on the Windowpane",
			"subtitle": "Chapter: Subsurface Flow • Reward: +4 Inventory Slots",
			"description": "Memory Echo: Gentle raindrops tapping against glass, blending into the steady, reassuring rhythm of a quiet room.",
			"hint": "Discover Dandelion Seedbed, Water Pump, and Willow Wrench.",
			"source": "Chapter Reward: +4 Inventory Slots & Spore-Pouch Logistics.",
			"required_entries": ["struct_dandelion_seedbed", "struct_water_pump", "struct_willow_wrench"],
			"required_flags": [],
			"reward_slots": 4,
			"reward_label": "+4 Inventory Slots",
			"links": ["struct_water_pump", "struct_willow_wrench"],
		},
		{
			"id": "mem_06",
			"tab": TAB_MEMORIES,
			"title": "6. Stories Under the Covers",
			"subtitle": "Chapter: Outer Wilderness • Reward: +4 Inventory Slots",
			"description": "Memory Echo: Mom reading a worn storybook aloud, pausing to do every funny voice even when Vera's eyes stay closed.",
			"hint": "Discover Fabricator, Dandelion Infusion Tea, and Wish Block.",
			"source": "Chapter Reward: +4 Inventory Slots & Mycelial Network Storage.",
			"required_entries": ["struct_fabricator", "mat_infusion_tea", "mat_wish_block"],
			"required_flags": [],
			"reward_slots": 4,
			"reward_label": "+4 Inventory Slots",
			"links": ["struct_fabricator", "mat_wish_block"],
		},
		{
			"id": "mem_07",
			"tab": TAB_MEMORIES,
			"title": "7. A Tiny Moon in a Snowglobe",
			"subtitle": "Chapter: Shoreline Echoes • Reward: +2 Inventory Slots",
			"description": "Memory Echo: A fuzzy black-and-white ultrasound photo taped beside the bed—like a tiny crescent moon tucked inside a snowglobe.",
			"post_elias_description": "Memory Echo: A tiny inked baby footprint taped right beside the old ultrasound photo—the crescent moon finally came home.",
			"hint": "Discover Echo Petals and place Wish Lanterns along the eastern shore.",
			"source": "Chapter Reward: +2 Inventory Slots & Wish Lantern decor.",
			"required_entries": ["flora_echo_petals"],
			"required_flags": ["shore_lanterns_placed"],
			"reward_slots": 2,
			"reward_label": "+2 Inventory Slots",
			"links": ["flora_echo_petals", "npc_elias"],
		},
		{
			"id": "mem_08",
			"tab": TAB_MEMORIES,
			"title": "8. Little Fingers",
			"subtitle": "Chapter: Elias's Playground • Reward: +2 Inventory Slots",
			"description": "Memory Echo: A tiny, impossibly warm hand curling tightly around Vera's thumb on a crisp Hallow's Eve morning.",
			"hint": "Welcome Elias at the first Hallow's Eve event.",
			"source": "Chapter Reward: +2 Inventory Slots & +10% Sibling EXP.",
			"required_entries": ["npc_elias"],
			"required_flags": ["elias_arrived"],
			"reward_slots": 2,
			"reward_label": "+2 Inventory Slots",
			"links": ["npc_elias"],
		},
		{
			"id": "mem_09",
			"tab": TAB_MEMORIES,
			"title": "9. Checkmate, Big Sis",
			"subtitle": "Chapter: Growing Up • Reward: +2 Inventory Slots",
			"description": "Memory Echo: Wooden chess pieces clacking softly on a tray table, followed by an excited whisper: \"Wait—can I take that move back?\"",
			"hint": "Play Companion Chess with Elias once he turns 6.",
			"source": "Chapter Reward: +2 Inventory Slots & Wooden Chess Set decor.",
			"required_entries": ["npc_elias"],
			"required_flags": ["elias_chess_unlocked"],
			"reward_slots": 2,
			"reward_label": "+2 Inventory Slots",
			"links": ["npc_elias"],
		},
		{
			"id": "mem_10",
			"tab": TAB_MEMORIES,
			"title": "10. A Field of Golden Wishes",
			"subtitle": "Chapter: Master Herbarium • Reward: Golden Cover",
			"description": "Memory Echo: Bright morning sunlight streaming through warm curtains as Vera takes a deep breath—and her eyes flutter open.",
			"hint": "Construct the Dandeloon monument.",
			"source": "Chapter Reward: Golden Herbarium Cover & Ending Keepsake.",
			"required_entries": ["struct_dandeloon"],
			"required_flags": ["dandeloon_built"],
			"reward_slots": 0,
			"reward_label": "Golden Herbarium Cover",
			"links": ["struct_dandeloon"],
		},
	]
