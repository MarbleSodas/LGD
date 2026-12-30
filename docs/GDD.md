---
title: "Let's Grow Dandelions (LGD) — Master Game Design Document"
project: LGD
status: "Standardized — synced with modular Google Drive GDD (01–04)"
date: 2026-12-28
drive_folder: "https://drive.google.com/drive/folders/1Zkw8r1cp3UwGhVxNuG8UVHP6IVVAYg7m"
drive_sources:
  - "01 - LGD Overview & Glossary (1DWW8jx0unZbq0QwY8YLUnIf8Y-4M5L1YwNzaU_pJPYU)"
  - "02 - LGD Characters & Schedules (14wiOtcE99R_Q9ltWFAXv10T0EZ6gL6yIDa8Va0n_2ms)"
  - "03 - LGD Systems, Structures & Recipes (10CMQTDFt7vx5po5qoHvppW3glTMchc5iziULbErarAQ)"
  - "04 - LGD Quests, Timeline & Dialogue (1MfXfpwDxPFMQfNibAowbUpZZ8-YqoqytruB4pkOFiHg)"
engine: "Godot 4.7, GL Compatibility, GDScript"
viewport: "1024×512 reference, 1152×648 window override"
---

# Let's Grow Dandelions (LGD) — Master Game Design Document

*Consolidated local mirror of the four modular Google Drive GDD documents. All terminology is standardized against the Canonical Terminology Glossary in Section 1.3.*

---

# 1. Overview & Glossary

## 1.1 Executive Summary & Narrative Context

*Let's Grow Dandelions* (LGD) is a cozy automation and farming simulation game set inside the dream world of **Vera**, a 10-year-old girl currently in a coma. Grounded by memories of her parents and their advice to stay calm and gather information, Vera wakes up inside the **Mushroom Cottage** in an unfamiliar realm and begins building a world powered by **Dandelion Tufts** (wishes).

The inhabitants of this dream world reflect her real-world family and helpers:

- **Glider** — Represents Vera's mother (a nurse in real life), serving as her primary early-game guide and quest giver.
- **Bucee** — Represents Vera's father (a software engineer in real life), appearing as a beaver who runs **Bucee's Store** and leaves concise developer-style **Dad's Notes** across the island.
- **Elias** — Vera's younger brother, born in the real world after she enters her coma, who arrives on **Fall 30, Year 1 (Day 47)** as the game's first human NPC.
- **The Tinkerer** — Bucee's late father-in-law (Glider's father / Vera's maternal grandfather), who passed away before Vera was born. A gentle ghost working in the **Cottage Basement** who never got to meet Vera alive, responsible for player and **Mouse Helper** upgrades. Unlocks on **Day 11** (after Year 1 Day 10), preceded by one warm folded note left in the **Mushroom Cottage** inviting Vera down in a couple of days. Known only as **the Tinkerer** until he researches the **Hot Air Balloon** for Vera, when his name (**Kevin**) is revealed.

## 1.2 Core Cozy Accessibility Pillars

- **Purely Additive Progression:** Every upgrade feels rewarding without punishing earlier setups. Nothing the player plants is permanently destroyed.
- **No Wind-Drift Penalties:** Wild **Dandelions** always yield full **Dandelion Tufts**. **Dandelion Seedbeds** are a feel-good upgrade that accelerate growth and stack yield multipliers cleanly.
- **Simple Binary Hydration:** Connect a **Water Pump** (placed adjacent to any stream, pond, or river) via **Fungal Aqueducts** to a Tier III **Dandelion Seedbed**. If connected, it is hydrated—no water-pressure math, pump caps, or pipe bottlenecks.
- **All-Purpose Generalist Mouse Helpers:** No micromanaged job roles or specialized huts. Every **Mouse Helper** automatically harvests nearby plants, trees, granite, and geodes, fertilizes seedbeds, feeds **Processors** and **Fabricators**, and hauls goods to **Barrels**. Upgrades apply globally to all **Mouse Helpers**.

## 1.3 Canonical Terminology Glossary

All design documents, dialogue, UI strings, and new code content must use these exact canonical terms:

