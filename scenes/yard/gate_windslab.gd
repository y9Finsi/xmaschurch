@tool
extends MeshInstance3D
## Visual snow gathered on a closed gate. The authored hint and barrier retain
## their independent shape; this shell follows a single wind-formed ridge.
const SEGMENTS := 24
const BANDS := 4

func _ready() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_vertex(st,Vector3(-.14,.87,-.03))
	for band in range(1,BANDS+1):
		var r := float(band)/BANDS
		for i in SEGMENTS:
			var theta := TAU*float(i)/SEGMENTS
			var x := cos(theta)
			var z := sin(theta)
			var rim := 1. + .09*cos(theta*3.+.72) + .036*sin(theta*7.0)
			var east := 1.33 if x > 0. else 1.16
			var fall := .86*pow(1.-r*r,lerpf(1.34,2.18,.5+z*.5))
			var crown := .045*sin(theta*3.+.4)*(1.-r)*r
			var vertex := Vector3(-.14 + x*r*east*rim,fall+crown-.065*r,z*r*lerpf(.53,.73,.5+z*.5)*rim-.03)
			_vertex(st,vertex)
	for i in SEGMENTS:
		var after := (i + 1) % SEGMENTS
		for n: int in [0,1+i,1+after]:
			st.add_index(n)
		for band in range(BANDS-1):
			var a := 1+band*SEGMENTS+i
			var b := 1+band*SEGMENTS+after
			var c := a+SEGMENTS
			var d := b+SEGMENTS
			for n: int in [a,c,d,a,d,b]:
				st.add_index(n)
	st.generate_normals()
	st.generate_tangents()
	mesh = st.commit()


func _vertex(st: SurfaceTool, p: Vector3) -> void:
	st.set_uv(Vector2(p.x,p.z))
	st.add_vertex(p)
