@tool
extends Node3D

const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const BOARD := preload("res://assets/materials/temple_structure/parish_lectern_board.tres")
const POST := preload("res://assets/materials/temple_structure/parish_lectern_post.tres")
const OAK := preload("res://assets/materials/temple_structure/parish_organ_oak.tres")
const BRONZE := preload("res://assets/materials/finish_library/patinated_bronze.tres")
const LEATHER := preload("res://assets/materials/finish_library/binding_leather.tres")
const PAPER := preload("res://assets/materials/finish_library/aged_paper.tres")

const LETTERS := {
	"A":[14,17,17,31,17,17,17],"B":[30,17,17,30,17,17,30],
	"C":[14,17,16,16,16,17,14],"D":[30,17,17,17,17,17,30],
	"E":[31,16,16,30,16,16,31],"F":[31,16,16,30,16,16,16],
	"G":[14,17,16,23,17,17,14],"H":[17,17,17,31,17,17,17],
	"I":[14,4,4,4,4,4,14],"J":[7,2,2,2,18,18,12],
	"K":[17,18,20,24,20,18,17],"L":[16,16,16,16,16,16,31],
	"M":[17,27,21,21,17,17,17],"N":[17,25,21,19,17,17,17],
	"O":[14,17,17,17,17,17,14],"P":[30,17,17,30,16,16,16],
	"Q":[14,17,17,17,21,18,13],"R":[30,17,17,30,20,18,17],
	"S":[15,16,16,14,1,1,30],"T":[31,4,4,4,4,4,4],
	"U":[17,17,17,17,17,17,14],"V":[17,17,17,17,10,10,4],
	"X":[17,17,10,4,10,17,17],"Y":[17,17,10,4,4,4,4],
	"Z":[31,1,2,4,8,16,31]," ":[0,0,0,0,0,0,0],
	"5":[31,16,16,30,1,1,30],"8":[14,17,17,14,17,17,14],"1":[4,12,4,4,4,4,14],"2":[14,17,1,2,4,8,31],"3":[30,1,1,14,1,1,30],
	"4":[2,6,10,18,31,2,2],"7":[31,1,2,4,8,8,8],".":[0,0,0,0,0,12,12]
}

@onready var table_top: MeshInstance3D = $Столешница
var _scratch: Node3D


func _ready() -> void:
	table_top.mesh = FORM.bevel_box(Vector3(.74,.041,.39),.012)
	table_top.material_override = BOARD
	table_top.position.y = .873
	_scratch = Node3D.new()
	_scratch.name = "Столярные детали"
	add_child(_scratch)
	_mould("Цоколь", Vector3(0,.029,0),Vector3(.61,.058,.38),.012,BOARD)
	_mould("Профиль цоколя",Vector3(0,.075,0),Vector3(.52,.042,.32),.009,BOARD)
	_mould("Внутренняя панель",Vector3(0,.447,0),Vector3(.317,.689,.155),.009,OAK)
	_mould("Передняя филёнка",Vector3(0,.447,.084),Vector3(.253,.603,.020),.006,POST)
	for s: float in [-1.0,1.0]:
		_mould("Резная опора",Vector3(s*.189,.443,0),Vector3(.078,.677,.187),.015,POST,Vector3(0,0,s*.076))
		_mould("Башмак",Vector3(s*.204,.117,0),Vector3(.114,.061,.248),.012,BOARD)
		_mould("Торец",Vector3(s*.169,.768,0),Vector3(.096,.060,.242),.012,BOARD)
	_mould("Верхняя рама",Vector3(0,.815,0),Vector3(.557,.049,.282),.011,BOARD)
	_mould("Нижняя рама",Vector3(0,.142,0),Vector3(.448,.061,.24),.008,BOARD)
	_mould("Крест",Vector3(0,.474,.103),Vector3(.026,.242,.015),.003,BRONZE)
	_mould("Перекладина",Vector3(0,.524,.106),Vector3(.147,.022,.012),.003,BRONZE)
	_mould("Клин под книгой",Vector3(0,.891,-.106),Vector3(.432,.058,.081),.010,OAK)
	_mould("Наклонный подиум",Vector3(0,.914,-.021),Vector3(.438,.034,.309),.012,BOARD,Vector3(.235,0,0))
	_mould("Упор книги",Vector3(0,.918,.122),Vector3(.412,.031,.029),.007,BOARD)
	var book := Node3D.new()
	book.name = "Книга"
	_scratch.add_child(book)
	book.position = Vector3(0,.949,-.024)
	book.rotation.x = .235
	var cover := _mould("Переплёт",Vector3(0,0,0),Vector3(.384,.019,.271),.006,LEATHER)
	cover.reparent(book, false)
	var spine := _mould("Корешок",Vector3(0,.012,0),Vector3(.026,.018,.277),.006,LEATHER)
	spine.reparent(book, false)
	for side: float in [-1.0,1.0]:
		var m := MeshInstance3D.new()
		m.name = "Левая страница" if side < 0.0 else "Правая страница"
		m.mesh = FORM.curved_book_leaf(side)
		m.material_override = _page(side < 0.0)
		book.add_child(m)