| Concept | Canonical Term | Notes / Deprecated Terms to Avoid |
|---|---|---|
| **Game Title** | *Let's Grow Dandelions* (LGD) | — |
| **Protagonist** | **Vera** | 10-year-old girl in a coma. Avoid legacy code name *Hana* in all prose and UI. |
| **Mother NPC** | **Glider** | Nurse in real life. |
| **Father NPC** | **Bucee** | Software engineer in real life; beaver shopkeeper. |
| **Brother NPC** | **Elias** | First human NPC; arrives Fall 30, Year 1 (Day 47). |
| **Tinkerer NPC** | **The Tinkerer** *(**Kevin** after Hot Air Balloon research)* | Located in the Cottage Basement. Call him **the Tinkerer** in dialogue, UI, and prose until he researches the **Hot Air Balloon** for Vera, when his name (**Kevin**) is revealed. |
| **Helper Creatures** | **Mouse Helpers** (singular: **Mouse Helper**) | Avoid *Rat Helpers*, *Helper Rats*, *Rats*, or *Mice Helpers*. |
| **Helper Housing** | **Mushroom Mouse Hut** | Plural: **Mushroom Mouse Huts**. Avoid *Helper Housing* or *Mouse Huts* as official building names. |
| **Home Base** | **Mushroom Cottage** | Avoid *Mushroom Home*, *Mushroom House*, or plain *the cottage*. |
| **The Tinkerer's Workshop** | **Cottage Basement** | Accessed via an interior door in the **Mushroom Cottage**, 6 steps down. |
| **Mushroom Resource** | **Shrooms** (singular: **Shroom**) | Avoid *Mushroom* / *Mushrooms* as item names. |
| **Core Crop / Currency** | **Dandelion** (plant) / **Dandelion Tufts** (harvested resource) | Always capitalize **Dandelion Tufts** in costs and recipes (avoid bare *Tufts*). |
| **Bucee's Shop** | **Bucee's Store** | Avoid *Trader*, *Trader building*, or *Trader Shop*. |
| **Processing Stations** | **Processor**, **Fabricator** | — |
| **Storage Container** | **Barrel** (plural: **Barrels**) | — |
| **End-Game Monument** | **Dandeloon** | Avoid *The Dandeloon* as a proper noun; use "the **Dandeloon**" in prose. |
| **Farming Plot** | **Dandelion Seedbed** | Upgrades: **Sprout Cluster** (Tier I), **Deep-Root Network** (Tier II), **Golden Canopy & Hydro-Aerated Seedbed** (Tier III). |
| **Hydration Tools** | **Water Pump**, **Fungal Aqueduct**, **Willow Wrench** | Underground pipes are **Fungal Aqueducts**. |
| **Processed Goods** | **Dandelion Fiber**, **Wish Block**, **Wish Fertilizer**, **Super Wish Nectar**, **Dandelion Infusion Tea**, **Metal Parts**, **Scrap Ore**, **Wish Shards**, **Mycelial Relay**, **Echo Petals** | Always use full **Dandelion Infusion Tea** (avoid shortened *Infusion Tea*). |
| **Eastern Zone** | **Elias's Playground** | 700-tile radius landmass east of the main island. |
| **Elias Minigames** | **Turn-Based Protection Battler** (Fall 30 / Day 47), **Companion Chess** (Age 6) | Avoid *Defense Minigame* or *Battler minigame*. |
| **Helper Side Arc** | **The Mouse Union**, **Barnaby** (acorn-capped mouse), **Mouse Hats**, **Mouse Scarves** | Avoid *Rat Union* or *Rat Hats*. |

## 1.4 World Layout & Concentric Exploration Zones

The core world is a **1,000-tile radius** circular island surrounded by ocean, with a dedicated **700-tile radius** eastern zone reserved for **Elias's Playground** (unlocked on Fall 30, Year 1 / Day 47):

1. **Inner Base Sanctuary (0–150 Tile Radius):** Centered on the **Mushroom Cottage**. A gentle, winding stream borders the sanctuary to the west, offering cozy aesthetics and an accessible early-game fresh water source for basic crafting and early Tier III hydration without cluttering the living area.
2. **Mid-Game Exploration Ring (150–400 Tile Radius):** Features natural pond clusters and **Mossy Granite** outcrops. Encourages outward expansion for automated mining (**Stone** + **Scrap Ore**) and bulk water extraction via **Mouse Helper** routes and **Fungal Aqueduct** networks.
3. **Outer Wilderness (400–1,000 Tile Radius):** Contains major river arteries, outer beaches, and glowing **Geode** clusters (**Stone** + **Wish Shards**) to fuel late-game production while keeping heavy automation away from the central sanctuary.
4. **Elias's Playground (700-Tile Radius Eastern Realm):** Restricted until **Fall 30, Year 1 (Day 47) at 6:00 AM**. Houses **Elias**, late-game mineral nodes, and the companion minigame spaces.

