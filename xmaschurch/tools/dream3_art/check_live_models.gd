extends RefCounted
## Audit actual placed scene geometry, not just the source directory.
static func check(world:Node)->Dictionary:
	var out:={"holders":0,"meshes":0,"unique_meshes":0,"uv_surfaces":0,"actors":0,"layer_uploads":0,"issues":[]}
	var seen:={}
	var cast_materials:={}
	var cast_profiles:={}
	out["cast_poses"]={}
	out["rig_records"]=[]
	out["fir_variants"]=[]
	for node in world.find_children("*","Node3D",true,false):
		if node.has_meta(&"dream3_source"):
			out.holders+=1
			var geometry:=node.find_children("*","MeshInstance3D",true,false)
			if geometry.is_empty():out.issues.append("empty model "+str(node.get_path()))
			if str(node.get_meta(&"dream3_source")).ends_with("/Douglas_Fir_A.glb"):
				var variants:=node.find_children("A_LOD*","Node3D",true,false)
				out.fir_variants.append(variants.size())
				if variants.size()!=1 or variants[0].name!=&"A_LOD0":out.issues.append("extra tree variants: "+str(node.get_path()))
			for c in node.find_children("*","CollisionObject3D",true,false):
				if c.name!=&"OriginalDoorCollision" and (c.collision_layer!=0 or c.collision_mask!=0):out.issues.append("imported collider "+str(c.get_path()))
		if node.get_script()!=null and node.get_script().resource_path.ends_with("/tableau_actor.gd"):
			out.actors+=1
			if not node.current or node.current.layers.size()!=4 or node.current.canvas_size.y<160:
				out.issues.append("bad figure "+str(node.get_path()))
				continue
			if not node.motion_profile or node.motion_profile==node.current.motion_profile or cast_profiles.has(node.motion_profile):
				out.issues.append("shared or absent mutable painting profile "+str(node.get_path()))
			if cast_materials.has(node._mat):out.issues.append("actors share mutable material "+str(node.get_path()))
			cast_profiles[node.motion_profile]=true
			cast_materials[node._mat]=true
			var kk:=str(node._key)
			out.cast_poses[kk]=int(out.cast_poses.get(kk,0))+1
			out.rig_records.append({"path":str(node.get_path()),"pose":kk,"rig":str(node.current.resource_path),"normal":str(node.current.composite_normal),"shader":str(node._mat.shader.resource_path),"profile":str(node.motion_profile.resource_name) if node.motion_profile else "","child_neutral":kk in node.FINISH.CHILD,"relief":node._mat.get_shader_parameter("relief"),"active":node.is_processing()})
			var record:Dictionary=out.rig_records.back()
			var branch:Node=node
			while branch.get_parent() and branch.get_parent().name!=&"StoryStage":branch=branch.get_parent()
			var lights:Array[String]=[]
			for source in branch.find_children("*","Light3D",true,false):
				lights.append(str(branch.get_path_to(source)))
			record["scene"]=str(branch.name);record["local_lights"]=lights
			record["surface_master"]="res://scenes/dreams/snow_road/liza_ink_master.tres"
			record["texture_layers"]=[node.current.reference_texture,node.current.composite_normal,node.current.reference_texture.get_base_dir()+"/paper_field.png"]
			for layer in node.current.layers:record.texture_layers.append(layer.texture_path)
			record["source_selection"]="registered_silhouette" if node._author_rig else "existing_shadow_cast_drawing"
			record["animation"]="8 Hz crowd" if node._crowd else ("fixed support" if not node.inspection_motion else "independent paper hinges")
			for property in ["legs_art","trunk_art","head_art","arm_art","paper_normal","paper_field","rest_drawing"]:
				var tex=node._mat.get_shader_parameter(property)
				if tex==null or tex.get_width()<40:out.issues.append("missing rig layer "+str(node.get_path())+":"+property)
				else:out.layer_uploads+=1
		if not node is MeshInstance3D:continue
		out.meshes+=1
		if not node.mesh:out.issues.append("empty mesh "+str(node.get_path()));continue
		if not node.get_aabb().is_finite() or not node.global_transform.is_finite():out.issues.append("invalid bounds "+str(node.get_path()))
		if not node.mesh is ArrayMesh or seen.has(node.mesh.get_rid()):continue
		seen[node.mesh.get_rid()]=true
		out.unique_meshes+=1
		for surface in node.mesh.get_surface_count():
			var mat:Material=node.get_active_material(surface)
			if mat is StandardMaterial3D and mat.albedo_texture:
				out.uv_surfaces+=1
				if (node.mesh.surface_get_format(surface)&Mesh.ARRAY_FORMAT_TEX_UV)==0:out.issues.append("textured without UV "+str(node.get_path()))
	var garage_row=world.get_node_or_null("StoryStage/RepeatedGarages")
	if garage_row:
		var originals:=0
		var minimum:=INF
		for bay in garage_row.get_children():
			if bay.has_meta(&"garage_sweep_clearance"):
				minimum=minf(minimum,float(bay.get_meta(&"garage_sweep_clearance")))
			for hinge in bay.find_children("*Hinge","Node3D",true,false):
				if not hinge.has_meta(&"original_garage_leaf"):continue
				var leaf:=world.get_node_or_null(hinge.get_meta(&"original_garage_leaf")) as MeshInstance3D
				var collider:=hinge.get_node_or_null("OriginalDoorCollision") as AnimatableBody3D
				if not leaf or not collider or collider.collision_layer!=1:
					out.issues.append("not an original colliding garage leaf "+str(hinge.get_path()))
				originals+=1
		out["original_garage_leaves"]=originals
		out["minimum_garage_clearance_m"]=minimum
		if originals!=28 or minimum<1.43:out.issues.append("garage leaf/clearance audit failed")
	var cloud=world.get_node_or_null("StoryStage/SnowRoad/FloatingMemories")
	if cloud:
		out["drift_groups"]=cloud.get_child_count()
		out["drift_lights"]=cloud.find_children("*","Light3D",true,false).size()
		if out.drift_lights!=0:out.issues.append("a lamp is attached to a floating prop")
		var areas:Array=[]
		var ids:Array=[]
		for cluster in cloud.get_children():
			var bounds:=AABB();var first:=true
			for m in cluster.find_children("*","MeshInstance3D",true,false):
				if not m.mesh:continue
				var ab:AABB=m.global_transform*m.get_aabb()
				bounds=ab if first else bounds.merge(ab);first=false
				if m.layers!=(1<<10):out.issues.append("floating object not isolated from light: "+str(m.get_path()))
				for idx in m.mesh.get_surface_count():
					var mat=m.get_active_material(idx)
					if not mat is ShaderMaterial or not mat.shader.resource_path.ends_with("/drift_ink.gdshader"):out.issues.append("floating material not fogged: "+str(m.get_path()))
			bounds=bounds.grow(.27) # full drift amplitude plus tolerance
			if bounds.intersects(AABB(Vector3(-2.15,-.2,-380.),Vector3(4.3,3.1,394.))):out.issues.append("floating model in walking/head space: "+str(cluster.name))
			for idx in areas.size():
				if areas[idx].intersects(bounds):out.issues.append("overlap: "+str(cluster.name)+"/"+str(ids[idx]))
			areas.append(bounds);ids.append(cluster.name)
	var orbit=world.get_node_or_null("StoryStage/SixteenStoreys/TiltedBottle/MemoriesInTheCurrent")
	if orbit:
		out["submerged_surfaces"]=0
		for m in orbit.find_children("*","GeometryInstance3D",true,false):
			var materials:Array=[]
			if m is MultiMeshInstance3D:materials.append(m.material_override)
			elif m is MeshInstance3D and m.mesh:
				for j in m.mesh.get_surface_count():materials.append(m.get_active_material(j))
			for mat in materials:
				out.submerged_surfaces+=1
				if not mat is ShaderMaterial or not mat.shader.resource_path.ends_with("/drift_ink.gdshader") or float(mat.get_shader_parameter("inner_water"))<.99 or m.layers!=(1<<10):
					out.issues.append("submerged material is still directly lit: "+str(m.get_path()))
	return out
