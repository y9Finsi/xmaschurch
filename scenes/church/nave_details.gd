extends Node3D

const OAK_STOCK := preload("res://scenes/church/parish_wood_finish.gd")
const TICK := preload("res://assets/audio/foley_b/clock_tick.ogg")

func _ready() -> void:
	_apply_parish_stock.call_deferred()
	var door := get_node("%Здание/Structure/Doors/MainDoor")
	var threshold := door.get_node("Свет порога") as Node3D
	door.open_changed.connect(func(open: bool): threshold.visible = open)
	threshold.visible = door.is_open
	var clock := AudioStreamPlayer3D.new()
	get_node("%Напольные часы").add_child(clock)
	clock.position = Vector3(0, 1.56, 0)
	clock.stream = TICK
	clock.max_distance = 24 if GameState.day == 0 else 9
	clock.volume_db = -23
	var timer := Timer.new()
	add_child(timer)
	timer.timeout.connect(func():
		if (GameState.day == 0 and GameState.has_entered_church) or (GameState.day > 0 and GameState.phase != GameState.Phase.NIGHT):
			clock.pitch_scale = 0.98 if clock.pitch_scale > 1.0 else 1.02
			clock.play()
	)
	timer.start(1.0)


func _apply_parish_stock() -> void:
	var furniture:=get_parent().get_node_or_null("Мебель")
	if not furniture:return
	OAK_STOCK.apply_stock(furniture.get_node_or_null("Напольные часы"),["MS_veneer_dark_ps1","MS_mahogany_ps1"],2)
	OAK_STOCK.apply_stock(furniture.get_node_or_null("Вешалка"),["MS_mahogany_ps1"],2)
	OAK_STOCK.apply_stock(furniture.get_node_or_null("Табурет"),["wood_table"])
	var building:=get_parent().get_node_or_null("Здание/Structure")
	if building:
		for cross in building.find_children("Wooden cross","Node3D",true,false):
			OAK_STOCK.apply_stock(cross,["material_0"],2,true)
	var world:=get_parent().get_parent()
	var interior:=world.get_node_or_null("Художественный проход/Sanctuary/Sanctuary angel with cross/Weathered Latin cross")
	OAK_STOCK.apply_stock(interior,["material_0"],2,true)
