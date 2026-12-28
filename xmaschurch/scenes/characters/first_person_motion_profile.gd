extends Resource
## A shared movement/camera preset. A scene can assign its own copy on the Player.
## speed remains the authored maximum for jumping; the multiplier is ground-only.

@export_group("Ground movement")
@export_range(0.5, 1.25, 0.01) var walk_speed_scale := 0.90
## Zero preserves exact, immediate ground speed for precision platforming.
@export_range(0.0, 60.0, 0.5) var acceleration := 30.0
@export_range(0.0, 80.0, 0.5) var braking := 45.0

@export_group("Camera gait")
## Travel in metres between two steps at full speed. Camera and foley share the cadence.
@export_range(0.3, 3.0, 0.01, "suffix:m") var step_distance := 1.44
@export_range(0.0, 0.05, 0.001, "suffix:m") var sway := 0.010
@export_range(0.0, 0.05, 0.001, "suffix:m") var rise := 0.015
@export_range(0.0, 1.0, 0.01, "suffix:°") var pitch_degrees := 0.10
@export_range(0.0, 1.0, 0.01, "suffix:°") var roll_degrees := 0.18
@export_range(0.02, 0.4, 0.01, "suffix:s") var ease_in := 0.07
@export_range(0.02, 0.4, 0.01, "suffix:s") var ease_out := 0.09
