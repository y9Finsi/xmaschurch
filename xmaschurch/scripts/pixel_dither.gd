extends RefCounted
## PixelDither – Color quantizer with palette support, annie (2025), MIT.
## Source: https://godotshaders.com/shader/pixeldither-color-quantizer-with-palette-support/
## Adaptation for the project's shared camera finish; see docs/PIXEL_DITHER_LICENSE.md
## No demo assets are used. Palette lookup is generated from exact HEX values.

const SOURCE_URL := "https://godotshaders.com/shader/pixeldither-color-quantizer-with-palette-support/"
const SCHEMA := "xmaschurch.pixeldither"
const VERSION := 1
const PALETTE_KEYS := ["ega16", "grayscale16", "custom"]
const MODE_KEYS := ["rgb", "palette"]
const EGA16 := [
	"#000000", "#0000AA", "#00AA00", "#00AAAA", "#AA0000", "#AA00AA", "#AA5500", "#AAAAAA",
	"#555555", "#5555FF", "#55FF55", "#55FFFF", "#FF5555", "#FF55FF", "#FFFF55", "#FFFFFF"
]
const GRAY16 := [
	"#000000", "#111111", "#222222", "#333333", "#444444", "#555555", "#666666", "#777777",
	"#888888", "#999999", "#AAAAAA", "#BBBBBB", "#CCCCCC", "#DDDDDD", "#EEEEEE", "#FFFFFF"
]


# Author-approved CameraLab export, 2026-12-24. Shared by every gameplay
# camera and by the lab's reset; the preview can still temporarily disable it.
const GAMEPLAY_SETTINGS := {
	"enabled": true, "mode": "rgb", "palette_preset": "custom", "palette_hex": GRAY16,
	"levels": 3, "threshold": .29, "dithering": true, "dithering_size": 6,
	"pixel_size": 6, "intensity": .08,
}


static func default_settings() -> Dictionary:
	return GAMEPLAY_SETTINGS.duplicate(true)


static func preset_colors(key: String) -> Array:
	return GRAY16.duplicate() if key == "grayscale16" else EGA16.duplicate()


## Accept only 2–32 ordered RGB hex values. No file load, alpha conversion,
## deduplication, or sorting. Reject the whole edit rather than lose colors.
static func parse_palette(input: String) -> Dictionary:
	var normalized := input
	for delimiter in [",", ";", "\n", "\r", "\t"]:
		normalized = normalized.replace(delimiter, " ")
	var parts := normalized.split(" ", false)
	if parts.size() < 2 or parts.size() > 32:
		return {"ok": false, "error": "Нужно от 2 до 32 цветов HEX."}
	var colors: Array = []
	for part in parts:
		var token := part.strip_edges().to_upper()
		if token.begins_with("#"):
			token = token.substr(1)
		if token.length() != 6 or not Color.html_is_valid(token):
			return {"ok": false, "error": "Некорректный HEX: " + part}
		colors.append("#" + token)
	return {"ok": true, "colors": colors}


## Precompute the exact nearest-palette result of the original shader's
## quantized RGB lattice. Layout: (r + g * levels, b). Ties retain the first
## palette color, as in the original loop. 16³ = 4096 RGBA8 cells, 16 KiB.
static func build_lookup(levels: int, palette_hex: Array) -> Image:
	levels = clampi(levels, 2, 16)
	if palette_hex.size() < 2 or palette_hex.size() > 32:
		return null
	# All inputs are rational RGB values: snapped channel / (levels-1)
	# and palette byte / 255. Compare with their common integer denominator
	# to avoid platform float rounding choosing another color for exact ties.
	var colors: Array[Vector3i] = []
	var points: Array[Vector3i] = []
	var divisor := levels - 1
	for hex in palette_hex:
		if not Color.html_is_valid(str(hex)):
			return null
		var color := Color.html(str(hex))
		var rgb := Vector3i(roundi(color.r * 255.), roundi(color.g * 255.), roundi(color.b * 255.))
		colors.append(rgb)
		points.append(rgb * divisor)
	var width := levels * levels
	var bytes := PackedByteArray()
	bytes.resize(width * levels * 4)
	for b in levels:
		for g in levels:
			for r in levels:
				var point := Vector3i(r, g, b) * 255
				var best := 0
				var distance := (point - points[0]).length_squared()
				for i in range(1, points.size()):
					var candidate := (point - points[i]).length_squared()
					if candidate < distance:
						distance = candidate
						best = i
				var at := (r + g * levels + b * width) * 4
				var chosen := colors[best]
				bytes[at] = chosen.x
				bytes[at + 1] = chosen.y
				bytes[at + 2] = chosen.z
				bytes[at + 3] = 255
	return Image.create_from_data(width, levels, false, Image.FORMAT_RGBA8, bytes)
