extends Node

var out: FileAccess
var mesh_stats := {}
var mat_stats := {}
var texture_stats := {}
var world: Node
var scanned := {}
var sampler_re := RegEx.new()

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		get_tree().quit(2)
		return
	out = FileAccess.open(args[0], FileAccess.WRITE)
	if not out:
		get_tree().quit(3)
		return
	sampler_re.compile("uniform\\s+sampler2D\\s+(\\w+)\\s*([^;]*);")
	call_deferred("_start", args)

func _start(args: PackedStringArray) -> void:
	GameState.reset_game()
	GameState.day = args[1].to_int()
	GameState.phase = args[2].to_int()
	GameState.has_entered_church = GameState.day > 0
	GameState.skip_day_spawn = true
	var scene_only := "--scene-only" in args and args.size() >= 4 and args[3] != "-"
	var roots: Array[String] = []
	if not scene_only:
		world = load("res://main.tscn").instantiate()
		add_child(world)
		roots.append("res://main.tscn")
		for i in 8:
			await get_tree().process_frame
	if args.size() >= 4 and args[3] != "-":
		roots.append(args[3])
		var extra: PackedScene = load(args[3])
		var stage := extra.instantiate()
		stage.name = "QAExtraScene"
		var dream_debug := args.size() >= 6 and args[4] == "--dream1-stage" and "debug_start" in stage
		if dream_debug:
			stage.set("debug_start", args[5].to_int())
		add_child(stage)
		if dream_debug:
			await get_tree().create_timer(.43).timeout
		for i in 12:
			await get_tree().process_frame
		_walk(stage)
	if is_instance_valid(world):
		_walk(world)
	for from_res: String in roots:
		_scan_resources(from_res)
	_write({"t": "environment", "godot": Engine.get_version_info().string,
		"display": DisplayServer.get_name(), "day": GameState.day, "phase": GameState.phase})
	out.close()
	get_tree().quit()

func _write(row: Dictionary) -> void:
	out.store_line(JSON.stringify(row))

func _scan_resources(path: String) -> void:
	if scanned.has(path):
		return
	scanned[path] = true
	var ds: Array[String] = []
	for dep: String in ResourceLoader.get_dependencies(path):
		var pieces := dep.split("::")
		var target := pieces[-1]
		if target.begins_with("uid://"):
			var id := ResourceUID.text_to_id(target)
			target = ResourceUID.get_id_path(id) if ResourceUID.has_id(id) else target
		ds.append(target)
	_write({"t": "deps", "p": path, "children": ds, "exists": ResourceLoader.exists(path)})
	for target: String in ds:
		if target.begins_with("res://"):
			_scan_resources(target)

func _walk(node: Node) -> void:
	if node is MultiMeshInstance3D:
		var mm: MultiMesh = node.multimesh
		if mm and mm.mesh:
			_visit(node, mm.mesh, mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count)
	elif node is MeshInstance3D and node.mesh:
		_visit(node, node.mesh, 1)
	elif node is CSGShape3D and node.is_root_shape():
		var meshes: Array = node.get_meshes()
		if meshes.size() >= 2 and meshes[1] is Mesh:
			_visit(node, meshes[1], 1)
		else:
			_write({"t": "other", "p": str(node.get_path()), "class": node.get_class(), "vis": node.is_visible_in_tree(), "empty": true})
	elif node is FogVolume:
		_write({"t": "effect", "p": str(node.get_path()), "class": node.get_class(),
			"vis": node.is_visible_in_tree(), "mat": _mat(node.material)})
	elif node is WorldEnvironment and node.environment:
		var e: Environment = node.environment
		_write({"t": "effect", "p": str(node.get_path()), "class": node.get_class(),
			"vis": true, "resource": _rid(e), "fog": e.fog_enabled,
			"fog_density": e.fog_density, "volumetric_fog": e.volumetric_fog_enabled,
			"glow": e.glow_enabled, "sky": _mat(e.sky.sky_material) if e.sky else ""})
	elif node is CanvasItem and (node.material or node is TextureRect or node is Sprite2D):
		var tex_id := _tex(node.texture) if node is TextureRect or node is Sprite2D else ""
		_write({"t": "effect", "p": str(node.get_path()), "class": node.get_class(),
			"vis": node.is_visible_in_tree(), "mat": _mat(node.material), "texture": tex_id})
	elif node is SpriteBase3D or node is Label3D or node is GPUParticles3D or node is CPUParticles3D or node is GridMap:
		var row := {"t": "other", "p": str(node.get_path()), "class": node.get_class(), "vis": node.is_visible_in_tree(),
			"mat": _mat(node.material_override), "overlay": _mat(node.material_overlay)}
		if node is Sprite3D:
			row["texture"] = _tex(node.texture)
		elif node is GPUParticles3D:
			for i in node.draw_passes:
				var mesh: Mesh = node.get_draw_pass_mesh(i)
				if mesh:
					_visit(node, mesh, node.amount)
		elif node is CPUParticles3D and node.mesh:
			_visit(node, node.mesh, node.amount)
		_write(row)
	for c: Node in node.get_children(true):
		_walk(c)

