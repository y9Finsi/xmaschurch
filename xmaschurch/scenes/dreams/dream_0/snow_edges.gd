
extends RefCounted
## Low-poly visual crust above the existing garage shells and at the found bottle.
## No mesh here supplies a collider, nor does it bring in another texture atlas.

static func roof(seed: float) -> ArrayMesh:
	var seam := PackedVector3Array()
	var cols := 35
	var rows := 9
	for j in rows:
		var f := j / float(rows-1)
		for i in cols:
			var u := i / float(cols-1)
			var x := lerpf(-6.32, 6.31, u)
			var front := 2.165 - (.047 + .095 * (0.5+0.5*sin(x*2.27+seed))
				+ .15 * pow(.5+.5*cos(x*.84+seed), 4.0) + .033*sin(x*7.6+seed))
			var back := -2.141 + .051 * sin(x * 2.8 + seed)
			var z := lerpf(back, front, f)
			var shelf := smoothstep(0.0, .16, minf(f,1.0-f))
			var height := .004 + shelf*(.023+.010*sin(x*1.19+f*8.0+seed)+.009*cos(f*16.0+seed))
			if i == 0 or i == cols-1:
				height *= .42
			seam.append(Vector3(x,height,z))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(rows-1):
		for i in range(cols-1):
			var k := j*cols+i
			_top(st,seam[k],seam[k+1],seam[k+cols])
			_top(st,seam[k+1],seam[k+cols+1],seam[k+cols])
	# Let the front edge taper to the surrounding iron rather than using a
	# constant-height vertical wall of white. Back & sides are almost flush.
	var rim := PackedInt32Array()
	for i in cols:
		rim.append(i)
	for j in range(1,rows):
		rim.append(j*cols+cols-1)
	for i in range(cols-2,-1,-1):
		rim.append((rows-1)*cols+i)
	for j in range(rows-2,0,-1):
		rim.append(j*cols)
	for i in rim.size():
		var a := seam[rim[i]]
		var b := seam[rim[(i+1)%rim.size()]]
		var c := Vector3(a.x,-.025,a.z)
		var d := Vector3(b.x,-.025,b.z)
		_point(st,a)
		_point(st,c)
		_point(st,b)
		_point(st,b)
		_point(st,c)
		_point(st,d)
	return _finish(st)


static func dig_berm() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Brushed lobes are open at bootside, not three complete snowballs.
	for wedge: Vector3 in [Vector3(.28,1.91,0), Vector3(2.17,2.74,1), Vector3(3.21,4.59,2), Vector3(5.36,6.01,3)]:
		var prev := PackedVector3Array()
		for i in 12:
			var t := i / 11.0
			var a := lerpf(wedge.x,wedge.y,t)
			var lump := pow(sin(t*PI),.67) * (.67+.33*cos(a*9.0+wedge.z))
			var axis := Vector2(cos(a),sin(a))
			var r := .81+.10*sin(5.0*a)+.036*cos(11.0*a)
			var curr := PackedVector3Array()
			for k in 3:
				var stride := r + (k-1)*(.018+.105*lump)
				var xz := axis * stride * Vector2(.59,.61)
				var y := -.004 if k != 1 else .008+.040*lump
				curr.append(Vector3(xz.x,y,xz.y))
			if i != 0:
				for k in 2:
					_top(st,prev[k],curr[k],prev[k+1])
					_top(st,curr[k],curr[k+1],prev[k+1])
			prev = curr
	return _finish(st)


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.index()
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _top(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	_point(st,a)
	if (b-a).cross(c-a).y > 0.0:
		_point(st,c)
		_point(st,b)
	else:
		_point(st,b)
		_point(st,c)


static func _point(st: SurfaceTool,p: Vector3) -> void:
	st.set_uv(Vector2(p.x+p.y*.59,p.z+p.y*.41))
	st.add_vertex(p)

