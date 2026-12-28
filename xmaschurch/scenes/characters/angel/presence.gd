@tool
extends RefCounted
## Speech energy is an accent, not an idle clock. Typing/voice sample values
## shape the real lip layer; a phrase earns a single slower neck/shoulder beat.
var opening := 0.0
var phrase := 1.0
var silence := 1.0
var energy := 0.0

func advance(delta: float, speech: float) -> void:
	if delta <= 0.0:
		return
	var voiced := clampf(speech, 0.0, 1.0)
	if voiced > .11:
		if silence > .20:
			phrase = 0.0
		silence = 0.0
	else:
		silence += delta
	phrase = minf(1.0, phrase + delta / .76)
	opening = lerpf(opening, voiced, 1.0 - exp(-delta * (21.0 if voiced > opening else 15.0)))
	energy = lerpf(energy, voiced, 1.0 - exp(-delta * 4.2))

func cue() -> float:
	return sin(PI * phrase) ** 2

static func breath(time: float) -> float:
	# Faster diaphragmatic inhale, eased release. Each joint samples the same
	# breath with its own offset; this does not put separate sines on the body.
	var phase := fposmod(time, 1.0)
	if phase < .405:
		return .5 - .5 * cos(PI * phase / .405)
	return .5 + .5 * cos(PI * pow((phase - .405) / .595, .88))


static func registration(rig: SpriteRig) -> void:
	# The logical coordinates of the original rig do not change. The stored
	# 2x crop can therefore carry better pigment without moving any joint,
	# adding a sprite, or changing the colour/normal canvas registration.
	for key in rig._bones:
		var layer := rig.rig_def.get_layer(key)
		var spr := (rig._bones[key] as Node2D).get_node("Sprite") as Sprite2D
		if spr.texture == null or layer.content_size.x <= 0.0 or layer.content_size.y <= 0.0:
			continue
		var sampling := layer.content_size / spr.texture.get_size()
		spr.scale = sampling
		spr.offset = (layer.content_offset - layer.pivot) / sampling


static func pin(bone: Node2D, anchor_local: Vector2, target_global: Vector2) -> void:
	# A rigid joint may rotate but its illustrated contact must stay put.
	var carrier := bone.get_parent() as Node2D
	bone.position = carrier.to_local(target_global) - bone.transform.basis_xform(anchor_local)


static func deform_lips(sprite: Sprite2D, shader: Shader, uv_rect: Vector4, center: Vector2, amount: float) -> void:
	var mat := sprite.material as ShaderMaterial
	if mat == null or mat.shader != shader:
		mat = ShaderMaterial.new()
		mat.shader = shader
		sprite.material = mat
	mat.set_shader_parameter("uv_rect", uv_rect)
	mat.set_shader_parameter("lip_center",center)
	mat.set_shader_parameter("openness",amount)
