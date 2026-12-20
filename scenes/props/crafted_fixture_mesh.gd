@tool
extends RefCounted
## Shared original low-poly geometry for in-world woodwork, not collision shapes.

static func _vertex(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)


static func triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3,
		ta: Vector2, tb: Vector2, tc: Vector2) -> void:
	# Godot's front faces use clockwise winding.
	var n := (c - a).cross(b - a).normalized()
	if n.dot(outward) >= 0.0:
		_vertex(st, a, n, ta)
		_vertex(st, b, n, tb)
		_vertex(st, c, n, tc)
	else:
		_vertex(st, a, -n, ta)
		_vertex(st, c, -n, tc)
		_vertex(st, b, -n, tb)


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	triangle(st, a, b, c, n, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE)
	triangle(st, a, c, d, n, Vector2.ZERO, Vector2.ONE, Vector2.DOWN)


static func point(axis: int, u: int, v: int, x: float, y: float, z: float) -> Vector3:
	var p := Vector3.ZERO
	p[axis] = x
	p[u] = y
	p[v] = z
	return p


static func bevel_box(size: Vector3, bevel: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	var k := h - Vector3.ONE * minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.72)
	for axis in range(3):
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for sign_x: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sign_x
			var x := sign_x * h[axis]
			quad(st, point(axis,u,v,x,-k[u],-k[v]), point(axis,u,v,x,k[u],-k[v]),
				point(axis,u,v,x,k[u],k[v]), point(axis,u,v,x,-k[u],k[v]),n)
		# One strip for each pair of outward main-face planes.
		for s: float in [-1.0, 1.0]:
			for t: float in [-1.0, 1.0]:
				quad(st, point(axis,u,v,s*h[axis],t*k[u],-k[v]),
					point(axis,u,v,s*h[axis],t*k[u],k[v]),
					point(axis,u,v,s*k[axis],t*h[u],k[v]),
					point(axis,u,v,s*k[axis],t*h[u],-k[v]),
					point(axis,u,v,s,t,0.0))
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			for c: float in [-1.0, 1.0]:
				triangle(st, Vector3(a*h.x,b*k.y,c*k.z),Vector3(a*k.x,b*h.y,c*k.z),
					Vector3(a*k.x,b*k.y,c*h.z), Vector3(a,b,c), Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN)
	st.generate_tangents()
	return st.commit()


static func curved_book_leaf(side: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var u0 := i / 12.0
		var u1 := (i + 1) / 12.0
		var a := leaf_point(u0, 0.0, side)
		var b := leaf_point(u1, 0.0, side)
		var c := leaf_point(u1, 1.0, side)
		var d := leaf_point(u0, 1.0, side)
		var uu0 := 1.0-u0 if side < 0.0 else u0
		var uu1 := 1.0-u1 if side < 0.0 else u1
		var va := 1.0 if side < 0.0 else 0.0
		var vb := 1.0-va
		triangle(st,a,b,c,Vector3.UP,Vector2(uu0,va),Vector2(uu1,va),Vector2(uu1,vb))
		triangle(st,a,c,d,Vector3.UP,Vector2(uu0,va),Vector2(uu1,vb),Vector2(uu0,vb))
		for edge: float in [0.0, 1.0]:
			a = leaf_point(u0, edge, side)
			b = leaf_point(u1, edge, side)
			quad(st,a,a-Vector3.UP*.013,b-Vector3.UP*.013,b,Vector3(0,0,side*(2.0*edge-1.0)))
	var fore_a := leaf_point(1.0,0.0,side)
	var fore_b := leaf_point(1.0,1.0,side)
	quad(st,fore_a,fore_b,fore_b-Vector3.UP*.013,fore_a-Vector3.UP*.013,Vector3(side,0,0))
	st.generate_tangents()
	return st.commit()


static func leaf_point(u: float, v: float, side: float) -> Vector3:
	return Vector3(side*(.008+u*.171), .016 + sin(u*PI)*.016 + (v-.5)*u*.005, side*(v-.5)*.249)


static func organ_pipe(family: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 16
	# Each family uses a true window in the shell. The rear inside wall is dark
	# incidentally, not a rectangle floating on the front cylinder.
	var mouth_bottom := float([-.36,-.40,-.43][family])
	var mouth_top := mouth_bottom + float([.13,.10,.075][family])
	for i in sides:
		var t0 := TAU*(float(i)-.5)/float(sides)
		var t1 := TAU*(float(i)+.5)/float(sides)
		var a := Vector3(sin(t0),0,cos(t0))
		var b := Vector3(sin(t1),0,cos(t1))
		var n := a+b
		quad(st,a*.5-Vector3.UP*.5,b*.5-Vector3.UP*.5,b*.5+Vector3.UP*mouth_bottom,a*.5+Vector3.UP*mouth_bottom,n)
		if i != 0:
			quad(st,a*.5+Vector3.UP*mouth_bottom,b*.5+Vector3.UP*mouth_bottom,
				b*.50+Vector3.UP*mouth_top,a*.50+Vector3.UP*mouth_top,n)
		else:
			quad(st,a*.5+Vector3.UP*mouth_bottom,a*.38+Vector3.UP*mouth_bottom,
				a*.37+Vector3.UP*mouth_top,a*.50+Vector3.UP*mouth_top,Vector3.RIGHT)
			quad(st,b*.5+Vector3.UP*mouth_bottom,b*.38+Vector3.UP*mouth_bottom,
				b*.37+Vector3.UP*mouth_top,b*.50+Vector3.UP*mouth_top,Vector3.LEFT)
			quad(st,a*.5+Vector3.UP*mouth_bottom,b*.5+Vector3.UP*mouth_bottom,
				b*.38+Vector3.UP*mouth_bottom,a*.38+Vector3.UP*mouth_bottom,Vector3.UP)
			quad(st,a*.5+Vector3.UP*mouth_top,b*.5+Vector3.UP*mouth_top,
				b*.37+Vector3.UP*(mouth_top-.018),a*.37+Vector3.UP*(mouth_top-.018),Vector3.DOWN)
		quad(st,a*.5+Vector3.UP*mouth_top,b*.5+Vector3.UP*mouth_top,b*.49+Vector3.UP*.50,a*.49+Vector3.UP*.50,n)
		quad(st,a*.49+Vector3.UP*.50,b*.49+Vector3.UP*.50,b*.45+Vector3.UP*.50,a*.45+Vector3.UP*.50,Vector3.UP)
		quad(st,a*.45+Vector3.UP*.50,b*.45+Vector3.UP*.50,b*.45+Vector3.UP*.44,a*.45+Vector3.UP*.44,-n)
	st.generate_tangents()
	return st.commit()
