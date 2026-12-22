extends RefCounted
## Use only for player footsteps, including authored player ladder/intro foley.
## The existing Master bus still controls final volume for every surface.
const WALK_DB := -42.0
const SNOW_TRIM_DB := -3.0 # The snow source files are naturally a few dB louder.
const DREAM_INTERIOR_TRIM_DB := -9.0
const COVER_TRIM_DB := -15.0 # Follow the temple's existing wind occlusion.
const SCRIPTED_TRIM_DB := -27.0
