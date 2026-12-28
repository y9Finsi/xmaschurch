@tool
extends RefCounted
## Technical maps only. Hair pieces share the pose's full-canvas field.
const JAW := preload("res://scenes/characters/angel/jaw.gdshader")
const MATTE := preload("res://assets/characters/angelessa_direct/optics/jaw.res")
const FORMS := {
	"angel_provided_idle": "res://assets/characters/angelessa_direct/optics/provided-locks.res",
	"angel_crossed": "res://assets/characters/angelessa_direct/optics/crossed-locks.res",
	"angel_thinking": "res://assets/characters/angelessa_direct/optics/thinking-locks.res",
	"angel_hair_touch": "res://assets/characters/angelessa_direct/optics/hair_touch-locks.res",
	"angelessa_opening_seated": "res://assets/characters/angelessa_direct/optics/opening-locks.res",
	"angelessa_seated": "res://assets/characters/angelessa_direct/optics/cheek-locks.res",
}
const CHEEK_HEAD := "res://assets/characters/angelessa_direct/optics/cheek-head.res"

static func bind_hair(actor: SpriteRig3D) -> void:
	var id := actor.rig_def.id
	if not actor._layers or not FORMS.has(id):
		return
	var locks := load(FORMS[id]) as Texture2D
	for key in ["hair", "hair_back", "hair_far", "head"]:
		if key == "head" and id != "angelessa_seated":
			continue
		actor._layers.set_registered_form(key, load(CHEEK_HEAD) if key == "head" else locks)


static func head_material_uv(actor: SpriteRig3D) -> Transform2D:
	# Reproject only the mask's read coordinates. Color, crop alpha, head
	# shape and normals already share the correct MovingNormals affine.
	if not actor._rig or actor.rig_def == null or not actor._viewport:
		return Transform2D.IDENTITY
	var definition := actor.rig_def.get_layer("head")
	var head := actor._rig._bones.get("head") as Node2D
	if not definition or not head:
		return Transform2D.IDENTITY
	var paint := head.get_node_or_null("Sprite") as Sprite2D
	if not paint or paint.texture == null or is_zero_approx(paint.global_transform.determinant()):
		return Transform2D.IDENTITY
	var rect := paint.get_rect()
	if rect.size.x < 1. or rect.size.y < 1.:
		return Transform2D.IDENTITY
	var canvas := Vector2(actor.rig_def.canvas_size)
	var scale_uv := definition.content_size / (rect.size*canvas)
	if is_zero_approx(scale_uv.x) or is_zero_approx(scale_uv.y):
		return Transform2D.IDENTITY
	var offset_uv := definition.content_offset/canvas
	if paint.flip_h:
		offset_uv.x += definition.content_size.x/canvas.x
		scale_uv.x *= -1.
	if paint.flip_v:
		offset_uv.y += definition.content_size.y/canvas.y
		scale_uv.y *= -1.
	var viewport := Vector2(actor._viewport.size)
	var uv_to_viewport := Transform2D(Vector2(viewport.x,0.),Vector2(0.,viewport.y),Vector2.ZERO)
	var sprite_to_authored := Transform2D(Vector2(scale_uv.x,0.),Vector2(0.,scale_uv.y),offset_uv-rect.position*scale_uv)
	return sprite_to_authored*paint.global_transform.affine_inverse()*uv_to_viewport


static func apply_head_material_uv(actor: SpriteRig3D) -> void:
	var map := head_material_uv(actor)
	actor._live_material.set_shader_parameter("head_material_u",Vector3(map.x.x,map.y.x,map.origin.x))
	actor._live_material.set_shader_parameter("head_material_v",Vector3(map.x.y,map.y.y,map.origin.y))


class Contact:
	var sprite: Sprite2D
	var proxy: Sprite2D
	var previous: Material
	var paint := ShaderMaterial.new()
	var normal := ShaderMaterial.new()

var contacts: Array[Contact] = []
var head: Sprite2D


func bind_jaw(actor: SpriteRig3D) -> void:
	if actor.rig_def.id != "angel_hair_touch":
		return
	head = actor._rig._bones.head.get_node("Sprite")
	for key in ["torso", "shoulder_collar"]:
		var pair := Contact.new()
		pair.sprite = actor._rig._bones[key].get_node("Sprite")
		pair.paint.shader = JAW
		pair.paint.set_shader_parameter("jaw_mask", MATTE)
		pair.sprite.material = pair.paint
		if actor._layers:
			pair.proxy = actor._layers._proxy_by_key[key]
			var original := pair.proxy.material as ShaderMaterial
			pair.previous = original
			pair.normal.shader = JAW
			pair.normal.set_shader_parameter("write_normal", true)
			pair.normal.set_shader_parameter("jaw_mask", MATTE)
			for param in ["registered_normal", "uv_rect", "part"]:
				pair.normal.set_shader_parameter(param, original.get_shader_parameter(param))
			pair.proxy.material = pair.normal
		contacts.append(pair)
	update_jaw()


func update_jaw() -> void:
	if contacts.is_empty():
		return
	var rect := head.get_rect()
	var inverse := head.global_transform.affine_inverse()
	for pair in contacts:
		var crop := pair.sprite.get_rect()
		var rel := inverse * pair.sprite.global_transform
		var origin := (rel * crop.position - rect.position) / rect.size
		var dx := rel.x * crop.size.x / rect.size
		var dy := rel.y * crop.size.y / rect.size
		for mat: ShaderMaterial in [pair.paint, pair.normal]:
			mat.set_shader_parameter("jaw_origin", origin)
			mat.set_shader_parameter("jaw_x", dx)
			mat.set_shader_parameter("jaw_y", dy)


func release_jaw() -> void:
	# The actor reuses both the color sprites and the normal proxies.
	for pair in contacts:
		if is_instance_valid(pair.sprite) and pair.sprite.material == pair.paint:
			pair.sprite.material = null
		if is_instance_valid(pair.proxy) and pair.proxy.material == pair.normal:
			pair.proxy.material = pair.previous
	contacts.clear()
	head = null
