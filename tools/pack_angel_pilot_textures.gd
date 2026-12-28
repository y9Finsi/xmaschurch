extends SceneTree
## Convert only staged Angelessa images, without an EditorFileSystem import.
## Checks dimensions on an independent reload; production references .res,
## never an unimported raw PNG from the source catalog.
const DEST := "res://assets/characters/angelessa_pilot"
const POSES := ["provided","crossed","thinking","hair_touch","opening","cheek"]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1,2] or not args[0].is_absolute_path():
		push_error("Pass one absolute staging folder after --.")
		quit(2)
		return
	var count := 0
	var selected := ["opening","cheek"] if args.has("seated-only") else (["provided","crossed","thinking","hair_touch"] if args.has("standing-only") else POSES)
	for pose: String in selected:
		var dir: String = args[0].path_join(pose)
		var folder := DirAccess.open(dir)
		if folder == null:
			push_error("Missing Angelessa staging pose "+pose)
			quit(2)
			return
		for file: String in folder.get_files():
			if file.get_extension().to_lower() != "png":
				continue
			var normal := file == "form.png"
			var bytes := FileAccess.get_file_as_bytes(dir.path_join(file))
			var im := Image.new()
			if im.load_png_from_buffer(bytes) != OK:
				push_error("Cannot decode "+file)
				quit(2)
				return
			if not normal and im.get_format() == Image.FORMAT_RGBA8:
				# Alpha-edge RGB does not carry visible pigment. Dilation
				# mirrors Godot's source importer to avoid dark bilinear fringes.
				im.fix_alpha_edges()
			if im.generate_mipmaps(normal) != OK:
				quit(2)
				return
			var tex := PortableCompressedTexture2D.new()
			tex.keep_compressed_buffer = true
			tex.create_from_image(im,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS,normal)
			var out := DEST.path_join(pose).path_join(file.get_basename()+".res")
			if ResourceSaver.save(tex,out) != OK:
				push_error("Cannot save "+out)
				quit(2)
				return
			var test := ResourceLoader.load(out,"Texture2D",ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
			if not test or test.get_size() != Vector2(im.get_size()):
				push_error("Cannot round-trip "+out)
				quit(2)
				return
			count += 1
	print("ANGEL_PILOT_TEXTURES ",count," portable lossless mipmapped resources")
	quit(0 if count==(23 if args.has("seated-only") else (44 if args.has("standing-only") else 67)) else 1)
