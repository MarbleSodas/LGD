---
title: "LGD — Game Design Document"
project: LGD
status: "Rebuild draft — canon integrated, systems reconciled"
date: 2026-11-11
supersedes: "LGD — Master Game Design Document (Google Drive, 2026-11-10)"
canon_sources:
  - "LGD — Character Profiles (Google Drive)"
  - "LGD Story (Google Drive)"
  - "Lets Grow Dandelions (Google Drive)"
baseline_commit: "706ea09"
engine: "Godot 4.7, GL Compatibility, GDScript"
viewport: "1024×512 reference, 1152×648 window override"
---

# LGD — Game Design Document

> [!IMPORTANT] What this document is
> This is the rebuilt design document. The systems spine from the previous draft survives; the narrative scaffolding does not. The canon documents settle who the game is about: **Vera**, a twelve-year-old girl inside a dream her father built, guided by her mother wearing a squirrel's shape. The cozy loop is not a frame around the story — it is the mother's strategy.
>
> Every system below is judged by one question: **does it serve the sentence "a girl is being kept gently busy inside a world her father made"?**
>
> **How to read the state markers.** This is a design document for a game that does not yet exist, so most sections mix what is built with what is planned. Use the markers:
>
> - **✅ Built** — verified against the repository at `706ea09`. You can trust it.
> - **🟡 Partial** — exists but is narrower or safer than this design.
> - **🧭 Target** — specified here, not yet implemented. May be Phase 0 or Phase 1; the milestone is named inline.
>
> A row without a marker in a table is a **target number**, not a built one. If a claim is marked 🧭 and a milestone task below says "add it", the task is the plan and the row is the goal — do not read the row as already true.

---

## Document Control

| Field | Value |
|---|---|
| Status | Rebuild draft — canon integrated; systems reconciled; awaiting Eugene's approval |
| Supersedes | `LGD — Master Game Design Document`, Google Drive, 2026-11-10 |
| Canon sources | `LGD — Character Profiles`, `LGD Story`, `Lets Grow Dandelions` |
| Repository baseline | `706ea09` — working tree dirty, see §8.1 |
| Engine | Godot 4.7, GL Compatibility, GDScript |
| Reference viewport | 1024×512; window override 1152×648; canvas_items stretch; expand aspect |
| Art | Cozy storybook pixel art, nearest-neighbor filtering, warm upper-left lighting |
| Design authority | Eugene owns all canon, lore, and final dialogue. This document owns structure and systems. |

### Status legend

| Marker | Meaning |
|---|---|
| **Canon** | Stated by Eugene. Do not contradict. |
| **Proposed** | Drafted to fill a gap. Awaiting a yes or no. |
| **Open** | Deliberately undecided. Do not hard-code the answer into dialogue or art. |
| ✅ Built | Exists in the repository and works |
| 🟡 Partial | Exists but is narrower or safer than this design |
| 🧭 Target | Specified here, not yet implemented |
| 🧭 Target (M1/M2) | Specified here; lands in the named milestone, not before |
| ⚠️ | Known defect, trap, or contradiction |
| `[OPEN: canon]` | Blocking story question; see §9.2 |
| `[TUNE]` | Number pending playtest |
| `[ART GAP]` | Asset not yet produced |

### How to read the canon sections

> [!DANGER] The reading rule
> **Section 1 records what is true. It is not a script.**
>
> The character bible defines three tiers of knowledge:
>
> - **Canon** may be stated by the game.
> - **Proposed** is awaiting a decision.
> - **Open** must never be answered on screen.
>
> Dialogue may only confirm what Vera knows (§1.3). Glider's true identity, the father's authorship, the nature of the world, and the ending are **author knowledge**. They are for the design team. They must never be spoken aloud by a character. If a line states one of those facts directly, rewrite the line as a deflection.

### Naming

| Context | Name | Rule |
|---|---|---|
| Fiction, dialogue, UI, this document | **Vera** | Canon. The protagonist's name. |
| Code identifiers today | **Hana** | Pending rename. Tracked in §8.5. Never partially rename. |
| The squirrel Vera meets | **Glider** | Her cover name. Never "mother" on screen in Acts I–II. |
| Author truth | **the mother** | Design documents only. |
| The absent builder | **the father / the beaver** | Never named on screen. "Someone who lived here" is the in-world attribution. |

> [!WARNING] Hana vs Vera
> The previous GDD, the player scene root, the world scene instance, and both art guides say **Hana**. Fiction now uses **Vera**. The rename is a small, reference-checked code task (§8.5); it is not permission to mix the names in new content. **All new writing uses Vera.**

---

# 1. Canon

## 1.1 Premise

**Canon.** Vera is a girl in a dream-like world. The world is a construction, not a place: her father built it, and built the Processor inside it. Her mother is present inside the dream and can interact with her, but only by keeping the dream coherent enough that Vera is not distressed.

**One sentence.** A girl who cannot remember her name is led through a handmade dream by her mother pretending to be a squirrel, in a world her father built and never explained.

**Dramatic question.** Not "will she escape" but **"how much can she bear to understand?"**

**Tone consequence.** The cozy loop is not a distraction from the story — it is the mother's strategy. Gardening, building, hauling: every chore is a way of keeping Vera's attention on something harmless for one more day.

## 1.2 The three rules of the dream

These govern every scene. They are also the rules the player slowly learns.

| Rule | Statement | Design consequence |
|---|---|---|
| **R1** | The world must keep making sense. Contradictions are emergencies. | Glider redirects, re-frames, or sends Vera on an errand the moment a seam shows. No seam is ever left open in front of Vera. |
| **R2** | Authorship stays hidden. The world's maker is never named. | Dad's work is attributed to "someone who lived here", "the old machine", "the way things grow here". Never "my husband", never "your father". |
| **R3** | Every oddity is a clue. Nothing is decorative. | The grid, the regrowing resources, the Processor's maker's mark — all foreshadowing. If an oddity exists, it must pay off; if it pays off, it must be missable. |

**Proposed corollary — coherence is a resource.** The more Vera pushes at a contradiction, the harder Glider works to smooth it. The visible tell: Glider repeats herself, over-explains, or changes the subject with an offer. This is never a failure state or a meter — it is a texture.

## 1.3 Vera — protagonist

**Canon.** Main character. In the dream world. Does not remember her name at the start.

| Attribute | Value |
|---|---|
| Role | Player character, the camera, the only person who can change the world |
| Age | **12** (answered 2026-11-10) |
| Wants, surface | To understand where she is and how to get home |
| Wants, real | To be somewhere her father's absence is explainable |
| Fear | That she is the reason something is wrong |
| Flaw | She gathers information the way her father taught her — methodically, relentlessly — which is exactly what the dream cannot survive |

### What Vera knows

This is the ceiling. Dialogue may confirm these and no more.

- She fell asleep and woke here.
- She cannot remember her name.
- Her dad used to tell her: stay calm, gather information first.
- Glider is friendly and helps her.
- The world has rules she is learning: plant, build, store, process.

### Voice

Plain, practical, a little formal. She repeats adult maxims she has heard. Short questions, no monologues, never sarcastic. Her humour is accidental. When frightened she gets quieter and more precise, not louder.

**Canon sample:** "Dad always tells me to stay calm and gather some information first." That is the whole character in one line: she copes by collecting facts.

### Arc

| Stage | Surface | Player inference |
|---|---|---|
| Start | "I'm lost." | The player is with her. |
| Early | "This place is strange but kind." | Something is being managed. |
| Mid | "Glider is hiding something." | Glider is protecting her. |
| Late | "My dad made this." | Her mother is inside it with her. |
| End | **Open.** | The player should know more than Vera, and feel the gap. |

## 1.4 Glider — the mother

**Canon.** Glider is Vera's mother from the real world, interacting with her inside the dream. She is careful — "careful-ish" — to keep the dream making sense so Vera is not distressed.

### What Vera sees, and what is true

| Vera sees | What is true |
|---|---|
| A squirrel called Glider who talks a lot | Her mother, wearing a shape she chose |
| A helpful local who knows the area | A woman managing a constructed world in real time |
| Calls her "Sweetie" constantly | A mother's endearment slipping through the cover |
| Hesitated before giving her name | She almost said her own name |
| Gives chores, quests, errands | She is giving Vera something safe to do |
| "I'll help you get things started around here" | "I'm not leaving you alone in here." |

### The name

**Canon.** The document beat: *"my name's… Glider! Yes, Glider is my name."*

That ellipsis is the most important pause in the game. She nearly said her real name. The over-correction — "Yes, Glider is my name" — is her recovering. This must never be explained on screen in Act I. It is a seed.

**Proposed.** The shape she chose is a flying squirrel, and she never glides. Not because she can't — because gliding is play, and she is working. Optional late beat: Vera notices and asks her to try. Whether she does is **open**.

### The protocol

Authoring rules for every Glider line:

1. Answer questions with questions, or with an errand.
2. Never contradict the world in front of Vera. If Vera is right about a seam, agree, then reframe it as normal.
3. Attribute dad's work to someone else: "Someone built that." "The old machine."
4. Endearments surface under stress. "Sweetie" is not decoration — it is a tell.
5. Never enter the house Vera builds. **Proposed and load-bearing:** the space Vera makes is the one place her mother cannot follow, because it belongs entirely to Vera.
6. Keep the loop going. If Vera stops moving, Glider gives her a task.

### Where she slips

Authored moments, spaced across the game. Each is choice-triggered or quest-triggered, never ambient.

| ID | Slip | Trigger | What Vera reads it as |
|---|---|---|---|
| **G1** | Says "Sweetie" before Vera has told her anything | First meeting | Warmth |
| **G2** | Finishes Vera's sentence | After two or more ASK choices in one conversation | Attentiveness |
| **G3** | Calls the Processor "his", then corrects to "its" | Processor discovery + NOTICE | She knew the maker |
| **G4** | Refuses to cross the cottage threshold | Cottage completion | Politeness |
| **G5** | Portrait breaks for exactly one line | High coherence pressure at Q4 | A trick of the light |

### What she is afraid of

**Open, and it changes the whole ending.**

| Option | Fear | Consequence |
|---|---|---|
| A | Waking. Vera waking means the dream ends and Glider loses her. | The loop is a holding action against morning. |
| B | Remembering. Vera remembering means she learns why she is asleep. | The loop is a delay of a specific fact. |
| C | Being found out. Vera realising her mother is inside it with her. | The loop is a performance that must not break. |
| D | Nothing. She is simply a mother in a bad situation doing her best, and the fear is ours to infer. | The performance stays warm rather than sinister. |

**Recommendation.** Write Acts I–II assuming **D**, so the performance stays warm rather than sinister. Decide A, B, or C only when the ending is written.

## 1.5 The Father — the beaver

**Canon.** Dad leaves the field notes. He appears later as a beaver. He built the Processor. He built the entire dream world. None of this is revealed early.

| Attribute | Value |
|---|---|
| Presence now | Offstage, handwriting only |
| Form later | A beaver — builder, dam-maker, patient, tooth and timber |
| Function | The absent author. Every system is his signature. |
| Reveal timing | **Open.** "Later", per Eugene. |

**Why a beaver.** Beavers build structures that change the shape of a landscape and then leave. That is exactly what he did. The choice is not a joke — it is the thesis. If the game ever shows a dam, the player should feel the whole story click.

### Field note voice

Warm, practical, slightly over-explaining. He teaches by writing things down for a child who asks too many questions. He never mentions the dream.

**Canon sample 1 — On Building.** "A house is just a decision you can stand inside. Pick a flat bit, face it the way the light comes, and start. If you get it wrong, take it apart — wood doesn't mind."

**Canon sample 2 — On Machines.** "Machines are only opinions made out of parts. This one thinks wood should be acorns. It's wrong, but it's consistent, and that's most of what you need."

**Canon sample 3 — On Asking.** "You'll want to know why. Write the question down and keep it in your pocket. Questions keep better than answers."

**Proposed.** Notes are physical pickups placed in authored spots, not quest rewards — so the player can find them out of order and feel the world is older than their playthrough. See §5.5.

## 1.6 The Rat — a mechanism, not a character

**Canon.** The rat is a helper mechanism. It must not have dialogue, quests, a name, a portrait, or an emotional arc.

> [!DANGER] Hard guardrail
> The rat is equipment. It is the player's hands at a distance. If a scene needs the rat to feel something, the scene is wrong.

| Allowed | Not allowed |
|---|---|
| Carry, harvest, deposit, return | Dialogue of any kind |
| Be assigned a zone or task | A name the player chooses |
| Be upgraded for speed or capacity | A quest, a gift, or a backstory |
| UI labels such as "Rat", "Helper", "Assistant" | A journal entry or an ending beat |
| Physical comedy such as an overloaded backpack | Sadness, loyalty, or protest |

**Why this rule exists.** The emotional cast is three people — Vera, her mother, her father. Adding a fourth dilutes the reveal. The rat's job is to make the cozy loop legible so the story has room to breathe.

**As built:** Idle, Move, Harvest, Deposit, ReturnHome. Leave the emotional contract alone. The "Mushroom Mouse Hut" is its housing, not its home.

## 1.7 The dream world

**Canon.** Built by the father. Contains the Processor he built.

### Coherence language

The world is maintained, so imperfection is always repaired rather than decayed.

| Tell | Expression | Glider's cover |
|---|---|---|
| Resources regrow too fast | A node refills within a day | "Things grow quickly here." |
| The grid | Everything sits on 32-pixel cells | Never mentioned; the player just feels it |
| The edge | **Open** — a wall, a fog, a shoreline, a dam | Glider blocks the path with a task |
| Repetition | The same three NPC lines; Glider has "a lot to do today" | Busyness as camouflage |

## 1.8 The Processor

**Canon.** Dad built it.

**Proposed.** It is the single most obviously manufactured piece of furniture in a world of plants and rocks. It should look maintained — oiled, clean, its input slot worn smooth — while everything around it is overgrown. Vera can notice this at any time; Glider calls it "the old machine".

**Proposed maker's mark.** A small beaver-tooth notch on the casing, repeated on the field notes' binding. No text. The player draws the line themselves.

## 1.9 The Herbarium — the lore surface

The design already specifies a Herbarium: a book-shaped UI containing information about plants and what they can be used for, with search and links between recipes, and inventory slots unlocked by filling it. That is the ideal place to hide the truth without a single cutscene.

**Proposed uses:**

- Plant entries are Vera's own writing. Her voice improves as she learns, so the book quietly records her growing confidence.
- Field notes get pressed into it. Dad's pages become Herbarium pages, not a separate codex. **One book, two authors.**
- Entries can change. Late in the game, an entry Vera wrote earlier gains a second line in a different hand. No prompt, no fanfare.
- The Processor appears in the book as a "plant". Categorising it there is a quiet joke and a quiet clue.
- Empty slots stay empty. Do not fill the book. Absence is the point.

## 1.10 The reveal ladder

**Canon constraint.** Everything is hidden from Vera and hinted slowly through story progression. Each rung must be earnable by attention, not gated by a cutscene. A player who ignores it loses nothing; a player who notices gets a chill.

| Rung | Surface | Hint | Artifact | Player infers |
|---|---|---|---|---|
| **L1 — Arrival** | A kind world | It is too tidy; things regrow overnight | Field Note 1, in an adult's handwriting | Someone made this |
| **L2 — Kindness** | Glider helps | She knows what Vera will ask; "Sweetie"; she won't enter the house when one exists | Repeated endearment under stress | She is not a stranger |
| **L3 — Authorship** | An old machine | The Processor is maintained; maker's mark; the "his" slip | Maker's mark and Field Note 2 | Her father was here |
| **L4 — The shape** | A squirrel | A one-line portrait break; the unfinished name | G5 and the replay of the ellipsis | Glider is someone else |
| **L5 — The builder** | **Open** | The dam, the edge, the beaver | **Open** | Her father built all of it |

**Pacing rule.** No two rungs in the same quest. One rung per act, minimum.

## 1.11 Dialogue choices — the hint engine

Choices exist for one reason: to let the player lean on the story without the story ever confirming anything.

### Choice design contract

- **Choices are attention, not plot.** Every path returns to the same beat. No good or bad option, no hidden correct option, no lockout.
- **Three verbs only.** Every choice is an **ASK**, a **TEND**, or a **NOTICE**.
- **Flags record attention, not progress.** `vera_asked_about_dad`, `vera_noticed_processor`. Later scenes reference them quietly. They never gate the ending.
- **Maximum three choices.** More than three turns a conversation into a menu.
- **Silence is a choice.** A fourth, wordless option is always allowed and always safe.

