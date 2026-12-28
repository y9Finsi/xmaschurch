extends "res://scenes/dreams/snow_road/stage_kit.gd"
## Added objects belong to the same physical street. Mesh families are
## instanced in batches: no extra interactive colliders or campaign triggers.

func many(p:Node3D,n:String, transforms:Array, mat:Material)->void:
	if transforms.is_empty():return
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	var cube:=BoxMesh.new()
	cube.size=Vector3.ONE
	mm.mesh=cube
	mm.instance_count=transforms.size()
	for i in transforms.size():mm.set_instance_transform(i,transforms[i])
	var item:=MultiMeshInstance3D.new()
	item.name=n;item.multimesh=mm;item.material_override=mat
	p.add_child(item)

func box_transform(pos:Vector3,size:Vector3)->Transform3D:return Transform3D(Basis.from_scale(size),pos)

func panel(p:Node3D)->void:
	var site:=group(p,"SixteenStoreysBesideTheGlass",Vector3(18.,-.08,-6.),-.13)
	# Not a scaled five-storey texture: every storey, window and balcony
	# has a human-scale module. Bottle and tower stand on the same grade.
	var concrete:=ShaderMaterial.new()
	concrete.shader=preload("res://scenes/dreams/snow_road/panel_concrete.gdshader")
	box(site,"ConcreteShell",Vector3(0,24.,0),Vector3(11.5,48.,8.4),concrete)
	var sills:Array=[];var reveals:Array=[];var dark:Array=[];var amber:Array=[];var cool:Array=[];var rails:Array=[];var snow:Array=[]
	for floor_i in 16:
		var y:=1.62+3.*floor_i
		reveals.append(box_transform(Vector3(0,y-1.48,4.205),Vector3(11.50,.049,.032)))
		for j in 5:
			var x:float=-4.38+2.19*j
			var w:=1.22 if j!=2 else .78
			reveals.append(box_transform(Vector3(x,y,4.231),Vector3(w+.18,1.53,.085)))
			var panes:Array=amber if (floor_i*19+j*7)%17 in [3,5] else (cool if j==2 and floor_i%3!=1 else dark)
			panes.append(box_transform(Vector3(x,y+.015,4.29),Vector3(w,1.34,.051)))
			sills.append(box_transform(Vector3(x,y-.71,4.35),Vector3(w+.24,.088,.39)))
			rails.append(box_transform(Vector3(x+.13,y,4.332),Vector3(.043,1.34,.031)))
			if j in [0,4] and floor_i>0:
				sills.append(box_transform(Vector3(x,y-.91,4.60),Vector3(1.62,.14,.86)))
				reveals.append(box_transform(Vector3(x,y-.48,4.99),Vector3(1.64,.68,.071)))
				snow.append(box_transform(Vector3(x,y-.117,4.99),Vector3(1.68,.047,.103)))
				for sign_x in [-1.,1.]:rails.append(box_transform(Vector3(x+sign_x*.81,y-.47,4.62),Vector3(.044,.78,.73)))
		for s in [-1.,1.]:
			reveals.append(box_transform(Vector3(s*3.26,y,4.209),Vector3(.037,3.,.027)))
		for w_i in 3:
			var z:float=-2.5+w_i*2.4
			var lights:Array=cool if (w_i+floor_i*2)%9==0 else dark
			lights.append(box_transform(Vector3(-5.786,y,z),Vector3(.075,1.26,1.15)))
			sills.append(box_transform(Vector3(-5.84,y-.70,z),Vector3(.23,.07,1.34)))
	many(site,"PrecastSeamsAndRecesses",reveals,surface("464b4e"))
	many(site,"WindowFrames",rails,surface("394348",.42))
	many(site,"BalconyConcrete",sills,concrete)
	many(site,"DarkUnoccupiedFlats",dark,surface("1f3039",.42,.09))
	many(site,"HomesStillAwake",amber,surface("ba8a55",.12,.57))
	many(site,"StairwellLandings",cool,surface("6d9baf",.18,.39))
	many(site,"SnowOnBalconies",snow,surface("9aa3a5"))
	box(site,"Roof",Vector3(0,48.08,0),Vector3(11.83,.21,8.68),surface("89949a"))
	box(site,"RoofAccess",Vector3(1.6,48.74,-1.6),Vector3(3.1,1.38,2.4),concrete)
	box(site,"Vestibule",Vector3(.25,1.14,4.5),Vector3(1.31,2.27,.55),surface("333c3c"))
	box(site,"DoorLamp",Vector3(.26,2.47,4.90),Vector3(.36,.13,.10),surface("d6a675",.05,1.7))
	box(site,"PorchRoof",Vector3(0,2.72,4.9),Vector3(2.44,.15,1.70),concrete)
	lamp(site,"PorchSpill",Vector3(.28,2.34,5.22),"edb47f",2.1,5.2)
	# Lower residential block and a bare street lamp give a second baseline.
	var lower:=model(p,"FiveStoreyWing",BLOCK+"cortino_panelak_1.glb",Vector3(-25.8,.0,-9.6),13.2,.33)
	lower.scale.x=.85
	model(p,"StreetLampAtFoot",CEM+"Lamp_Post_01.glb",Vector3(-9.3,0,2.7),3.24,.18)
	# The old 25m omni floated outside the building and lit the entire
	# bottle like a floodlight. A single actually lit flat (floor 4, bay 2)
	# spills a small warm pool just outside its window, facing the street.
	var spill := SpotLight3D.new()
	spill.name = "StreetWindowBounce"
	# Pick the actual emitted amber instance from the geometry list, never a
	# hardcoded point disconnected from the current pane layout.
	var pane: Transform3D = amber[0]
	for candidate: Transform3D in amber:
		if candidate.origin.distance_squared_to(Vector3(0.,13.635,4.29)) < pane.origin.distance_squared_to(Vector3(0.,13.635,4.29)):
			pane = candidate
	spill.position = pane.origin+Vector3(0.,0.,pane.basis.z.length()*.5+.035)
	spill.set_meta(&"source_amber_pane",pane.origin)
	spill.rotation = Vector3(-.40,PI,0.)
	spill.light_color = Color("d5b68f")
	spill.light_energy = .42
	spill.light_specular = .10
	spill.light_volumetric_fog_energy = 0.
	spill.spot_range = 4.
	spill.spot_angle = 52.
	spill.spot_angle_attenuation = 1.55
	spill.spot_attenuation = 1.88
	site.add_child(spill)

