class_name DialogueChoice
extends Resource

## A player-selectable reply attached to a DialogueEntry.
##
## Choices exist to record *attention*, not to branch the plot: every path is
## expected to return to the same beat. See the LGD Character Profiles doc, §9.
##
## Authoring rules:
## - Keep it to three visible choices plus an optional silence.
## - Every choice should be an ASK, a TEND, or a NOTICE.
## - Never gate story progress on a choice; use flags for later colour only.

## Text shown on the choice button.
@export_multiline var text: String = ""

## Dialogue to run after this choice is picked.
## Typed as Resource to avoid a cyclic script dependency with DialogueResource;
## assign a DialogueResource in the inspector. Empty closes the conversation.
@export var next_dialogue: Resource

## Optional story flag set when the player picks this reply.
@export var set_flag: String = ""

@export_group("Visibility")
## Optional gate. When set, the choice only appears if this flag matches
## required_flag_value.
@export var required_flag: String = ""
@export var required_flag_value: bool = true

## Optional gate. When set, the choice disappears once this flag is true.
@export var hidden_if_flag: String = ""