| Verb | Example | Reveals | Effect on Glider |
|---|---|---|---|
| **ASK** | "Where am I?" | Facts Vera wants | Guard up, shorter answers, more deflection |
| **TEND** | "Are you okay?" | Glider's real state | Guard down, she almost slips |
| **NOTICE** | "That machine looks new." | The world's seams | She changes the subject with a task |

### Worked example — the intro, rewritten

> Glider: "Oh, sorry about that Sweetie, what's your name?"
> Vera: "I… don't remember…"
> Glider: "Awww, that's alright Sweetie, my name's… Glider! Yes, Glider is my name."

Choices at the ellipsis:

| Choice | Verb | Glider's reply | Flag |
|---|---|---|---|
| "Who are you?" | ASK | "Just someone who lives here. Now — do you like dandelions?" | — |
| "Are you okay?" | TEND | "Me? I'm— yes. Yes. I'm fine, Sweetie." **Portrait break.** | — |
| "Why did you pause?" | NOTICE | "Pause? I didn't pause. You must be tired." | `vera_noticed_name` |
| "…" | Silence | Glider fills the silence with the dandelion gift. | — |

Three of the four paths produce the same gift. The choice changes what Vera carries out of the scene, not where she goes.

**Proposed optional pressure system.** Three ASK choices in one conversation flips Glider to a "smoothing" variant of her next line. Cosmetic only. Do not build until choice content exists.

## 1.12 Canon status

### Settled

| Question | Answer | Date |
|---|---|---|
| Protagonist name | Vera | 2026-11-10 |
| Vera's age | 12 | 2026-11-10 |
| Is the mother alive in the real world? | Yes | 2026-11-10 |
| Is Dad canon? | Yes — field notes now, beaver later | 2026-11-10 |
| Is Glider canon? | Yes — the mother inside the dream | 2026-11-10 |
| Is the rat a character? | No — mechanism | 2026-11-10 |

### Open

Five questions remain deliberately undecided; they are listed in full in §9.2. Until answered, write every scene so all answers remain possible. Avoid "you're dreaming" and avoid "you're not dreaming". Glider must never lie outright — she deflects. A deflection survives any ending; a lie does not.

---

# 2. Experience

## 2.1 High concept

LGD is a quiet, systems-driven cozy game about making a small patch of a handmade dream habitable. Vera plants, builds, and tends. A rat does the hauling. A squirrel named Glider points toward what is next. Every chore is gentle; every kindness is load-bearing. Progress is measured in mornings that feel easier — and in the player slowly noticing that the world is too tidy to be real.

**Working tagline:** *A small home, grown one quiet day at a time.*

**Design tagline:** *Nothing here is decorative.*

## 2.2 Elevator pitch

You wake in a meadow that is already growing back. A squirrel called Glider gives you three dandelion tufts and something to do. Plant a seed. Build a shelf. Teach a rat which row is theirs. By the end of the week the walk from bed to harvest is shorter, the storage is fuller, and someone else has started leaving the light on for you.

The world is kind. That is the first clue.

## 2.3 Target audience and session shape

| Dimension | Target |
|---|---|
| Audience | Cozy sim / management-lite players; fans of Stardew Valley, Spiritfarer, A Short Hike, Cozy Grove |
| Age | 10+ |
| Session length | 20–45 minutes (one to two in-game days) |
| Vertical slice | 45–90 minutes |
| Full-game target | 8–15 hours |
| Input | Keyboard + mouse, gamepad parity |
| Platform | Desktop first (macOS/Windows/Linux), controller-first UI discipline |
| Monetization | Premium, no live service, no real-time gating |

## 2.4 Emotional tone

- Gentle, tactile, slightly wistful. The world is not hostile; it is **attended**. The fantasy is competence without urgency: the player becomes the person who knows where everything is and who has made the place easier for someone else.
- The undertow is grief and care. The player should feel safe before they feel watched. Warmth first; the management underneath is inferred, never announced.

**Tone rules**

- No fail states, no starvation, no permadeath of plants or companions.
- No timers that punish exploration.
- NPCs are warm but not saccharine; they have their own routines.
- Comedy comes from physicality (the rat overloading a backpack), not from cruelty.
- The story never punishes a player for not noticing. Clues are earned by attention, never required for progress.

## 2.5 Design pillars

| # | Pillar | What it means | Design test |
|---|---|---|---|
| **P1** | Tactile calm | Few actions, each readable and satisfying. No twitch inputs, no animation-cancel tech. | Does this action feel good repeated 200 times? |
| **P2** | Delegation over multiplication | Automation removes busywork, not decisions. The player assigns where and what; the companion handles how. | Does this make the player plan more, or just click more? |
| **P3** | Mornings that improve | Progression is felt as reduced friction, not bigger numbers. | Is the walk shorter, the haul lighter, the yield higher? |
| **P4** | A hand-made small world | Authored pockets with sightlines and secrets. No procedural sprawl. | Can the player describe this place from memory? |
| **P5** | Nothing is decorative | Every oddity carries a story clue, and no clue is required to finish the loop. | If the player ignores this, do they lose anything but a chill? |

## 2.6 Anti-pillars

**Systems non-goals**

- ❌ Combat, damage, enemy waves.
- ❌ Hunger, thirst, temperature, disease.
- ❌ Tool durability or breakage.
- ❌ Crops that die permanently from neglect.
- ❌ Real-time (wall-clock) growth.
- ❌ Infinite procedural maps.
- ❌ Daily quest FOMO or streak penalties.
- ❌ Multiplayer in Phase 0.

**Narrative non-goals**

- ❌ A villain. The antagonist is a situation, not a person.
- ❌ A twist that invalidates the cozy loop ("it was all a dream, so nothing mattered").
- ❌ A fourth emotional lead. The rat stays a mechanism.
- ❌ Lore dumps, codex walls, or cutscenes that explain the dream.
- ❌ Clues gated behind a correct dialogue choice.

## 2.7 Core loops

### Loop stack

```text
┌─────────────────────────────────────────────────────────────────────┐
│ SESSION LOOP (30–90 min)                                            │
│  Return → read overnight results → spend → unlock → open a pocket   │
│                                                                     │
│  ┌───────────────────────────────────────────────────────────────┐  │
│  │ HOUR LOOP (one in-game day, ~15 min real)                     │  │
│  │  Plan → tend → delegate → gather/build → turn in → sleep      │  │
│  │                                                               │  │
│  │  ┌─────────────────────────────────────────────────────────┐  │  │
│  │  │ MINUTE LOOP (10–60 sec)                                 │  │  │
│  │  │  Notice → walk → act → collect → store → next           │  │  │
│  │  └─────────────────────────────────────────────────────────┘  │  │
│  └───────────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────────┘
```

### Minute-to-minute loop

| Beat | Player action | System response | Target duration |
|---|---|---|---|
| Notice | Scan for ripe crops, glints, prompt icons | Hover highlight, floating ready icon | 1–3 s |
| Approach | Walk/run | Footstep cadence, grass rustle | 2–6 s |
| Act | Interact / use tool / place | Anticipation frame, impact frame, particle + sound | 0.3–2.0 s |
| Collect | Auto-pickup or press | Item flies to inventory, counter ticks | 0.2–0.5 s |
| Store | Deposit to container / quest / hotbar | Stack merge, container panel update | 1–4 s |
| Delegate | Mark a zone or task for the rat | Task chip above rat, path line preview | 3–8 s |
| Reset | Return to next task | Idle breathing, ambient loop | continuous |

**Minute-loop rule:** the player should never walk more than 8 seconds between meaningful decisions inside the home plot. If they do, the plot is too large or storage is badly placed.

### Hour-to-hour loop (one day)

```text
06:00  Wake → morning report → collect overnight growth
06:10  Read quest tracker (max 3 tracked quests)
06:15  Plan the day: choose 1 primary + 2 secondary goals
06:20  Tend crops (water, harvest, replant)
06:40  Assign rat work zone / collect rat haul
07:00  Gather, build, craft, explore
12:00  Midday checkpoint: deposit, refill can, eat (flavor only)
16:00  Turn in quests, shop/trade, social check-in
19:00  Golden hour: photography/ambience beat, optional
21:00  Wind down: store tools, feed companion, decorative building
23:00  Sleep → day rollover → autosave
02:00  Gentle pass-out: wake at home, no item loss
```

### Energy budget

Target 100.

| Action | Energy | Notes |
|---|---|---|
| Till soil | 2 | Hoe |
| Water a tile | 1 | Per tile; can holds 20 |
| Plant seed | 0 | Free, encourages planting |
| Harvest crop | 1 | |
| Chop tree | 3 | Per hit, 2–3 hits |
| Mine stone | 4 | Per hit, 3 hits |
| Build placement | 0 | Cost is materials, not energy |
| Craft | 2 | Per craft operation |
| Sprint | 0 | No drain; movement is never punitive |

At < 20 energy, Vera's run speed drops to walk and the ambient mix softens. At 0 energy, actions take 25% longer and a single gentle prompt appears: "Maybe tomorrow." No hard block, no collapse penalty.

Energy and watering-can charges persist under the player save payload (§7.3). Reloading never refills them. Sleeping restores energy to max and the can to 20 charges.

### Session-to-session loop

```text
Return
  → Morning report: "While you were away, the rat stored 12 wood."
  → Overnight growth + respawns applied
  → Spend resources: build, craft, expand plot
  → Unlock one buildable, recipe, or pocket
  → Advance one relationship/quest beat
  → Push the frontier: repair bridge, clear path, open biome
  → Save and stop at a natural morning
```

### Long-term progression axes

| Axis | What grows | Player-facing effect |
|---|---|---|
| Plot | 12 → 24 → 48 tilled tiles | More simultaneous crops |
| Storage | 30 → 36 → 48 slots per container | Less walking to deposit |
| Automation | 1 rat → 2 rats → zone priorities | Fewer manual loops |
| Tools | Tier I → II → III | Larger area, lower energy |
| World | 3 pockets → 5 pockets | New resources, new NPCs |
| Knowledge | Recipes, crop pairs, NPC schedules | Better planning |
| Attention | Vera's notes, field pages, changed entries | A second reading of the same world |

### Loop failure modes and fixes

| Failure | Symptom | Fix |
|---|---|---|
| Walking tax | Player spends >40% of time traversing | Place storage at plot edge; unlock shortcut paths |
| Inventory churn | Constant full-inventory interruptions | Rat auto-haul, stack size 400, deposit-all button |
| Quest confusion | Player does not know what counts | Quest tracker shows exact counters |
| Automation opacity | Player cannot tell what the rat is doing | Task chip + path line + morning report |
| Day too short | Player cannot finish one goal | 45 s per in-game hour; sleep anytime |
| Day too long | Sessions drag | Sleep anytime; no forced waiting |
| Story noise | Clues compete with chores | One rung per act; no clue in a tutorial beat |

## 2.8 What success looks like

A first-time player, given no instructions beyond the tutorial, should:

1. Harvest and deposit the first quest within 4 minutes.
2. Plant, water, sleep, and harvest a crop within 12 minutes.
3. Assign the rat a work zone and see it complete a loop within 20 minutes.
4. Say some version of "I want to see what's past the creek" before minute 30.
5. Finish the slice with a theory about Glider that they were never told.

---

# 3. Mechanics

> The systems here are the previous draft's approved spine, reconciled to canon. Numbers marked `[TUNE]` are playtest targets, not promises.

## 3.1 Vera — player character

**As built:** `CharacterBody2D`, instant 8-direction velocity, `walk_speed 160`, `run_speed 220`, sprite flip on X, `movement_enabled`, interaction area lookup, dialogue lock.

### Target specification

| Parameter | Value | Rationale |
|---|---|---|
| Walk speed | 160 px/s | Keep as-built |
| Run speed | 220 px/s | Keep as-built |
> [!NOTE] 🧭 Target vs as-built
> **As built**, `player.gd` sets `velocity = direction * speed` directly — instant, no acceleration ramp and no friction. The 1400/1800 px/s² values are **Phase 1 target physics**, not a tune. Adding them is a physics change, not a parameter tweak.
| Collision shape | Capsule 12×18 at feet | Predictable doorway clearance |
| Interact radius | 40 px | One tile + a little |
| Interact forward offset | 20 px | Prevents "talking to the wall" selection |
| Tool reach | 48 px arc, 90° cone | Directional, not radial |
| Pickup radius | 24 px, auto | Reduces micro-walking |
| Input buffer | 120 ms | Forgives early presses |

### Action priority (highest wins)

1. Dialogue active — block all gameplay input
2. Modal UI open — block world input, allow UI navigation
3. Placement mode — LMB places, RMB cancels
4. Deletion mode — LMB deletes, RMB cancels
5. Tool use (held tool) — LMB / X
6. Context interact — E / A
7. Hotbar selection — 1–0 / bumpers
8. Movement — always available unless 1–4

**Interaction targeting:** score all candidates in the forward cone by `(angle × 0.6) + (distance × 0.4)`; choose the lowest. Require line-of-sight against building collision. Show the prompt on the winning target only.

> [!NOTE] 🧭 Target vs as-built
> **As built**, there is no tool belt and no `tool_type` concept on `InventoryItem`. Tools are inventory items like any other. The 4-slot tool belt, the 1–4 selection, and the `tool_type`/`tool_tier` fields are **Phase 1**. Phase 0 keeps the 10-slot buildables-only hotbar and preserves `Registries.HOTBAR_SIZE` and the current save shape.

### Tool tiers

| Tier | Upgrade effect | Gate |
|---|---|---|
| I | 1 tile / 2 hits per node | Start |
| II | 1 tile, −1 energy, +1 yield on nodes | Q4 reward |
| III | 3-tile line (hoe/can), 1-hit nodes | Phase 1 |

**No durability.** Tools never break. Upgrades are permanent.

## 3.2 Farming and ecology

**As built:** plants are placed `BuildableItem` scenes with `GrowthComponent` real-time stage timers, harvested through `InteractionManager` with a timed progress bar. There is no soil, water, or day logic.

**Target model:** separate soil from crop.

```text
SOIL TILE                         CROP (optional)
state: UNTILLED | TILLED          id, growth_points, stage, watered_today
moisture: 0 | 1 | 2               modifier: NONE | COMPOST | MULCH | RICH
modifier: NONE | COMPOST | MULCH  wilt_days
```

### Soil state machine

```text
UNTILLED ──hoe (2 energy)──► TILLED
TILLED ──water (1)──► moisture = min(2, moisture + 1)
TILLED ──day rollover──► moisture = max(0, moisture - 1)
TILLED + moisture 0 for 0 days ──► stays TILLED (no penalty)
```

### Crop life cycle

```text
PLANTED ──watered day──► GROWING (stage 1..n) ──final stage──► HARVESTABLE
HARVESTABLE ──harvest──► removed  OR  regrow reset to stage 0
GROWING ──7 days no water──► WILTED
WILTED ──water──► GROWING (resumes, no loss)
WILTED ──14 days──► returns seed to soil (still no item loss)
```

> [!WARNING] Design stance
> Nothing the player planted is permanently destroyed. Neglect costs time, never progress. This is also a story stance: the world repairs rather than decays.

### Growth tick

Runs once at 06:00, after weather is rolled, not per frame.

```gdscript
func advance_day(day: int) -> void:
	for plot in tilled_plots:
		var crop := plot.crop
		if crop == null:
			if not Weather.is_raining:
				plot.moisture = max(0, plot.moisture - 1)
			continue

		# Rain satisfies the full daily need; watering must reach crop.water_per_day.
		var watered := Weather.is_raining or plot.moisture >= crop.water_per_day

		if watered:
			crop.dry_days = 0
			crop.wilt_days = 0
			if crop.wilted:
				crop.wilted = false
			crop.growth_points += 1
		else:
			crop.dry_days += 1
			if crop.dry_days >= 7:
				crop.wilted = true
			if crop.wilted:
				crop.wilt_days += 1
				if crop.wilt_days >= 14:
					return_seed_to_soil(plot)  # seed is refunded; no item loss
					continue

		if not Weather.is_raining:
			plot.moisture = max(0, plot.moisture - 1)
```