func burial(p:Node3D)->void:
	var soil:ShaderMaterial=preload("res://assets/materials/grounds/yard_soil.tres").duplicate()
	soil.set_shader_parameter("tint",Color("5d4d43"))
	soil.set_shader_parameter("sky_bounce",.012)
	soil.set_shader_parameter("finish_specular",.19)
	soil.set_shader_parameter("inherit_vertex_color",false)
	var snow:=preload("res://assets/materials/grounds/snow.tres")
	var mound:=SurfaceTool.new();mound.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center:=Vector3(-.16,.04,.60)
	for ring_i in 4:
		for i in 24:
			for ij in [[0,0],[1,0],[0,1],[0,1],[1,0],[1,1]]:
				var r:float=(ring_i+ij[0])*.25
				var a:float=(i+ij[1])*TAU/24.
				var rim:=1.+.077*sin(3.*a)+.042*sin(7.*a)
				var y:=.015+.235*pow(1.-r, .58)+.037*r*sin(9.*a+r*5.)
				var v:=Vector3(.58*r*cos(a)*rim,y,1.21*r*sin(a)*rim)
				mound.set_uv(Vector2(v.x,v.z)*1.4)
				mound.add_vertex(center+v)
	mound.generate_normals()
	var earth:=mesh_node(p,"TurnedEarth",mound.commit(),Vector3.ZERO,soil)
	earth.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# A broken low, tapering edge, not a bead necklace of snowballs.
	var edge_mesh:=SurfaceTool.new();edge_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		if i in [2,3,14,19,20,29]:continue
		for ij in [[0,0],[1,0],[0,1],[0,1],[1,0],[1,1]]:
			var k:int=(i+ij[1])%32;var a:float=k*TAU/32.
			var radius:float=(.91+.065*sin(k*.79)) if ij[0]==0 else (1.13+.084*cos(k*1.73))
			var bed_rim:=.018+.021*sin(a*3.) if ij[0]==0 else -.070+.017*sin(a*3.2)
			var v:=Vector3(.582*cos(a)*radius,bed_rim,1.19*sin(a)*radius)
			edge_mesh.set_uv(Vector2(v.x,v.z));edge_mesh.add_vertex(center+v)
	edge_mesh.generate_normals()
	mesh_node(p,"BrokenThawLine",edge_mesh.commit(),Vector3.ZERO,surface("879095",.07))
	var clods:Array=[]
	for i in 39:
		var a:=i*2.399;var r:=.87+.28*absf(sin(i*1.41));var sx:=.022+.037*absf(sin(i*.47))
		clods.append(box_transform(center+Vector3(.54*cos(a)*r,.003,1.17*sin(a)*r),Vector3(sx,.018+sx*.15,sx*.72)))
	many(p,"LooseEarthInSnow",clods,surface("605347"))
	var stem:=surface("4d5554");var petals:=surface("666367")
	for i in 3:
		var tip:=center+Vector3(-.19+i*.13,.188,.34-i*.14)
		stick(p,tip+Vector3(.24,-.10,.53),tip,.012,stem)
		stick(p,tip+Vector3(.14,-.045,.23),tip+Vector3(.03,.009,.16),.015,stem)
		for j in 5:
			var a:=j*TAU/5.
			var bud:=orb(p,"CarnationOnTheMound",tip+Vector3(cos(a)*.023,0,sin(a)*.023),.032,petals)
			bud.scale.y=.65
	# A newly set timber cross is the foreground silhouette: behind it the
	# older stone crosses recede. A thin steel plate catches a little sky.
	var cross:=group(p,"FathersTimberCross",Vector3(-.13,0,-.24),-.09)
	# Use actual age-darkened timber grain for each stock direction; the
	# decorative handled plate and authored shapes keep their own surface.
	var timber := (preload("res://assets/materials/finish_library/porch_timber.tres").duplicate() as ShaderMaterial)
	timber.set_shader_parameter("tint",Color("9b846c"))
	timber.set_shader_parameter("roughness_floor",.83)
	var crossbeam := timber.duplicate() as ShaderMaterial
	crossbeam.set_shader_parameter("grain_axis",1)
	box(cross,"Upright",Vector3(0,.98,0),Vector3(.108,1.96,.12),timber)
	box(cross,"Crossbeam",Vector3(0,1.36,.0),Vector3(.84,.115,.135),crossbeam)
	box(cross,"UpperBeam",Vector3(0,1.72,.00),Vector3(.39,.076,.13),crossbeam)
	var foot:=box(cross,"Footrest",Vector3(0,.70,0),Vector3(.48,.077,.13),crossbeam);foot.rotation.z=-.19
	box(cross,"Plate",Vector3(0,.99,.076),Vector3(.25,.145,.025),surface("82796c",.43))
	for y in [.98,1.012]:box(cross,"IncisedMark",Vector3(0,y,.092),Vector3(.14,.008,.009),surface("51483d"))
	for j in 2:
		var wx:float=[-.54,.44][j]; var wz:float=[.03,-.11][j]
		var wreath:=group(p,"NeedleWreath",Vector3(wx,.53,wz),-.24+.20*j)
		wreath.rotation.x=-.39
		var frame:=TorusMesh.new();frame.inner_radius=.28;frame.outer_radius=.38;frame.rings=24;frame.ring_segments=7
		var backing:=mesh_node(wreath,"FirBacking",frame,Vector3.ZERO,surface("39473d"))
		backing.rotation.x=PI/2;backing.scale=Vector3(.88,1.,1.26)
		var needles:Array=[]
		for k in 23:
			var a:=k*TAU/23.;var pos:=Vector3(.294*cos(a),.399*sin(a),.018)
			var tf:=box_transform(pos,Vector3(.084,.15,.045));tf.basis=Basis(Vector3.BACK,a-.60)*tf.basis;needles.append(tf)
			if k%4==0:
				for petal in 5:
					var pa:=petal*1.257;var rose:=orb(wreath,"WinterRose",pos+Vector3(.029*cos(pa),.025*sin(pa),.046),.037,surface(["75777e","999ba0","81838b"][j]))
					rose.scale.z=.64
		many(wreath,"Sprigs",needles,surface("576351"))
		var ribbon:=box(wreath,"FuneralRibbon",Vector3(0,.02,.075),Vector3(.105,.79,.024),surface("2f3036"));ribbon.rotation.z=.52-.12*j
		var edge:=box(ribbon,"GoldEdge",Vector3(.044,0,.019),Vector3(.012,.77,.009),surface("8c7a5f",.35,.09))
		box(wreath,"RibbonTail",Vector3(.075,-.32,.087),Vector3(.066,.28,.026),surface("32303a")).rotation.z=-.18
		box(wreath,"RibbonTail",Vector3(-.018,-.37,.078),Vector3(.061,.26,.024),surface("5c544c")).rotation.z=.24
	model(p,"ShovelInSnow",CEM+"Shovel_Dirt_01.glb",Vector3(-1.19,.02,-.61),1.14,.57).rotation.z=-.18
	for i in 4:
		model(p,"BackRail",CEM+"Fence_Iron_2m_01.glb",Vector3(-5.1+i*1.63,0,-4.15),.90,.02)
	for i in 2:
		model(p,"Leafless",CEM+"Tree_Dead_01.glb",Vector3(-4.3+i*7.18,0,-3.2-i*.72),4.0+i*.55,-.48+i*1.35)
	model(p,"GatePostLamp",CEM+"Lamp_Post_01.glb",Vector3(-3.60,.0,-2.21),2.27,0.)
	lamp(p,"LastLight",Vector3(-3.6,2.0,-2.21),"bdaca2",.88,4.5)
	lamp(p,"KneelingSonSideLight",Vector3(1.31,2.17,.69),"d4c9bd",2.28,3.68,true)
	for i in 2:
		var x:=.25+i*.22;var z:=.8+i*.32
		var glass:=CylinderMesh.new();glass.top_radius=.07;glass.bottom_radius=.065;glass.height=.14
		mesh_node(p,"GraveLight",glass,Vector3(x,.17,z),surface("6e4945",.38))
		var wick:=orb(p,"WarmWick",Vector3(x,.252,z),.022,surface("c9a484",0.,.46))
		wick.scale.y=1.23

