extends SceneTree
## Shim for godot-editor-mcp's `validate_project` tool.
##
## The authoring addon lives in `res://addons/godot_editor_mcp/` so the
## playtesting addon (`@satelliteoflove/godot-mcp`) can own the standard
## `res://addons/godot_mcp/` path. The authoring server discovers validators at
## `addons/godot_mcp/validation_runner.gd`, so forward to the real runner.
##
## If the playtesting addon is reinstalled with
## `npx -y @satelliteoflove/godot-mcp --install-addon .`, its installer deletes
## this shim with the rest of `addons/godot_mcp/`; restore it afterwards.

const Validation := preload("res://addons/godot_editor_mcp/validation.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var include_warnings := args.has("--include-warnings")
	var scopes: Array = []
	for arg in args:
		if str(arg).begins_with("--scope="):
			scopes.append(str(arg).trim_prefix("--scope="))
	var result: Dictionary = Validation.run(
		ProjectSettings.globalize_path("res://"), include_warnings, scopes
	)
	print("GODOT_MCP_VALIDATION " + JSON.stringify(result))
	quit()