**Ordering invariant:** weather is rolled first, then this tick runs. Rain therefore counts for the day being advanced.

**Growth representation:** keep integer `growth_points` (days), derive the visual stage:

```text
stage = floor(growth_points / growth_days * stage_count), clamped to stage_count - 1
```

### Crop roster (working names — rename freely)

| Crop | Seed | Yield | Days | Stages | Regrow | Moisture need | Notes |
|---|---|---|---|---|---|---|---|
| Dandelion | `dandelion_seed` | `dandelion_tuft` ×1 | 2 | 3 | No | 1/day | Tutorial crop |
| Mushroom | `shroom_spore` | `shroom` ×2 | 3 | 3 | 2 days | 1/day | +1 yield in shade |
| Reed | `reed_seed` | `reed` ×3 | 4 | 3 | 3 days | 2/day | Requires wet soil |
| Berry | `berry_seed` | `berry` ×2 | 5 | 3 | 2 days | 1/day | — |
| Root | `root_seed` | `root` ×1 | 6 | 3 | No | 1/day | Higher value; Phase 1 |
| Bloom | `bloom_seed` | `bloom` ×1 | 7 | 3 | No | 1/day | Decorative/value; Phase 1 |

### Fertilizer and modifiers

| Modifier | Effect | Duration | Source |
|---|---|---|---|
| Compost | +1 growth point immediately | One-time | Craft: 3 shroom |
| Mulch | Moisture does not decay for 2 days | 2 days | Craft: 2 wood |
| Rich soil | +1 harvest yield | One harvest | Quest reward |

One modifier per tile. Applying a second replaces the first with a confirmation prompt. Modifiers attach to and are consumed by the soil tile, not the crop: COMPOST applies immediately, MULCH expires with the tile, and RICH is consumed when that tile's crop is harvested.

**Harvest interaction:** 0.4 s hold, cancelable by movement, yields items directly to inventory. If the inventory is full, a `GroundItem` spawns at the plot instead of dropping the yield; ground items despawn at day rollover and are auto-swept to the nearest container if space exists — no lost loot.

**Wild ecology:** wild nodes are separate from crops. They respawn at day rollover, never grow in real time, and are capped per region.

## 3.3 Building, placement, storage, crafting

**As built:** `PlacementManager` handles snapping, previews, costs, flip, and bulk placement; `DeletionManager` handles highlight, bulk delete, and 100% refund; `PlantingSystem` owns `occupied_tiles`.

### Placement validation order

1. Mode is PLACE and a buildable is active
2. Player can afford `build_costs`
3. Tile is inside the buildable region (not water/cliff/road-blocked)
4. Footprint fits and every tile is free in `occupied_tiles`
5. No overlap with player, NPC, rat, or another footprint
6. Terrain tag allows it (e.g., reed only on wet soil)
7. Preview valid → confirm places, deducts cost, registers footprint

### Placement rules

| Rule | Value |
|---|---|
| Grid | 32×32 px |
| Rotation | 90° steps for supported buildables |
| Flip | Horizontal only, `supports_flip` |
> [!NOTE] 🧭 Target vs as-built
> **As built**, `_place_bulk()` in `placement_manager.gd` already validates all tiles before charging and consumes materials only after validation — so "validate all before charging" is already true. The **32-tile cap** is the only delta, and it is 🧭 Target: there is no cap today, so a drag can place unbounded tiles. Partial-report on a partial success is also 🧭 Target.
>
> | Bulk placement | Drag rectangle, max 32 tiles 🧭; validate all before charging (as-built) |
| Placement range | 3 tiles from Vera |
| Cancel | RMB / B — nothing was spent, so nothing is refunded |
| Occupied tiles | Center tile stored for multi-tile objects |

### Dismantle and refund rules

| Case | Behavior |
|---|---|
| Player-built, empty | 100% material refund |
| Player-built, container has items | Blocked: "Empty it first" (or explicit "send to inventory" if space) |
| Player-built, crop growing | Refund seed only; crop is lost with confirmation |
| World-generated node | No refund; yields normal harvest |
| Bulk dismantle | Per-object validation; partial success reported |

### Storage tiers

| Buildable | Slots | Restriction | Cost (target) |
|---|---|---|---|
| Barrel | **30** (as-built: `ContainerInventory` default) | Any | 20 wood |
| Chest 🧭 | 36 | Any | 30 wood + 5 stone — no `.tres` exists yet |
| Silo 🧭 | 48 | Materials only | 40 wood + 20 stone — no `.tres` exists yet |

> [!WARNING] Container migration invariant
> The barrel keeps its as-built 30 slots so v1 contents are never orphaned. On load, any saved container with more slots than its current `slot_count` merges overflow into free slots; if space runs out, the remainder spills to ground at the container with a `push_warning`. Container load never silently discards items.

**Container UI:** grid, sort, "Deposit all matching," "Take all," shift-click transfer, capacity label. Storage contents save inside the placed object's `get_save_data()` so `PlantingSystem` round-trips them unchanged.

### Crafting stations

| Station | Function | Phase |
|---|---|---|
| Processor | 1 input → 1 output over time (existing: wood → acorn) | ✅ Phase 0 |
| Workbench | Recipe list, multi-input crafting | Phase 0 |
| Kitchen | Consumable buffs (flavor only) | Phase 1 |

Recipes are `.tres` resources; unlocked recipes persist in `Registries` (`unlocked_recipes` already exists).

### Housing

- **`mushroom_house`** is both a building and the rat's home/task board. It stores assigned source zones, output container, and rat assignment. It must be placed before the rat can work.
- **`cozy_cottage`** is Vera's home. It is player-built (20 shroom + 30 wood, 2×2 footprint). It is the one interior Glider never enters (G4, §3.7).

## 3.4 Companion AI — the rat

**As built:** `RatAssistant` + `StateMachine` with Idle, MoveToSource, Harvest, Deposit, ReturnHome. Tasks assigned by `MushroomHouse`: deposit if full → harvest → flush inventory. Movement is direct steering with no pathfinding, so it can wedge on buildings.

> [!NOTE] 🧭 Target FSM
> The eight-state contract below (with `NavigationAgent2D`, `STUCK` recovery, and stamina) is a **Phase 1** upgrade. Phase 0 keeps the five-state direct-steering build. M3's exit criteria are written against the five-state build.

### Phase 0: as-built FSM

The rat ships today with **five states** and **direct steering** — no `NavigationAgent2D`, no stamina, no task chip. This is the Phase 0 contract.

```text
                 ┌──────────────┐
      ┌─────────►│    IDLE      │◄────────────┐
      │          └──────┬───────┘             │
      │                 │ task assigned       │
      │          ┌──────▼───────┐             │
      │          │   ASSIGNED   │             │
      │          └──────┬───────┘             │
      │                 │                     │
      │          ┌──────▼───────┐   unreachable│
      │          │    GOTO      ├──────► STUCK│
      │          └──────┬───────┘             │
      │                 │ arrived             │
      │          ┌──────▼───────┐             │
      │          │    WORK      │             │
      │          └──────┬───────┘             │
      │                 │ carry full / done   │
      │          ┌──────▼───────┐             │
      │          │    HAUL      │             │
      │          └──────┬───────┘             │
      │                 │ at container        │
      │          ┌──────▼───────┐             │
      │          │    STORE     ├─────────────┘
      │          └──────┬───────┘
      │                 │ stamina < 20
      │          ┌──────▼───────┐
      └──────────┤     REST     │
                 └──────────────┘
```

### State contract (Phase 0, as built)

| State | Enter | Update | Exit |
|---|---|---|---|
| **Idle** | Clear task, play idle | 1 Hz scan for new task | Task assigned |
| **Move** | Set `target_position` from coords | Direct steering toward target; `move_and_slide()` | Arrived within threshold |
| **Harvest** | Face source, play work anim | Harvest 1.2 s | Tile empty |
| **Deposit** | Face container, play work anim | Deposit 0.4 s | Carry empty |
| **ReturnHome** | Path home | Direct steering | Arrived |

> [!NOTE] 🧭 Target FSM (Phase 1)
> The eight-state contract below — `NavigationAgent2D` pathfinding, `STUCK` recovery, `REST` stamina, and the `ASSIGNED`/`GOTO`/`WORK`/`HAUL`/`STORE` split — is the **Phase 1 target**, not Phase 0. It is listed here so the milestone exit criteria stay legible, but M3 must not depend on nav-agent pathfinding. Direct steering is the Phase 0 truth.

| State | Enter | Update | Exit |
|---|---|---|---|
| IDLE | Clear task, play idle | 1 Hz scan for new task | Task assigned |
| ASSIGNED | Reserve target tile | Show task chip | Immediately → GOTO |
| GOTO | NavigationAgent2D target | Repath every 0.5 s; stuck timer 1.5 s | Arrived or STUCK |
| WORK | Face target, play work anim | Harvest 1.2 s / deposit 0.4 s | Carry full or tile empty |
| HAUL | Path to output container | — | Arrived |
| STORE | Transfer matching items | 0.4 s | Inventory empty |
| REST | Path home, sit | Restore 10 stamina/s | Stamina 100 |
| STUCK | Play confused anim, repath | 2 s | Retry once, then return home |

### Task priority

1. Deposit if carry ≥ 80% capacity
2. Deposit if the current item type is complete for the quest
3. Harvest nearest ready crop inside an assigned zone
4. Flush inventory at 20:00
5. Idle wander within 3 tiles of home

### Tuning

| Parameter | Value |
|---|---|
| Move speed | 80 px/s (as-built) |
| Carry capacity | **10 units** (as-built: `RatInventory.max_capacity`); 12 is 🧭 Target |
| Harvest duration | 1.2 s |
| Deposit duration | 0.4 s (as-built) |
| Work radius | Assigned zone, max 12 tiles from home |
| Repath interval | 0.5 s |
| Stuck threshold | 1.5 s without progress |
| Stamina | 100; work −5, travel −0.5/s, rest +10/s |
| Task scan | 1 Hz |

### Command interface

Hold **C / LB** to open a companion wheel with four context actions:

```text
            FOLLOW
   WAIT ────┼──── WORK HERE
            RETURN HOME
```

- **Follow** — trails Vera at 2 tiles.
- **Work here** — assigns the current 5×5 area as a temporary zone.
- **Wait** — stops in place, retains assignment.
- **Return home** — clears task, paths home, rests.

### Save policy

`CompanionManager` is the single source of truth. `MushroomHouse.get_save_data()` must stop embedding `rat.get_save_data()`; migration ignores the legacy rat sub-key. Save only `home_tile`, assigned zones, carried items, and stamina. On load the rat respawns at home in IDLE. The round-trip test asserts exactly one restore path.

**Ownership split:** `MushroomHouse` remains the task board (source/output zones, harvest priority). `CompanionManager` owns identity, assignment records, and persistence. The rat node executes tasks and never writes save data directly. If `home_tile` no longer resolves to a mushroom house on load, the rat returns to IDLE and the task board prompts reassignment.

## 3.5 Glider — gameplay role

**As built:** `NPCBase` with `NavigationAgent2D`, wander/talk states, dialogue injection, quest steering, and house-reward logic.

**Target role:** mentor, quest giver, and scout — never a hauler.

| Behavior | Detail |
|---|---|
| Schedule | Morning at home plot, midday at lookout, evening at home (Phase 1) |
| Interaction | Dialogue + action menu (`NPCAction` resources already exist) |
| Utility | "Scout" assignment reveals resource pins on the map for 1 day |
| Limits | Cannot carry items; cannot be assigned to farm work |
| Narrative | Every line follows the §1.4 protocol. Slips G1–G5 are authored, not ambient. |

Glider stays cheap in Phase 0: dialogue, quest turn-in, one schedule switch. The scout utility is Phase 1.

## 3.6 Inventory, itemization, tools, progression

**As built:** 20 slots, `{item_id, count}` save shape, stack default 400, categories Material / Tool / Consumable / Misc, drag/drop, sort, held item, slot expansion signal.

### Target

| Parameter | As-built | Target |
|---|---|---|
| Base slots | 20 | 24 (new worlds only; v1 keeps saved value) — 🧭 Target, no code yet |
| Max slots | Configurable | 40 |
| Hotbar | 10 buildables | 10 buildables (unchanged) |
| Tool belt | None | 4 tools |
| Stack default | 400 | 400 (keep for compatibility) |
| Stack overrides | None | Per item (materials 999, consumables 99, tools 1) |
| Sorting | Category → id | Category → id → count |
| Split stack | Not specified | Right-click / X, 1/10/half |
| Quick move | Not specified | Shift-click / Y |

### Item schema extension

Additive; defaults preserve existing `.tres` files.

```gdscript
class_name InventoryItem
extends Resource

@export var id: String = ""
@export var display_name: String = ""
@export var icon: Texture2D
@export var max_stack: int = 400
@export var description: String = ""
@export_enum("Material", "Tool", "Consumable", "Misc") var category: String = "Misc"

# --- Target additions (all optional) ---
@export_group("Itemization")
@export var tags: PackedStringArray = []          # "seed", "placeable", "quest"
@export var tool_type: String = ""                # "hoe", "can", "axe", "pick"
@export var tool_tier: int = 0
@export var energy_cost: int = 0
@export var place_buildable_id: String = ""       # seeds/placeables bridge to BuildableItem
@export var crop_id: String = ""                  # seed → CropData
@export var value: int = 0
@export var is_quest_item: bool = false
```

### Tool acquisition

| Tool | Source | Tier I use |
|---|---|---|
| Hoe | Start | Till soil |
| Watering Can | Start | Water 1 tile, 20 charges |
| Axe | Q2 reward | Chop trees |
| Pick | Q3 reward | Mine deposits |

### Progression and unlocks

**As built:** unlocks are inventory-driven:
`shroom → mushroom_plant, mushroom_house`; `acorn → tree`; `wood → barrel, cozy_cottage`; `wood + stone → processor`.

The target removes rules that collide with quest gating instead of layering quest unlocks on top.

- **Removed from `_unlock_rules`:** `shroom → mushroom_plant, mushroom_house` and `wood → barrel`.
- **Kept:** `acorn → tree` (harmless early unlock) and `wood → cozy_cottage` (the player home is not quest-gated).
- **Removed:** the `wood + stone → processor` rule; the processor is granted at Q3 acceptance.
- **Re-pointed:** the `wood_to_acorn` recipe unlock moves from the legacy `quest_shroom_collector` hook to Q3 acceptance.

| Trigger | Unlocks |
|---|---|
| Start | Dandelion, hoe, can |
| Q1 (`q_turning_ground`) complete | Mushroom plant, barrel, mushroom house, rat manager, dandelion seed recipe |
| Q2 (`q_helpers_home`) complete | Axe; rat permanent assignment |
| Q3 (`q_store_it`) accepted | Processor, `wood_to_acorn` recipe |
| Q3 complete | Chest, workbench, pick, Wetstone Creek |
| Q4 (`q_glider_errand`) complete | Shade Grove access; berry is Phase 0, bloom is Phase 1 |
| Tool tier II | Q4 reward |

## 3.7 Spatial story rules

These are mechanics because the story lives in where things are.

| Rule | Implementation | Why |
|---|---|---|
| **The threshold** | Glider's pathing excludes the cottage interior and a 1-tile margin around its door. She stops at the edge and talks from there. | G4. The space Vera makes is the one place her mother cannot follow. |
| **The maintained machine** | The Processor uses a distinct clean/oiled sprite state and never inherits weather grime. | L3. It is the only obviously manufactured object. |
| **The maker's mark** | A 3-pixel beaver-tooth notch on the Processor casing and on every field note binding. No text, no prompt. | R3. The player draws the line. |
| **The edge** | Every region boundary is a natural blocker (creek, hedge, fallen log, fog). Glider's "blocked path" dialogue offers a task instead of a wall. | R1. Contradictions are emergencies, including the edge of the world. |
| **Regrowth** | Wild nodes refill at day rollover, faster than feels natural. | L1. The world is maintained, not wild. |
| **The grid** | Everything sits on 32-pixel cells. Never mentioned in dialogue. | R3. The player feels it before they name it. |

---

# 4. World and Environment

## 4.1 Topology principles