func _mould(label: String,p: Vector3, size: Vector3, bevel: float, material: Material,
		angle := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = label
	m.mesh = FORM.bevel_box(size,bevel)
	m.material_override = material
	m.position = p
	m.rotation = angle
	_scratch.add_child(m)
	return m


func _page(left: bool) -> StandardMaterial3D:
	var image := Image.create(128,128,true,Image.FORMAT_RGB8)
	for y in image.get_height():
		for x in image.get_width():
			var edge := clampf(minf(minf(float(x),127.0-x),minf(float(y),127.0-y))/12.0,0.0,1.0)
			var gutter := 1.0 - smoothstep(0.0,23.0,float(127-x if left else x))
			var paper := Color("#bf9a65").lerp(Color("#dfc591"),edge)
			var grain := (float((x*151+y*97+(x*y)%228)%23)-11.0)*.0028
			var fibre := Color(grain,grain,grain,0.0)
			var wear := (.3 + .7*absf(sin(y*.13))) * (1.0 - edge) * .105
			image.set_pixel(x,y,paper.darkened(.24*gutter + wear) + fibre)
	var ink := Color("#4b3425")
	var rubric := Color("#893d2b")
	var soft := Color("#6b4c33")
	if left:
		_print(image,"IOANNES",39,11,rubric)
		image.fill_rect(Rect2i(19,23,89,1),soft)
		_print(image,"L",15,32,rubric,2)
		_print(image,"UX IN TENEBRIS",32,34,ink)
		_print(image,"LUCET ET",32,46,ink)
		_print(image,"TENEBRAE EAM NON",15,59,ink)
		_print(image,"COMPREHENDERUNT",15,71,ink)
		_print(image,"IO 1.5",17,96,soft)
		_print(image,"47",58,111,soft)
	else:
		_print(image,"ORATIO",46,13,rubric)
		# A broad blank gutter separates this liturgical response from the
		# mostly filled left leaf; asymmetry is readable even at tape resolution.
		_print(image,"VIGILATE ET",31,38,ink)
		_print(image,"ORATE",47,51,ink)
		image.fill_rect(Rect2i(43,66,42,2),rubric)
		_print(image,"DOMINE EXAUDI",25,78,ink)
		_print(image,"ORATIONEM MEAM",22,91,ink)
		_print(image,"48",58,111,soft)
	image.generate_mipmaps()
	var finish := StandardMaterial3D.new()
	finish.albedo_texture = ImageTexture.create_from_image(image)
	finish.albedo_texture.resource_name = "Lectern illuminated Gospel leaf" if left else "Lectern response leaf"
	finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	finish.roughness = .98
	finish.metallic_specular = .08
	return finish


func _print(image: Image, text: String, x: int, y: int, ink: Color, size := 1) -> void:
	var col := x
	for ch in text:
		var glyph: Array = LETTERS.get(ch,LETTERS[" "])
		for row in 7:
			for cell in 5:
				if glyph[row] & (1 << (4-cell)):
					image.fill_rect(Rect2i(col+cell*size,y+row*size,size,size),ink)
		col += 6 * size
