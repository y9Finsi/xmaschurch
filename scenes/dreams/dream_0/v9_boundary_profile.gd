extends RefCounted
## Shared visible terrain only. Same constants as V9 bank-profile.cjs.
static func unit_step(value: float) -> float:
	return clampf(value,0.0,1.0)

static func height_at(x: float,z: float) -> float:
	var yard_south := 4.2*unit_step((13.6-z)/2.6)*unit_step((x-28.6)/1.0)
	var yard_east := 3.8*unit_step((x-34.7)/2.3)*unit_step((15.6-z)/.6)
	var west_join := 4.2*unit_step((-8.1-x)/1.7)*minf(unit_step((z-8.4)/2.6),unit_step((17.4-z)/1.6))
	var forest_side := 4.5*unit_step((absf(x)-15.0)/3.0)*unit_step((10.8-z)/2.4)
	var forest_back := 4.2*unit_step((-28.4-z)/2.6)
	if z>=11.0:
		return maxf(0.0,maxf(yard_south,maxf(yard_east,west_join)))
	return maxf(0.0,maxf(west_join,maxf(forest_side,forest_back)))