- **Hub-and-pockets, not open sprawl.** The home plot is the emotional and logistical center.
- Every pocket is visible from a landmark, and every landmark is visible from the hub.
- Paths are shortcuts earned, not long detours endured.
- Region edges are natural: creek, hedge, cliff, fallen log, fog.
- No region requires a load screen in Phase 0. One scene, region nodes toggled by visibility.
- Each pocket teaches one clause of the dream's rules without naming them (§4.6).

## 4.2 Region map

```text
                         ┌─────────────────────┐
                         │   WINDWARD RISE     │
                         │  wind, stone, view  │
                         │      (Phase 1)      │
                         └──────────┬──────────┘
                                    │ repaired bridge
        ┌───────────────────────────┼───────────────────────────┐
        │                           │                           │
┌───────▼────────┐        ┌─────────▼─────────┐        ┌────────▼───────┐
│  SHADE GROVE   │        │    HOME MEADOW    │        │ WETSTONE CREEK │
│ mushrooms,     │◄───────┤  plot, cottage,   ├───────►│ reed, clay,    │
│ shade, forage  │  path  │  Glider, storage  │  path  │ water refill   │
└────────────────┘        └─────────┬─────────┘        └────────────────┘
                                    │
                          ┌─────────▼─────────┐
                          │    QUIET RUIN     │
                          │    (Phase 1)      │
                          └───────────────────┘
```

| Region | Function | Resources | Unlock | Size (tiles) | Implementation |
|---|---|---|---|---|---|
| **Home Meadow** | Hub, tutorial, building | Wood, shroom, dandelion | Start | 48×40 | 🟡 Partial — only region with placed nodes |
| **Wetstone Creek** | Water, reed, stone | Stone, reed, clay | Q3 complete | 44×32 | 🧭 Target — region visibility toggle not built |
| **Shade Grove** | Forage, mushroom farming | Shroom, acorn, shade crops | Q4 complete | 40×36 | 🧭 Target — opens on the slice's final beat |
| **Windward Rise** | Vista, late-game stone | Stone, bloom seed | Phase 1 | 40×40 | 🧭 Target |
| **Quiet Ruin** | Restoration project | Salvage, lore | Phase 1 | 32×32 | 🧭 Target |

> [!NOTE] Phase 0 region scope
> Phase 0 ships **three playable pockets**: Home Meadow, Wetstone Creek, and Shade Grove. Windward Rise is visible from the hub and its bridge is visibly broken; Quiet Ruin is fogged. This resolves the previous draft's contradiction between "one region plus a teaser" and the Q3/Q4 unlock table. See D7 in §9.1.

## 4.3 Resource nodes and respawn

Respawns resolve once at day rollover, not on timers.

| Node | Yield | Tool | Respawn | Cap per region | Notes |
|---|---|---|---|---|---|
| Tree | Wood ×2–4, acorn 0–1 | Axe | 4 days (stump) | 12 | Replant acorns for player trees |
| Stone deposit | Stone ×2–3 | Pick | 3 days | 8 | Creek/Rise only |
| Mushroom patch | Shroom ×1–2 | None | 2 days | 10 | Shade bonus |
| Dandelion | Tuft ×1 | None | 1 day | 12 | Tutorial; the first L1 tell |
| Reed cluster | Reed ×2 | None | 2 days | 8 | Wet soil |
| Berry bush | Berry ×1–3 | None | 2 days | 6 | — |

**Rules**

- Do not respawn inside a placed building's footprint.
- Do not respawn within 2 tiles of Vera's bed.
- Cap totals so the world never becomes a wall of nodes.
- Nodes the player planted are not wild nodes and never respawn automatically.

> [!NOTE] 🧭 Target vs as-built
> **As built**, `PlantingSystem.to_save_data()` writes only `buildable_id` and merges `get_save_data()` extras. There is no `wild` flag and no `ready_day` field in any buildable today — wild trees, mushroom patches, and dandelions are saved identically to player-placed objects.
>
> **Target (M1):** plant entries gain `"wild": true` and `"ready_day": int`. Harvesting sets `ready_day = current_day + respawn_days`; day rollover flips readiness in place. Wild nodes are never re-spawned or duplicated on load. Player-placed objects have `"wild": false` and never respawn. Until M1 lands, wild nodes restore exactly as saved and the day-rollover respawn rule has nothing to act on.

## 4.4 Time, lighting, weather

### Clock

| Parameter | Value |
|---|---|
| Day start | 06:00 |
| Day end | 26:00 (02:00 next day) |
| Real seconds per game hour | 45 `[TUNE]` |
| Full day | 15 real minutes |
| Sleep | Anytime; advances to 06:00 |
| Pass-out | 02:00; wake at home, no penalty |
| Autosave | Every 60 s, on sleep, on quest turn-in, on scene exit |

### Time bands and tint

`CanvasModulate`, low saturation so it does not fight baked upper-left lighting.

| Band | Hours | Tint | Ambience |
|---|---|---|---|
| Dawn | 05:00–07:00 | `#FFE3C8` | Birds, soft wind |
| Morning | 07:00–11:00 | `#FFF6E6` | Birds, distant tools |
| Midday | 11:00–16:00 | `#FFFFFF` | Insects, leaves |
| Golden | 16:00–19:00 | `#FFD9A0` | Warmer wind, crickets in |
| Dusk | 19:00–21:00 | `#C9A6C8` | Crickets, owl |
| Night | 21:00–02:00 | `#6E7FA8` | Wind, water, fireflies |

> [!WARNING] Renderer check
> Validate `PointLight2D` behavior under GL Compatibility during M0. If 2D lights are unreliable, use `CanvasModulate` + additive sprite overlays (window glow, fireflies) and skip real lights.

### Weather

| Weather | Weight (spring) | Effect | Visual |
|---|---|---|---|
| Clear | 55% | Crops need watering | Bright tint |
| Overcast | 20% | No watering needed | Desaturated |
| Rain | 15% | Auto-waters all outdoor crops; can refills | Streak particles, puddle decals |
| Mist | 7% | Reduced far visibility | Fog overlay; Phase 1 |
| Wind | 3% | Glider scout reveals +1 pin; leaves drift | Drift particles; Phase 1 |

Weather is rolled at 06:00, persisted, and shown in the clock widget. No severe weather, no crop destruction.

## 4.5 Audio and ambience

**As built:** no audio files, no buses.

### Target

| Bus | Content | Mix |
|---|---|---|
| Master | — | 0 dB |
| Music | 2–3 sparse loops | −8 dB, duck −6 dB in dialogue |
| Ambience | Wind, birds, water, crickets | −12 dB |
| SFX | Footsteps, tools, UI, rat | −4 dB |
| UI | Clicks, confirms, toasts | −8 dB |

**Rules**

- Music enters on region transition, never on a timer.
- One ambient bed + one accent layer at a time.
- Footsteps vary by surface: grass, dirt, stone, wood.
- The rat gets a tiny bell/click when it completes a task — the player should hear progress without looking.
- Silence is an instrument. When Glider is managing a seam, the ambient bed should thin, not swell.

**Placeholder:** all audio is Phase 1. Use silent buses and temporary CC0 references during Phase 0.

## 4.6 Story geography — how each pocket carries the ladder

**Proposed.** Each region makes one rule of the dream physical without explaining it.

| Region | Physical expression | Ladder role | What the player may infer |
|---|---|---|---|
| **Home Meadow** | Dandelions regrow in a day; the cottage sits on a perfect grid; Field Note 1 is in an adult's hand | L1 home | Someone made this place, and it is being kept |
| **Wetstone Creek** | The creek runs clear and never floods; stone is too evenly distributed; reeds only grow in neat wet bands | Reinforces L1–L2 | The world is maintained, not wild |
| **Shade Grove** | The canopy is regular enough to read as a ceiling; mushrooms fruit in rings; a field page is pressed into a stump | Reinforces L3 | The maker had a system, and a reason for shade |
| **Windward Rise** | From the top, the creek, the hedge, and the meadow line up like a drawing; a dam is visible at the edge (Phase 1) | L5 | Her father built all of it |
| **Quiet Ruin** | A half-finished structure with the same beaver-tooth notch; salvage that is clearly manufactured (Phase 1) | L5 | The builder was here, and left in a hurry |

---

# 5. Narrative Design

> [!NOTE] Authority
> Eugene owns all lore, character history, themes, and final dialogue. This section specifies **structure, triggers, and constraints**. Sample lines are either canon quotes or clearly marked drafts. Nothing here is permission to write past the §1.3 ceiling.

## 5.1 Act structure

| Act | Quests | Surface | Rungs | Slips | Player inference | Slice |
|---|---|---|---|---|---|---|
| **I — Arrival and Kindness** | Q0, Q1, Q2 | A kind world with small chores | L1, L2 | G1, G2, optional G4 | Someone made this; Glider is not a stranger | Phase 0 |
| **II — Authorship and Shape** | Q3, Q4 | An old machine; a squirrel who pauses | L3, L4 | G3, G5 | Her father was here; Glider is someone else | Phase 0 |
| **III — The Builder** | Phase 1+ | The edge, the dam, the beaver | L5 | **Open** | Her father built all of it | Phase 1 |

**Slice boundary.** Phase 0 ends after Q4 with the Shade Grove reveal. It does **not** resolve the dream, name the mother, or show the beaver. The ending of the slice is a door opening, not a curtain.

**Pacing rule.** No two rungs in the same quest. One rung per act, minimum. Slips are spaced so a player can miss one and still feel the pattern.

## 5.2 Quest chain

All five quests use item IDs that already exist (`shroom`, `wood`, `stone`, `acorn`, `dandelion_tuft`) or proposed IDs (`dandelion_seed`, `berry_seed`). Numbers are `[TUNE]`, not canon.

### Q0 — First Morning

| Field | Value |
|---|---|
| ID | `q_first_morning` |
| Giver | Glider |
| Prereq | None |
| Teaches | Movement, interact, inventory, quest tracker |
| Rung | **L1 — Arrival** |
| Slips | **G1** — "Sweetie" before Vera has told her anything |
| Function | Establish place, kindness, and the first seam: the meadow is already regrowing |

**Surface.** Glider welcomes Vera, gives her three dandelion tufts (canon beat), and asks for five shrooms to "get the pantry started." The chores are real, small, and immediately useful.

**What is actually happening.** Glider is giving Vera a first safe loop. The meadow's dandelions regrow faster than they should. Field Note 1 is lying near the first patch, in an adult's handwriting, and does not explain itself.

**Objectives**

| # | Objective | Type | Target | Count |
|---|---|---|---|---|
| 1 | Speak with Glider | TALK | `glider` | 1 |
| 2 | Gather shrooms | HARVEST | `shroom` | 5 |
| 3 | Deliver shrooms | DELIVER | `shroom` | 5 |

**Rewards:** `dandelion_seed` ×4, `wood` ×20.
**Unlocks:** build menu tutorial; Q1 becomes available.

**Dialogue requirements**

- The ellipsis beat from `LGD Story` is canon and must be preserved: *"my name's… Glider! Yes, Glider is my name."*
- The four-way choice at the ellipsis (§1.11) is the first implementation of ASK / TEND / NOTICE / silence.
- Glider may say "Things grow quickly here." She may not explain why.
- Vera may mention her dad's maxim. She may not theorize about the world.

**Edge cases:** player harvests 5 before talking → objective 2 auto-completes on accept; delivery still requires talking.

### Q1 — Turning the Ground

| Field | Value |
|---|---|
| ID | `q_turning_ground` |
| Giver | Glider |
| Prereq | `q_first_morning` |
| Teaches | Till, plant, water, sleep, harvest |
| Rung | **L2 — Kindness** |
| Slips | **G2** — Glider finishes Vera's sentence after two or more ASK choices |
| Function | Routine becomes comfort; the player starts to feel managed |

**Surface.** Glider teaches the garden: till four tiles, plant four dandelions, water them, sleep, and harvest. She frames the work as "a list of small mornings" — never as a lesson about the world.

**What is actually happening.** The first night is the first test of the dream's coherence. Vera sleeps and wakes into the same day-shaped routine. Glider is delighted by the harvest because it means Vera stopped asking questions for a day.

**Objectives**

| # | Objective | Type | Target | Count |
|---|---|---|---|---|
| 1 | Till soil | COUNTER `till` | — | 4 |
| 2 | Plant seeds | COUNTER `plant:dandelion` | — | 4 |
| 3 | Water crops | COUNTER `water` | — | 4 |
| 4 | Sleep | FLAG `slept_once` | — | 1 |
| 5 | Harvest dandelions | HARVEST | `dandelion_tuft` | 4 |

**Rewards:** `dandelion_seed` ×4, `wood` ×15.
**Unlocks:** mushroom plant, barrel, mushroom house, rat manager, dandelion seed recipe.

**Dialogue requirements**

- G2 is conditional, not automatic: it fires only if the player used two or more ASK choices in the same conversation. It is a reward for pressing, not a default.
- The endearment under stress is the artifact. No portrait break yet; save that for G5.
- Glider may mention "the old machine" in passing if Vera asks about the Processor site. She does not describe it.

**Edge cases:** rain counts as watering; the player can plant fewer than four and replant; sleeping with unwatered crops delays the quest, never fails it.

### Q2 — A Helper's Home

| Field | Value |
|---|---|
| ID | `q_helpers_home` |
| Giver | Glider |
| Prereq | `q_turning_ground` |
| Teaches | Building, companion assignment, automation |
| Rung | None — this is the delegation chapter |
| Slips | **G4** — optional; fires on the first Glider conversation after the cottage is completed, whichever chapter that is |
| Function | The mother gives Vera hands so she can rest; the player gives up busywork, not decisions |

**Surface.** Glider wants Vera to stop carrying everything herself. Build a mushroom house, assign the rat a work zone, and let it store ten items. The rat is equipment; Glider treats it like a helpful appliance.

**What is actually happening.** Delegation is care. Glider is teaching Vera to build a life that can run without her constant attention — which is also a life that can run without Glider. The mushroom house is the rat's housing, not a character's home.

**Objectives**

| # | Objective | Type | Target | Count |
|---|---|---|---|---|
| 1 | Build a mushroom house | BUILD | `mushroom_house` | 1 |
| 2 | Assign a work zone | FLAG `rat_zone_assigned` | — | 1 |
| 3 | Let the rat store items | COUNTER `rat_stored` | — | 10 |

**Rewards:** `wood` ×30, `stone` ×10, rat joins permanently.
**Unlocks:** axe; rat permanent assignment; Q3 becomes available.

**Dialogue requirements**

- Glider never gives the rat a name, a voice, or a feeling. She may call it "the helper."
- G4 fires on the first Glider interaction after the cottage is completed, whichever chapter that is. She stops at the threshold, makes an excuse, and does not enter. Vera reads it as politeness. If the cottage is finished before Q1, defer G4 until Q1 completes so the beat has room.
- No rung is attached to this quest. Do not add an L3 hint here.

**Edge cases:** if the house is destroyed before turn-in, objective 1 reopens; rat storage counts only items deposited into a container, not carried.

### Q3 — Store It Away

| Field | Value |
|---|---|
| ID | `q_store_it` |
| Giver | Glider |
| Prereq | `q_helpers_home` |
| Teaches | Containers, crafting, processor |
| Rung | **L3 — Authorship** |
| Slips | **G3** — calls the Processor "his", then corrects to "its" |
| Function | The first unmistakable manufactured object; the first time Glider's cover slips |

**Surface.** Glider needs storage and acorns. Build a barrel, store twenty wood, build a Processor, and process three wood into acorns. She is vague about why she needs acorns, and changes the subject with a task if pressed.

**What is actually happening.** The Processor is her husband's work. It is oiled, clean, and worn smooth at the input slot while everything around it is overgrown. She knows how it works because she watched him build it. She almost says so.

**Objectives**

| # | Objective | Type | Target | Count |
|---|---|---|---|---|
| 1 | Build a barrel | BUILD | `barrel` | 1 |
| 2 | Store wood | COLLECT (scope: CONTAINER) | `wood` | 20 |
| 3 | Build a processor | BUILD | `processor` | 1 |
| 4 | Process wood into acorns | CRAFT | `wood_to_acorn` | 3 |

**Rewards:** `stone` ×20, pick.
**Unlocks:** chest, workbench, pick, Wetstone Creek.

**Dialogue requirements**

- G3 fires only if the player chose NOTICE at the Processor. Otherwise Glider's line is neutral and the maker's mark carries the clue alone.
- The maker's mark must be visible in the Processor sprite and on Field Note 2. No prompt, no tooltip.
- Glider may call it "the old machine." She may not call it "your father's."
- Vera may notice it looks new. She may not conclude who made it.

