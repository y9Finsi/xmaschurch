extends Node3D
## Dust belongs to transmitted light at an actual opening. Keep the two
## chandeliers' real lights, but never draw a phantom cone below them.
const SCATTER := preload("res://scenes/environment/atmosphere_reset/local_scatter.gd")
var _tracked: Array[Dictionary] = []
@onready var _world: Node3D = get_parent()

func _ready() -> void:
	var world_env := _world.get_node_or_null("Окружение/Небо и туман") as WorldEnvironment
	if world_env:
		SCATTER.apply_native_glow_fallback(world_env.environment)
	var church := _world.get_node("Храм/Здание")
	_place(church, &"ApseWindowAir", church.get_node_or_null("Lighting/ApseApertureKey"), 4.80,
		Vector2(.52,.44),Vector2(.94,.69),Color(.58,.64,.79),.146,.153,Vector2(13.,19.),
		Vector2(.40,.66),Vector2(.26,.23),26,3.35)
	_place(church, &"WestWindowAir", church.get_node_or_null("Lighting/WestApertureKey"), 5.45,
		Vector2(.29,.61),Vector2(.58,.84),Color(.57,.64,.79),.102,.115,Vector2(12.,18.),
		Vector2(.49,.56),Vector2(.16,.33),21,2.75)
	var wing := _world.get_node("Жилое крыло")
	var kitchen := wing.get_node("Кухня")
	var kitchen_key := kitchen.get_node_or_null("Обстановка/Window/SkyBounce")
	_place(kitchen, &"KitchenWindowAir",kitchen_key, 2.75,
		Vector2(.34,.27),Vector2(.47,.48),Color(.49,.58,.73),.083,.076,Vector2(4.,8.),
		Vector2(.54,.65),Vector2(.19,.17),12,1.10)
	var bedroom := wing.get_node("Спальня")
	var sky := bedroom.get_node_or_null("Рассеяние от окна")
	_place(bedroom, &"LateWindowAir",sky, 2.70,
		Vector2(.40,.29),Vector2(.44,.55),Color(.51,.57,.70),.074,.066,Vector2(4.,7.),
		Vector2(.46,.48),Vector2(.18,.19),10,1.02)

func _place(parent: Node3D, tag: StringName, light: Light3D, length_m: float,
	start: Vector2, finish: Vector2, tone: Color, density: float, peak: float, fade: Vector2,
	shape: Vector2, core: Vector2, count: int, reference: float) -> void:
	if light == null:
		return # No real source; do not create a proxy from an omni or an ornament.
	var near := parent.to_local(light.global_position)
	var far := parent.to_local(light.global_position - light.global_basis.z.normalized()*length_m)
	var mesh := SCATTER.install(parent,tag,near,far,start,finish,tone,density,peak,fade,shape)
	var dust := SCATTER.aperture_dust(mesh,core,tone,count,near.distance_to(far))
	_tracked.append({"mesh":mesh,"dust":dust,"lamp":light,"reference":reference,"last":-1.})
	_sync(_tracked.back())

func _process(_delta: float) -> void:
	for entry in _tracked:
		_sync(entry)

func _sync(entry: Dictionary) -> void:
	var lamp: Light3D = entry.lamp
	var day_window := lamp.is_in_group("aperture_window_lights")
	# All four volumes follow actual light output; small cold residential
	# sources may still light a sill at night, but don't draw a bright beam.
	var gain := clampf(lamp.light_energy / float(entry.reference),0.,1.) if lamp.is_visible_in_tree() else 0.
	if not day_window:
		gain *= 0.20 if GameState.phase == GameState.Phase.EVENING else 0. if GameState.phase == GameState.Phase.NIGHT else 1.
	if absf(gain-float(entry.last)) < .007:
		return
	entry.last = gain
	var effect: MeshInstance3D = entry.mesh
	effect.visible = gain > .01
	effect.set_instance_shader_parameter(&"strength",gain)
	var dust: CPUParticles3D = entry.dust
	(dust.mesh.material as ShaderMaterial).set_shader_parameter(&"gain",gain)
	dust.emitting = effect.visible
