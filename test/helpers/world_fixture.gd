extends Node

## Reusable minimal world fixture for integration-style GUT tests.
## Builds a TileMapLayer (32px tiles), YSortRoot, player with InteractArea,
## a UI layer, and a fully wired PlantingSystem. Add this node to the tree
## (or to a test) to trigger _ready on the children.

const DEFAULT_TILE_SIZE: int = 32

var tile_map: TileMapLayer
var ground_decals: TileMapLayer
var ysort_root: Node2D
var player: CharacterBody2D
var interact_area: Area2D
var ui_root: CanvasLayer
var planting_system: PlantingSystem
var tile_size: int = DEFAULT_TILE_SIZE


func setup(tile_px: int = DEFAULT_TILE_SIZE) -> void:
	tile_size = tile_px
	name = "WorldFixture"

	var shared_tile_set: TileSet = _make_tile_set(tile_px)

	tile_map = TileMapLayer.new()
	tile_map.name = "TileMapLayer"
	tile_map.tile_set = shared_tile_set
	add_child(tile_map)

	ground_decals = TileMapLayer.new()
	ground_decals.name = "GroundDecals"
	ground_decals.tile_set = shared_tile_set
	add_child(ground_decals)

	ysort_root = Node2D.new()
	ysort_root.name = "YSortRoot"
	add_child(ysort_root)

	player = CharacterBody2D.new()
	player.name = "Hana"
	player.add_to_group("player")
	var collision := CollisionShape2D.new()
	collision.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(16, 16)
	collision.shape = rect
	player.add_child(collision)

	interact_area = Area2D.new()
	interact_area.name = "InteractArea"
	var area_collision := CollisionShape2D.new()
	area_collision.name = "CollisionShape2D"
	var circle := CircleShape2D.new()
	circle.radius = 36.0
	area_collision.shape = circle
	interact_area.add_child(area_collision)
	player.add_child(interact_area)
	ysort_root.add_child(player)

	ui_root = CanvasLayer.new()
	ui_root.name = "UI"
	ui_root.add_to_group("ui_layer")
	add_child(ui_root)

	planting_system = PlantingSystem.new()
	planting_system.name = "PlantingSystem"
	planting_system.tile_map = tile_map
	planting_system.ground_decals = ground_decals
	planting_system.ysort_root = ysort_root
	planting_system.player = player
	planting_system.ui_root = ui_root
	planting_system.tile_size = Vector2(tile_px, tile_px)
	add_child(planting_system)


func place_player_at_tile(coords: Vector2i) -> void:
	player.global_position = tile_map.map_to_local(coords)


func _make_tile_set(tile_px: int) -> TileSet:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(tile_px, tile_px)
	var image := Image.create(tile_px * 8, tile_px * 5, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.3, 0.7, 0.3, 1.0))
	var texture := ImageTexture.create_from_image(image)
	var atlas := TileSetAtlasSource.new()
	atlas.texture = texture
	atlas.texture_region_size = Vector2i(tile_px, tile_px)
	atlas.create_tile(Vector2i.ZERO)
	tile_set.add_source(atlas, 1)
	var atlas_zero := TileSetAtlasSource.new()
	atlas_zero.texture = texture
	atlas_zero.texture_region_size = Vector2i(tile_px, tile_px)
	for x in range(8):
		for y in range(5):
			atlas_zero.create_tile(Vector2i(x, y))
	tile_set.add_source(atlas_zero, 0)
	return tile_set


## Lightweight stand-in for UI panels that buildings open.
class StubPanel:
	extends Control

	var is_open: bool = false
	var open_calls: Array = []
	var close_count: int = 0
	var current_building: Node = null
	var linked_inventory = null

	func open(a = null, b = null, c = null) -> void:
		is_open = true
		open_calls.append([a, b, c])
		current_building = c
		linked_inventory = a

	func close() -> void:
		is_open = false
		close_count += 1