**Edge cases:** building is enough for objective 3; crafting is a separate objective, so an empty processor does not soft-lock.

### Q4 — The Glider's Errand

| Field | Value |
|---|---|
| ID | `q_glider_errand` |
| Giver | Glider |
| Prereq | `q_store_it` |
| Teaches | Bulk turn-in, region unlock, slice completion |
| Rung | **L4 — The shape** |
| Slips | **G5** — one-line portrait break; replay of the unfinished name |
| Function | The player learns Glider is someone else, without the game confirming who |

**Surface.** A big delivery: forty shrooms and twenty wood. Glider is preparing something and will not say what. When Vera pushes, Glider's answer is warmer and less careful than usual.

**What is actually happening.** Glider is tired. The delivery is real, but it is also a way to keep Vera busy while Glider manages something at the edge of the grove. The unfinished name is still unfinished. For one line, the squirrel's face is not a squirrel's face.

**Objectives**

| # | Objective | Type | Target | Count |
|---|---|---|---|---|
| 1 | Deliver shrooms | DELIVER | `shroom` | 40 |
| 2 | Deliver wood | DELIVER | `wood` | 20 |
| 3 | Speak with Glider | TALK | `glider` | 1 |

**Rewards:** `berry_seed` ×2, tool tier II.
**Unlocks:** Shade Grove.

**Dialogue requirements**

- G5 is choice-triggered (TEND or NOTICE at the right beat), never ambient. One line only. The portrait returns immediately.
- The player may ask "Why did you pause?" again. Glider's answer must deflect, not lie.
- Do not confirm "mother", "dream", or "father" in text, portrait, or UI.
- End the slice on a door opening: Glider acknowledges there is more of the place than she has shown. No lore dump, no credits crawl.

**Edge cases:** bulk turn-in re-validates at the panel; if inventory changed, refuse with a clear message. Q4 completion should not require the player to have built the cottage.

### Side quests

`quest_shroom_collector` (50 shrooms → 50 stone) remains an optional repeatable side quest. It sits outside Q0–Q4, carries no rung or slip, and must never gate the main chain. Canon C6: no change to its numbers.

## 5.3 Dialogue engine

### As built

```text
DialogueResource {
  dialogue_id: String
  speaker_name: String
  portrait: Texture2D
  entries: Array[DialogueEntry]
}

DialogueEntry {
  text, speaker_override, portrait_override, expression, translation_key,
  quest_to_start, quest_to_complete,
  choices: Array[DialogueChoice]
}

DialogueChoice {
  text,
  next_dialogue: DialogueResource,
  set_flag: String,
  required_flag: String, required_flag_value: bool,
  hidden_if_flag: String
}
```

> [!NOTE] 🧭 Target vs as-built
> **As built**, `DialogueResource` has no `npc_id` field and no existing `.tres` sets one. Adding it is a **Phase 0 addition** (additive; existing files load with an empty value), but it must land before any TALK objective is wired — otherwise TALK can only match by dialogue file, which breaks once a dialogue is reused across NPCs.

`DialogueManager` owns the active dialogue, `shown_dialogues`, and the `choice_selected` signal. Picking a choice sets its flag and hands off to `next_dialogue`. A choice with no `next_dialogue` closes the conversation.

This is already enough to ship the canon choice contract:

| Contract requirement | As-built support |
|---|---|
| Choices are attention, not plot | Every choice returns to the same beat by authoring |
| Three verbs + silence | Separate `DialogueResource` branches per choice |
| Flags record attention | `set_flag` on `DialogueChoice` |
| Choices can be conditional | `required_flag` / `hidden_if_flag` |
| Quest events | `quest_to_start` / `quest_to_complete` on entries |
| No lockout | No failure state, no gated progression |

> [!IMPORTANT] Rebuild decision: no node graph in Phase 0
> The previous draft specified a full `DialogueNode` graph (`LINE / CHOICE / BRANCH / EVENT / JUMP / END / CAMERA`) as an M4 deliverable. The shipped choice system already satisfies the canon requirement. Building a graph engine in Phase 0 adds migration risk and authoring overhead without adding player value.
>
> **Phase 0 authors content on the linear + choices model.** The node graph is deferred to Phase 1, when a single conversation needs mid-flow conditions or events. The Phase 1 graph must load legacy `entries` unchanged.

### Phase 1 target (deferred — spec moved to Phase 1 plan)

> [!NOTE] Out of scope for this document
> The full `DialogueNode` graph spec — node types (`LINE / CHOICE / BRANCH / EVENT / JUMP / END / CAMERA`), event types, and the extended `QuestCondition` enum — is **not carried here**. It belongs in the Phase 1 design note. Carrying it here would create two dialogue models to maintain while only one ships.
>
> The Phase 1 graph must load legacy `entries` unchanged, reuse `DialogueChoice`, and append enum values to `QuestCondition` rather than reordering them.

## 5.4 Quest state machine

### As built

`QuestState { LOCKED = 0, UNLOCKED = 1, ACTIVE = 2, COMPLETED = 3 }`, `required_items`, `rewards`, `unlock_conditions`, `condition_operator`, `reward_dialogue_id`; deposits tracked separately.

### Target

Append states to preserve saved integers.

```gdscript
enum QuestState {
	LOCKED = 0,             # display: "Not started"
	UNLOCKED = 1,           # display: "Available"
	ACTIVE = 2,
	COMPLETED = 3,
	READY_TO_COMPLETE = 4,  # new
	# FAILED = 5 is reserved for Phase 1; do not add it in Phase 0
}
```

```text
             unlock_conditions met
LOCKED ─────────────────────────────► UNLOCKED
UNLOCKED ──accept (dialogue)────────► ACTIVE
ACTIVE ──all required objectives────► READY_TO_COMPLETE
READY_TO_COMPLETE ──turn in─────────► COMPLETED
ACTIVE ──timer expired (opt-in)────► FAILED
FAILED ──retry (opt-in)────────────► ACTIVE
```

### Objectives

```gdscript
class_name QuestObjective
extends Resource

enum Type {
	DELIVER,   # consume at turn-in
	COLLECT,   # query inventory or container; do not consume
	BUILD,     # a placed buildable with id exists
	HARVEST,   # lifetime counter
	TALK,      # dialogue finished with npc_id
	REACH,     # region/point visited
	CRAFT,     # recipe completed at a station
	FLAG,      # arbitrary story flag
	COUNTER    # generic counter key (till, plant, water, rat_stored)
}

enum CollectScope { INVENTORY, CONTAINER, ANY }

@export var id: String = ""
@export var type: Type = Type.DELIVER
@export var target_id: String = ""
@export var required_count: int = 1
@export var optional: bool = false
@export var hidden_until_active: bool = false
@export var description_key: String = ""
@export var collect_scope: CollectScope = CollectScope.INVENTORY
@export var counter_key: String = ""
```

**QuestResource additions:** `objectives: Array[QuestObjective]`, `turn_in_npc_id`, `category`, `sort_order`, `repeatable`, `time_limit_days`.

**Backward compatibility:** if `objectives` is empty and `required_items` is non-empty, synthesize `DELIVER` objectives at load. Existing quests keep working with zero edits.

**Counters:** `QuestManager` gains `_counters: Dictionary` (`{ "harvest:shroom": 12 }`), saved as `counters` inside the existing quests payload. `from_save_data` defaults missing counters to `{}`.

### Objective → event source

| Objective | Emitted by | Signal / query | Counter key |
|---|---|---|---|
| HARVEST | PlantingSystem | `harvested(item_id, amount)` | `harvest:<item_id>` |
| COUNTER (till) | PlantingSystem | `tile_tilled(coords)` | `till` |
| COUNTER (plant) | PlantingSystem | `object_placed(buildable_id, coords)` | `plant:<crop_id>` |
| COUNTER (water) | PlantingSystem | `tile_watered(coords)` | `water` |
| BUILD | PlantingSystem | `object_placed` / `object_removed` | existence query |
| COLLECT | Inventory / ContainerInventory | `has_item` / container sum at check time | none |
| CRAFT | ProcessingComponent / workbench | `processing_complete(recipe_id)` / `craft_completed(recipe_id)` | `craft:<recipe_id>` |
| TALK | DialogueManager | `dialogue_finished(dialogue_id)` + `DialogueResource.npc_id` | `talk:<npc_id>` |
| REACH | region Area2D | `body_entered(player)` | `reach:<region_id>` |
| FLAG | GameState | `flag_changed(name, value)` | none |
| COUNTER (rat) | CompanionManager | `item_stored(item_id, amount)` | `rat_stored` |

**Load reconciliation:** after `from_save_data`, `QuestManager.reconcile_states()` re-synthesizes objectives for ACTIVE quests and promotes ACTIVE → READY_TO_COMPLETE where every non-optional objective is already satisfied. Legacy ACTIVE saves must not stall under the new FSM.

**Turn-in:** READY_TO_COMPLETE requires all non-optional objectives complete. DELIVER items are consumed transactionally at turn-in; if inventory changed since the panel opened, re-validate and refuse with a clear message. This preserves the existing deposit panel's transactional behavior.

## 5.5 Field notes

Field notes are physical pickups, not quest rewards. They can be found out of order. They never explain the dream. They are pressed into the Herbarium, so the book has two authors.

| Note | Title | Location | Function | Canon status |
|---|---|---|---|---|
| FN1 | **On Asking** | Home Meadow, near the first dandelion patch | L1 artifact: an adult's handwriting in a child's world | **Canon sample** |
| FN2 | **On Machines** | Beside the Processor, under a clean drip tray | L3 artifact: the maker explains the machine as an opinion | **Canon sample** |
| FN3 | **On Building** | Inside the cottage, on a sill | G4 artifact: the house as a decision you can stand inside | **Canon sample** |
| FN4 | **On Water** | Wetstone Creek, in a reed bundle | Teaches that the creek is managed, not wild | `[OPEN: canon]` |
| FN5 | **On Keeping** | Shade Grove, pressed into a stump | The first note that sounds like a parent, not an engineer | `[OPEN: canon]` |
| FN6 | **On Leaving** | Windward Rise, Phase 1 | The note that makes the dam click | `[OPEN: canon]` |

**Rules**

- A note is never a quest reward and never auto-collected.
- A note never names the dream, the mother, or Vera.
- A note may be found in any order after its region opens.
- The Herbarium entry for a note preserves its handwriting. Do not restyle it.
- No note is required to finish a quest.

## 5.6 Placeholder policy

The previous draft used `[NARRATIVE PLACEHOLDER: Eugene to author lore/backstory]` throughout. Canon now fills most of those slots, so the old tags are retired. They are replaced by three specific markers:

| Marker | Meaning | Shipping rule |
|---|---|---|
| `[OPEN: canon]` | A question Eugene has deliberately left undecided | May exist in design docs; never in shipping dialogue |
| `[TUNE]` | A number awaiting playtest | May exist in design docs and code constants |
| `[ART GAP]` | An asset not yet produced | May exist in design docs and tickets |

**Validator:** the content validator greps shipping `.tres` and `.tscn` files for all three markers and fails the build if one is found in a player-facing string.

## 5.7 Writing rules

These are non-negotiable. They exist to protect the reveal and the tone.

1. **Dialogue ceiling.** A character may only confirm what Vera knows (§1.3). Author knowledge stays author knowledge.
2. **Deflect, do not lie.** Glider answers questions with questions, errands, or reframes. A lie breaks the ending; a deflection survives any ending.
3. **No "you're dreaming."** And no "you're not dreaming." Both close doors the ending may need.
4. **Glider never explains.** If she starts explaining, the scene is over.
5. **Vera never monologues.** Short questions. Adult maxims. Quiet precision under fear.
6. **"Sweetie" is a tell.** Use it under stress, not as decoration.
7. **The rat never talks.** No dialogue, no name, no portrait, no arc.
8. **No fourth lead.** The emotional cast is Vera, her mother, her father.
9. **Clues are physical.** A notch, a clean machine, a regrowing patch. Not a codex entry that says "the world is a dream."
10. **The player may know more than Vera. Never less.** The gap is the story.
11. **One rung per act.** Do not stack revelations in a single quest.
12. **Attention is optional.** A player who ignores every clue still finishes the loop and feels the warmth.

## 5.8 Content authoring workflow

1. Write dialogue in the choice schema: one `DialogueResource` per branch, `set_flag` for attention, `next_dialogue` to return to the shared beat.
2. Mark every unresolved line with the exact marker (`[OPEN: canon]`, `[TUNE]`, `[ART GAP]`).
3. Attach conditions and events in the inspector, not in code.
4. Run the dialogue validator: every `next_dialogue` resolves; every quest event references a real quest; every flagged choice returns to a reachable beat; no shipping line contains a marker.
5. Test with a debug dialogue launcher that jumps to any `dialogue_id` and any node.
6. Only Eugene promotes a line from draft to canon.

---

# 6. UI and UX

## 6.1 HUD layout at 1024×512

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ ┌──────────────┐                    ┌─ TOAST ─┐                  ┌─────────┐ │
│ │ DAY 3 · 08:20│                    │ +5 wood │                  │ MINIMAP │ │
│ │ SPRING·CLEAR │                    └─────────┘                  │  96×96  │ │
│ └──────────────┘                                                 └─────────┘ │
│ ┌──────────────┐                                                             │
│ │ QUEST TRACK  │                                                             │
│ │ ▸ Gather  3/5│                                                             │
│ │ ▸ Deliver 0/5│                                                             │
│ └──────────────┘                                                             │
│                                                                              │
│                                                                              │
│                          ⌜ E  Harvest ⌟                                      │
│                                                                              │
│ ┌────┬────┬────┬────┐                                     ┌───────────────┐  │
│ │HOE │CAN │AXE │PICK│                                     │ RAT · HAULING │  │
│ └────┴────┴────┴────┘        ┌────┬────┬┬────┬────┐       │ ▓▓▓▓▓░░░ 5/12 │  │
│  tool belt (4)               │ 1  │ 2  ││ 9  │ 0  │       └───────────────┘  │
│                              └────┴────┴┴────┴────┘                          │
│                                  hotbar (10)                                 │
└──────────────────────────────────────────────────────────────────────────────┘
```

### HUD element specification

| Element | Rect (x, y, w, h) | Behavior |
|---|---|---|
| Clock/weather | 8, 8, 148, 44 | Always visible; click opens map |
| Quest tracker | 8, 60, 200, 72 | Max 3 quests; collapsible; J opens log |
| Minimap | 920, 8, 96, 96 | Toggle M; region + pins |
| Toasts | 352, 8, 320, 32 | Queue max 3; 2.5 s each |
| Interact prompt | world-space | Follows target; shows glyph |
| Tool belt | 8, 448, 168, 44 | 1–4; hidden during build mode |
| Hotbar | 276, 448, 472, 56 | 10 slots; 1–0 when build mode active |
| Rat status | 856, 432, 160, 48 | Only when rat assigned |
| Dialogue | 128, 368, 768, 128 | Portrait 64×64 left; nameplate above |

**Rules**

- 8 px safe margin.
- All HUD elements respect a 16 px "quiet zone" around the center action area.
- HUD fades to 70% opacity when no input for 6 s; returns instantly on input.
- HUD clicks (clock, minimap) are consumed before world placement input; input precedence is defined in §6.5.
- Never place critical information in the bottom 64 px except hotbar/tool belt.

## 6.2 Menu flows

```text
MAIN MENU
├── Continue ──► World Select ──► Load
├── New World ──► Name ──► Confirm ──► Intro
├── Settings
│   ├── Audio
│   ├── Controls (remap)
│   ├── Display (window mode, UI scale)
│   └── Accessibility (text speed, reduce motion, high contrast)
└── Quit