## One authored, legible score in three planes. Small echoes live by the snow,
## inhabited slices sit behind them, city silhouettes never obstruct the lane.
const DRIFT_ASSETS := "res://assets/dream3/drift_catalogue/"
const TOYS := "res://assets/dream1_apartment/"
const DRIFT_MODELS := {
	"panel": BLOCK+"cortino_panelak_1.glb", "tall_panel": BLOCK+"cortino_panelak_2.glb",
	"khrushchyovka": DRIFT_ASSETS+"khrushchyovka_silhouette.glb",
	"overpass": DRIFT_ASSETS+"fps_bridge.glb", "truss": DRIFT_ASSETS+"bridge_through_truss.glb",
	"deck_truss": DRIFT_ASSETS+"bridge_deck_truss.glb", "girder": DRIFT_ASSETS+"bridge_concrete_girder.glb",
	"covered_car": DRIFT_ASSETS+"covered_car.glb", "utility": DRIFT_ASSETS+"classic_utility.glb",
	"sofa": OLD+"sofa_floral_2seat.glb", "chair": DRESS+"kitchen_chair.glb",
	"pendant": DRESS+"pendant.glb", "door": DRESS+"cabin_door.glb", "mug": DRESS+"mug.glb",
	"bed": DRESS+"bed.glb", "crt": OLD+"tv_cabinet_crt.glb", "flask": THERMOS,
	"block": TOYS+"toy_red_cube.glb", "arch": TOYS+"toy_blue_arch.glb", "roof": TOYS+"toy_yellow_roof.glb",
	"mitten": DRESS+"mitten.glb", "book": DRESS+"books.glb", "pot": DRESS+"pot.glb",
	"plate": PROP+"clean_plate.glb", "ladle": DRESS+"ladle.glb", "jug": DRESS+"jug.glb",
	"clock": DRESS+"clock.glb", "stool": DRESS+"stool.glb", "bench": DRESS+"bench.glb",
}
# Mass models drag, not just dimensions: a CRT is dense; a pendant catches air.
const DRIFT_MASS := {
	"panel": 1., "tall_panel": 1., "khrushchyovka": 1., "overpass": 1.,
	"truss": .98, "deck_truss": 1., "girder": 1., "pier": .97,
	"covered_car": .88, "utility": .92, "wall": .77,
	"room": .83, "room_empty": .88, "room_bed": .85,
	"sofa": .72, "bed": .66, "crt": .64, "bench": .54,
	"door": .45, "stool": .45, "chair": .38, "clock": .37, "pot": .32, "book": .25,
	"pendant": .18, "flask": .16, "jug": .16, "plate": .12, "block": .11, "arch": .13, "roof": .11,
	"mug": .085, "ladle": .075, "lid": .06, "frame": .21, "ornament": .045, "mitten": .025,
}
# name, kind, centre in metres, height/size, yaw, roll, plane (0/1/2).
const DRIFT_SCORE := [
	["EntrySky","panel",Vector3(-5,31,-12),24.0,.65,-.75,2],
	["HallLightBeyondHome","pendant",Vector3(5.8,2.88,-6),.55,.17,.16,0],
	# Leave the apartment entrance clear. Children's objects begin in its wake.
	["RedBlockByTheCarpet","block",Vector3(-5.12,1.40,-23.6),.20,.31,.18,0],
	["LastLampAtHome","pendant",Vector3(-5.89,3.50,-25),.84,.20,.10,0],
	["UpperLanding","room_bed",Vector3(-11.5,4.85,-31),2.68,1.02,-.13,1],
	["BlueArchBeyondHome","arch",Vector3(5.37,1.91,-26.8),.24,-.32,-.20,0],
	["SmallPictureBook","book",Vector3(6.23,.95,-34),.32,-.48,.25,0],
	["BedroomOnHorizon","bed",Vector3(11.3,5.57,-37.7),1.42,-.66,.10,1],
	["BeyondTheSwing","chair",Vector3(6.32,3.35,-40.6),1.37,.76,-.22,0],
	["WinterEstateHighWindows","khrushchyovka",Vector3(23,10.8,-50),13.45,-.24,.08,2],
	# The swings sit on the left. The eye-level echoes are beyond their feet.
	["ChildhoodMitten","mitten",Vector3(5.35,1.31,-52.2),.21,.30,-.27,0],
	["ChildhoodBlocks","roof",Vector3(-5.48,1.60,-57.8),.30,.34,.32,0],
	["ChildhoodStool","stool",Vector3(6.76,2.20,-61.9),.51,-.61,.14,0],
	["BlueBlockAtTheVerge","arch",Vector3(-6.33,2.82,-65),.30,.49,-.21,0],
	["WalkToShelter","tall_panel",Vector3(18.1,9.3,-66),8.9,-.48,.04,2],
	["OutsideBedroom","room",Vector3(11.3,4.18,-64),2.58,-.70,.10,1],
	["CommuterOverpassWest","deck_truss",Vector3(-20.8,9.6,-68),4.60,-.82,.10,2],
	# The tea is already inside the scene; lid and mugs below are echoes, not pickups.
	["EmptyPlaceAtTable","chair",Vector3(8.6,3.31,-88),1.34,-.74,.14,0],
	["PorcelainAtTheStop","mug",Vector3(5.16,1.55,-91.3),.19,.70,.08,0],
	["ThermosCapNearTheSnow","lid",Vector3(-5.32,1.20,-91.8),.14,-.29,.17,0],
	["SkylightThroughAWindow","wall",Vector3(10.95,5.31,-94),3.33,-.72,.14,1],
	["FirstThermos","flask",Vector3(-6.19,2.87,-99),.51,.44,-.24,0],
	["SecondMitten","mitten",Vector3(5.60,2.57,-101),.23,-.67,.20,0],
	["WarmWindows","room_empty",Vector3(-12.1,6.0,-103),2.67,1.03,.10,1],
	["UnderASnowCover","covered_car",Vector3(19.7,4.4,-101),1.43,-.65,-.07,2],
	["StreetCrossingAboveTheStop","overpass",Vector3(-28.7,10.5,-103),8.15,.55,-.07,2],
	# Clear the camera, family and star at the New Year read. Only the following gap owns their echoes.
	["LostTreeDecoration","ornament",Vector3(-5.04,1.46,-119.7),.24,.24,.31,0],
	["ThePhotographAfterMidnight","frame",Vector3(5.72,1.85,-121.2),.43,-.67,.15,0],
	["LastFurniture","sofa",Vector3(10.83,3.51,-126),1.29,.62,-.12,1],
	["TelevisionRecedes","crt",Vector3(-12.13,5.2,-129),1.05,-.67,.07,1],
	["ClockStoppedAfterMidnight","clock",Vector3(-6.07,2.62,-127.5),.46,.41,-.18,0],
	["LastToyBeforeThePhone","ornament",Vector3(6.48,.87,-132),.20,-.27,-.23,0],
	["EasternBalconies","tall_panel",Vector3(24.5,12.65,-134),13.1,-.59,.06,2],
	# The phone's real stand is alone. The kitchen begins past it.
	["ForgottenSeatBesideTheCall","chair",Vector3(-8.21,2.29,-160.5),1.22,.52,-.19,0],
	["SmallEnamelPot","pot",Vector3(5.51,1.48,-157.6),.28,.1,.22,0],
	["ColdSpoonAfterThePhone","ladle",Vector3(-5.30,1.34,-163.9),.46,.15,.39,0],
	["LightLeftOn","room_empty",Vector3(11.74,4.15,-161),2.73,-.76,.08,1],
	["UnwashedPlate","plate",Vector3(6.62,2.76,-166),.29,-.47,-.32,0],
	["ForgottenKitchenJug","jug",Vector3(-5.98,.98,-167.8),.24,.49,.11,0],
	["ConcreteSpanBeforeTheStones","girder",Vector3(-27.4,9.0,-157),2.51,.93,.05,2],
	["ShoulderOfTheTower","pier",Vector3(17.44,7.3,-168.0),7.75,-.17,.12,2],
	# Funeral: broad spacing, no small item over the cross or mourners.
	["ApartmentsPastTheStones","khrushchyovka",Vector3(24.9,13.0,-189),12.37,-.58,.16,2],
	["MournersFarWindow","wall",Vector3(-14.9,7.9,-191),3.70,.38,.14,1],
	["HospitalHorizon","bed",Vector3(11.22,4.60,-194),1.48,.33,.09,1],
	["BenchFromTheWaitingRoom","bench",Vector3(5.81,1.44,-191.8),.78,-.07,.08,0],
	["MournersColdCup","mug",Vector3(-5.69,1.16,-193.4),.21,.14,-.20,0],
	["MissingSuburbanRoad","truss",Vector3(-26.0,8.41,-202),4.82,-.81,.10,2],
	["FirstShotApproach","door",Vector3(7.4,3.45,-195.4),2.21,-.44,-.16,0],
	["CupBehindTheGarage","mug",Vector3(5.48,2.18,-211.4),.24,.23,.21,0],
	["ForgottenCup","mug",Vector3(-5.63,1.45,-217.83),.31,.65,.20,0],
	["DistantHome","panel",Vector3(19.3,10.2,-219),8.65,2.91,-.09,2],
	["SnowboundUtilityCar","utility",Vector3(-18.7,4.75,-218),1.70,.87,.12,2],
	["LastSpoonBeforeDinner","ladle",Vector3(6.26,1.08,-221),.43,-.71,.33,0],
	["EmptyPlaceBesideTheCut","plate",Vector3(-6.54,2.58,-224),.32,-.06,-.34,0],
	["KitchenNeverReturnedTo","room_bed",Vector3(-11.7,5.61,-216),2.74,1.04,-.14,1],
	["EmptyChair","chair",Vector3(-6.44,2.41,-241.2),1.18,.47,-.20,0],
	["CupOnTheOtherSide","mug",Vector3(5.52,1.48,-239.9),.25,.59,.22,0],
	["FallOfTheHallClock","clock",Vector3(-5.43,1.29,-245.6),.39,.50,-.27,0],
	["DiningBulb","pendant",Vector3(7.69,3.7,-246),.59,-.42,.14,0],
	["EmptyKitchenWall","room_empty",Vector3(12.1,5.89,-250),2.81,-.75,.16,1],
	["ConcreteBarAboveTheHall","girder",Vector3(24.4,9.1,-248.7),2.32,-.85,-.11,2],
	["ClosedPassengerWindow","covered_car",Vector3(-20.8,6.45,-248),1.43,.34,.14,2],
	["RelicPotByTheSnow","pot",Vector3(-5.42,1.12,-260.1),.31,-.34,.23,0],
	["LastThreshold","door",Vector3(7.93,3.66,-263.8),2.10,.58,-.15,0],
	["StoolBeyondTheHall","stool",Vector3(5.76,1.66,-264.5),.55,.74,.24,0],
	["DarkCupAtTheLastLight","mug",Vector3(-6.36,2.62,-266.65),.20,-.14,.27,0],
	# No drifting garage bays that could be mistaken for the authored seven pairs.
	["RowBeyondRow","pier",Vector3(-20.0,8.9,-279.4),6.27,-.46,.07,2],
	["SteelHorizon","truss",Vector3(24.7,9.3,-301.7),4.80,.96,-.06,2],
	["WindshieldOverTheRows","utility",Vector3(17.6,4.50,-287.3),1.70,-.28,.15,2],
	["RemnantAboveTheRows","wall",Vector3(-14.3,7.25,-309.3),4.36,.76,.09,1],
	["OldConcreteNearTheBottle","deck_truss",Vector3(-24.7,9.7,-319.7),4.84,.95,-.07,2],
	["LastBlockOfFlats","tall_panel",Vector3(-23.7,12.2,-338),10.57,.33,-.11,2],
	["LastDiversionOfTheRoad","pier",Vector3(21.4,8.3,-334),7.62,-.37,.07,2],
	["FadingPillowSide","mitten",Vector3(7.74,2.38,-329.5),.23,-.42,.20,0],
	["SmallLastCup","mug",Vector3(-6.48,1.84,-333.8),.27,.31,.29,0],
]

