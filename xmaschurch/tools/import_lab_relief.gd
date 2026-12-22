extends SceneTree

# Copy the lossless technical maps already embedded in the standalone lab.
func _initialize() -> void:
	var page := FileAccess.get_file_as_string("res://docs/demon-lab.html")
	var first := page.find("const data=") + "const data=".length()
	var last := page.find(",$=id", first)
	var data = JSON.parse_string(page.substr(first, last-first))
	if not data is Dictionary:
		quit(1)
		return
	var library := preload("res://addons/sprite_rig/live/relief_library.gd").new()
	for path in data.assets:
		var entry: Array = data.assets[path]
		var rect: Array = entry[0]
		var image := Image.new()
		if image.load_webp_from_buffer(Marshalls.base64_to_raw(entry[3])) != OK:
			quit(1)
			return
		var key := "res://" + str(path)
		library.fields[key] = ImageTexture.create_from_image(image)
		library.bounds[key] = Vector4(rect[0],rect[1],rect[2],rect[3])
	print("Copied ", library.fields.size(), " relief maps")
	quit(ResourceSaver.save(library,"res://scenes/characters/demon_fields.res",ResourceSaver.FLAG_COMPRESS))