func _iid(o: Object) -> String:
	return str(o.get_instance_id()) if o else ""

func _rid(r: Resource) -> String:
	return r.resource_path if r and not r.resource_path.is_empty() else _iid(r)

func _tex(tex: Texture2D) -> String:
	if not tex:
		return ""
	var id := _iid(tex)
	if not texture_stats.has(id):
		texture_stats[id] = true
		_write({"t": "texture", "id": id, "p": _rid(tex), "name": tex.resource_name,
			"class": tex.get_class(), "width": tex.get_width(), "height": tex.get_height()})
	return id

func _mat(mat: Material) -> String:
	if not mat:
		return ""
	var id := _iid(mat)
	if mat_stats.has(id):
		return id
	mat_stats[id] = true
	var d := {
		"t": "mat", "id": id, "p": _rid(mat), "name": mat.resource_name,
		"class": mat.get_class(), "textures": {}, "next": _mat(mat.next_pass)
	}
	if mat is BaseMaterial3D:
		for slot in BaseMaterial3D.TEXTURE_MAX:
			var tex: Texture2D = mat.get_texture(slot)
			if tex:
				d.textures[str(slot)] = _tex(tex)
		d["normal"] = mat.normal_enabled
		d["strength"] = mat.normal_scale
		d["tri"] = mat.uv1_triplanar
		d["tri2"] = mat.uv2_triplanar
		d["cull"] = mat.cull_mode
		d["unshaded"] = mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
		d["vertex_color"] = mat.vertex_color_use_as_albedo
		d["filter"] = mat.texture_filter
		d["transparency"] = mat.transparency
		d["normal_slot"] = BaseMaterial3D.TEXTURE_NORMAL
		d["albedo_slot"] = BaseMaterial3D.TEXTURE_ALBEDO
		d["roughness_slot"] = BaseMaterial3D.TEXTURE_ROUGHNESS
		d["ao_slot"] = BaseMaterial3D.TEXTURE_AMBIENT_OCCLUSION
	elif mat is PanoramaSkyMaterial:
		d.textures["panorama"] = _tex(mat.panorama)
	elif mat is ShaderMaterial and mat.shader:
		var code: String = _shader_source(mat.shader.code)
		d["normal_writes"] = code.contains("NORMAL_MAP") or code.contains("NORMAL =")
		d["shader"] = _rid(mat.shader)
		d["has_normal_map"] = code.contains("NORMAL_MAP")
		d["uses_uv"] = code.contains("UV")
		d["unshaded"] = code.contains("unshaded")
		d["uniforms"] = {}
		for result: RegExMatch in sampler_re.search_all(code):
			var uniform := result.get_string(1)
			var tex: Variant = mat.get_shader_parameter(uniform)
			d.uniforms[uniform] = result.get_string(2).strip_edges()
			d.textures[uniform] = _tex(tex) if tex is Texture2D else ""
		# Includes and aliased uniform types can hide bindings from the regex.
		for uniform: Dictionary in mat.shader.get_shader_uniform_list():
			var name := str(uniform.get("name", ""))
			if name.is_empty() or d.textures.has(name):
				continue
			var bound: Variant = mat.get_shader_parameter(name)
			if bound is Texture2D:
				d.textures[name] = _tex(bound)
	_write(d)
	return id

func _shader_source(code: String, seen: Dictionary = {}) -> String:
	var all_code := code
	for line in code.split("\n"):
		if not line.strip_edges().begins_with("#include"):
			continue
		var parts := line.split('"')
		if parts.size() < 3 or not parts[1].begins_with("res://") or seen.has(parts[1]):
			continue
		seen[parts[1]] = true
		if FileAccess.file_exists(parts[1]):
			all_code += "\n" + _shader_source(FileAccess.get_file_as_string(parts[1]), seen)
	return all_code


