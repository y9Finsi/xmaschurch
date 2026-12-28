extends Node3D
## Night 2 mounts a pre-cut wall, its exact concave collision, and the original
## UV-interpolated tiles. Other days retain the closed cabin.
const OPEN_TILES := preload("res://scenes/yard/sauna_window_baked/sauna_window_tile0.res")
const TILE_PATH := ^"Interior/WashWallRear/wall_grime"

var _sauna: Node3D
var _rear: CSGBox3D
var _tiles: MeshInstance3D
var _source_tiles: Mesh
var _region: Rect2
var _rear_visible: bool
var _rear_collision: bool


func install(sauna: Node3D, pane: CSGBox3D) -> bool:
	_rear = sauna.get_node_or_null(^"WallBack") as CSGBox3D
	_tiles = sauna.get_node_or_null(TILE_PATH) as MeshInstance3D
	if _rear == null or _tiles == null or _tiles.mesh == null:
		return false
	_sauna = sauna
	_source_tiles = _tiles.mesh
	_rear_visible = _rear.visible
	_rear_collision = _rear.use_collision
	var half := Vector2(pane.size.x, pane.size.y) * .5
	_region = Rect2(Vector2(pane.position.x, pane.position.y) - half, half * 2.)
	global_transform = sauna.global_transform
	$OpenWall.transform = _rear.transform
	$OpenWall.collision_layer = _rear.collision_layer
	$OpenWall.collision_mask = _rear.collision_mask
	$OpenWall/Timber.material_override = _rear.material
	$OpenWall/Timber.set_instance_shader_parameter(&"sauna_shell_origin", _rear.get_instance_shader_parameter(&"sauna_shell_origin"))
	_rear.hide()
	_rear.set_deferred(&"use_collision", false)
	_tiles.mesh = OPEN_TILES
	return true


func below_sill_blocks(eye: Vector3, legs: Vector3) -> bool:
	if not is_instance_valid(_sauna) or not is_instance_valid(_rear):
		return false
	var a := _sauna.to_local(eye)
	var b := _sauna.to_local(legs)
	var z := _rear.position.z + _rear.size.z * .5
	if (a.z - z) * (b.z - z) >= 0. or is_equal_approx(a.z, b.z):
		return false
	var hit := a.lerp(b, (z - a.z) / (b.z - a.z))
	return hit.y < _region.position.y and not _region.has_point(Vector2(hit.x, hit.y))


func uninstall() -> void:
	if _source_tiles == null:
		return
	if is_instance_valid(_tiles) and _tiles.mesh == OPEN_TILES:
		_tiles.mesh = _source_tiles
	if is_instance_valid(_rear):
		_rear.visible = _rear_visible
		_rear.set_deferred(&"use_collision", _rear_collision)
	_source_tiles = null
	$OpenWall.set_deferred(&"collision_layer", 0)
	hide()


func _exit_tree() -> void:
	uninstall()
