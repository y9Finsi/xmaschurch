extends SceneTree
## Pack staging PNGs into independent lossless resources. No writes in the
## project: the caller explicitly promotes the verified staged set.
const POSES = ["provided","crossed","thinking","hair_touch","opening","cheek"]
func _initialize() -> void:
	var a:=OS.get_cmdline_user_args()
	if a.size()!=2 or not a[0].is_absolute_path() or not a[1].is_absolute_path():
		push_error("Pass absolute STAGE and OUTPUT");quit(2);return
	var count:=0
	for p in POSES:
		var folder:=DirAccess.open(a[0].path_join(p))
		if folder==null:
			quit(3);return
		var dest:=a[1].path_join(p)
		DirAccess.make_dir_recursive_absolute(dest)
		var reg=JSON.parse_string(FileAccess.get_file_as_string(a[0].path_join(p).path_join("registration.json")))
		var inputs:Array=reg.order.duplicate()
		inputs.append("form");inputs.append("reference")
		for k in inputs:
			var im:=Image.load_from_file(a[0].path_join(p).path_join(k+".png"))
			if im==null or im.is_empty():
				push_error("Missing "+p+"/"+k);quit(4);return
			var normal:bool=k=="form"
			if im.get_format()==Image.FORMAT_RGBA8:
				im.fix_alpha_edges()
			if im.generate_mipmaps(normal)!=OK:
				quit(5);return
			var tex:=PortableCompressedTexture2D.new()
			tex.keep_compressed_buffer=true
			tex.create_from_image(im,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS,normal)
			var path:=dest.path_join(k+".res")
			if ResourceSaver.save(tex,path)!=OK:
				quit(6);return
			var check:=ResourceLoader.load(path,"Texture2D",ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
			if check==null or check.get_size()!=Vector2(im.get_size()):
				quit(7);return
			count+=1
	print("ANGEL_SOURCE_STACK_PACKED ",count)
	quit(0 if count==76 else 8)
