extends RefCounted
## Analysis of the selected tabletop actor only. Never called by gameplay.
## Build a temporary shader from the live implementation, so registered UV,
## cut/stack normals, pose-specific shading and compositing stay identical.
const MODES := ["Итог", "Цвет без света", "Нормали", "Глубина слоёв", "Материалы",
	"Маска R", "Маска G", "Маска B", "Маска A",
	"Diffuse", "Specular", "Rim", "Контактные тени", "Эмиссия"]
const BODY := "res://addons/sprite_rig/live/live_finish_body.gdshaderinc"
const LIGHT := "res://addons/sprite_rig/live/light.gdshaderinc"
const FINISH := "res://addons/sprite_rig/live/finish.gdshader"
const SHEET := "res://addons/sprite_rig/live/sheet.gdshader"
const ANGEL := "res://scenes/characters/angel/angel_pilot_finish.gdshader"
const SNOW := "res://scenes/dreams/snow_road/family_live_snow.gdshader"
const CARD := "res://scenes/dreams/snow_road/shadow_illustration.gdshader"
const PATHS := [FINISH,SHEET,ANGEL,SNOW,CARD]
var _variants := {}
var _uniform_names := {}
var _uniform_re := RegEx.create_from_string("(?m)^\\s*uniform\\s+\\w+\\s+(\\w+)")
var _active: Array[Dictionary]=[]
var _actor: WeakRef
var _process_mode := Node.PROCESS_MODE_INHERIT

func _include_text(source: String, path: String) -> String:
	var resource := load(path) as ShaderInclude
	return source.replace('#include "'+path+'"',resource.code) if resource else source

# RendererDummy can provide no reflection. Fallback to declarations in the
# actual shader/includes, filtering comments and never altering global uniforms.
func _parameters(shader: Shader) -> PackedStringArray:
	var path := shader.resource_path
	if _uniform_names.has(path):
		return _uniform_names[path]
	var result: PackedStringArray=[]
	var merged := _uniform_source(shader.code,{})
	for found in _uniform_re.search_all(merged):
		var key := found.get_string(1)
		if key not in result:
			result.append(key)
	for item: Dictionary in shader.get_shader_uniform_list():
		var key := str(item.get("name",""))
		if not key.is_empty() and (int(item.get("usage",0)) & PROPERTY_USAGE_GROUP)==0 and key not in result:
			result.append(key)
	_uniform_names[path]=result
	return result

func _uniform_source(code: String, seen: Dictionary) -> String:
	var result: PackedStringArray=[]
	for line in code.split("\n"):
		var raw:=line.split("//",true,1)[0].strip_edges()
		if raw.begins_with("#include"):
			var path:=raw.get_slice('"',1)
			if not seen.has(path):
				seen[path]=true
				result.append(_uniform_source(FileAccess.get_file_as_string(path),seen))
		else:
			result.append(raw)
	return "\n".join(result)

func _entrypoint(source: String, name: String) -> Vector2i:
	var start := source.find("void "+name+"(")
	if start<0:
		return Vector2i(-1,-1)
	var open := source.find("{",start)
	var nesting := 1
	for i in range(open+1,source.length()):
		match source[i]:
			"{": nesting+=1
			"}": nesting-=1
		if nesting==0:
			return Vector2i(open+1,i)
	return Vector2i(-1,-1)

