extends Node3D
## Fixed bathroom and WC leaves: both faces use sister lever castings. Their
## original collision follows the authored open position and is not changed.
const FITTINGS := preload("res://scenes/dreams/dream_1/door_fittings.gd")

func _ready() -> void:
	FITTINGS.leaf($OpenDoor0,.0065)
	FITTINGS.leaf($OpenDoor1,.0065)
	$Grip0.hide()
	$Grip1.hide()
	for i in 2:
		var front := 1.0 if i == 0 else -1.0
		var leaf_x := 1.38 if i == 0 else 3.904
		FITTINGS.lever(self,Vector3(leaf_x+.024*front,.98,-4.5),front*PI*.5,i==0)
		FITTINGS.lever(self,Vector3(leaf_x-.024*front,.98,-4.5),-front*PI*.5,i==1)
