extends Node
## Opt-in, renderer-side overrides. Keep authored Resource and Light3D
## values intact: story tweens still read their own unscaled inputs.
const FOG_GLOBAL := &"xmas_fog_multiplier"
const CHARACTER_GLOBAL := &"xmas_character_lite"
var _shadows := true
var _fog := 1.0
var _character_lite := false
var _watching := false

var _lights: Dictionary[int, Light3D] = {}
var _shadow_flags: Dictionary[int, bool] = {}
var _fog_nodes: Dictionary[int, Node] = {}
var _applied_air: Dictionary[int, Environment] = {}
var _air_signature: Dictionary[int, Array] = {}
var _applied_banks: Dictionary[int, FogMaterial] = {}
var _bank_densities: Dictionary[int, float] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	set_process(false)


func configure(shadows: bool, fog_multiplier: float, simplified_characters: bool) -> void:
	var old_shadows := _shadows
	var old_fog := _fog
	_shadows = shadows
	_fog = clampf(fog_multiplier, 1.0, 2.0)
	if old_fog != _fog:
		RenderingServer.global_shader_parameter_set(FOG_GLOBAL, _fog)
		_air_signature.clear()
		_bank_densities.clear()
	if _character_lite != simplified_characters:
		_character_lite = simplified_characters
		RenderingServer.global_shader_parameter_set(CHARACTER_GLOBAL, _character_lite)
	if _shadows and not old_shadows:
		_restore_shadows()
	if _fog == 1.0 and old_fog != 1.0:
		_restore_air()
	var should_watch := not _shadows or _fog != 1.0
	if should_watch and not _watching:
		_watching = true
		get_tree().node_added.connect(_watch_node)
		get_tree().node_removed.connect(_forget_node)
		_scan(get_tree().root)
	elif not should_watch and _watching:
		_disconnect_watchers()
	elif should_watch:
		# A second override was enabled while the first was already active.
		if old_shadows and not _shadows or old_fog == 1.0 and _fog != 1.0:
			_scan(get_tree().root)
	set_process(should_watch)
	if should_watch:
		_process(0.0)


func _scan(node: Node) -> void:
	_watch_node(node)
	for child in node.get_children():
		_scan(child)


func _watch_node(node: Node) -> void:
	if not _shadows and node is Light3D:
		_lights[node.get_instance_id()] = node
	if _fog != 1.0 and (node is WorldEnvironment or node is Camera3D or node is FogVolume):
		_fog_nodes[node.get_instance_id()] = node


func _forget_node(node: Node) -> void:
	var id := node.get_instance_id()
	if _shadow_flags.get(id, false) and node is Light3D:
		_write_shadow(node, node.shadow_enabled)
	_shadow_flags.erase(id)
	_lights.erase(id)
	_fog_nodes.erase(id)


func _disconnect_watchers() -> void:
	if not _watching:
		return
	_watching = false
	get_tree().node_added.disconnect(_watch_node)
	get_tree().node_removed.disconnect(_forget_node)


func _process(_delta: float) -> void:
	if not _shadows:
		for id in _lights:
			var lamp := _lights[id]
			var authored := lamp.shadow_enabled
			if authored == _shadow_flags.get(id, false):
				continue
			_shadow_flags[id] = authored
			if authored:
				_write_shadow(lamp, false)
	if _fog != 1.0:
		_sync_air()


func _write_shadow(lamp: Light3D, enabled: bool) -> void:
	# Light3D.get_base() is the light RID, not its instance RID.
	RenderingServer.light_set_shadow(lamp.get_base(), enabled)


func _restore_shadows() -> void:
	for id in _lights:
		var lamp := _lights[id]
		if is_instance_valid(lamp) and _shadow_flags.get(id, false):
			_write_shadow(lamp, lamp.shadow_enabled)
	_lights.clear()
	_shadow_flags.clear()


