@tool
extends EditorPlugin

const preview_scene = preload("./preview.tscn")

var preview_2d: CameraPreview
var preview_3d: CameraPreview

func _enter_tree() -> void:
	# Initialise preview for 2D and 3D editor and make it start invisible before
	# it is added so it does not flash visible for one frame.
	preview_3d = preview_scene.instantiate() as CameraPreview
	preview_3d.request_hide()
	
	preview_2d = preview_scene.instantiate() as CameraPreview
	preview_2d.request_hide()

	# Setup signals.
	EditorInterface.get_selection().selection_changed.connect(_on_editor_selection_changed)
	# Attach after the editor UI is ready (retries if viewports are not there yet).
	_attach_previews()

func _exit_tree() -> void:
	if preview_3d:
		preview_3d.queue_free()
		
	if preview_2d:
		preview_2d.queue_free()

# Adds preview overlays to the editor viewports. Runs deferred and retries for a
# few frames, so it works even if the editor viewports are not created yet when
# the plugin loads (or when the plugin is enabled on a reloaded project).
func _attach_previews() -> void:
	for attempt in range(30):
		if not is_inside_tree():
			return
		if preview_3d.get_parent() == null:
			var host_3d := _find_host(EditorInterface.get_editor_viewport_3d(0), "Node3DEditorViewportContainer")
			if host_3d:
				host_3d.add_child(preview_3d)
		if preview_2d.get_parent() == null:
			var host_2d := _find_host(EditorInterface.get_editor_viewport_2d(), "Control")
			if host_2d:
				host_2d.add_child(preview_2d)
		if preview_3d.get_parent() != null and preview_2d.get_parent() != null:
			break
		await get_tree().process_frame
	_on_editor_selection_changed()

# Walks up from a viewport looking for a container Control to host the overlay.
# Prefers the exact class name (like "Node3DEditorViewportContainer"), falls back
# to the first suitable Control ancestor so it keeps working if class names
# change between Godot versions.
func _find_host(node: Node, preferred_class: String) -> Control:
	if node == null:
		return null
	var current: Node = node
	var fallback: Control = null
	while current != null:
		current = current.get_parent()
		if current == null:
			break
		if current.get_class() == preferred_class:
			return current as Control
		if fallback == null and current is Control and current.get_class() != "SubViewportContainer":
			fallback = current as Control
	return fallback

func _on_editor_selection_changed() -> void:
	var selected_nodes: Array[Node] = EditorInterface.get_selection().get_selected_nodes()
	var selected_camera_3d: Camera3D = get_camera_3d_or_null(selected_nodes)
	var selected_camera_2d: Camera2D = get_camera_2d_or_null(selected_nodes)
	
	if selected_camera_3d:
		preview_3d.link_with_camera_3d(selected_camera_3d)
		preview_3d.request_show()
	else:
		preview_3d.request_hide()
		
	if selected_camera_2d:
		preview_2d.link_with_camera_2d(selected_camera_2d)
		preview_2d.request_show()
	else:
		preview_2d.request_hide()

func get_camera_3d_or_null(nodes: Array[Node]) -> Camera3D:
	var camera: Camera3D
	
	for node in nodes:
		if node is Camera3D:
			camera = node as Camera3D
			break
			
	return camera

func get_camera_2d_or_null(nodes: Array[Node]) -> Camera2D:
	var camera: Camera2D
	
	for node in nodes:
		if node is Camera2D:
			camera = node as Camera2D
			break
			
	return camera
