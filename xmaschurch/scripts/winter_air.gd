extends RefCounted

# Shallow, softly feathered pockets leave clear air between the camera
# and the tree line. Positions are local to the set that owns the fog.
static func bank(parent: Node3D, center: Vector3, extent: Vector3, density: float, moonlit := false) -> FogVolume:
	var fog := FogVolume.new()
	fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	fog.position = center
	fog.size = extent
	var mist := FogMaterial.new()
	mist.density = density
	mist.edge_fade = 1.7
	mist.albedo = Color("b2c5df")
	mist.emission = Color(.235,.34,.48) if moonlit else Color(.026,.053,.088)
	fog.material = mist
	parent.add_child(fog)
	return fog

# A spotlight cookie for the actual west window; shadow maps still
# occlude the projection on the pews and altar.
static func rose() -> ImageTexture:
	var pattern := Image.create(128,128,false,Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var p := (Vector2(x,y)-Vector2(63.5,63.5))/64.
			var r := p.length()
			var ray := absf(sin(p.angle()*6.))
			var petal := r - .24*ray
			var rim := 1.0 - smoothstep(.83,.94,r)
			var lead := smoothstep(.04,.15,ray)*smoothstep(.008,.038,absf(petal-.38))
			var pane := Color("7dc7ff") if petal < .38 else Color("ff8958")
			if r < .21 or r > .74:
				pane = Color("fff1a5")
			pattern.set_pixel(x,y,pane*rim*lerpf(.08,1.,lead))
	pattern.generate_mipmaps()
	return ImageTexture.create_from_image(pattern)
