extends Node3D
## Steel street door: two rolled iron pulls move with Hinge. Keep the original
## aperture, rail, transom, seals, swing and collision under flow ownership.
const FITTINGS := preload("res://scenes/dreams/dream_1/door_fittings.gd")
const FITTED_CONCRETE := preload("res://assets/materials/refboard_world/dream_landing_concrete.tres")
const TREAD_SNOW := preload("res://assets/materials/grounds/snow.tres")

func _ready() -> void:
	FITTINGS.leaf($Hinge/SteelDoor,.010)
	$Hinge/Grip.hide()
	FITTINGS.bow($Hinge,Vector3(.91,1.041,.032),0.0)
	FITTINGS.bow($Hinge,Vector3(.91,1.041,-.032),PI)
	_add_packed_toe()
	_add_landing_saddle()

func _add_packed_toe() -> void:
	# The narrow toe of the walkable ramp used to begin in empty air ahead of
	# the lowest step. Give that footprint a soft, rough snow surface now.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 5:
		for col in 10:
			var a := Vector2(col,row)
			var p := _toe(a)
			var q := _toe(a+Vector2.RIGHT)
			var r := _toe(a+Vector2.DOWN)
			var s := _toe(a+Vector2.ONE)
			for v in [p,q,r,q,s,r]:
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	st.set_material(TREAD_SNOW)
	var toe := MeshInstance3D.new()
	toe.name = "PressedSnowAtTreads"
	toe.mesh = st.commit()
	add_child(toe)


func _toe(q: Vector2) -> Vector3:
	var across := q.x/5.0-1.0
	var t := q.y/5.0
	var z := lerpf(-2.401+.059*absf(across),-2.194,t)
	var x := across*lerpf(.69,.88,t) + .021*sin(q.y*q.x*.43)
	var valid := maxf(.002,.23687+(z+1.89)*.58442-.004)
	var y := lerpf(valid,.003,pow(absf(across),7.0)*.83)
	return Vector3(x,y,z)


func _add_landing_saddle() -> void:
	# Align the visible last step with the short approach plane at the
	# upper landing, without painting over the existing flight or the tile.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var left := Vector3(-.85,1.676,3.925)
	var right := Vector3(.85,1.676,3.925)
	var rear_left := Vector3(-.85,1.849,4.104)
	var rear_right := Vector3(.85,1.849,4.104)
	var points: Array[Vector3] = [left,right,rear_left,right,rear_right,rear_left,
		left,rear_left,Vector3(-.85,1.673,4.104),
		right,Vector3(.85,1.673,4.104),rear_right]
	var climb := (rear_left-left).normalized()
	st.set_smooth_group(-1)
	for i in points.size():
		var p := points[i]
		# Concrete034 is rectangular: U spans 1.10m and V .55m.
		# Measure the ramp along its slope, not along horizontal Z.
		var uv := Vector2(p.x/1.10,(p-left).dot(climb)/.55)
		if i >= 6:
			var side := 1.0 if i < 9 else -1.0
			uv = Vector2(side*(p.z-left.z)/1.10,(p.y-left.y)/.55)
		st.set_uv(uv)
		st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	st.set_material(FITTED_CONCRETE)
	var seat := MeshInstance3D.new()
	seat.name = "WornLandingNose"
	seat.mesh = st.commit()
	add_child(seat)
