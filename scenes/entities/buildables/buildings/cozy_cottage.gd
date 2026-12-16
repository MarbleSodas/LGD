class_name CozyCottage
extends Node2D

## A 2x2 decorative cottage. The placement center is the bottom-right tile,
## matching the footprint convention used by PlantingSystem and PlacementManager.

var _center_tile: Vector2i = Vector2i.ZERO
var _flipped: bool = false

func set_placement_data(center_tile: Vector2i, flipped: bool) -> void:
	_center_tile = center_tile
	_flipped = flipped

func get_center_tile() -> Vector2i:
	return _center_tile

func get_occupied_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for x in range(-1, 1):
		for y in range(-1, 1):
			tiles.append(_center_tile + Vector2i(x, y))
	return tiles