IN-GAME (Esc / Start)
├── Resume
├── Inventory (Tab / Y)
├── Herbarium (H / Dpad-Left)
├── Crafting (K / Dpad-Right)
├── Quest Log (J / Dpad-Up)
├── Map (M / Dpad-Down)
├── Companion (C / LB)
├── Settings
└── Save & Return to Menu
```

Inventory, Herbarium, crafting, and quest log are full-screen overlays sharing a left nav rail and a right detail pane. One modal at a time. Esc closes the topmost modal only.

**Pause semantics:** opening any full-screen menu pauses the world (`get_tree().paused = true`) but not UI. Time also pauses during dialogue and modals so the player never misses a quest window or a day boundary.

### Build menu

A left-edge expandable panel, opened with Q / LB.

| Element | Behavior |
|---|---|
| Search | Filters buildables by name and category |
| Categories | Plants, Storage, Processing, Structures |
| Preview | Hover shows footprint, cost, and terrain requirement |
| Bind | Drag or press 1–0 to assign the selected buildable to a hotbar slot |
| Validation | Unaffordable or invalid entries are shown disabled with the reason |

### Map

Full-screen map opened with M / Dpad-Down.

| Element | Behavior |
|---|---|
| Fog | Undiscovered regions are blacked out; explored regions persist |
| Pins | Resources, quests, the cottage, the rat's home, and Glider's lookout |
| Waymarks | Player-placed markers, max 8 |
| Tracking | One tracked marker shows an off-screen arrow and distance; it clears when the target is on screen |
| Clock click | Opens the map directly |

## 6.3 Dialogue UI

- Panel 768×128 at bottom center, 9-patch frame.
- Portrait 64×64, left, with a 4 px inner border.
- Speaker nameplate above-left of the panel.
- Body text 8×14 pixel font, 3 lines max, typewriter at 40 chars/s.
- Continue indicator bottom-right; E / A advances, Esc / B closes if allowed.
- Choices appear as a vertical list above the panel, max 4, with focus highlight.
- No auto-advance. Text speed is a setting (20/40/80/instant).
- The choice list never shows verb labels. ASK / TEND / NOTICE are authoring taxonomy, not UI.
- A choice that only sets a flag uses a subtle "noted" tick on the choice row after selection; no toast, no journal popup.

## 6.4 Herbarium UI

The Herbarium is a book, not a codex. It is the one screen where the story is allowed to be read rather than inferred.

### Layout

```text
┌───────────────────────────────┬───────────────────────────────┐
│  INDEX                        │  ENTRY                        │
│  [ search… ]                  │  Dandelion                    │
│                               │  ┌─────────┐                  │
│  PLANTS                       │  │ sketch  │  Found: meadow   │
│   ▸ Dandelion                 │  └─────────┘  Uses: tuft, seed │
│   ▸ Mushroom                  │                               │
│   ▸ Reed                      │  Vera: "It comes back        │
│   ▸ Berry                     │  faster than it should."      │
│                               │                               │
│  FIELD NOTES                  │  Recipes: ── dandelion seed   │
│   ▸ On Asking                 │           ── compost          │
│   ▸ On Machines               │                               │
│                               │  [ 3 / 12 pages ]             │
│  RECIPES                      │                               │
│   ▸ Dandelion seed            │                               │
└───────────────────────────────┴───────────────────────────────┘
```

### Behavior

| Element | Behavior |
|---|---|
| Search | Filters plants, notes, and recipes by name and tag |
| Cross-links | Recipe names jump to the recipe page; plant names jump back |
| Entry body | Vera's own writing. Voice improves as the game progresses. |
| Field notes | Pressed into the book as pages. Same book, different hand. |
| Slot counter | Filling entries unlocks inventory slots (20 → 24 → 40) |
| Late change | An entry can gain a second line in a different hand, with no prompt |
| Processor | Appears under PLANTS as "Old Machine". Quiet joke, quiet clue. |
| Empty pages | Stay empty. Do not fill the book. Absence is the point. |

**Input:** H opens the book; left/right turns pages; Tab switches index/entry; Esc closes. Gamepad: Dpad-Left opens, bumpers turn pages.

**Save:** entry discovery, note placement, and slot unlocks persist in the dedicated `herbarium` payload (§7.3). Do not rebuild entries from current inventory on load; a plant may be discovered and later consumed.

## 6.5 Input mapping

**Current actions (as-built):** `Up`, `Left`, `Right`, `Down`, `sprint`, `hotbar_1..0`, `place`, `cancel`, `bulk_modifier`, `toggle_inventory`, `toggle_delete_mode`, `harvest`, `rotate_build`, `toggle_build_menu`, `ui_cancel`.

### Target mapping

| Action | Keyboard/Mouse | Gamepad | Notes |
|---|---|---|---|
| Move | WASD / arrows | Left stick | Deadzone 0.25 |
| Sprint | Shift | Left stick click | Hold |
| Interact | E | A / Cross | Context prompt |
| Use tool / place | LMB | X / Square | Context-sensitive |
| Cancel / back | RMB | B / Circle | Also closes modal |
| Tool 1–4 | 1–4 | D-pad L/R + face | Tool belt |
| Hotbar 1–0 | 1–0 | Bumpers cycle | Build mode |
| Toggle build menu | Q | LB / L1 | |
| Rotate | R | RB / R1 | Build mode |
| Delete mode | F | Y / Triangle | Hold to confirm bulk |
| Bulk modifier | Shift or Ctrl | RT / R2 | |
| Inventory | Tab | Y / Triangle (non-build) | |
| Herbarium | H | D-pad Left | New |
| Quest log | J | D-pad Up | New |
| Map | M | D-pad Down | New |
| Companion wheel | C (hold) | LT (hold) | New |
| Pause | Esc | Start | |
| UI accept | Enter / Space | A | |
| UI cancel | Esc | B | |

**Routing precedence:** UI consumes input first (HUD, modals), then placement/deletion modes, then tool use, then context interact, then movement — matching §3.1. A click on the clock or minimap never reaches the placement manager.

> [!WARNING] Input refactor sequencing
> The current actions are named `Up`, `Left`, `Right`, `Down` and are referenced in `player.gd` and UI. Renaming to `move_up` etc. is a Phase 0 refactor. Keep the old names as aliases during the transition and grep all references before removing them. Do not rename input actions in the same commit as gameplay changes.

## 6.6 Accessibility and feedback

- Remappable keyboard and gamepad bindings.
- Text speed and instant-text options.
- Reduce motion: disables screen shake, bobbing, and camera ease.
- High-contrast interaction highlights: color and shape (outline + icon), not color alone.
- UI scale 1× / 1.5× / 2× (integer, nearest-neighbor).
- Subtitles for all non-text audio cues (bell, rat task complete).
- No color-only states for soil moisture: dry = cracked overlay, wet = darker tile + droplet icon.
- Hold-to-confirm for destructive actions; default focus is always Cancel.
- The Herbarium's body text is never smaller than the dialogue font; it is the reading surface.

---

# 7. Technical Architecture

## 7.1 Autoload boundaries

| Autoload | Owns | Must not own | Save payload |
|---|---|---|---|
| `GameState` | World identity, story flags | Inventory, quests | `story_flags` |
| `Inventory` | Slots, stacks, held item | Build unlocks, hotbar | `inventory` |
| `Registries` | Item/buildable catalogs, unlocks, hotbar, recipes | Runtime world objects | `registries` |
| `QuestManager` | Quest states, deposits, counters | Dialogue display | `quests` |
| `DialogueManager` | Active dialogue, shown IDs | Quest logic | `dialogue` |
| `TipsManager` | Seen tutorial tips | Anything else | `tips` |
| `SaveManager` | World folders, JSON, migration | Gameplay state | — |
> [!NOTE] 🧭 Target vs as-built
> Only the first seven rows of this table exist in `project.godot` today. `WorldClock`, `AudioManager`, and `CompanionManager` are **not registered** — they are design targets created in M0, M6, and M3 respectively. Do not read this table as a list of implemented autoloads. Their creation tasks are in §8.2.

| `WorldClock` 🧭 | Day, time, season, weather | Growth logic | `world_clock` |
| `AudioManager` 🧭 | Buses, music, ambience | SFX ownership | `settings` (partial) |
| `CompanionManager` 🧭 | Companion registry, assignments, morning report | Task execution, pathfinding | `companions` |

**Boundary rules**

- Autoloads never reach into scene nodes. They expose signals and methods.
- Scene nodes may read autoloads; autoloads may not `find_child()` into the world except `SaveManager`'s existing save-time lookup (acceptable, but isolate it).
- `WorldClock` emits `day_advanced(day)`, `hour_changed(hour)`, `weather_changed(weather)`; `PlantingSystem`, `QuestManager`, and `AudioManager` subscribe.
- Do not add a global event bus in Phase 0. Signals on the owning autoload are enough.

**Player-owned state:** energy and watering-can charges live on the Vera scene node and persist under the existing `player` key via `to_save_data()` / `from_save_data()`. No new autoload; reload never refills them.

## 7.2 Resource schemas

All resources use `class_name`, `@export`, typed arrays, and stable string IDs. New fields get defaults so existing `.tres` files load unchanged.

### `BuildableItem` extensions

> [!NOTE] 🧭 Target vs as-built
> **As built**, `BuildableItem` has no `terrain_tags`, `requires_tilled_soil`, `max_per_region`, `dismantle_refund`, `unlock_quest_id`, or `category` fields. These are all 🧭 Target additions for M1/M2. Adding them is additive and defaults preserve existing `.tres` files, but they must be added before any buildable uses them — the reed-on-wet-soil rule (§3.2) and the region caps (§4.3) both depend on `terrain_tags`.

### `CropData` (new)

```gdscript
class_name CropData
extends Resource

@export var id: String = ""
@export var display_name: String = ""
@export var seed_item_id: String = ""
@export var harvest_item_id: String = ""
@export var harvest_min: int = 1
@export var harvest_max: int = 1
@export var growth_days: int = 3
@export var stage_count: int = 3
@export var regrow_days: int = 0                       # 0 = no regrow
@export var water_per_day: int = 1
@export var shade_bonus_yield: int = 0
@export var allowed_terrain: PackedStringArray = ["soil"]
@export var stage_textures: Array[Texture2D] = []
```

### `RecipeData` (new; workbench)

```gdscript
class_name RecipeData
extends Resource

@export var id: String = ""
@export var display_name: String = ""
@export var inputs: Dictionary = {}                    # { item_id: count }
@export var outputs: Dictionary = {}                   # { item_id: count }
@export var craft_time: float = 0.0
@export var station: String = "workbench"              # "workbench" | "processor"
@export var unlocked_by_default: bool = false
@export var unlock_quest_id: String = ""
@export var category: String = "Materials"
```

**Phase 0 duality:** `ProcessorRecipe` stays the processor's data class; `RecipeData` is the workbench's. CRAFT objectives count processor completions from `ProcessingComponent.processing_complete` and workbench completions from `craft_completed`. Unifying the two classes is a Phase 1 refactor.

### `QuestResource` extensions

```gdscript
@export var objectives: Array[QuestObjective] = []
@export var turn_in_npc_id: String = ""
@export var category: String = "Main"
@export var sort_order: int = 0
@export var repeatable: bool = false
@export var time_limit_days: int = 0                   # 0 = none
@export var narrative_rung: String = ""                # "L1".."L5", empty for side quests
@export var narrative_slips: PackedStringArray = []    # "G1".."G5"
# existing: id, title, description, required_items, rewards,
# npc_id, unlock_conditions, condition_operator, reward_dialogue_id
```

## 7.3 Save/load schema and versioning

### As built

```text
user://saves/<world_id>/world.json     { id, name, created_at, last_played, version: 1 }
user://saves/<world_id>/save.json      { version: 1, timestamp, inventory, planting,
                                         tips, story_flags, dialogue, registries,
                                         quests, player, ui_state }
```

Known payload shapes:

- `inventory` → `{ max_slots, slots: [{ item_id, count } | null] }`
- `quests` → `{ states: { quest_id: int }, deposits: { quest_id: { item_id: count } } }`
- `planting` → `{ plants: [{ x, y, buildable_id, ...extra }] }`

### Target: version 2, additive only

```json
{
  "version": 2,
  "timestamp": "2026-11-10T08:20:00",
  "world_clock": { "day": 3, "minutes": 500, "season": "spring", "weather": "clear" },
  "inventory": { "max_slots": 24, "slots": [] },
  "planting": {
    "plants": [
      { "x": -20, "y": 43, "buildable_id": "tree", "wild": true, "ready_day": 0 }
    ],
    "soil": [
      { "x": 4, "y": 7, "state": "TILLED", "moisture": 1, "modifier": "NONE" }
    ]
  },
  "quests": {
    "states": { "q_first_morning": 3, "q_turning_ground": 2 },
    "deposits": { "q_first_morning": { "shroom": 5 } },
    "counters": { "harvest:shroom": 9, "till": 4 }
  },
  "companions": {
    "rat_1": { "home_tile": [10, 4], "zones": [[3, 4, 7, 7]], "stamina": 100, "items": {} }
  },
  "herbarium": { "entries": [], "notes": [], "unlocked_slots": 20 },  # 🧭 Target: no Herbarium code exists yet
  "tips": {},
  "story_flags": {},
  "dialogue": {},
  "registries": {},
  "player": {
    "position": { "x": 320, "y": 200 },
    "energy": 72,
    "can_charges": 14,
    "tool_tier": 1
  },
  "ui_state": {},
  "settings": { "text_speed": 40, "reduce_motion": false }
}
```

### Migration rules

| Rule | Detail |
|---|---|
| Never rename keys | Add new keys; keep old ones readable |
| Default missing keys | Every `from_save_data` treats absence as a default |
| Append enum values only | Quest states and condition types must never be reordered |
| Version dispatch | `_migrate(data)` switches on version; v1 → v2 fills defaults |
| Unknown keys | Preserve and round-trip them; do not silently delete |
| Atomic write | Write `save.json.tmp`, `flush()`, verify size > 0, then `rename()` over `save.json` |
| Backup | Keep `save.json.bak` from the previous successful save |
| Corruption | If parse fails, try `.bak`; if both fail, load a fresh world and keep the corrupt file for diagnosis |
| Autosave | 60 s, on sleep, on turn-in, on scene exit; never mid-dialogue or mid-placement |
| Newer save | `version > SAVE_VERSION` loads best-effort read-only; saving is blocked with a clear message |
| Container overflow | Merge into free slots; spill remainder to ground at the container; never silently discard |
| Quest reconciliation | Re-evaluate ACTIVE quests after load and promote to READY_TO_COMPLETE when satisfied |
| Inventory slots | v1 worlds keep their saved `max_slots`; only new worlds start at 24 |
| Rat save | `CompanionManager` is the only restore path; the legacy `rat` sub-key is erased on migration |

### Migration skeleton

```gdscript
func _migrate(data: Dictionary) -> Dictionary:
	var v := int(data.get("version", 1))
	if v > SAVE_VERSION:
		push_warning("Save version %d is newer than %d; loading read-only." % [v, SAVE_VERSION])
		read_only = true
		return data

	if not data.get("planting") is Dictionary:
		data["planting"] = {}
	if not data["planting"].get("soil") is Array:
		data["planting"]["soil"] = []
	if not data.get("quests") is Dictionary:
		data["quests"] = {}
	if not data["quests"].get("counters") is Dictionary:
		data["quests"]["counters"] = {}

	# Herbarium has no legacy source; seed defaults so the payload is always present.
	data["herbarium"] = data.get("herbarium", {"entries": [], "notes": [], "unlocked_slots": 20})

	if v < 2:
		data["world_clock"] = data.get("world_clock", {
			"day": 1, "minutes": 360, "season": "spring", "weather": "clear"
		})
		data["companions"] = data.get("companions", {})
		data["player"] = data.get("player", {})
		data["player"]["energy"] = data["player"].get("energy", 100)
		data["player"]["can_charges"] = data["player"].get("can_charges", 20)
		data["version"] = 2

	# Legacy mushroom-house entries embed a `rat` sub-dictionary. Move it into the
	# companions payload instead of dropping it, so rat state survives the migration.
	for entry in data["planting"].get("plants", []):
		if entry is Dictionary and entry.get("rat") is Dictionary:
			var rat_data: Dictionary = entry.erase("rat")
			data["companions"][rat_data.get("home_id", rat_data.get("home_tile", "rat_1"))] = rat_data
	return data
