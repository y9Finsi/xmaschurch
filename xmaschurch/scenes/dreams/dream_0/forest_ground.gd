extends RefCounted
## Analytic sample used for authored props and post-impact placement. The
## matching render mesh and its collision are baked, not built on entry.
const V9_PROFILE := preload("res://scenes/dreams/dream_0/v9_boundary_profile.gd")


static func height_at(x: float, z: float) -> float:
	var seam := 1.0 - smoothstep(8.8, 11.0, z)
	var banks := smoothstep(3.2, 7.5, absf(x))
	var ridge := .23 + .60 * pow(.5 + .5 * sin(z * .28 + x * .38),2.0)
	var wind := banks * (.12 * sin(x * .77 - z * .29) + .09 * sin(x * 1.7 + z * .48))
	var back := 1.12 * (1.0 - smoothstep(-28.5,-20.0,z))
	var outer := .73 * smoothstep(10.0,17.5,absf(x))
	var lane_roll := .075 * sin((z - 11.0) * .30) * smoothstep(-9.5,-3.4,z)
	var base := seam * (banks * ridge + wind + back + outer + lane_roll)
	# One heavy lee-side berm and two staggered right shelves. Keep the
	# packed, curved track and the two authored interaction pads intact.
	var west := .92 * snow_profile(x, z, Vector2(-4.75,-13.8), Vector2(3.08,6.8), -.18)
	var east := .59 * snow_profile(x, z, Vector2(4.15,-15.44), Vector2(2.48,5.68), .28)
	var low_tail := .66 * snow_profile(x, z, Vector2(-1.50,-23.9), Vector2(7.85,5.0), .22)
	var edge := absf(x - footpath_center(z))
	var off_footpath := smoothstep(1.17,2.13,edge)
	var hoof := .12 * snow_profile(x,z,Vector2(4.95,-7.1),Vector2(2.8,4.0),.3)
	var footway := smoothstep(-15.2,-10.5,z)*(1.0-smoothstep(8.5,11.0,z))
	var pad := smoothstep(.60,1.45,Vector2(x+1.73,z+10.90).length())
	# Sculpt the real collision surface; this shallow depression still
	# permits the previous W route without step/jump or changed speed.
	var hollow := .048 * (1.0-smoothstep(.25,1.05,edge)) * footway * pad
	# The exposed shoulders are ledges with a drift rising around their foot,
	# not equally round loose stones centered on unchanged ground.
	var stone_drift := .24 * snow_profile(x,z,Vector2(-3.73,-9.12),Vector2(1.39,1.84),-.21)
	var author_height := base + (west+east+low_tail+hoof+stone_drift)*off_footpath*pad - hollow
	var bank := V9_PROFILE.height_at(x,z)
	return maxf(author_height,bank) if bank>0.0 else author_height


static func footpath_center(z: float) -> float:
	if z > 5.0:
		return lerpf(-.52,1.0,smoothstep(5.0,11.0,z))
	if z > -4.9:
		return lerpf(.86,-.52,smoothstep(-4.9,5.0,z))
	return lerpf(.15,.86,smoothstep(-11.3,-4.9,z))


static func snow_profile(x: float, z: float, pivot: Vector2, radii: Vector2, lean: float) -> float:
	var h := Vector2(x,z)-pivot
	var q := Vector2(h.x+h.y*lean,h.y)/radii
	return pow(maxf(0.0,1.0-q.length_squared()),2.0)
