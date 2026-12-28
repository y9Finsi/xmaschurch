extends SceneTree
# Target the exact production builder used by the Day 2 trail event. No
# unrelated scene is loaded and no test fixture can change live game saves.
const Probe := preload("res://tools/tape_mcp_probe.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var holder := Node3D.new()
	holder.name = "Day2BranchFixture"
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	var mcp := Probe.new()
	if not await mcp.open(camera):
		printerr("FAIL auth")
		quit(1)
		return
	var actual = load("res://scenes/events/day_02/day2_cemetery_story.gd").new()
	var tint := ShaderMaterial.new()
	tint.shader = preload("res://scenes/events/day_02/day2_tree_spirit.gdshader")
	var vp: SubViewport = actual._build_perched_rig(holder,tint)
	var puppet := vp.get_node("PerchedRig") as SpriteRig
	var head := puppet._bones["head"] as Node2D
	var before := head.rotation
	for i in range(25):
		await process_frame
	var tests := [
		vp.size == Vector2i(461,1024),
		puppet.rig_def != null,
		puppet.get_layer_keys().size() >= 9,
		not is_equal_approx(before,head.rotation),
		tint.get_shader_parameter("portrait") == vp.get_texture(),
		is_equal_approx(float(tint.get_shader_parameter("sheet_relief")),1.44) and is_equal_approx((tint.get_shader_parameter("live_style") as Vector4).x,1.44) and is_equal_approx((tint.get_shader_parameter("live_style") as Vector4).z,1.44),
		not (await mcp.read_node(puppet)).is_empty(),
		vp.transparent_bg and not puppet.ground_shadow,
	]
	var failed := tests.count(false)
	print("PERCHED_SPIRIT_RESULT ",JSON.stringify({"checks":tests.size(),"passed":tests.size()-failed,"failed":failed,"rig_keys":puppet.get_layer_keys()}))
	actual.free()
	holder.queue_free()
	await process_frame
	quit(1 if failed>0 else 0)
