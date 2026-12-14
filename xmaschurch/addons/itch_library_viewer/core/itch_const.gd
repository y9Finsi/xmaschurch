@tool
extends RefCounted
## Constants shared across the addon. Never instantiated — access via
## `const ItchConst = preload(".../itch_const.gd")` then `ItchConst.API_BASE`.

const ADDON_ID: String = "itch_library_viewer"
const ADDON_VERSION: String = "0.1.0"
const USER_AGENT: String = ADDON_ID + "/" + ADDON_VERSION + " (Godot 4.6)"

# --- API -------------------------------------------------------------------

const API_BASE: String = "https://api.itch.io"
const EP_PROFILE: String = "/profile"
const EP_CREDENTIALS_INFO: String = "/credentials/info"
const EP_OWNED_KEYS: String = "/profile/owned-keys"
const EP_GAME_UPLOADS: String = "/games/%d/uploads"
const EP_UPLOAD_DOWNLOAD: String = "/uploads/%d/download"

const API_KEYS_URL: String = "https://itch.io/user/settings/api-keys"

## itch.io returns 50 owned keys per page.
const PER_PAGE: int = 50
## Hard stop so a malformed response can never spin the pagination loop forever.
const MAX_PAGES: int = 400

# --- Links -----------------------------------------------------------------

const KOFI_URL: String = "https://ko-fi.com/Q6L726G7AH"

# --- Thumbnails ------------------------------------------------------------

## Grid tile widths in pixels, offered in the toolbar. Values stay inside the
## range the `thumbnail_size` editor setting allows.
const THUMBNAIL_PRESETS: Array[Dictionary] = [
	{"label": "Small", "size": 96},
	{"label": "Medium", "size": 128},
	{"label": "Large", "size": 192},
]


## The editor's UI scale factor, which already folds in display DPI and the
## user's "Display Scale" preference. Grid tiles are multiplied by it so a
## "Small" tile is the same physical size on a HiDPI laptop and a 1080p monitor.
static func editor_scale() -> float:
	if Engine.is_editor_hint():
		return maxf(0.5, EditorInterface.get_editor_scale())
	return 1.0


## The preset size closest to `size`, so a value typed directly into Editor
## Settings still selects a sensible entry in the dropdown.
static func nearest_thumbnail_preset(size: int) -> int:
	var best: int = THUMBNAIL_PRESETS[0]["size"]
	for preset: Dictionary in THUMBNAIL_PRESETS:
		if absi(int(preset["size"]) - size) < absi(best - size):
			best = int(preset["size"])
	return best


# --- Cache -----------------------------------------------------------------

## Bump to force every user's on-disk library cache to be re-fetched.
const CACHE_VERSION: int = 1

# --- Classifications -------------------------------------------------------

## itch.io `game.classification` values, in the order we show them.
const CLASSIFICATIONS: Array[String] = [
	"assets",
	"tool",
	"game",
	"soundtrack",
	"game_mod",
	"book",
	"comic",
	"physical_game",
	"other",
]

const CLASSIFICATION_NAMES: Dictionary = {
	"assets": "Asset packs",
	"tool": "Tools",
	"game": "Games",
	"soundtrack": "Soundtracks",
	"game_mod": "Game mods",
	"book": "Books",
	"comic": "Comics",
	"physical_game": "Physical games",
	"other": "Other",
}

# --- Platform traits -------------------------------------------------------

## `game.traits` / `upload.traits` entries we surface as platform filters.
const PLATFORM_TRAITS: Array[String] = [
	"p_windows",
	"p_linux",
	"p_osx",
	"p_android",
]

const PLATFORM_NAMES: Dictionary = {
	"p_windows": "Windows",
	"p_linux": "Linux",
	"p_osx": "macOS",
	"p_android": "Android",
}


## Returns the human-readable label for a classification id, falling back to a
## title-cased version of the raw id so unknown future values still read well.
static func classification_name(id: String) -> String:
	if CLASSIFICATION_NAMES.has(id):
		return CLASSIFICATION_NAMES[id]
	if id.is_empty():
		return "Uncategorised"
	return id.replace("_", " ").capitalize()


## Returns the human-readable label for a platform trait id.
static func platform_name(trait_id: String) -> String:
	if PLATFORM_NAMES.has(trait_id):
		return PLATFORM_NAMES[trait_id]
	return trait_id.replace("p_", "").capitalize()


## The platforms named in a `traits` array, in PLATFORM_TRAITS order so the
## labels read the same everywhere they appear. Unknown traits are ignored.
static func platform_names(traits: Array) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for id: String in PLATFORM_TRAITS:
		if traits.has(id):
			names.append(platform_name(id))
	return names