func _collect_air(environment: Environment, output: Dictionary[int, Environment]) -> void:
	if environment != null and (environment.fog_enabled or environment.volumetric_fog_enabled):
		output[environment.get_instance_id()] = environment


func _sync_air() -> void:
	var air: Dictionary[int, Environment] = {}
	var banks: Dictionary[int, FogMaterial] = {}
	var world := get_viewport().find_world_3d()
	if world != null:
		_collect_air(world.environment, air)
		_collect_air(world.fallback_environment, air)
	for node in _fog_nodes.values():
		if node is WorldEnvironment or node is Camera3D:
			_collect_air(node.environment, air)
		elif node is FogVolume and node.material is FogMaterial:
			var material := node.material as FogMaterial
			banks[material.get_instance_id()] = material
	for id in _applied_air:
		if not air.has(id):
			_write_air(_applied_air[id], 1.0)
			_air_signature.erase(id)
	for id in _applied_banks:
		if not banks.has(id):
			_write_bank(_applied_banks[id], _applied_banks[id].density)
			_bank_densities.erase(id)
	for id in air:
		var env := air[id]
		var signature := [env.fog_enabled, env.fog_light_color, env.fog_light_energy,
			env.fog_sun_scatter, env.fog_density, env.fog_height, env.fog_height_density,
			env.fog_aerial_perspective, env.fog_sky_affect, env.fog_mode,
			env.volumetric_fog_enabled, env.volumetric_fog_density, env.volumetric_fog_albedo,
			env.volumetric_fog_emission, env.volumetric_fog_emission_energy, env.volumetric_fog_anisotropy,
			env.volumetric_fog_length, env.volumetric_fog_detail_spread, env.volumetric_fog_gi_inject,
			env.volumetric_fog_temporal_reprojection_enabled, env.volumetric_fog_temporal_reprojection_amount,
			env.volumetric_fog_ambient_inject, env.volumetric_fog_sky_affect]
		if signature != _air_signature.get(id, []):
			_write_air(env, _fog)
			_air_signature[id] = signature
	for id in banks:
		var material := banks[id]
		if not _bank_densities.has(id) or _bank_densities[id] != material.density:
			_write_bank(material, material.density * _fog)
			_bank_densities[id] = material.density
	_applied_air = air
	_applied_banks = banks


func _write_air(env: Environment, scale_factor: float) -> void:
	# The calls mirror Environment's stock setters with only density changed.
	RenderingServer.environment_set_fog(env.get_rid(), env.fog_enabled,
		env.fog_light_color, env.fog_light_energy, env.fog_sun_scatter, env.fog_density * scale_factor,
		env.fog_height, env.fog_height_density, env.fog_aerial_perspective, env.fog_sky_affect, env.fog_mode as RenderingServer.EnvironmentFogMode)
	RenderingServer.environment_set_volumetric_fog(env.get_rid(), env.volumetric_fog_enabled,
		env.volumetric_fog_density * scale_factor, env.volumetric_fog_albedo, env.volumetric_fog_emission,
		env.volumetric_fog_emission_energy, env.volumetric_fog_anisotropy, env.volumetric_fog_length,
		env.volumetric_fog_detail_spread, env.volumetric_fog_gi_inject,
		env.volumetric_fog_temporal_reprojection_enabled, env.volumetric_fog_temporal_reprojection_amount,
		env.volumetric_fog_ambient_inject, env.volumetric_fog_sky_affect)


func _write_bank(material: FogMaterial, density: float) -> void:
	RenderingServer.material_set_param(material.get_rid(), &"density", density)


func _restore_air() -> void:
	for env in _applied_air.values():
		_write_air(env, 1.0)
	for material in _applied_banks.values():
		_write_bank(material, material.density)
	_fog_nodes.clear()
	_applied_air.clear()
	_air_signature.clear()
	_applied_banks.clear()
	_bank_densities.clear()


func _exit_tree() -> void:
	_restore_shadows()
	_restore_air()