func build(shader: Shader) -> Shader:
	if not shader or shader.resource_path not in PATHS:
		return null
	var path := shader.resource_path
	if _variants.has(path):
		return _variants[path] as Shader
	var source := _include_text(_include_text(shader.code,BODY),LIGHT)
	var marker := _entrypoint(source,"fragment")
	var key := _entrypoint(source,"light")
	if marker.x<0 or key.x<0:
		return null
	var light := source.substr(key.x,key.y-key.x)
	const DIFFUSE_PATTERN := "(DIFFUSE_LIGHT\\s*\\+=\\s*[^;]+;)"
	var diffuse := RegEx.create_from_string(DIFFUSE_PATTERN)
	if not diffuse.search(light):
		return null
	light = diffuse.sub(light, "if(atelier_debug == 9){ $1 }", true)
	var spec := RegEx.create_from_string("SPECULAR_LIGHT\\s*\\+=\\s*[^;]+;")
	var split := spec.search(light)
	if not split:
		return null
	if path==ANGEL:
		light=spec.sub(light,'''if(atelier_debug==10) SPECULAR_LIGHT+=incoming*protect*vec3(glint*material_response.y*live_style.z*.28)*light_coverage;
		if(atelier_debug==11) SPECULAR_LIGHT+=incoming*protect*(rim_ink*rim*.36)*light_coverage;
		if(atelier_debug==12) SPECULAR_LIGHT+=incoming*vec3(1.-shade);''')
	else:
		light=spec.sub(light,'''if(atelier_debug==10) SPECULAR_LIGHT+=lighting*protect*vec3(glint*surface_response.x*live_style.z*.28)*paper_light_coverage;
		if(atelier_debug==11) SPECULAR_LIGHT+=lighting*protect*(rim_ink*rim*.36)*paper_light_coverage;
		if(atelier_debug==12) SPECULAR_LIGHT+=lighting*(vec3(1.)-shadow)*paper_light_coverage;''')
	source=source.substr(0,key.x)+"\nif(atelier_debug>=9 && atelier_debug<=12){\n"+light+"\n}\n"+source.substr(key.y)
	marker=_entrypoint(source,"fragment")
	var fragment := source.substr(marker.x,marker.y-marker.x)
	var prelude := ""
	var debug := ""
	match path:
		FINISH,SNOW:
			# These values are in the exact live stack and corrected local UV of this fragment.
			const ANCHOR := "surface_response=vec3(gloss,edge,part);"
			if ANCHOR not in fragment:
				return null
			fragment=fragment.replace("accessory_mask=texture(surface_masks,rest_p).g;",
				"accessory_mask=texture(surface_masks,rest_p).g; atelier_accessory_raw=accessory_mask;")
			fragment=fragment.replace(ANCHOR,ANCHOR+'''
		atelier_depth = part;
		atelier_raw_mask = use_surface_masks ? texture(surface_masks,p) : vec4(0.);
		if (articulated_accessory>0 && use_surface_masks) atelier_raw_mask.g = atelier_accessory_raw;
		atelier_material = vec3(skin,cloth,hair) + vec3(.73,.42,.13)*horn + vec3(.22,.72,.48)*feathers;
		atelier_pigment=authored.rgb;
			''')
			prelude='vec3 atelier_material=vec3(0.); vec4 atelier_raw_mask=vec4(0.); float atelier_depth=0.; vec3 atelier_pigment=vec3(0.); float atelier_accessory_raw=0.;'
		ANGEL:
			prelude='vec3 atelier_material=vec3(skin,fabric,hair)+vec3(.22,.72,.48)*wing+vec3(.73,.42,.13)*gold; vec4 atelier_raw_mask=material_mask; float atelier_depth=depth; vec3 atelier_pigment=source.rgb;'
		SHEET:
			prelude='vec3 atelier_material=vec3(0.); vec4 atelier_raw_mask=vec4(0.); float atelier_depth=0.; vec3 atelier_pigment=source.rgb;'
		CARD:
			prelude='vec3 atelier_material=vec3(0.); vec4 atelier_raw_mask=vec4(0.); float atelier_depth=0.; vec3 atelier_pigment=col.rgb;'
	debug='''
	if(atelier_debug==1) { ALBEDO=vec3(0.); EMISSION=atelier_pigment; }
	if(atelier_debug==2) { ALBEDO=vec3(0.); EMISSION=NORMAL_MAP; }
	if(atelier_debug==3) { ALBEDO=vec3(0.); EMISSION=vec3(atelier_depth); }
	if(atelier_debug==4) { ALBEDO=vec3(0.); EMISSION=clamp(atelier_material,vec3(0.),vec3(1.)); }
	if(atelier_debug==5) { ALBEDO=vec3(0.); EMISSION=vec3(atelier_raw_mask.r); }
	if(atelier_debug==6) { ALBEDO=vec3(0.); EMISSION=vec3(atelier_raw_mask.g); }
	if(atelier_debug==7) { ALBEDO=vec3(0.); EMISSION=vec3(atelier_raw_mask.b); }
	if(atelier_debug==8) { ALBEDO=vec3(0.); EMISSION=vec3(atelier_raw_mask.a); }
	if(atelier_debug>=9 && atelier_debug<=12) EMISSION=vec3(0.);
	if(atelier_debug==13) ALBEDO=vec3(0.);
	'''
	var exported := prelude+"\n"+fragment+"\n"+debug if path in [FINISH,SNOW] else fragment+"\n"+prelude+"\n"+debug
	source=source.substr(0,marker.x)+"\n"+exported+source.substr(marker.y)
	# The uniform must be declared before included light and fragment functions but
	# after shader_type/render_mode. The first include is always at global scope.
	var mode_at := source.find("render_mode")
	var declaration := source.find("\n", source.find(";", mode_at if mode_at>=0 else 0))
	if declaration<0:
		return null
	source=source.insert(declaration+1,"uniform int atelier_debug = 1;\n")
	var variant := Shader.new()
	variant.code=source
	_variants[path]=variant
	return variant