func flotsam(p:Node3D)->void:
	for i in DRIFT_SCORE.size():
		var v:Array=DRIFT_SCORE[i]
		var kind:String=v[1]
		var island:=group(p,v[0],v[2],v[4])
		var relic:Node3D
		match kind:
			"wall": relic=_floating_cut(island,float(v[3]))
			"room", "room_bed", "room_empty": relic=_inhabited_slice(island,float(v[3]),kind)
			"pier": relic=_street_support(island,float(v[3]))
			"lid": relic=_loose_lid(island,float(v[3]))
			"frame": relic=_family_frame(island,float(v[3]))
			"ornament": relic=_fir_ornament(island,float(v[3]))
			_: relic=model(island,"RememberedObject",DRIFT_MODELS[kind],Vector3.ZERO,v[3] * (2.0 if kind in ["panel", "tall_panel", "khrushchyovka"] and v[0] != "EntrySky" else 1.0))
		if kind in ["plate","ladle"]:
			# These sources lie flat, so the authored value is their longest
			# edge, not their tiny elevation above a kitchen countertop.
			var flat:AABB=bounds.get(DRIFT_MODELS[kind],AABB())
			var broadest:=maxf(flat.size.x,maxf(flat.size.y,flat.size.z))
			if flat.size.y>.0001 and broadest>.0001:
				relic.scale*=flat.size.y/broadest
			relic.rotation.x=.50 if kind=="plate" else -.42
		relic.rotation.z=v[5]
		var local_frame:=island.global_transform.affine_inverse()
		var rest_hull:=AABB()
		var measured:=false
		for mi in relic.find_children("*","MeshInstance3D",true,false):
			if not mi.mesh: continue
			var item:AABB=(local_frame*mi.global_transform)*mi.get_aabb()
			rest_hull=rest_hull.merge(item) if measured else item
			measured=true
		# Rotate around the visible object, not a GLB origin on its foot or in the next flat.
		if measured:
			relic.position-=rest_hull.get_center()
			rest_hull.position=-rest_hull.size*.5
		island.set_meta(&"drift_bounds",rest_hull)
		island.set_meta(&"drift_kind",kind)
		island.set_meta(&"drift_tier",int(v[6]))
		island.set_meta(&"sway_period",25.+fmod(float(i)*4.73,20.))
		island.set_meta(&"sway_phase",fmod(float(i)*2.18,TAU))
		island.set_meta(&"sway_span",[.095,.165,.195][v[6]])
		island.set_meta(&"drift_mass",float(DRIFT_MASS.get(kind,.60)))
		for light in relic.find_children("*","Light3D",true,false): light.free()
		for foreign in relic.find_children("*","CollisionObject3D",true,false): foreign.free()
		horizon_coat(island)

