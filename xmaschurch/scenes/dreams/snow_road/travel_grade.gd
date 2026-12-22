extends RefCounted
## Travel, not playback time, develops the colour of the Snow Road.
## Stops and camera turns do not change it; only arriving farther can.

const KNOTS := [
	[&"Entry", 4.0, 1.0],
	[&"FirstApartment", -14.0, 1.0],
	[&"Swing", -46.0, .90],
	[&"BusStop", -78.0, .85],
	[&"NewYear", -111.0, .75],
	[&"PhoneRing", -137.0, .50],
	[&"Phone", -151.0, .42],
	[&"Cemetery", -176.0, .25],
	[&"FirstDrink", -203.0, .20],
	[&"Dinner", -231.0, .15],
	[&"EmptyHall", -253.0, .10],
	[&"Garages", -274.0, .08],
	[&"GarageEnd", -323.0, 0.0],
	[&"Glass", -350.0, 0.0],
]

var distance_frontier := 0.0
var saturation := 1.0
var middle_tone_dimming := 0.0
var _curves := PackedVector2Array()
var _entry_z := 4.0

func configure(route: Node) -> void:
	distance_frontier = 0.0
	saturation = 1.0
	middle_tone_dimming = 0.0
	_curves.clear()
	for knot in KNOTS:
		var marker := route.get_node_or_null(NodePath(knot[0])) as Node3D if route else null
		var at := marker.global_position.z if marker else float(knot[1])
		if _curves.is_empty():
			_entry_z = at
		var metres := _entry_z - at
		var value := float(knot[2])
		if not _curves.is_empty():
			var preceding := _curves[-1]
			metres = maxf(preceding.x + .01, metres)
			value = minf(preceding.y, value)
		_curves.append(Vector2(metres, value))

func advance(player_z: float) -> void:
	var metres := maxf(0.0, _entry_z - player_z)
	if metres <= distance_frontier or _curves.size() < 2:
		return
	distance_frontier = metres
	var v := _curves[-1].y
	for i in range(1, _curves.size()):
		var a := _curves[i - 1]
		var b := _curves[i]
		if metres <= b.x:
			v = lerpf(a.y, b.y, smoothstep(a.x, b.x, metres))
			break
	# High point of the walk is a record, not a weighted camera or fog flag.
	saturation = minf(saturation, v)
	middle_tone_dimming = .26 * smoothstep(.10, .99, 1.0 - saturation)
