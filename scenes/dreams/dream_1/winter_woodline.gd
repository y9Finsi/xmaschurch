@tool
extends Node3D

const CANOPY := preload("res://scenes/environment/winter_canopy.gd")
const FOREST_FIELD := preload("res://scenes/dreams/dream_1/forest_ground.gd")

@export_enum("Forest", "Wake") var composition: int = 0

func _ready() -> void:
	if composition == 1:
		_plant_wake_banks()
	else:
		_plant_forest_banks()

func _plant_forest_banks() -> void:
	# Aperture 1 near the footpath, aperture 2 in front of the interactable
	# spruce. Lower crowns close the ground gaps, tall crowns sit behind.
	var trees: Array = []
	for site: Array in [
		[-3.6, .85, 7.6, 1.02, 1.12, 1], [-5.85, -2.25, 4.25, 1., .56, 0],
		[-6.95, -.9, 10.8, .86, -.74, 2], [-3.96, -3., 2.35, .89, .54, 1],
		[4.42, 1.43, 5.9, 1.02, 2.55, 1], [5.82, -2.39, 8.85, 1.09, 1.26, 0],
		[4.76, -7.9, 2.62, .77, -.95, 0], [5.53, -9.1, 6.0, .81, .2, 1],
		[-6.16, -9.55, 9.2, .87, .77, 0], [-4.80, -18.1, 3.1, .79, 1.44, 1],
		[-5.71, -16.1, 8.25, .92, -.41, 1], [-7.2, -15.5, 5.35, 1.17, 2.8, 2],
		[5.95, -19.45, 4.46, 1.03, 1.67, 1], [7.95, -16.95, 9.3, .93, .72, 0],
		[-3.6, -21.41, 2.65, 1.15, 1.87, 1], [-6.1, -23.3, 7.4, .93, 2.41, 0],
		[5.93, -22.65, 2.9, .98, .44, 1], [4.75, -26.3, 7.5, .93, 2.94, 2],
		[-2.88, -27.9, 3.36, .87, .29, 1], [-9.1, -26.8, 7.8, .91, 1.78, 2],
		[8.1, -26.4, 7.55, .96, -.58, 1], [12.8, -24.8, 7.2, 1.03, 2.68, 1],
		[-8.7, -5.44, 6.2, 1.25, .55, 3], [6.1, -12.54, 5.7, 1.12, 2.14, 3],
		[-10.1, -21.15, 4.82, .96, -.81, 3],
	]:
		var x: float = site[0]
		var z: float = site[1]
		trees.append([Vector3(x, FOREST_FIELD.height_at(x,z) - .095,z), site[2], site[3], site[4], site[5]])
	CANOPY.plant(self, "WoodlineBehindFootpath", trees)

func _plant_wake_banks() -> void:
	# The player wakes east of the track, and crosses (8,21) -> (4,15).
	# Dark spruce groups stay well outside that diagonal, never on the
	# footprints, bottle snowbank, or main approach marker.
	var trees: Array = []
	for site: Array in [
		[-.8, 24.65, 8.1, 1.04, -.7, 0], [1.36, 26.94, 4.35, .84, 1.56, 1],
		[-1.45, 29.3, 10.25, .86, 1.05, 2], [-2.7, 23.32, 2.95, 1.08, -.67, 1],
		[.3, 21.95, 2.8, .92, .5, 0], [-3.86, 18.41, 6.8, .97, 1.24, 1],
		[10.78, 16.65, 8.7, .95, .51, 1], [12.75, 17.88, 3.7, 1.08, 1.47, 0],
		[13.6, 14.15, 10., 1., .9, 2], [15.4, 13.53, 5.7, .87, 2.4, 1],
		[21.7, 16.65, 7.6, 1.06, .8, 0], [23.7, 14.15, 10.9, .87, -.44, 2],
		[25., 18.45, 3.9, 1.12, .57, 1], [31.1, 27.86, 7.8, 1.1, -.56, 1],
		[30.8, 31.76, 8.4, 1., 1.8, 0], [25.6, 39.1, 8.9, .86, 2.53, 1],
		[22.8, 37.4, 7.3, .93, -.67, 3], [9.4, 13.55, 5.9, 1.29, -1.65, 3],
	]:
		var x: float = site[0]
		var z: float = site[1]
		trees.append([Vector3(x,-.049,z), site[2], site[3], site[4], site[5]])
	CANOPY.plant(self, "FoothillsBehindYard", trees)