func _ink_texture(path:String,tint:String)->StandardMaterial3D:
	var key:Array=[path,tint]
	if not materials.has(key):
		var m:=StandardMaterial3D.new()
		m.albedo_color=Color(tint)
		m.albedo_texture=load(path)
		materials[key]=m
	return materials[key]

func _inhabited_slice(host:Node3D,height:float,kind:String)->Node3D:
	var cut:=group(host,"InhabitedSlice")
	cut.scale=Vector3.ONE*(height/2.75)
	var concrete:=surface("79818a")
	var planks:=_ink_texture(TOYS+"parquet_worn.png","a49a88")
	var bedroom:=kind=="room_bed"
	var wall_file:="wall_bedroom_window.glb" if bedroom else "wall_lounge_window.glb"
	# Only a rear skin and a clipped side return. The door reveals empty sky;
	# furniture stays visible at a glance, never boxed behind a full facade.
	box(cut,"ExposedSlabSection",Vector3(0,.08,-.1),Vector3(3.42,.16,2.37),concrete)
	box(cut,"WornRoomFloor",Vector3(-.10,.174,.05),Vector3(3.17,.036,2.07),planks)
	box(cut,"FracturedScreedReturn",Vector3(.92,.013,.95),Vector3(1.14,.07,.42),concrete).rotation.y=-.10
	var rear:=model(cut,"PaperedWallAndWindow",OLD+wall_file,Vector3(-.41,.18,-1.12),2.43)
	rear.scale.x=.94
	var doorway:=model(cut,"DoorwayToNothing",OLD+"wall_partition_door.glb",Vector3(-1.61,.18,-.18),2.43,PI*.5)
	doorway.scale.x=.74
	match kind:
		"room_bed":
			model(cut,"BedEnd",OLD+"bed_double_blue.glb",Vector3(.55,.20,-.26),.88,-.14)
			model(cut,"Nightstand",OLD+"bedside_cabinet.glb",Vector3(-.86,.20,.26),.56,.09)
		"room_empty":
			model(cut,"EmptyTableCorner",OLD+"side_table_round.glb",Vector3(.66,.20,-.14),.64,.14)
			model(cut,"ChairLeftOut",DRESS+"kitchen_chair.glb",Vector3(-.49,.20,.39),.98,-.22)
		_:
			model(cut,"CroppedSofa",OLD+"armchair_wingback.glb",Vector3(.32,.20,-.36),1.30,-.19)
			model(cut,"RedundantFootstool",OLD+"footstool.glb",Vector3(-.69,.20,.31),.42,.14)
	return cut