```

`SAVE_VERSION` is 2. `read_only` makes `save_game()` return false with a user-facing message instead of overwriting a newer save.

> [!DANGER] Current save risk
> `_save_json()` writes directly to the target file. A crash mid-write can corrupt a save. Atomic replace + backup is a Phase 0 requirement, not a polish task.

## 7.4 Scene and node architecture

```text
World (Node2D)
├── TileMapLayer            ground
├── SoilLayer (TileMapLayer) 🧭 Target (M1): tilled / wet variants
├── YSortRoot                entities sorted by Y
│   ├── Vera                 (currently named "Hana"; rename §8.5)
│   ├── Glider
│   ├── RatAssistant
│   └── Buildables
├── PlantingSystem
│   ├── PlacementManager
│   ├── DeletionManager
│   └── InteractionManager
├── NavigationRegion2D
└── UI (CanvasLayer)
    ├── ClockWidget 🧭 Target (M5)
    ├── HerbariumPanel 🧭 Target (M5)
    └── …
```

**Rules**

- Keep node names stable. `SaveManager` looks up Vera and `PlantingSystem` by name until §8.5 lands.
- Add `SoilLayer` as a sibling; do not repurpose the ground layer.
- Crops are `Sprite2D`-based like existing plants, but growth is driven by `CropPlot`, not `GrowthComponent` timers.
- Keep `Plant` for legacy/wild plants; add `growth_mode: TIMER | DAY` so existing scenes keep working.
- One `NavigationRegion2D`; bake after placing static building collisions. NPCs use `NavigationAgent2D`; **the rat uses direct steering in Phase 0** (§3.4) and gains nav-agent pathfinding in Phase 1.
- Disable `_process` on off-screen ambient nodes via `VisibleOnScreenNotifier2D` where it matters.
- The cottage's interior is a separate collision/zone 🧭 Target (M2) so Glider's pathing can exclude it (§3.7).

## 7.5 Performance budgets

| Metric | Budget | Measurement |
|---|---|---|
| Frame rate | 60 FPS @ 1152×648 | Godot profiler |
| Frame time | ≤ 16.6 ms | `Performance.get_monitor(TIME_PROCESS)` |
| Script time | ≤ 6 ms | Profiler |
| Draw calls | ≤ 150 | `RENDERING_TOTAL_DRAW_CALLS_IN_FRAME` |
| Visible sprites | ≤ 400 | Scene audit |
| Total nodes | ≤ 2,500 active | Remote scene tree |
| Physics bodies | ≤ 80 | Debugger |
| AI updates | Rat 10 Hz, NPC 5 Hz | Code audit |
| Crop growth | 1 tick per day | Code audit |
| Save size | ≤ 2 MB | File size |
| Save duration | ≤ 100 ms | Timed log |
| Load duration | ≤ 1.5 s | Timed log |
| Texture memory | ≤ 128 MB | Monitor |
| Audio voices | ≤ 16 simultaneous | Bus config |

**Optimization rules**

- No per-frame `find_child`, `get_nodes_in_group`, or dictionary allocation in `_process`.
- Cache node references in `@onready`.
- Use `Timer` or accumulated delta for AI ticks, not per-frame state machines.
- Day rollover work is batched and spread across frames if it exceeds 4 ms.
- Do not add per-crop `_process`; a single `PlantingSystem` day tick is enough.

## 7.6 Validation harness

Per project guidelines, validation is manual/runtime today. Add a small deterministic harness in Phase 0:

```text
tests/
├── headless_day_advance.gd      # pure FarmDayTick; no scene tree required
├── headless_save_roundtrip.gd   # SceneTree script; loads world.tscn; one rat restore path
├── headless_dialogue_graph.gd   # every next_dialogue resolves, no unreachable choices (linear + choices model)
└── fixtures/v1_save/            # committed v1 save + expected-state manifest
```

**Harness shape:** `--script` requires a `SceneTree`-extending script. Autoloads are only reliable with the project loaded, so the save round-trip test calls `change_scene_to_file("res://scenes/world/world.tscn")` and awaits two frames. The day-advance test calls a pure `FarmDayTick.advance(plots, day, weather)` extracted from `PlantingSystem`; it must not depend on scene nodes. The v1 fixture is committed, never hand-made at test time.

**30-day invariants:** growth only when watered; wilt clears on the first watered day; `wilt_days` resets; reed requires moisture 2; moisture decays once per day; no crop is removed without returning its seed; wild nodes never duplicate and flip readiness in place.

Run with:

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script tests/<file>.gd
```

### Mandatory smoke checks

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import --no-header
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 120 --no-header
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . \
  --scene res://scenes/world/world.tscn --quit-after 120 --no-header
```

Fail on `ERROR`, `SCRIPT ERROR`, parse errors, missing resources, or failed assertions even when the exit code is 0. Use an isolated `user://` directory for save tests; never touch the player's real saves.

## 7.7 Godot 4.7 specifics and traps

| Topic | Guidance |
|---|---|
| Renderer | GL Compatibility; no Forward+ features, no SDFGI, no volumetric fog |
| Stretch | `canvas_items` + `expand`; design for 1024×512 but tolerate wider aspect |
| Pixel snap | `snap_2d_transforms_to_pixel` and `snap_2d_vertices_to_pixel` are on; do not animate sprites at sub-pixel positions |
| Texture filter | 0 (nearest); never change per-sprite |
| TileMap | Use `TileMapLayer`; one layer for ground, one for soil |
| Physics interpolation | On; ensure teleports (save load, region transitions) call `reset_physics_interpolation()` |
| Navigation | Bake `NavigationRegion2D` after static geometry changes; `NavigationAgent2D` for rat/NPC |
| Resources | Stable `uid://`; commit `.gd.uid`; avoid moving `.tres` without updating references |
| Typed arrays | Use `Array[QuestObjective]`, `Array[DialogueNode]`; they serialize correctly in `.tres` |
| Signals | Prefer typed signal args; disconnect on free where the emitter outlives the receiver |
| 2D lights | Validate under GL Compatibility before committing to `PointLight2D` |
| Pause | UI uses `PROCESS_MODE_ALWAYS`; world nodes pause |
| JSON | Godot JSON has no integer type; all numbers load as floats — cast with `int()` on read |
| Container object version | `storage_building.gd` uses a per-object `version` key; rename to `object_version` when touched to avoid confusion with save dispatch |
| Legacy scene | `scenes/barrel.tscn` duplicates `scenes/entities/buildables/resources/barrel.tscn`; remove after reference check |
| Cottage | `cozy_cottage.gd` is a plain `Node2D` with manual footprint math, not a `StorageBuilding`; do not assume container APIs |

---

# 8. Production

## 8.1 Phase 0 scope guardrails

### In scope