## 1.5 Player Controls & Building Mechanics

- **Core Movement:** Vera stays centered on screen; `WASD` moves; holding `Shift` sprints; mouse cursor handles UI, crafting, and interactions.
- **Mass Tile Fill:** Holding `Shift` while equipping a placeable item enables multi-tile area placement.
- **Two-Click Bounding Box:** Uses a 2-click rectangular drag selection (similar to *Satisfactory*) for batch structure or seed placement.

## 1.6 Time, Calendar & Save Systems

- **Daytime Cycle:** Each in-game day spans **10 minutes** of real time and is **always daytime** (**6:00 AM – 6:00 PM**, 50 real seconds per in-game hour), with subtle warm lighting shifts from morning to midday to golden afternoon—never turning dark or night.
- **Seasons & Weekdays:** A **122-day year** divided into **Winter (31 days)**, **Spring (30 days)**, **Summer (31 days)**, and **Fall (30 days)**. Weekdays follow the standard 7-day order (**Mon → Tue → Wed → Thu → Fri → Sat → Sun**), rolling continuously across seasons and advancing by +3 weekdays each year. Year 1 starts on **Summer 15 (Monday, Day 1 — Glider's Birthday)**, placing **Fall 30 (Friday, Day 47)** as **Elias's** arrival.
- **In-Game Calendar:** Physical calendar object inside the **Mushroom Cottage** displaying NPC birthdays (**Glider** Summer 15, **Bucee** Spring 17, plus **Elias** Fall 30 added after arrival) and seasonal holidays:
  - **Winter:** **Christmas Day** (Winter 25), **New Year's Day** (Winter 31).
  - **Spring:** **Resurrection Day** (2nd Sunday of Spring), **Remembrance Day** (Last Monday of Spring).
  - **Summer:** **Independence / Midsummer Day** (Summer 4).
  - **Fall:** **Harvest Opening** (1st Monday of Fall), **Thanksgiving / Gratitude Day** (4th Thursday of Fall), **Hallow's Eve** (Fall 30 — shared with **Elias's** Arrival / Birthday).
- **Save System:** Autosaves automatically at the **start of every new day cycle** (6:00 AM rollover); manual saves available anytime via the pause menu.

## 1.7 User Interface (UI) Architecture

- **Herbarium:** Interactive physical field book organized into three tabs — **Field Notes**, **People**, and **Memories** — with text search and cross-links. **Field Notes** are physical notes found in the world that unlock convenience buildables and alternate/more efficient recipes (such as **STUART**, **BOB**, and improved **Processor** recipes). **People** tracks NPC profiles, schedules, and keepsakes. Completing milestones unlocks **Pressed Memory Entries** that grant permanent inventory slots and blueprints.
- **Inventory System:** Expandable right-side slide-out drawer starting with **20 base slots** plus dedicated **Augment Slots**.
- **Build Menu & Hotbar:** Expandable left-side panel with fast search bar, plus a bottom `1–0` numeric hotbar for rapid field use.
- **Map & Navigation (`M`):** Displays the 1,000-tile main island and 700-tile eastern **Elias's Playground** under Fog of War, with custom and objective waymarks rendered on the HUD border.

---

# 2. Characters & Schedules

## 2.1 Character Profiles

### Vera (Protagonist)
- 10-year-old girl currently in a coma; retains memories of her parents and their advice.
- Wakes up inside the **Mushroom Cottage** and gathers **Dandelion Tufts** (wishes) to build and expand her dream world.

### Glider (Mother)
- Vera's mother; alive in the real world and works as a nurse. **Birthday:** Summer 15 (Day 1, Year 1 — Monday).
- Located in the **Mushroom Cottage**. Gifts Vera her starting **3 Dandelion Tufts** and provides core early-game quests (*Getting Started*, *Shrooms & Mushroom Mouse Huts*, *Trees & Acorns*, *The Processor*, *The Fabricator*).
- **Schedule:** Mon–Sat, **6:00 AM – 6:00 PM**. Unavailable Sundays (leaves a celebratory note/moment on Resurrection Day). Absent **Fall 29 (Day 46)**. During **Elias's** first year (122 days), takes 30-minute non-interactable feeding pauses every 2–3 in-game hours (relaxes as **Elias** grows).