func _collect(node: Node3D, found: Array[GeometryInstance3D]) -> void:
	if not node.is_visible_in_tree():
		return
	if node is GeometryInstance3D and node.material_override is ShaderMaterial:
		var original := node.material_override as ShaderMaterial
		if original.shader and original.shader.resource_path in PATHS:
			found.append(node)
	for child in node.get_children():
		if child is Node3D:
			_collect(child,found)

func _supports(material: ShaderMaterial, mode: int) -> bool:
	var path := material.shader.resource_path
	if mode==3 or mode==12:
		return path in [FINISH,SNOW,ANGEL] and bool(material.get_shader_parameter(&"use_stack"))
	if mode in [4,5,6,7,8]:
		return path in [FINISH,SNOW,ANGEL] and bool(material.get_shader_parameter(&"use_surface_masks"))
	return path in PATHS

func display(actor: Node3D, mode: int) -> Vector2i:
	restore()
	if not is_instance_valid(actor) or mode<=0 or mode>=MODES.size():
		return Vector2i.ZERO
	var found: Array[GeometryInstance3D]=[]
	_collect(actor,found)
	var unsupported := 0
	for geometry in found:
		var original := geometry.material_override as ShaderMaterial
		if not _supports(original,mode):
			unsupported+=1
			continue
		var variant := build(original.shader)
		if not variant:
			unsupported+=1
			continue
		var painted := ShaderMaterial.new()
		painted.render_priority=original.render_priority
		painted.shader=variant
		for key in _parameters(original.shader):
			var value: Variant=original.get_shader_parameter(key)
			if value!=null:
				painted.set_shader_parameter(key,value)
		painted.set_shader_parameter(&"atelier_debug",mode)
		_active.append({"geometry":weakref(geometry),"material":original})
		geometry.material_override=painted
	if not _active.is_empty():
		_actor=weakref(actor)
		_process_mode=actor.process_mode
		actor.process_mode=Node.PROCESS_MODE_DISABLED
	return Vector2i(_active.size(),unsupported)

func restore() -> void:
	for item in _active:
		var geometry := item.geometry.get_ref() as GeometryInstance3D
		if is_instance_valid(geometry):
			geometry.material_override=item.material
	_active.clear()
	if _actor:
		var actor := _actor.get_ref() as Node3D
		if is_instance_valid(actor):
			actor.process_mode=_process_mode
		_actor=null

func inspect(actor: Node3D) -> PackedStringArray:
	var found: Array[GeometryInstance3D]=[]
	var findings: PackedStringArray=[]
	_collect(actor,found)
	for geometry in found:
		var original := geometry.material_override as ShaderMaterial
		var bound := original.shader.resource_path
		var art := original.get_shader_parameter(&"art" if bound==SHEET else &"live_albedo") as Texture2D
		if bound in [SHEET,FINISH,SNOW,ANGEL] and not art:
			findings.append("%s: отсутствует цвет" % geometry.name)
		if bound in [FINISH,SNOW,ANGEL]:
			for config in [[&"use_stack",&"stack"],[&"use_surface_masks",&"surface_masks"],[&"use_relief_map",&"relief_map"]]:
				var field := original.get_shader_parameter(config[1]) as Texture2D
				if original.get_shader_parameter(config[0]):
					if not field:
						findings.append("%s: активен %s, но карты нет" % [geometry.name,config[1]])
					elif art and config[1]!=&"stack" and not _same_canvas(art,field):
						findings.append("%s: пропорции %s отличаются от цветового холста" % [geometry.name,config[1]])
		if bound==SHEET and original.get_shader_parameter(&"has_sheet_normal"):
			var sheet_normal := original.get_shader_parameter(&"sheet_normal") as Texture2D
			if not sheet_normal or not art or not _same_canvas(art,sheet_normal):
				findings.append("%s: несогласованная нормаль карточки" % geometry.name)
	return findings

func _same_canvas(art: Texture2D, field: Texture2D) -> bool:
	var a := art.get_width()/maxf(1.,art.get_height())
	var b := field.get_width()/maxf(1.,field.get_height())
	return absf(a-b)<=.006
