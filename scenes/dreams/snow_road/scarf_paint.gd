extends RefCounted
## Original vector fabric, rendered into each character's own painted arm/neck
## coordinates. The chevron is identical when held, at the shelter and at the glass.
static var worn:Texture2D
static var folded:Texture2D
static func texture(in_hand:bool)->Texture2D:
	if in_hand and folded:return folded
	if not in_hand and worn:return worn
	var strokes:String
	if in_hand:
		strokes="""<path d="M17 22 Q40 12 72 19 L102 31 Q107 37 98 43 L79 45 L77 77 L58 78 L51 46 L25 42 Q12 38 17 22Z" fill="#72343a"/>
		<path d="M18 22 Q48 12 76 23 L99 33 Q72 40 52 34 L19 33Z" fill="#b74f4a"/>
		<path d="M57 44 L74 45 L76 76 L61 77Z" fill="#973d40"/><path d="M60 63 L68 67 L76 60 L76 64 L68 71 L60 67Z" fill="#cb7462"/>"""
	else:
		strokes="""<path d="M62 25 Q75 22 88 25 C79 49 89 64 83 91 L63 95 Q70 66 60 42Z" fill="#642d38"/>
		<path d="M42 28 Q49 28 62 30 C59 49 69 69 60 100 L39 96 Q48 71 41 55 Q36 41 42 28Z" fill="#a24645"/>
		<path d="M44 52 Q49 66 44 86 L42 94 L48 96 Q58 74 51 52Z" fill="#79323b"/>
		<path d="M39 86 L47 92 L64 83 L63 88 L48 97 L39 91Z" fill="#d37a64"/>
		<path d="M15 14 Q31 8 44 12 Q64 23 99 11 L106 21 Q95 37 63 39 Q31 36 16 25 Q12 19 15 14Z" fill="#79303a"/>
		<path d="M16 14 Q30 7 43 11 Q71 23 99 11 L103 18 Q83 29 62 31 Q39 29 15 19Z" fill="#be5750"/>
		<path d="M25 24 Q46 32 63 33 Q84 31 98 24 Q87 35 64 37 Q42 34 25 27Z" fill="#96413f"/>"""
	var svg:='<svg xmlns="http://www.w3.org/2000/svg" width="120" height="106" viewBox="0 0 120 106">'+strokes+'</svg>'
	var im:=Image.new()
	if im.load_svg_from_string(svg,2.)!=OK:return null
	im.generate_mipmaps()
	var tex:=ImageTexture.create_from_image(im)
	if in_hand:folded=tex
	else:worn=tex
	return tex
