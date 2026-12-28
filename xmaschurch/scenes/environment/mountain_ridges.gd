@tool
extends MeshInstance3D

# This deterministic mesh is shared by the chapel and the festive dream.
# Re-bake the asset with build_mesh() after editing the authored profile.
const BAKED_RIDGES := preload("res://assets/models/mountain_ridges_baked.res")
const SEGMENTS := 384
const SLOPE_STEPS := 24
# Move the ridges deeper into the scene fog while keeping their angular height.
const DISTANCE_SCALE := 1.20
# The cemetery terrain reaches Z = -164 m, behind the graves and both paths.
# Give that sector a continuous, world-space setback; keep the other skylines.
const CEMETERY_SETBACK := 125.0
const DISTANT_SHADE := 0.43
const COLD_AIR := Color(0.26, 0.38, 0.55)


func _ready() -> void:
	var source := material_override as StandardMaterial3D
	if source:
		var rock := source.duplicate() as StandardMaterial3D
		rock.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		rock.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
		rock.roughness = 0.98
		rock.metallic = 0.0
		rock.metallic_specular = 0.08
		material_override = rock
	mesh = BAKED_RIDGES


func build_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_ridge(surface, 103.0, 34.0, 0.0, 0.28, Color(0.28, 0.36, 0.49), Color(0.82, 0.88, 0.95))
	_add_ridge(surface, 152.0, 51.0, 1.6, 1.0, Color(0.43, 0.53, 0.67), Color(0.74, 0.82, 0.91))
	surface.index()
	return surface.commit()


func _add_ridge(surface: SurfaceTool, radius: float, height: float, phase: float, depth: float, rock: Color, snow: Color) -> void:
	var points := PackedVector3Array()
	for section in range(SLOPE_STEPS + 1):
		for segment in SEGMENTS:
			var angle := TAU * float(segment) / SEGMENTS
			var across := float(section) / SLOPE_STEPS
			var profile := angle + phase
			var massif := 0.5 + 0.5 * sin(profile * 3.0 + 0.7 * cos(profile * 2.0))
			var peaks := pow(absf(sin(profile * 5.0 + 0.9 * sin(profile * 3.0))), 6.0)
			var crest := height * (0.23 + 0.37 * massif + 0.35 * peaks)
			crest += height * (0.052 * sin(profile * 19.0) + 0.028 * cos(profile * 31.0))
			var crest_radius := radius + 7.0 * sin(profile * 4.0) + 3.0 * cos(profile * 11.0)
			var bend := sin(across * PI) * (0.12 * sin(profile * 7.0) + 0.05 * cos(profile * 17.0))
			var ridge_weight := pow(maxf(0.0, sin((across + bend) * PI)), 1.55)
			var slope := (0.55 * sin(profile * 21.0 + across * 3.0) + 0.45 * cos(profile * 13.0 - across * 5.0))
			var north := smoothstep(0.08, 0.80, -sin(angle))
			# Continue the distant foothill below the skyline seen from the roof.
			# This skirt stays at the same XZ clearance as the ridge above it.
			var low_apron := 60.0 * north * (1.0 - smoothstep(0.0, 0.24, across))
			var y := lerpf(-33.0, crest, ridge_weight) + 5.0 * slope * sin(across * TAU) - low_apron
			var distance := (crest_radius + lerpf(-27.0, 35.0, across) - 4.0) * DISTANCE_SCALE + CEMETERY_SETBACK * north
			# Keep a readable silhouette at the new distance without raising the base.
			y += maxf(y, 0.0) * north * 0.35
			points.append(Vector3(cos(angle) * distance, y * DISTANCE_SCALE, sin(angle) * distance))

	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for section in range(SLOPE_STEPS + 1):
		var inner_row := maxi(0, section - 1) * SEGMENTS
		var outer_row := mini(SLOPE_STEPS, section + 1) * SEGMENTS
		var row := section * SEGMENTS
		for segment in SEGMENTS:
			var previous := (segment + SEGMENTS - 1) % SEGMENTS
			var next := (segment + 1) % SEGMENTS
			var tangential := points[row + next] - points[row + previous]
			var radial := points[outer_row + segment] - points[inner_row + segment]
			var normal := tangential.cross(radial).normalized()
			normals.append(normal)
			colors.append(_slope_color(points[row + segment] / DISTANCE_SCALE, normal, rock, snow, depth))

	for section in SLOPE_STEPS:
		for segment in SEGMENTS:
			var next := (segment + 1) % SEGMENTS
			var row := section * SEGMENTS
			var a := row + segment
			var b := row + next
			var c := row + SEGMENTS + segment
			var d := row + SEGMENTS + next
			for index in [a, c, b, b, c, d]:
				surface.set_normal(normals[index])
				surface.set_color(colors[index])
				surface.add_vertex(points[index])


func _slope_color(point: Vector3, normal: Vector3, rock: Color, snow: Color, depth: float) -> Color:
	# Keep relief in the authored pigment; the direction now comes from the live key.
	var shade := lerpf(0.85, 1.0, smoothstep(0.20, 0.94, normal.y))
	var angle := atan2(point.z, point.x)
	var gullies := sin(angle * 28.0 + 0.6 * sin(point.y * 0.20)) + 0.45 * cos(angle * 47.0)
	var snowline := 4.0 + 10.0 * gullies
	var cover := smoothstep(snowline, snowline + 17.0, point.y) * smoothstep(0.32, 0.82, normal.y)
	var face := rock.lerp(snow, cover).darkened(1.0 - shade * (1.0 - depth * DISTANT_SHADE))
	# The real scene fog still supplies the phase and distance falloff.
	return face.lerp(COLD_AIR * shade, lerpf(0.05, 0.10, depth))