func _visit(node: GeometryInstance3D, mesh: Mesh, instances: int) -> void:
	var id := _iid(mesh)
	var mats: Array[String] = []
	if not mesh_stats.has(id):
		mesh_stats[id] = true
		var surface_d: Array[Dictionary] = []
		for j in mesh.get_surface_count():
			var primitive := Mesh.PRIMITIVE_TRIANGLES
			if mesh is ArrayMesh:
				primitive = mesh.surface_get_primitive_type(j)
			surface_d.append(_basis(mesh.surface_get_arrays(j), primitive))
		_write({"t": "mesh", "id": id, "p": _rid(mesh), "name": mesh.resource_name, "surfs": surface_d, "class": mesh.get_class()})
	for j in mesh.get_surface_count():
		var mat: Material
		if node is MeshInstance3D:
			mat = node.get_active_material(j)
		else:
			mat = node.material_override if node.material_override else mesh.surface_get_material(j)
		mats.append(_mat(mat))
	var origin: Node = node
	var scene := ""
	while origin:
		if not origin.scene_file_path.is_empty():
			scene = origin.scene_file_path
			break
		origin = origin.get_parent()
	_write({"t": "instance", "p": str(node.get_path()), "scene": scene, "mesh": id, "mats": mats,
		"overlay": _mat(node.material_overlay), "vis": node.is_visible_in_tree(), "count": instances,
		"neg_scale": node.global_basis.determinant() < 0.0, "shadow": node.cast_shadow})

func _basis(a: Array, primitive: int) -> Dictionary:
	if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null:
		return {"v": 0}
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = PackedVector3Array() if a[Mesh.ARRAY_NORMAL] == null else a[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = PackedFloat32Array() if a[Mesh.ARRAY_TANGENT] == null else a[Mesh.ARRAY_TANGENT]
	var uv: PackedVector2Array = PackedVector2Array() if a[Mesh.ARRAY_TEX_UV] == null else a[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = PackedVector2Array() if a[Mesh.ARRAY_TEX_UV2] == null else a[Mesh.ARRAY_TEX_UV2]
	var ix: PackedInt32Array = PackedInt32Array() if a[Mesh.ARRAY_INDEX] == null else a[Mesh.ARRAY_INDEX]
	var v := verts.size()
	var d := {"v": v, "n": norms.size(), "tg": tangents.size() / 4, "uv": uv.size(), "uv2": uv2.size(),
		"index": ix.size(), "bad_n": 0, "bad_tg": 0, "bad_uv": 0, "degenerate_tri": 0, "degenerate_uv": 0,
		"back": 0, "side": 0, "bad_index": 0, "tri": 0, "primitive": primitive,
		"cw": 0, "ccw": 0}
	for j in norms.size():
		if not norms[j].is_finite() or absf(norms[j].length() - 1.0) > 0.025:
			d.bad_n += 1
	for j in uv.size():
		if not uv[j].is_finite():
			d.bad_uv += 1
	for j in tangents.size() / 4:
		var t := Vector3(tangents[j * 4], tangents[j * 4 + 1], tangents[j * 4 + 2])
		if not t.is_finite() or absf(t.length() - 1.0) > 0.025 or absf(absf(tangents[j * 4 + 3]) - 1.0) > 0.025 or (j < norms.size() and absf(t.dot(norms[j])) > 0.075):
			d.bad_tg += 1
	if primitive != Mesh.PRIMITIVE_TRIANGLES:
		return d
	var n_tri: int = (v if ix.is_empty() else ix.size()) / 3
	d.tri = n_tri
	for j in n_tri:
		var u := j * 3
		var i0 := u if ix.is_empty() else ix[u]
		var i1 := u + 1 if ix.is_empty() else ix[u + 1]
		var i2 := u + 2 if ix.is_empty() else ix[u + 2]
		if mini(i0, mini(i1, i2)) < 0 or maxi(i0, maxi(i1, i2)) >= v:
			d.bad_index += 1
			continue
		var face := (verts[i2] - verts[i0]).cross(verts[i1] - verts[i0]) # clockwise Godot front
		if face.length_squared() < 1e-18:
			d.degenerate_tri += 1
			continue
		if norms.size() == v:
			var dprod := face.normalized().dot((norms[i0] + norms[i1] + norms[i2]).normalized())
			if dprod < -0.025:
				d.back += 1
				d.ccw += 1
			elif dprod < 0.025:
				d.side += 1
			else:
				d.cw += 1
		if uv.size() == v and absf((uv[i1] - uv[i0]).cross(uv[i2] - uv[i0])) < 1e-10:
			d.degenerate_uv += 1
	return d