- **Three authored pockets:** Home Meadow, Wetstone Creek, and Shade Grove (which opens on the slice's final beat). Windward Rise is visible but unreachable; Quiet Ruin is fogged.
- **Four crops:** dandelion, mushroom, reed, berry.
- **Six buildables exist today** (dandelion, mushroom plant, tree, barrel, mushroom house, processor, stone_deposit) plus the untracked `cozy_cottage`. **Chest and workbench are 🧭 Target** — no `.tres` files exist yet, so the Phase 0 buildable count is 7, not 9. See §3.3.
- **One rat companion, one Glider NPC.**
- **Five quests:** Q0–Q4.
- **Day cycle, three weather types, energy, save v2, controller parity.**
- **Ground-item overflow and day-rollover sweep.**
- **HUD, inventory, Herbarium, crafting, quest log, map, pause, dialogue choices.**
- **Cottage threshold rule** (Glider pathing excludes the interior).
- **Field Notes 1–3** placed as physical pickups.

### Out of scope

Combat, fishing, cooking, romance, seasons beyond spring, additional biomes, multiplayer, localization, achievements, Steam integration, procedural generation, tool durability, animal husbandry, player augments (original pitch), shops, the Phase 1 dialogue node graph, recorded audio content (buses and silent placeholders only), and the beaver reveal.

> [!WARNING] Baseline working tree is dirty
> At `706ea09` the tree already contains pre-existing modified/deleted art-review files, untracked images, `.opencode/`, and `.DS_Store`. Do not stage, revert, or delete them. Work on a branch and keep Phase 0 commits limited to the files each task names.

## 8.2 Milestones

| Milestone | Deliverable | Exit criteria |
|---|---|---|
| **M0 — Foundation** | Input refactor, `WorldClock`, `SoilLayer` stub, save v2 skeleton, atomic write, debug overlay | Import + main scene + world scene clean; save/load round-trip passes with a v1 save |
| **M1 — Farming** | Soil states, 4 crops, watering, day rollover growth, harvest, field notes as pickups | 4 crops grow only when watered; 30-day headless test passes; no crop loss on neglect |
| **M2 — Building** | Validation order, dismantle rules, chest, workbench, cottage threshold zone, refund fix | Container cannot be deleted with items; bulk placement capped at 32 tiles with partial report; no negative inventory; Glider cannot enter the cottage |
| **M3 — Companion** | Rat nav + FSM + command wheel + morning report | Rat completes 20 consecutive harvest→store loops without stuck state; persists safely |
| **M4 — Content** | Choice-driven dialogues, 5 quests, Glider slips G1–G5, field notes, legacy quest retirement | All quests completable end-to-end; every `next_dialogue` resolves; every quest's rung/slip mapping is present |
| **M5 — UI/UX** | HUD, quest log, map, crafting UI, Herbarium UI, controller focus | Full loop playable with gamepad only; Herbarium search and cross-links work |
| **M6 — Persistence and polish** | v1→v2 migration, autosave, backup, audio buses, settings | Save from v1 loads in v2; crash-mid-write test recovers from `.bak` |
| **M7 — Validation** | Playtest build, perf pass, canon audit, bug triage | All acceptance criteria met; no `ERROR` in logs; no author knowledge stated on screen |

**Suggested sequencing:** M0 → M1 → M3 → M2 → M4 → M5 → M6 → M7. Companion before building because the rat exposes storage and pathing issues early.

### M0 atomic tasks

- [ ] Rename input actions to `move_up` / `move_down` / `move_left` / `move_right`, keep old names as aliases (separate commit)
- [ ] Add `WorldClock` autoload with `day_advanced`, `hour_changed`, `weather_changed` signals
- [ ] Add `SoilLayer` `TileMapLayer` sibling in `world.tscn`
- [ ] Add `version: 2` dispatch and `_migrate()` in `SaveManager`
- [ ] Atomic write: tmp file → verify → rename; keep `save.json.bak`
- [ ] Debug overlay: day/time/weather/energy panel (F3)
- [ ] Record the dirty-tree baseline; do not touch pre-existing modified/deleted paths
- [ ] Commit `tests/fixtures/v1_save/` and `headless_save_roundtrip.gd`
- [ ] Smoke: import + main scene + world scene clean

### M1 atomic tasks

- [ ] `CropData` resource class
- [ ] `CropPlot` node with day-based growth; `Plant.growth_mode: TIMER | DAY`
- [ ] Soil state/moisture payload under `planting.soil`
- [ ] Wild-node `wild` + `ready_day` fields and day-rollover readiness
- [ ] Hoe and watering can interactions with energy costs; persist energy and can charges in `player`
- [ ] Harvest → inventory, regrow support, ground-item overflow + sweep
- [ ] Field Note 1 pickup near the first dandelion patch; Herbarium hand-off stub
- [ ] `headless_day_advance.gd` 30-day pure-logic test

### M2 atomic tasks

- [ ] Placement validation order in `PlacementManager`
- [ ] Dismantle rules: empty-first, refund policy, bulk partial reporting
- [ ] Chest buildable + container capacity; container overflow merge/spill on load (no `chest.tres` exists yet — this task creates it)
- [ ] Workbench + `RecipeData` (no `workbench.tres` exists yet — this task creates it)
- [ ] Bulk placement 32-tile cap; preserve validate-all-before-charge behavior
- [ ] Cottage interior exclusion zone; Glider pathing never enters
- [ ] Remove legacy `scenes/barrel.tscn` after reference check

### M3 atomic tasks

**Phase 0 (as-built five-state build, direct steering):**

- [ ] Rat completes 20 consecutive harvest→store loops without wedging on buildings
- [ ] `CompanionManager` autoload; remove rat from `MushroomHouse.get_save_data()`
- [ ] Companion payload keyed by `home_tile`, not an object ID
- [ ] 20-loop soak + save/load single-restore-path test
- [ ] Morning report UI
- [ ] Companion wheel (C / LB): follow, work here, wait, home

**Phase 1 (deferred, not a Phase 0 task):** `NavigationAgent2D` pathfinding, repath + stuck timer, and the `GOTO`/`WORK`/`HAUL`/`STORE`/`REST`/`STUCK` states. The rat ships with Idle/Move/Harvest/Deposit/ReturnHome and direct steering — see §3.4.

### M4 atomic tasks

- [ ] Author Q0–Q4 `.tres` with objectives, rung/slip metadata, and dialogue branches
- [ ] Author the four-way intro choice at the name ellipsis
- [ ] Implement G1, G2, G3, G4, G5 as choice- or quest-triggered beats
- [ ] Field Notes 1–3 placed; FN4–FN6 slots reserved
- [ ] Replace `intro_awakening.tres` with the `LGD Story` beats plus the ellipsis choice
- [ ] Retire `build_base` (conditional on D9) and `test_quest` to `resources/quests/_legacy/` after reference check; keep `quest_shroom_collector` as an optional repeatable side quest
- [ ] Populate `narrative_rung` / `narrative_slips` on every Q0–Q4 quest resource
- [ ] De-hardcode `glider.gd` onto `NPCAction` + quest IDs
- [ ] Re-point `wood_to_acorn` unlock from the legacy quest to Q3 acceptance
- [ ] Dialogue validator: every `next_dialogue` resolves, no unreachable choices, no marker tags in shipping strings
- [ ] Canon audit: no line states author knowledge; no "dreaming" confirmation

### M5 atomic tasks

- [ ] Clock/weather widget, quest tracker, minimap toggle
- [ ] Quest log, map, crafting panels
- [ ] Herbarium book UI: index, search, cross-links, note pages, slot counter
- [ ] Gamepad bindings + focus navigation
- [ ] Toasts, prompts, accessibility settings

> [!NOTE] 🧭 Phase 1
> The 4-slot tool belt and `tool_type`/`tool_tier` fields are **Phase 1** (§3.1, §3.6). Phase 0 keeps the 10-slot buildables-only hotbar. Do not add the tool belt to M5.

### M6 atomic tasks

- [ ] v1→v2 migration matrix, including the 30-slot barrel and ACTIVE→READY cases
- [ ] Autosave on sleep, turn-in, scene exit
- [ ] Audio buses + settings
- [ ] Settings persistence

### M7 atomic tasks

- [ ] Playtest build
- [ ] Performance pass against §7.5 budgets
- [ ] Canon audit and acceptance review
- [ ] Bug triage

## 8.3 Acceptance criteria

### Functional

- [ ] New world → intro → Q0 → Q4 completable in one session.
- [ ] Save → quit → relaunch → continue restores inventory, quests, crops, soil, containers, rat home, time, weather, energy, can charges, and Herbarium entries.
- [ ] A v1 save loads without data loss (quests, inventory, placed objects, story flags, container contents).
- [ ] A v1 barrel with 30 slots loads with zero orphaned items.
- [ ] Dismantling a container with items is blocked or safely transfers contents.
- [ ] Crops never vanish from neglect; wilted crops revive when watered.
- [ ] Rat exits STUCK ≤ 3.5 s after last progress and completes a task or returns home ≤ 10 s; 20-loop soak passes.
- [ ] All 5 quests handle out-of-order progress without soft-locking.
- [ ] Mid-day save/load restores energy and can charges exactly (no refill exploit).
- [ ] Glider never crosses the cottage threshold, including after save/load and path recomputation.

### UX

- [ ] Full loop playable with gamepad only.
- [ ] Every interaction has a visible prompt and an audible/tactile confirmation.
- [ ] Quest tracker shows exact counters.
- [ ] No modal can trap the player; Esc always returns to gameplay.
- [ ] Herbarium search returns results across plants, notes, and recipes; cross-links navigate.
- [ ] Dialogue choices never exceed three visible options plus silence.

### Technical

- [ ] 60 FPS at 1152×648 on the target workstation.
- [ ] No `ERROR`, `SCRIPT ERROR`, missing resource, or parse warning in smoke logs.
- [ ] Save file ≤ 2 MB; save ≤ 100 ms; load ≤ 1.5 s.
- [ ] Draw calls ≤ 150; active nodes ≤ 2,500.
- [ ] No per-frame allocations in `_process` for AI or crops; verified with the Godot profiler over a 5-minute session (manual check — there is no CI).

### Content and narrative

- [ ] No `[OPEN: canon]`, `[TUNE]`, or `[ART GAP]` marker appears in a shipping string.
- [ ] No player-facing text says "Hana".
- [ ] No character states author knowledge (§1.3 ceiling).
- [ ] No line says "you're dreaming" or "you're not dreaming".
- [ ] The rat has no dialogue, name, portrait, quest, or emotional beat.
- [ ] Every reveal rung is reachable; one rung per act; no two rungs in the same quest.
- [ ] Every Glider line passes the §1.4 protocol audit.
- [ ] Every quest has an explicit rung/slip mapping and no unbound rung.
- [ ] Field Notes 1–3 are findable in any order and are never quest rewards.
- [ ] The slice ending opens Shade Grove without confirming mother, dream, or father.

## 8.4 Risk register

| # | Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|---|
| R1 | Save corruption on crash | Medium | High | Atomic write + `.bak` + migration tests |
| R2 | Rat pathfinding stuck | High | Medium | NavigationAgent2D, stuck timer, return-home fallback |
| R3 | Day cycle makes sessions drag | Medium | High | 45 s/hour, sleep anytime, no forced waiting |
| R4 | Inventory churn | High | Medium | Rat hauling, 24 slots, deposit-all, 400 stacks |
| R5 | Scope creep into combat/biomes | High | High | Explicit out-of-scope list; Phase 0 gate |
| R6 | Dialogue migration breaks old `.tres` | Medium | High | Legacy entries fallback + validator |
| R7 | 2D lights fail under GL Compatibility | Medium | Low | CanvasModulate fallback |
| R8 | Input refactor breaks existing scenes | Medium | Medium | Alias actions, grep, separate commit |
| R9 | Crop growth produces save bloat | Low | Medium | 1 tick/day, compact soil records |
| R10 | Art pass outruns systems | Medium | Medium | Systems-first milestone gate |
| **R11** | **Canon drift: a writer states author knowledge on screen** | **Medium** | **High** | **§1.3 ceiling, §1.4 protocol, M4 canon audit, Eugene sign-off on every promoted line** |
| **R12** | **Clue opacity: players miss every hint and read the game as pure cozy** | **Medium** | **Medium** | **Clues on three channels (art, notes, dialogue); optional; playtest recall question** |
| **R13** | **Tone mismatch: Glider reads sinister too early** | **Medium** | **High** | **Write Acts I–II with fear D; warmth first; no ominous scoring** |
| **R14** | **Cottage threshold pathing traps Glider** | **Low** | **Medium** | **Exclusion zone test; return-home fallback; G4 dialogue from doorway** |

## 8.5 Hana → Vera rename plan

This is a small, contained refactor. It is **not** part of the GDD rebuild; it is a tracked code task. Do not partially rename.

**Current occurrences (6):**

| File | Occurrence |
|---|---|
| `scenes/player/player.tscn` | Node name `"Hana"`; SpriteFrames path `hana_sprite_frames.tres` |
| `scenes/world/world.tscn` | Instance name `"Hana"` under `YSortRoot` |
| `scenes/world/world.gd` | `get_node_or_null("YSortRoot/Hana")` |
| `scripts/planting_system.gd` | `ysort_root.get_node_or_null("Hana")` |
| `scripts/autoloads/save_manager.gd` | `find_child("Hana", true, false)` (×2) |
| `tools/tmp_visual_check.gd` | `get_node_or_null("YSortRoot/Hana")` |

**Procedure**

1. Branch from the current baseline; do not mix with gameplay changes.
2. Rename the node in `player.tscn` and the world instance to `Vera`.
3. Update the four lookup sites.
4. `grep -rn "Hana" --include=*.gd --include=*.tscn --include=*.tres scenes scripts tools` must return zero.
5. Run import + main scene + world scene smoke tests.
6. Commit with the `.gd.uid` files untouched (no script moves).
7. Rename `hana_sprite_frames.tres` only in the art pass, with UID updates and reference checks.

**Save compatibility:** the save key is `player`, not the node name. No migration is required. Existing saves restore position and state unchanged.

---

# 9. Decisions and Open Questions

## 9.1 Decisions required from Eugene (D1–D9)

Each can be answered independently. The body assumes the recommended value; choosing another option requires the targeted edits noted.

| ID | Decision | Options | Recommendation | Status |
|---|---|---|---|---|
| **D1** | Day length (§4.4) | 45 s per in-game hour (15 min/day) vs 60 s (20 min/day) | 45 s | ☐ |
| **D2** | Energy model (§2.7) | Soft slowdown at 0 vs hard action block | Soft slowdown | ☐ |
| **D3** | Rat capacity (§3.4) | 12 units vs 6 (more trips, more visible) vs 24 (less friction) | 12 | ☐ |
| **D4** | Tool belt UI (§3.1, §6.1) | Separate 4-slot strip vs merge tools into the 10-slot hotbar | Separate | ☐ |
| **D5** | Quest states (§5.4) | Append READY_TO_COMPLETE + FAILED vs keep 4 states and auto-complete | Append | ☐ |
| **D6** | Weather (§4.4) | Clear + overcast + rain in Phase 0 vs all five types | Three types | ☐ |
| **D7** | Region count (§4.2, §8.1) | 3 playable pockets in Phase 0 (Home, Creek, Grove) vs 2 (faster) vs 5 (riskier) | 3 | ☐ |
| **D8** | Narrative tone (§2.4) | hopeful-quiet vs melancholy vs whimsical | **Resolved by canon:** warm surface, grief undertow | ☑ canon |
| **D9** | Player house (§3.3, §5.2) | Player-built cottage (`cozy_cottage`) vs Glider-granted 200-shroom house (`build_base`) | Player-built cottage; retire `build_base` | ☐ |

> [!WARNING] Two homes exist in the data today
> `build_base` (200 shrooms → `mushroom_house`) is still in `resources/quests/build_base_quest.tres` and `glider.gd` still grants the house on its completion. Meanwhile `cozy_cottage` is already unlockable by wood via `_unlock_rules`. Until D9 is answered, the code has two competing answers to "where does Vera live?", and G4 (§1.4) has no definite threshold to point at. **D9 is a decision, not a done thing.**

> [!NOTE] D8 resolution
> The character bible settles the tone: "The cozy loop is not a distraction from the story — it is the mother's strategy." That is neither pure whimsy nor melancholy. It is **warmth with an undertow**. D8 is closed; the remaining question is execution, not direction.

> [!NOTE] D9 context
> `cozy_cottage` already exists as a player buildable (20 shroom + 30 wood) and is unlocked by wood in `Registries`. The legacy `build_base` quest ("A Home for You", 200 shrooms) currently grants a `mushroom_house`, not a cottage. Keeping both creates two answers to "where does Vera live?" and muddies G4. Recommendation: the cottage is hers, the mushroom house is the rat's, and `build_base` retires.

## 9.2 Open canon questions

These block a full writing pass. Until answered, write every scene so all answers remain possible.

| # | Question | Why it blocks | Safe writing rule |
|---|---|---|---|
| **O1** | Why is Vera asleep? Ordinary sleep, illness, coma, grief, or something the game never names? | It is the load-bearing mystery. Every ending depends on it. | Never state a cause. Never imply a hospital, a bed, or a time skip. |
| **O2** | Does Vera wake at the end — and does the player see it, or only infer it? | Determines whether the final beat is a wake-up, a cut, or a refusal. | Do not promise a return. Do not promise that she stays. |
| **O3** | When does the beaver appear? Mid-game, ending, or post-credits? | Determines Act III's shape and the L5 artifact. | Keep the father offstage in Acts I–II. Field notes only. |
| **O4** | Does the dream world persist after Vera wakes? Is the house she built still there? | Determines whether the cottage is a monument or a discarded set. | Do not show the world after a waking. Do not say it ends. |
| **O5** | Which fear drives Glider: A, B, C, or D? (§1.4) | Changes her performance from warm to desperate to sinister. | Write Acts I–II with D. Decide A/B/C only when the ending is written. |

## 9.3 Design questions

| # | Question | Recommendation | Status |
|---|---|---|---|
| Q1 | Does the Herbarium gate inventory slots, or only track discovery? | Gate slots (20 → 24 → 40). It gives the book a mechanical reason to exist. | ☐ |
| Q2 | Is there a shop in Phase 0? | No. Quests and processing supply everything. | ☐ |
| Q3 | Does the cottage have an interior scene or a cutaway? | Cutaway in Phase 0; interior scene in Phase 1. | ☐ |
| Q4 | Does Glider's scout utility ship in Phase 0? | No. Phase 1. | ☐ |
| Q5 | Is there a day-one tutorial rail? | Soft prompts only; no forced tutorial. | ☐ |
| Q6 | Does the rat get upgrades in Phase 0? | No. Speed/capacity upgrades are Phase 1. | ☐ |

---

# Appendices

## Appendix A — Naming and file conventions

| Asset | Pattern | Example |
|---|---|---|
| Item | `resources/items/<id>.tres` | `resources/items/shroom.tres` |
| Buildable | `resources/buildables/<id>.tres` | `resources/buildables/barrel.tres` |
| Crop | `resources/crops/<id>.tres` | `resources/crops/dandelion.tres` |
| Recipe | `resources/recipes/<id>.tres` | `resources/recipes/wood_to_acorn.tres` |
| Quest | `resources/quests/<id>.tres` | `resources/quests/q_first_morning.tres` |
| Dialogue | `resources/dialogues/<id>.tres` | `resources/dialogues/q0_glider_intro.tres` |
| Script | `snake_case.gd` | `world_clock.gd` |
| Class | `PascalCase` | `WorldClock` |
| Scene | `<name>.tscn` | `crop_plot.tscn` |
| Signal | past tense | `day_advanced`, `quest_completed` |
| Save key | `snake_case`, stable forever | `world_clock`, `story_flags` |

**ID rules**

- IDs are lowercase `snake_case`, unique across their registry.
- Never reuse an ID for a different concept.
- Never rename an ID without a migration map.
- Quest IDs use the `q_` prefix; dialogue IDs use the quest prefix when tied to a quest.
- Fiction names live in `display_name`, never in IDs. `vera` may appear in flags; `hana` must not appear in new content.

## Appendix B — Glossary

| Term | Meaning |
|---|---|
| Buildable | A placeable object defined by `BuildableItem` |
| Crop | A plant with day-based growth defined by `CropData` |
| Plot | A tilled soil tile that can hold one crop |
| Zone | A rectangular area assigned to the rat for work |
| Day rollover | The 06:00 batch that advances growth, moisture, respawns, and weather |
| Ready to complete | All required objectives met; awaiting NPC turn-in |
| Morning report | Summary of companion and overnight activity shown on wake |
| Pocket | A hand-authored region with a distinct resource/visual identity |
| Legacy plant | An existing timer-grown `Plant` that keeps its old behavior |
| Rung | One step on the reveal ladder (L1–L5) |
| Slip | An authored moment where Glider's cover thins (G1–G5) |
| Ceiling | The limit of what Vera knows and may say (§1.3) |
| Deflection | A non-answer that survives any ending; preferred over a lie |
| Marker | A design-time tag (`[OPEN: canon]`, `[TUNE]`, `[ART GAP]`) |

## Appendix C — Provenance

| Source | Role | Location |
|---|---|---|
| `LGD — Character Profiles` | Narrative canon; character bible; reveal ladder; choice contract | Google Drive, Lets-Grow-Dandelions |
| `LGD Story` | Intro script and canon beats | Google Drive, Lets-Grow-Dandelions |
| `Lets Grow Dandelions` | Original systems pitch (movement, UI, helpers, buildings) | Google Drive, Lets-Grow-Dandelions |
| `LGD — Master Game Design Document` | Previous systems blueprint (superseded by this rebuild) | Google Drive, Lets-Grow-Dandelions |
| `LGD — Master Game Design Document (backup pre-tables)` | Pre-conversion backup | Google Drive, Lets-Grow-Dandelions |
| Repository guidelines | Engineering conventions and validation | `AGENTS.md` |
| Art direction | Style and animation guides | `art_review/` |

**Audit history:** the previous draft's skeptic plan audit, revision response, and delta re-audit are preserved in the Drive document and in the Obsidian plan record. They are not reproduced here. This rebuild inherits the approved systems spine at `706ea09` and adds the canon reconciliation.

**Rebuild audit (2026-11-11).** The rebuilt GDD was audited against the codebase at `706ea09` by the skeptic reviewer. Verdict: **revisions requested**. The audit found 12 critical findings and 12 high findings, all of them the same class of defect: **the document asserted things that do not exist in the repository** (autoloads, resource fields, save payloads, rat FSM states, dialogue node graph scope). Full record: `Obsidian/Projects/LGD/Reviews/LGD GDD Rebuild — Skeptic Audit.md`.

**Revisions applied.** Every critical and high finding was resolved by marking the claim's true state rather than by deleting it:

- **C1** — `WorldClock` / `AudioManager` / `CompanionManager` are now marked 🧭 Target with their milestone named, and the §7.1 table carries a 🧭 Target vs as-built callout.
- **C2** — inventory slot expansion marked 🧭 Target with no code behind it.
- **C3** — `_migrate()` now seeds `herbarium`, moves the legacy `rat` sub-key into `companions` instead of dropping it, and type-checks every key before creation.
- **C4** — rat FSM now documents the five-state as-built build and demotes the eight-state target to Phase 1.
- **C5** — `FAILED` is reserved, not added; `READY_TO_COMPLETE` is the only Phase 0 enum addition.
- **C6** — buildable count corrected to 7 existing + 2 target; D9 carries an explicit two-home warning.
- **C7** — Herbarium payload marked 🧭 Target with no backing code.
- **C8** — the Phase 1 dialogue node graph spec is reduced to a one-paragraph pointer.
- **C9** — wild-node save model marked 🧭 Target with the M1 dependency stated.
- **C10** — container capacities marked as-built vs 🧭 Target.
- **C11** — region table carries an implementation column.
- **C12** — acceptance criteria now carry a measurement column; §8.3 adds a measurement note.

**Known source typo:** `LGD Story` ends with "Gilder" (missing the l). Fix it on the next edit of that document; do not reproduce the typo in game text.

## Appendix D — Change log vs the previous draft

| Change | Previous draft | This rebuild | Why |
|---|---|---|---|
| Protagonist | Hana | **Vera** in all prose; Hana tracked as a code rename | Canon (2026-11-10) |
| Narrative | Placeholders throughout | Canon spine integrated; open questions isolated | Canon docs exist now |
| Intro text | "Non-canon prototype filler" | Dad and Glider are canon; only the prose is draft | Character bible supersedes the old warning |
| Glider | Generic mentor/scout | The mother in a squirrel shape; gameplay role unchanged | Canon |
| Rat | Companion | **Mechanism**, with a hard guardrail table | Canon |
| Tone | "Hopeful-quiet vs melancholy vs whimsical" (D8 open) | Warm surface, grief undertow; D8 closed | Canon consequence |
| Act structure | Beat skeleton B1–B6 | Acts I–III with rungs and slips mapped to Q0–Q4 | Makes the ladder playable |
| Dialogue engine | Node graph in Phase 0 | Linear + choices in Phase 0; node graph deferred to Phase 1 | As-built choices already satisfy the contract; less risk |
| Quest chain | Functional objectives only | Same objectives, plus rung/slip binding and authoring constraints | Canon cannot live in a separate doc |
| Field notes | Mentioned as an artifact | Physical pickups, 3 canon samples placed, 3 slots reserved | L1/L3/G4 need bodies |
| Herbarium | UI mention | Full lore surface + UI spec + slot economy | Canon makes it load-bearing |
| Regions | "1 region + teaser" vs D7 "4 pockets" | **3 playable pockets** in Phase 0 (Home, Creek, Grove) | Internal contradiction |
| Buildables | 8 | 9, including `cozy_cottage` | Repo already has the cottage |
| Player house | `build_base`, 200 shrooms, grants a mushroom house | D9: player-built cottage; `build_base` recommended for retirement | Two homes contradicted G4 |
| Acceptance criteria | Functional/UX/technical | Adds a content and narrative section | Canon integrity is testable |
| Writing rules | Scattered | One non-negotiable list (§5.7) | Prevent drift |

---

*End of document. Canon questions go to §9.2. Systems questions go to the owning subsystem section. Only Eugene promotes a line to canon.*