func _street_support(host:Node3D,height:float)->Node3D:
	var root:=group(host,"BrokenBridgePier")
	var cement:=_ink_texture("res://assets/textures/pbr_refboard/snow_powder_color_roughness.png","6d7075")
	var aggregate:=surface("62666b")
	box(root,"TaperedPillar",Vector3(0,height*.44,0),Vector3(1.48,height*.88,1.52),cement)
	box(root,"HammerheadSeat",Vector3(-.18,height*.92,.03),Vector3(5.05,.92,2.00),cement).rotation.z=-.028
	box(root,"EndOfTheSpan",Vector3(-1.20,height*.991,.10),Vector3(3.20,.29,1.19),aggregate).rotation.y=.045
	box(root,"DarkExpansionJoint",Vector3(-.80,height*1.01,-.48),Vector3(1.60,.085,.26),surface("363c41",.5))
	return root

func _loose_lid(host:Node3D,height:float)->Node3D:
	var root:=group(host,"SpunThermosLid")
	var shell:=CylinderMesh.new()
	shell.height=height*.75;shell.top_radius=height*.56;shell.bottom_radius=height*.48;shell.radial_segments=20
	mesh_node(root,"DentedSteelCup",shell,Vector3.ZERO,surface("899193",.63))
	var rim:=TorusMesh.new()
	rim.inner_radius=height*.47;rim.outer_radius=height*.57;rim.rings=20;rim.ring_segments=6
	mesh_node(root,"RolledRim",rim,Vector3.UP*height*.39,surface("b7b6ac",.58))
	return root

