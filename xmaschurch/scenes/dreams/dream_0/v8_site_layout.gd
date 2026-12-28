extends RefCounted

## Layout coordinates in Yard world space; authored geometry retained.

const REVISION := "V10-natural-garage-crossing"

const GATE_RIGHT := Vector2(13.3, 23.2)

const SWING := Vector3(7.04, .018, 58.02)

const DRYING := Vector3(-.7, 0.0, 58.3)

const RINK := Vector3(22.6, 0.0, 85.25)

const PORCH_BENCH := Vector3(18.67, .008, 96.2)

const MAIN_WALK := [Vector2(16, 95.6), Vector2(15, 91), Vector2(9.1, 88), Vector2(5, 84), Vector2(5, 78), Vector2(5, 72), Vector2(8.8, 66), Vector2(12.3, 61), Vector2(15.2, 54), Vector2(16.4, 48), Vector2(18.6, 41), Vector2(20.3, 36.75), Vector2(20.3, 33.15), Vector2(19.45, 30.4), Vector2(21.75, 27.42), Vector2(19.1, 26.5), Vector2(16.6, 26.54), Vector2(16.47, 25.5), Vector2(14.7, 25.4), Vector2(13, 24.3), Vector2(8.6, 21.1), Vector2(8.25, 18.3), Vector2(5, 14.4), Vector2(2.5, 10), Vector2(0.6, 5.9), Vector2(0.1, 1.9), Vector2(0.4, -5.35), Vector2(-0.72, -8.22), Vector2(-0.92, -10.68)]

const FIRST_COURT_SEATS := [Vector2(9.1, 88), Vector2(4.2, 89.2), Vector2(0.7, 92.4), Vector2(-1.5, 94.2)]

const SECOND_COURT_CUT := [Vector2(12.3, 61), Vector2(10.75, 59.25), Vector2(10.22, 56.75), Vector2(11.4, 54.35), Vector2(14.55, 51.54), Vector2(16.4, 48)]

const PLAYCOURT_LOOP := [Vector2(18.6, 57.5), Vector2(18, 54.4), Vector2(17.15, 51.15), Vector2(16.4, 48)]

const GARAGE_WEST_WALK := [Vector2(20.3, 36.75), Vector2(19.2, 37.26), Vector2(15, 36.55), Vector2(14.8, 36), Vector2(12.85, 35.5), Vector2(11.4, 32.9), Vector2(11.8, 31.63), Vector2(13.8, 31.08), Vector2(14.6, 31.08)]

const SHOP_VIA_ARCH := [Vector2(16, 95.6), Vector2(15, 91), Vector2(9.1, 88), Vector2(5, 84), Vector2(5, 78), Vector2(5, 72), Vector2(8.8, 66), Vector2(12.3, 61), Vector2(15.2, 54), Vector2(16.4, 48), Vector2(18.6, 41), Vector2(20.3, 36.75), Vector2(20.3, 33.15), Vector2(19.45, 30.4), Vector2(21.75, 27.42), Vector2(22.05, 25.28), Vector2(23.22, 24.9), Vector2(25.84, 23.35)]

const SHOP_SOUTH_APPROACH := [Vector2(25.84, 23.35), Vector2(23.22, 24.9), Vector2(22.05, 25.28), Vector2(21.75, 27.42), Vector2(19.45, 30.4), Vector2(20.3, 33.15), Vector2(20.3, 36.75)]

const RETURN_HOME_AFTER_WAKE := [Vector2(21.75, 27.42), Vector2(19.45, 30.4), Vector2(20.3, 33.15), Vector2(20.3, 36.75), Vector2(18.6, 41), Vector2(16.4, 48), Vector2(15.2, 54), Vector2(12.3, 61), Vector2(8.8, 66), Vector2(5, 72), Vector2(5, 78), Vector2(5, 84), Vector2(9.1, 88), Vector2(15, 91), Vector2(16, 95.6), Vector2(16, 95.585), Vector2(16, 96.82), Vector2(16, 98.75), Vector2(16, 98.87)]

const POST_BOTTLE_FOREST := [Vector2(16.6, 26.54), Vector2(16.47, 25.5), Vector2(14.7, 25.4), Vector2(13, 24.3), Vector2(8.6, 21.1), Vector2(8.25, 18.3), Vector2(5, 14.4), Vector2(2.5, 10), Vector2(0.6, 5.9), Vector2(0.1, 1.9), Vector2(0.4, -5.35), Vector2(-0.72, -8.22), Vector2(-0.92, -10.68)]

const PLAYCOURT_LEISURE := [Vector2(18.6, 57.5), Vector2(21.9, 56.3), Vector2(22, 52), Vector2(20.5, 49.2), Vector2(16.4, 48)]

const UTILITY_WALK := [Vector2(8.8, 66), Vector2(5.2, 64.3), Vector2(0.9, 64.2), Vector2(-4.7, 63.8), Vector2(-4.5, 60), Vector2(-4.5, 54.8), Vector2(-2.25, 49.3), Vector2(-2.3, 44.2), Vector2(-2.3, 42.25), Vector2(-2.3, 38.25)]

const SHOP_TO_MEET_APPROACH := [Vector2(25.84, 23.35), Vector2(23.22, 24.9), Vector2(22.05, 25.28), Vector2(21.75, 27.42), Vector2(19.45, 30.4), Vector2(20.3, 33.15), Vector2(20.3, 34.72)]

static func clearance(point: Vector3) -> float:
	var p := Vector2(point.x, point.z)
	var closest := 1000.0
	# Main and both optional approaches, return and garage apron.
	for route: Array in [MAIN_WALK, FIRST_COURT_SEATS, SECOND_COURT_CUT, PLAYCOURT_LOOP, PLAYCOURT_LEISURE, UTILITY_WALK, GARAGE_WEST_WALK, SHOP_VIA_ARCH, SHOP_SOUTH_APPROACH]:
		for i in range(route.size() - 1):
			closest = minf(closest,p.distance_to(Geometry2D.get_closest_point_to_segment(p,route[i],route[i + 1])))
	return closest
