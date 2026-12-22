@tool
extends SubViewport

## A low resolution normal/depth buffer. Uses the painted bones after animation.
const LAYER = preload("res://addons/sprite_rig/live/layer.gdshader")
const PARTS := {"legs":.08,"arm_left":.17,"head":.26,"torso":.36,"arm_right":.48,
	"eyes":.58,"brows":.61,"nose":.62,"mouth":.63,"hair":.78,"glove":.91}
var originals: Array[Sprite2D] = []
var proxies: Array[Sprite2D] = []
var source: SubViewport
var scale_ratio: Vector2

func bind(rig: SpriteRig, profile: Resource, fallback: Texture2D = null) -> void:
	var library: Resource = profile.layer_fields
	source = rig.get_viewport() as SubViewport
	name = "MovingNormals"
	disable_3d = true
	transparent_bg = true
	gui_disable_input = true
	render_target_update_mode = UPDATE_ONCE
	process_priority = 50
	size = source.size / 2
	scale_ratio = Vector2(size) / Vector2(source.size)
	for old in proxies:
		remove_child(old)
		old.queue_free()
	originals.clear()
	proxies.clear()
	var canvas := Vector2(rig.rig_def.canvas_size)
	if fallback == null and not rig.rig_def.composite_normal.is_empty():
		fallback = load(rig.rig_def.composite_normal)
	for layer in rig.rig_def.get_draw_order():
		if layer.texture_path.is_empty() or not rig._bones.has(layer.key):
			continue
		var original := rig._bones[layer.key].get_node("Sprite") as Sprite2D
		var proxy := Sprite2D.new()
		proxy.texture = original.texture
		proxy.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		proxy.centered = false
		var box := Vector4(0,0,canvas.x,canvas.y)
		var shader := ShaderMaterial.new()
		shader.shader = LAYER
		var normal := (load(layer.normal_path) as Texture2D) if not layer.normal_path.is_empty() else fallback
		if normal:
			shader.set_shader_parameter("slope",normal)
			shader.set_shader_parameter("has_slope",true)
		if library and library.fields.has(layer.texture_path):
			box = library.bounds[layer.texture_path]
			shader.set_shader_parameter("field", library.fields[layer.texture_path])
			shader.set_shader_parameter("has_field", true)
		proxy.region_enabled = true
		var start := Vector2(box.x,box.y)
		proxy.region_rect = Rect2(start,Vector2(box.z,box.w))
		proxy.offset = original.offset + start
		shader.set_shader_parameter("crop", box/Vector4(canvas.x,canvas.y,canvas.x,canvas.y))
		shader.set_shader_parameter("part", profile.layer_depths.get(layer.key, PARTS.get(layer.key,clampf(.1+layer.z_index*.085,.03,.97))))
		shader.set_shader_parameter("volume", profile.volume if layer.key not in ["eyes","mouth","nose","brows"] else 0.0)
		if rig.rig_def.id == profile.join_pose and layer.key in ["arm_left","torso"]:
			shader.set_shader_parameter("join_zone",profile.join_zone)
		proxy.material = shader
		add_child(proxy)
		originals.append(original)
		proxies.append(proxy)
	sync()

func sync() -> void:
	for i in proxies.size():
		proxies[i].transform = originals[i].global_transform.scaled(scale_ratio)

func _process(_dt: float) -> void:
	if not is_instance_valid(source) or source.render_target_update_mode == UPDATE_DISABLED or not get_parent().is_visible_in_tree():
		return
	sync()
	render_target_update_mode = UPDATE_ONCE