func _family_frame(host:Node3D,height:float)->Node3D:
	var root:=group(host,"PictureInWood")
	var wood:=surface("6b5446")
	box(root,"BackAndBevel",Vector3.ZERO,Vector3(height*1.38,height,.045),wood)
	var picture:=_ink_texture("res://assets/dream3/family_photo.jpg","b4b0a6")
	var card:=QuadMesh.new();card.size=Vector2(height*1.19,height*.80)
	mesh_node(root,"FamilyPrintEcho",card,Vector3(0,0,.024),picture)
	return root

func _fir_ornament(host:Node3D,height:float)->Node3D:
	var root:=group(host,"TinOrnament")
	var body:=orb(root,"PaintedTin",Vector3.ZERO,height*.43,surface("946658",.26))
	body.scale.y=1.12
	box(root,"CrimpCap",Vector3(0,height*.48,0),Vector3(height*.24,height*.13,height*.22),surface("a99f82",.6))
	return root

func _floating_cut(host:Node3D,size:float)->Node3D:
	var fragment:=group(host,"PrecastWindowCut")
	fragment.scale=Vector3.ONE*size/2.8
	var cement:=surface("69747c",.07)
	var skin:=surface("475663",.13)
	var chip:=surface("88919b",.05)
	# A thick closed cross-section; the opening remains an opening from
	# behind and below as well as from the street-facing front.
	box(fragment,"LeftPier",Vector3(-.95,.18,0.),Vector3(.54,2.02,.32),cement)
	box(fragment,"RightPier",Vector3(.92,.03,0.),Vector3(.43,1.75,.32),cement).rotation.z=-.06
	box(fragment,"Head",Vector3(-.06,.98,0.),Vector3(2.12,.30,.32),cement).rotation.z=.035
	box(fragment,"Sill",Vector3(-.07,-.65,.018),Vector3(2.13,.37,.41),cement).rotation.z=-.053
	box(fragment,"InteriorFloorSliver",Vector3(-.15,-.87,-.35),Vector3(2.13,.19,.81),skin).rotation.y=-.11
	for u in [-.68,.63]:box(fragment,"Frame",Vector3(u,.12,.036),Vector3(.052,1.34,.105),chip)
	for y in [-.46,.63]:box(fragment,"Frame",Vector3(-.04,y,.038),Vector3(1.44,.062,.105),chip)
	box(fragment,"Sash",Vector3(.03,.09,.036),Vector3(.056,1.08,.098),chip)
	for i in 6:
		var bite:=box(fragment,"PlasterBreak",Vector3(-1.17+.40*i,-.83+.09*sin(i*2.4),-.11),Vector3(.27,.17+.09*sin(i),.24),cement)
		bite.rotation=Vector3(.14*sin(i),.18*i,.12*sin(i*3.1))
	return fragment

