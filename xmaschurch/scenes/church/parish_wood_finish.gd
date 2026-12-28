@tool
extends RefCounted
## Explicit materials on known wood-only source surfaces; never classify a
## mixed icon/cloth/metal mesh from colour. This leaves props and physics intact.
const STOCK := preload("res://assets/materials/temple_structure/parish_stock.gdshader")
const OAK := preload("res://assets/textures/parish_detail_2026/parish_oak_color_rough.png")
const OAK_N := preload("res://assets/textures/parish_detail_2026/parish_oak_normal.png")
const END := preload("res://assets/textures/refboard_rebuild/timber_end_color.png")
const END_N := preload("res://assets/textures/refboard_rebuild/timber_end_normal_gl.png")
const END_R := preload("res://assets/textures/refboard_rebuild/timber_end_roughness.png")

static func apply_stock(root:Node3D, roles:Array[String], axis:=0, cross :=false)->void:
	if not is_instance_valid(root):return
	var views:=root.find_children("*","MeshInstance3D",true,false)
	if root is MeshInstance3D:views.push_front(root)
	for view:MeshInstance3D in views:
		if not view.mesh:continue
		for i in view.mesh.get_surface_count():
			var original:=view.get_active_material(i) as BaseMaterial3D
			if not original or not original.albedo_texture or str(original.resource_name) not in roles:continue
			var extent:=view.mesh.get_aabb().size
			var longitudinal:=axis if axis>0 else (1 if extent.x>=maxf(extent.y,extent.z) else (2 if extent.y>=extent.z else 3))
			var m:=ShaderMaterial.new();m.shader=STOCK
			m.resource_name="Parish stock / "+str(original.resource_name)
			m.set_shader_parameter("finish_map",OAK);m.set_shader_parameter("relief_map",OAK_N)
			m.set_shader_parameter("end_map",END);m.set_shader_parameter("end_relief",END_N);m.set_shader_parameter("end_rough",END_R)
			m.set_shader_parameter("original_atlas",original.albedo_texture)
			m.set_shader_parameter("grain_axis",longitudinal)
			m.set_shader_parameter("cross_stock",cross)
			m.set_shader_parameter("arm_border",extent.x*.17)
			m.set_shader_parameter("repeat_rate",Vector2(.86,2.7) if cross else Vector2(1.0,2.1))
			m.set_shader_parameter("stock_tint",Vector3(.80,.82,.86) if str(original.resource_name)=="MS_veneer_dark_ps1" else (Vector3(.96,.91,.84) if cross else Vector3.ONE))
			m.set_shader_parameter("roughness_floor",.78 if cross else .64)
			view.set_surface_override_material(i,m)
