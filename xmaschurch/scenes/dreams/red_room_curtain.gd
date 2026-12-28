@tool
extends MeshInstance3D
## Fold crests catch practical room light. The authored CSG bays remain behind
## each drape as the original, flat collision boundaries.

const HEIGHT := 5.18

@export_range(1.0, 20.0, 0.05) var span: float = 12.0:
	set(value):
		span = value
		if is_node_ready():
			_rebuild()

@export_range(0.0, 8.0, 0.01) var fold_phase := 0.0:
	set(value):
		fold_phase = value
		if is_node_ready():
			_rebuild()


@export var articulated_seam := false

func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strips := roundi(span * 26.0)
	var rows := [0.0, 0.13, 0.38, 0.75, 1.0]
	if articulated_seam:
		rows.clear()
		for row in 29:
			rows.append(row / 28.0)
	for col in range(strips):
		var x := span * (float(col) / strips - 0.5)
		var right := span * (float(col + 1) / strips - 0.5)
		for row in range(rows.size() - 1):
			var bottom: float = rows[row]
			var top: float = rows[row + 1]
			_vertex(surf, x, bottom)
			_vertex(surf, x, top)
			_vertex(surf, right, bottom)
			_vertex(surf, right, bottom)
			_vertex(surf, x, top)
			_vertex(surf, right, top)
	surf.index()
	surf.generate_tangents()
	mesh = surf.commit()


func _wave(x: float, row: float) -> float:
	var p := x * 10.1 + fold_phase + sin(x * 1.75 + fold_phase) * .38
	var weight := lerpf(.94, .78, row) + .11 * sin(x * 2.6 + fold_phase)
	return .092 + (cos(p + .32 * row) * .066 + cos(p * 1.92 - .8) * .012) * weight


func _vertex(surf: SurfaceTool, x: float, row: float) -> void:
	var cloth_x := x + span * 0.5
	var hem := .028 + .024 * (1.0 + sin(x * 5.0 + fold_phase))
	var h := hem + row * (HEIGHT - hem)
	var dx := (_wave(x + .006, row) - _wave(x - .006, row)) / .012
	var dy := (_wave(x, row + .003) - _wave(x, row - .003)) / (.006 * (HEIGHT - hem))
	surf.set_normal(Vector3(-dx, -dy, 1).normalized())
	surf.set_uv(Vector2(cloth_x, h))
	surf.add_vertex(Vector3(x, h, _wave(x, row)))
