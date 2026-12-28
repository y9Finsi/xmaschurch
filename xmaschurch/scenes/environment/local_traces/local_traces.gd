extends Node3D
## Marks are in the local coordinates of specific props. No random scattering,
## physical nodes, screen overlay, or extra world fog. Readers on Compatibility
## simply keep the materials already authored for that renderer.
enum Set { PARISH, SAUNA, ENTRY, YARD, PHONE, CURTAINS, CEMETERY }
@export var setting: Set = Set.PARISH

const HEEL := preload("res://scenes/environment/local_traces/heel_scuff.svg")
const TIDE := preload("res://scenes/environment/local_traces/tide.svg")
const RING := preload("res://scenes/environment/local_traces/ring.svg")
const WAX := preload("res://scenes/environment/local_traces/wax.svg")
const WET := preload("res://scenes/environment/local_traces/wet_orm.svg")

func _ready() -> void:
	# A streamed chunk may still be attaching the layout node itself.
	# Install after propagation so it is safe to add to that same parent.
	_dress.call_deferred()

func _dress() -> void:
	if not is_inside_tree():
		return
	var p := get_parent() as Node3D
	if p == null or RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return
	match setting:
		Set.PARISH:
			var furniture := p.get_node("Храм/Мебель")
			var candles := furniture.get_node("Стол со свечами") as Node3D
			mark(candles,"VotiveWaxRun",WAX,Vector3(-.25,.89,.16),Vector2(.23,.18),.25,Color("#cfb27db8"))
			mark(candles,"FineWaxAtPlinth",WAX,Vector3(-.46,.012,.47),Vector2(.38,.47),-.82,Color("#aa95689e"))
			var wing := p.get_node("Жилое крыло")
			mark(wing.get_node("Кухня/Обеденный стол"),"TeaRing",RING,Vector3(.32,.808,.02),Vector2(.113,.113),-.38,Color("#56331ab9"))
			mark(wing.get_node("Кухня/Стул у стола"),"ChairDraggedBack",HEEL,Vector3(.09,.006,.37),Vector2(.57,.71),-.21,Color("#6b5b4be5"))
			mark(wing.get_node("Умывальник"),"BasinSplashEdge",TIDE,Vector3(8.20,.023,-3.94),Vector2(.74,.50),.46,Color("#656460c4"),true)
			mark(wing.get_node("Вход в спальню"),"ThresholdTurn",HEEL,Vector3(9.20,.023,-5.62),Vector2(.89,.71),1.10,Color("#695d51bf"))
			var lamp := p.get_node("Двор/Сруб/Фонарь") as Light3D
			air(lamp,"WarmPorchAir",Vector3(.12,-.55,.18),Vector3(1.7,1.66,1.5),.09)
		Set.SAUNA:
			mark(p,"WashDrainTide",TIDE,Vector3(2.28,.177,-.78),Vector2(1.10,.65),.37,Color("#5f625aca"),true)
			mark(p,"BucketRunoff",TIDE,Vector3(.39,.17,-.55),Vector2(.46,.79),-.84,Color("#685a48ad"),true)
			# The moving jet already leaves the stones. Only collect the cooled
			# steam under the next ceiling board, downstream of that jet.
			air(p,"CondensationBelowCeiling",Vector3(.32,2.24,-1.30),Vector3(1.64,.74,1.31),.16)
		Set.ENTRY:
			mark(p,"SaltInsidePorch",HEEL,Vector3(.16,.449,-.69),Vector2(.65,1.06),-.29,Color("#b6aca1cf"))
			var door := p.get_node("Hinge") as Node3D
			var nick := mark(door,"ToeRubOnMovingKickplate",HEEL,Vector3(.70,.17,.052),Vector2(.37,.15),0.,Color("#afaaaac2"))
			nick.rotation = Vector3(PI*.5,0.,.21)
		Set.YARD:
			var lamp := p.get_node("Lamp/LampLight") as Light3D
			air(lamp,"SnowSuspendedUnderLamp",Vector3(.10,-.92,.17),Vector3(2.20,2.6,2.05),.10)
		Set.PHONE:
			mark(p.get_node("TableSet"),"OldMugRingBesidePhone",RING,Vector3(-.23,.739,.04),Vector2(.091,.091),.81,Color("#815b41ae"))
			mark(p.get_node("AngelChair"),"ChairHeel",HEEL,Vector3(.09,.014,.26),Vector2(.29,.50),.12,Color("#665d63a8"))
		Set.CEMETERY:
			# One cold waterline at the foot of the gate pier, below its iron
			# band. No new fog bank across the existing graves or approach.
			var pier: Vector3 = p.call("_point",36.,-1.64)
			var salt := mark(p,"LeachedGatePlinth",TIDE,pier+Vector3(.08,.14,.409),Vector2(.59,.19),0.,Color("#c1bdab8c"))
			salt.rotation.x = PI*.5
		Set.CURTAINS:
			# Low edge of the returning curtain; keep the performer's mark,
			# high-contrast zigzag composition and reveal lights clear.
			mark(p,"FloorAtCurtainReturn",HEEL,Vector3(-3.52,.012,6.34),Vector2(.64,.39),-.91,Color("#644d50a6"))

static func mark(host: Node3D, label: String, mask: Texture2D, pos: Vector3, extent: Vector2, yaw: float, tone: Color, wet := false) -> Decal:
	var out := Decal.new()
	out.name = label
	out.position = pos
	out.rotation.y = yaw
	out.size = Vector3(extent.x,.105,extent.y)
	out.texture_albedo = mask
	out.modulate = tone
	out.cull_mask = 1
	out.normal_fade = .65
	out.upper_fade = .22
	out.lower_fade = .22
	out.distance_fade_enabled = true
	out.distance_fade_begin = 4.5
	out.distance_fade_length = 3.0
	if wet:
		out.texture_orm = WET
		out.albedo_mix = .43
	out.add_to_group(&"local_surface_traces")
	host.add_child(out)
	return out

static func air(host: Node3D, label: String, pos: Vector3, extent: Vector3, density: float) -> FogVolume:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var out := FogVolume.new()
	var medium := FogMaterial.new()
	medium.density = density
	medium.albedo = Color(.83,.86,.89)
	medium.edge_fade = 2.0
	# Black emission: there is no glowing air after a source goes out.
	medium.emission = Color.BLACK
	out.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	out.name = label
	out.position = pos
	out.size = extent
	out.material = medium
	out.add_to_group(&"local_source_air")
	host.add_child(out)
	return out