## The keys are live base material instance IDs, not stable asset IDs.
## Keep reuse within this builder's scene; a static cache kept batches of
## generated materials alive across every re-entry into Snow Road.
var _air_ink: Dictionary[int, ShaderMaterial] = {}
var _submerged_ink: Dictionary[int, ShaderMaterial] = {}

func horizon_coat(object:Node3D,submerged:=false)->void:
	var ink_materials := _submerged_ink if submerged else _air_ink
	# Dream 0's swing is a batch, not a MeshInstance3D: otherwise its seat and
	# green poles would retain their original metallic/spotlit shader in the water.
	for batches in object.find_children("*","MultiMeshInstance3D",true,false):
		if not batches.multimesh:continue
		var batchmat:=ShaderMaterial.new()
		batchmat.shader=preload("res://scenes/dreams/snow_road/drift_ink.gdshader")
		batchmat.set_shader_parameter("inner_water",1. if submerged else 0.)
		batchmat.set_shader_parameter("batch_colours",1. if batches.multimesh.use_colors else 0.)
		batchmat.set_shader_parameter("original",Color("71868a"))
		batches.material_override=batchmat
		batches.layers=1<<10
		batches.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batches.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	var shapes:=object.find_children("*","MeshInstance3D",true,false)
	if object is MeshInstance3D:shapes.push_front(object)
	for mi in shapes:
		if not mi.mesh:continue
		mi.layers=1<<10
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		for si in mi.mesh.get_surface_count():
			var base:Material=mi.get_active_material(si)
			var key:=base.get_instance_id() if base else 0
			if not ink_materials.has(key):
				var mat:=ShaderMaterial.new()
				mat.shader=preload("res://scenes/dreams/snow_road/drift_ink.gdshader")
				mat.set_shader_parameter("inner_water",1. if submerged else 0.)
				if base is StandardMaterial3D:
					mat.set_shader_parameter("original",base.albedo_color)
					mat.set_shader_parameter("uv_factor",base.uv1_scale)
					mat.set_shader_parameter("uv_bias",Vector2(base.uv1_offset.x,base.uv1_offset.y))
					if base.albedo_texture:mat.set_shader_parameter("faded_map",base.albedo_texture)
				ink_materials[key]=mat
			mi.set_surface_override_material(si,ink_materials[key])
		mi.material_override=null # per-surface pigment owns this instance only