### Bucee (Father)
- Vera's father; works from home as a software engineer; appears as a beaver. **Birthday:** Spring 17.
- Arrives **1 day after finishing the first arc (*The Processor* quest)** at the next 6:00 AM rollover. Operates **Bucee's Store** and leaves concise developer-style **Dad's Notes** across the island.
- **Schedule:** Weekdays **2:00 PM – 6:00 PM**; Weekends, Holidays, and Birthday (Spring 17) **7:00 AM – 5:00 PM**.
- **Car Sale (`max(Day 10, bucee_arrival_day + 5)`):** Sells his car in the real world and switches to commuting by bicycle and metro. Weekday hours shift to **3:00 PM – 6:00 PM**, and a purchasable **Bicycle** is added to **Bucee's Store**. Absent **Fall 29 (Day 46)**.

### Elias (Brother)
- Vera's younger brother, born after she entered her coma; the game's **first human NPC**. **Birthday:** Fall 30 (shared with **Hallow's Eve**).
- Arrives on **Fall 30, Year 1 (Day 47, Friday) at 6:00 AM** after **Glider** and **Bucee's** 1-day absence (**Fall 29 / Day 46**), unlocking **Elias's Playground**.
- Ages naturally over time with distinct life-stage sprites.
- **Turn-Based Protection Battler (Fall 30 / Day 47):** Vera protects **Elias** against age-evolving enemies (*Diapers*, *Pacifiers* → *Homework*, *Bullies*). Vera's level reflects sibling relationship (easier EXP while **Elias** is young). **Elias** gains 1 level per in-game year (122 days), starting at a 1% chance per turn to deal 1 damage as a newborn.
- **Companion Chess (Age 6):** Starts around **400 ELO**, scales with matches and age (peak growth around age 12), capping around **1600 ELO**.

### The Tinkerer (Kevin — Name Revealed Later)
- **Bucee's** late father-in-law (**Glider's** father / **Vera's** maternal grandfather), who passed away before Vera was born. A gentle, slightly translucent ghost who never got to meet Vera alive, now tinkering in the **Cottage Basement** (accessed via an interior door in the **Mushroom Cottage**, 6 steps down).
- **Basement Buildup & Unlock:** Locked Days 1–10. After the **Mushroom Cottage** is built, one single warm folded note rests inside, gently inviting Vera to come down to the basement in a couple of days. Unlocks on **Day 11** (after Year 1 Day 10).
- **Name Reveal:** Referred to solely as **the Tinkerer** until he researches the **Hot Air Balloon** for Vera, at which point his name (**Kevin**) is revealed.
- Responsible for player and **Mouse Helper** upgrades (efficiency upgrades, **Spore-Pouch Logistics**, player augments, and workshop improvements).
- **Research Projects:**
  - **BOB** (*Breaker of Buildings*) — A researchable robot built to help break down and clear buildings.
  - **STUART** (*Storage That's Universally Available, Right There*) — A researchable universal storage system.
  - **Hot Air Balloon** — Research milestone that reveals the Tinkerer's name (**Kevin**).

## 2.2 Master NPC Schedule & Availability Matrix

| Character | Location | Base Days & Hours | Schedule Modifiers & Event Exceptions |
|---|---|---|---|
| **Vera** | **Mushroom Cottage** (spawn) | Always active (Player) | Always-daytime cycle runs 10 real-world minutes (6:00 AM – 6:00 PM). |
| **Glider** | **Mushroom Cottage** | Mon – Sat: 6:00 AM – 6:00 PM | Unavailable on Sundays. Absent **Fall 29 (Day 46)**. During **Elias's** Year 1 (122 days), takes 30-min non-interactable feeding pauses every 2–3 in-game hours. |
| **Bucee** | **Bucee's Store** *(1 day post-Arc 1)* | Weekdays: 2:00 PM – 6:00 PM<br>Weekends / Holidays / Birthday: 7:00 AM – 5:00 PM | Car Sale (`max(Day 10, arrival + 5)`): Weekday hours shift to **3:00 PM – 6:00 PM**; **Bicycle** added to store. Absent **Fall 29 (Day 46)**. |
| **Elias** | **Elias's Playground** *(Fall 30 / Day 47+)* | Daily: All Day | Unlocks at 6:00 AM on **Fall 30, Year 1 (Day 47)**. Hosts **Turn-Based Protection Battler** (Fall 30 / Day 47) and **Companion Chess** (Age 6). |
| **The Tinkerer** *(**Kevin** post-Hot Air Balloon)* | **Cottage Basement** | Always in workshop *(Day 11+)* | Gentle ghost (Glider's father / Vera's late grandfather). Locked Days 1–10 behind one warm folded note in the **Mushroom Cottage**. Name (**Kevin**) is revealed only after he researches the **Hot Air Balloon**. |

## 2.3 NPC Birthdays & Permanent Keepsake Buffs

| Character | Birthday | Keepsake Reward | Permanent Buff |
|---|---|---|---|
| **Glider** | Summer 15 *(Day 1, Yr 1)* | **Nurse's Thermos** | Cozy stamina / comfort keepsake buff |
| **Bucee** | Spring 17 | **Refactor Patch** | +15% **Processor** crafting speed |
| **Elias** | Fall 30 *(Hallow's Eve)* | **Paper Crown** | Bonus Sibling EXP gain |

---

# 3. Systems, Structures & Recipes

## 3.1 Core World Resources & Mouse Helpers

- **Dandelions / Dandelion Tufts:** Core resource and wish currency; wild **Dandelions** always give full yield.
- **Trees & Acorns:** **Acorns** take 30 seconds per growth stage; mature trees yield **3 Wood**.
- **Shrooms:** Foraged and quest-rewarded; used for **Mushroom Mouse Huts**, **Bucee's Store**, **Wish Fertilizer**, and late-game builds.
- **Mouse Helpers:** Generalist automation companions housed in **Mushroom Mouse Huts**. Automatically harvest plants, trees, **Mossy Granite**, and **Geodes**, fertilize **Dandelion Seedbeds**, feed **Processors** and **Fabricators**, and haul to **Barrels**, resting at their **Mushroom Mouse Hut** when idle.

## 3.2 Structure Catalog

| Structure Name | Category | Construction Cost | Primary Function |
|---|---|---|---|
| **Mushroom Cottage** | Core / Spawn | Initial (Pre-built) | Player spawn, houses **Glider**, contains calendar, leads 6 steps down to **Cottage Basement**. |
| **Cottage Basement** | Workshop | Initial (Interior door) | Houses **the Tinkerer** for player and **Mouse Helper** upgrades. |
| **Mushroom Mouse Hut** | Helper Housing | 50 Shrooms | Houses **Mouse Helpers** and anchors automated routines. |
| **Barrel** | Storage | 20 Wood | Storage accessible by Vera and **Mouse Helpers**. |
| **Processor** | Processing | 40 Wood, 10 Stone, 200 Dandelion Tufts | 1-to-1 transmutations and intermediate dandelion/mineral processing. |
| **Bucee's Store** | Commerce | 100 Wood, 40 Stone, 1,000 Dandelion Tufts, 200 Shrooms | 6 deterministic daily stock slots. |
| **Fabricator** | Advanced Crafting | 100 Wood, 20 Stone, 600 Dandelion Tufts, 20 Acorns | Advanced tools, consumables, and late-game components. |
| **Dandelion Seedbed** | Agriculture | 15 Wood, 50 Dandelion Tufts | 2×2 plot; +100% growth speed; supports Density Upgrades. |
| **Water Pump** | Hydration | 20 Wood, 10 Stone, 5 Dandelion Fiber | Placed next to fresh water to feed **Fungal Aqueducts**. |
| **Fungal Aqueduct** | Hydration | 2 Dandelion Fiber (per segment) | Underground pipe routing water up to 30 tiles. |
| **Dandeloon** | End-Game Monument | 1,000 Wood, 40 Stone, 1,000,000,000 Dandelion Tufts, 4 Shrooms, 20 Metal Parts | Ultimate late-game wish monument. |

## 3.3 Dandelion Farming Progression, Hydration & Bulk Logistics

### Seedbed Density Upgrades
| Tier | Name | Research / Upgrade Cost | Effect |
|---|---|---|---|
| **Base** | **Dandelion Seedbed** | 15 Wood, 50 Dandelion Tufts | 2×2 organized plot; +100% growth speed. |
| **Tier I** | **Sprout Cluster** | 500 Dandelion Tufts, 50 Wood | **2×** yield; **25%** faster growth. |
| **Tier II** | **Deep-Root Network** | 5,000 Dandelion Tufts, 200 Wood, 50 Stone | **5×** yield; **50%** faster regrowth. |
| **Tier III** | **Golden Canopy & Hydro-Aerated Seedbed** | 50,000 Dandelion Tufts, 1,000 Wood, 300 Stone, 20 Water Pumps | **10×** base yield; **75%** faster growth. Doubles to **20×** when connected to **Continuous Water Supply** + **Wish Fertilizer**. |

### Hydration Infrastructure
- **Water Pumps** sit adjacent to streams, ponds, or rivers; **Fungal Aqueducts** route water up to 30 tiles underground (binary connected = hydrated).
- Equipping the **Willow Wrench** toggles the subsurface pipe and flow overlay.

### Bulk Logistics & Storage Compression
1. **Tier I — Wish Crate Compression:** **Barrels** stack up to **10,000** agricultural items per slot.
2. **Tier II — Spore-Pouch Logistics:** **Mouse Helpers** move **2×** faster and carry **50 items** per trip.
3. **Tier III — Mycelial Network Storage:** **Mycelial Relays** link all **Barrels** globally across all storage, **Processors**, and **Fabricators**.

## 3.4 Salvage & Mineral Loop

- **Mossy Granite (150–400 tile ring):** Regenerates over time; yields **Stone** + **Scrap Ore** (2 Scrap Ore + 1 Wood → 1 **Metal Part** in 10s).
- **Geodes (400+ tile ring):** Regenerates over time; yields **Stone** + **Wish Shards** (used for **Super Wish Nectar** and **Mycelial Relays**).

## 3.5 Comprehensive Processing & Recipe Directory

| Item Name | Facility | Ingredients | Output | Craft Time | Utility |
|---|---|---|---|---|---|
| **Basic Transmute** | Processor | 1 Raw Material | 1 Refined Material | Variable | 1-to-1 resource conversion. |
| **Dandelion Fiber** | Processor | 10 Dandelion Tufts | 1 Dandelion Fiber | 5s | Thread for hydration, tools, and helper gear. |
| **Metal Parts** | Processor or Fabricator | 2 Scrap Ore, 1 Wood | 1 Metal Part | 10s | Structural metal for **Willow Wrench** and **Dandeloon**. |
| **Wish Fertilizer** *(Tier I)* | Processor | 50 Dandelion Tufts, 2 Shrooms | 3 Wish Fertilizer | 10s | Triples **Dandelion Seedbed** yield for 1 day (10 min). |
| **Super Wish Nectar** *(Tier II)* | Processor / Fabricator | *(Uses Wish Shards + Wish Fertilizer)* | Super Wish Nectar | TBD | Instant crop maturity + max yield for 2 days (20 min). |
| **Wish Block** | Processor | 1,000 Dandelion Tufts | 1 Wish Block | 15s | Compressed **Dandelion Tufts** for storage and framing. |
| **Dandelion Infusion Tea** | Fabricator | 20 Dandelion Tufts, 1 Shroom, 1 Acorn | 1 Dandelion Infusion Tea | 20s | +50% speed and 2× manual pickup radius for 1 day (10 min). |
| **Willow Wrench** | Fabricator | 15 Wood, 5 Dandelion Fiber, 2 Metal Parts | 1 Willow Wrench | 30s | Hotbar pipe-laying tool & subsurface overlay toggle (non-stackable). |

## 3.6 Herbarium Tabs, Field Notes & Memory Entries

The **Herbarium** is streamlined into three tabs:
- **Field Notes:** Physical notes discovered in the world and collected into the Herbarium. Reading/collecting a Field Note unlocks convenience buildables, alternate recipes, or efficiency upgrades — for example, the **STUART** field note, the **BOB** field note, and **Processor** recipe notes (alternate ingredients or improved efficiency).
- **People:** Profiles, live schedules, birthdays, and keepsakes for characters Vera meets (**Glider**, **Bucee**, **the Tinkerer / Kevin**, **Elias**, **Barnaby**).
- **Memories (Pressed Memory Entries):** Story chapters unlocked as Vera progresses through the world, granting permanent inventory slots and blueprints.

| # | Memory Entry | Chapter Theme | Rewards | Memory Echo |
|---|---|---|---|---|
| **1** | *Blowing on a Wish* | Sanctuary Meadow | +2 Inventory Slots, **Dandelion Seedbed** blueprint | Mom teaching Vera to make a wish on a dandelion in the park. |
| **2** | *Warm Tea & Bandages* | Cozy Remedies | +2 Inventory Slots, global **Auto-Fertilize** for **Mouse Helpers** | Lavender soap, a smoothed blanket, and Glider humming. |
| **3** | *Click-Clack Keyboard* | Workshop Basics | +2 Inventory Slots, **Dandelion Fiber** recipe | Dad typing softly on his laptop in a quiet room. |
| **4** | *Two Wheels in the Driveway* | Mid-Game Ring | +4 Inventory Slots, **Metal Parts** recipe | Dad steadying Vera's bike and promising to commute on two wheels. |
| **5** | *Rain on the Windowpane* | Subsurface Flow | +4 Inventory Slots, **Spore-Pouch Logistics** | Raindrops tapping glass, blending into a quiet room's steady rhythm. |
| **6** | *Stories Under the Covers* | Outer Wilderness | +4 Inventory Slots, **Mycelial Network Storage** | Mom reading a storybook aloud while Vera rests. |
| **7** | *A Tiny Moon in a Snowglobe* | Shoreline Echoes | +2 Inventory Slots, **Wish Lantern** decor | Fuzzy ultrasound photo beside the bed (adapts to baby footprint post-Fall 30 / Day 47). |
| **8** | *Little Fingers* | Elias's Playground | +2 Inventory Slots, +10% Sibling EXP | A tiny warm hand wrapping around Vera's thumb. |
| **9** | *Checkmate, Big Sis* | Growing Up (Chess Age 6+) | +2 Inventory Slots, **Wooden Chess Set** decor | Wooden chess pieces clacking on a tray table. |
| **10** | *A Field of Golden Wishes* | Master Herbarium / Dandeloon | Golden Herbarium Cover & Ending Keepsake | Quiet twilight-gold light across a still room; Mom and Dad holding hands in peace as they finally let Vera go. |

## 3.7 Calendar Rhythms & Bucee's Store Rotations

- **Winter (31 days) — Cozy Hearth & Wish Snow:** **Dandelion Infusion Tea** lasts 2× longer (2 days / 40 min); warm lantern decor in **Bucee's Store**. Holidays: **Christmas Day** (Winter 25), **New Year's Day** (Winter 31).
- **Spring (30 days) — Golden Bloom Days:** +50% **Dandelion Tuft** yield + seasonal garden decor in **Bucee's Store**. Holidays: **Resurrection Day** (2nd Sunday), **Remembrance Day** (Last Monday).
- **Summer (31 days) — Sunbeam Fireflies:** Late-afternoon golden-hour fireflies grant speed sparkle and bonus **Echo Petals**. Holidays: **Independence / Midsummer Day** (Summer 4).
- **Fall (30 days) — Acorn Harvest:** Mature trees drop 2× **Acorns**; **Mouse Helpers** wear tiny leaf hats and move 25% faster. Holidays: **Harvest Opening** (1st Monday), **Thanksgiving / Gratitude Day** (4th Thursday), **Hallow's Eve** (Fall 30, shared with **Elias's** Arrival / Birthday).
- **Bucee's Store (6 Slots, Deterministic Seed `world_id + current_day`):**
  - Slots 1–2: Materials & Utility (**Wood**, **Stone**, **Shrooms**, **Acorns**, **Wish Fertilizer**).
  - Slots 3–4: Cozy Decor (**Wish Lantern**, **Mushroom Stool**, **Wooden Fence**, **Stepping Stones**, **Flower Barrel**, **Park Bench**).
  - Slot 5: Rare / Seasonal (**Mouse Hats**, **Echo Petals**, **Wish Shards**, guaranteed themed item on Holidays).
  - Slot 6: Milestone / Permanent (**Bicycle** after Car Sale on `max(Day 10, bucee_arrival_day + 5)`, Keepsake Displays; falls back to bonus Decor).
  - *Godot Implementation Plan:* Add `DECOR` to `BuildableItem.BuildableType`, add `Decor`/`Augment` categories to `InventoryItem`, create `ShopItemEntry` (`.tres`) + `ShopManager` autoload + `shop_panel.tscn`, and start with a 12-asset decor/rare sprite pack aligned to `master_palette.gpl`.

---

# 4. Quests, Timeline & Dialogue

## 4.1 Design Principle: Player-Paced & Calendar-Interruptible

Progression quests and optional side arcs are **never locked to fixed day numbers**. Only real-world beats (Bucee's Car Sale, Fall 29 Absence, Fall 30 Elias's Arrival, Holidays, Birthdays) are calendar-anchored. Active quests pause cleanly during calendar events with zero lost progress, major cutscenes take turn-in priority, and shoreline/prep flavor adapts post-Fall 30 (Day 47).

## 4.2 Chronological Phases

1. **Phase 1 — Awakening & Core Survival (Arc 1):** Intro dialogue in **Mushroom Cottage** on **Summer 15, Year 1 (Monday, Day 1)** (Vera receives **3 Dandelion Tufts** from **Glider**) → *Getting Started* (controls + **Herbarium**) → *Shrooms & Mushroom Mouse Huts* (50 **Shrooms** → unlocks **Mouse Helpers**) → *Trees & Acorns* (**Acorns** → **Wood** → **Barrel**) → *The Processor* (unlocks **Processor** and finishes Arc 1).
2. **Phase 2 — Father's Arrival & Trade Expansion:** **Bucee** arrives **1 day after Arc 1 is finished** (next 6:00 AM rollover, unlocking **Dad's Notes**) → *Setting Up Shop* (build **Bucee's Store**).
3. **Phase 3 — Dynamic Shifts & Advanced Crafting:** *Event: Bucee's Car Sale* (`max(Day 10, bucee_arrival_day + 5)`; weekday hours shift to 3:00–6:00 PM; **Bicycle** stocked) → *The Fabricator* (build **Fabricator**).
4. **Phase 4 — Life & Growth (Fall 29–30 / Days 46–47+):** *Event: One-Day Absence* (**Fall 29 / Day 46**) → *Event: Elias's Arrival & Hallow's Eve* (**Fall 30 / Day 47** at 6:00 AM cutscene unlocks **Elias's Playground**, **Glider** Year 1 feeding pauses, **Turn-Based Protection Battler**, and **Companion Chess** at Age 6).
5. **Phase 5 — Endgame Goal:** *Master Quest: Constructing the Dandeloon* (1,000 Wood, 40 Stone, 1,000,000,000 Dandelion Tufts, 4 Shrooms, 20 Metal Parts).

## 4.3 Milestone-Driven Mid-Game Quests (Anytime Pace)

| Quest Name | Trigger & Giver | Objectives | Rewards |
|---|---|---|---|
| **Out Beyond the Stream** | **Bucee's Store** built (**Bucee**) | Discover Pond Cluster + **Mossy Granite** past 150-tile ring. | **Dandelion Seedbed** blueprint + Granite **Herbarium** entry. |
| **Roots Run Deeper** | First **Dandelion Seedbed** placed (**Glider**) | Build 4 Seedbeds, craft **Dandelion Fiber** & **Wish Fertilizer**, upgrade 1 to Tier I. | Global **Auto-Fertilize** for **Mouse Helpers** + Cultivation chapter. |
| **Plumbing the Dream** | **Fabricator** + first Granite mined (**Bucee**) | Refine **Metal Parts**, craft **Willow Wrench**, connect **Water Pump** + **Fungal Aqueducts** to Tier III Seedbed. | **Wish Crate Compression** + **Spore-Pouch Logistics** (via **the Tinkerer**). |
| **The Mycelial Web** | Outer Wilderness or first **Wish Block** (**Glider** & **Bucee**) | Harvest **Geodes**, craft 3 **Mycelial Relays**, link Outer **Barrel**, produce 10 **Wish Blocks**. | **Mycelial Network Storage** + **Dandeloon** blueprint. |
| **Lanterns on the Shore** | Discover Eastern Shoreline (Anytime) | Place 3 **Wish Lanterns** on eastern shore + collect 5 **Echo Petals**. | Foreshadowing before Fall 30 (Day 47) / path lighting after Fall 30 (Day 47). |

## 4.4 Optional Story Plots & Side Arcs

- **Dad's Dev-Log Scavenger Hunt** *(Processor unlocked)*: 10–12 numbered **Dad's Notes** shifting from terse dev notes to hospital-bedside messages. Rewards **Developer Duck** decor + permanent +10% crafting speed.
- **The Missing Sunday** *(West Stream on any Sunday post-Bucee's Store)*: Return **Glider's** Stethoscope Charm. Unlocks **Chamomile-Dandelion Tea** and **Restful Cushion** (cozy-advance to next day).
- **The Mouse Union / Naming Your Helpers** *(5+ Mushroom Mouse Huts built)*: **Barnaby** (acorn-capped mouse) requests cozy decor. Unlocks **Mouse Hats** & **Mouse Scarves**, helper naming, and faster rest recovery.
- **Messages in the Tide** *(Any outer beach tile)*: Glowing shore bottles (max 1 active, never expiring) carrying echoes from outside Vera's coma, displayed in the **Mushroom Cottage** as Memory Keepsakes.
- **Big Sister Prep / Welcome Corner** *(Fabricator + Eastern Shore)*: Craft a **Welcome Crib / Toy Chest**. Grants Vera Relationship Level 2 with **Elias** at launch (pre-Fall 30 / Day 47) or +1 Relationship Level and Playground toy corner (post-Fall 30 / Day 47).
