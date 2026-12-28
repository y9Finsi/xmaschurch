extends RefCounted
## Loaded only alongside the burial interior. Approach props stay with the world.

const PACK := "res://assets/models/winter_cemetery/"
const DEAD := preload(PACK + "Tree_Dead_01.glb")
const CRYPT := preload(PACK + "Crypt_01.glb")
const MARKER_CROSS := preload("res://assets/models/obviously_dracula_cemetery/grave_cross.glb")
const MARKER_ROUND := preload("res://assets/models/obviously_dracula_cemetery/grave_round.glb")
const MARKER_WORN := preload("res://assets/models/obviously_dracula_cemetery/grave_worn.glb")
const SPADE := preload(PACK + "Shovel_Dirt_01.glb")
const BROKEN := preload(PACK + "angel_broken.glb")
const MEMORIALS := preload("res://scenes/environment/yard_memorials.gd")
const WATCHER := preload("res://scenes/environment/grave_angel.gd")
const DEAD_BARK := preload("dead_bark.gdshader")
const DEAD_BARK_NORMAL := preload("res://assets/textures/close_finishes/dead_bark_n.png")
const DEAD_BARK_ROUGH := preload("res://assets/textures/close_finishes/dead_bark_r.png")
