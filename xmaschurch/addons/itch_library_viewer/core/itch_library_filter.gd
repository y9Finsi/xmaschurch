@tool
extends RefCounted
## Pure search / filter / sort over the cached library.
##
## Every function here takes arrays and returns arrays with no side effects and
## no editor dependencies, which is what lets the headless smoke test check the
## matching semantics against synthetic data.

enum SortMode {
	TITLE,
	RECENTLY_ADDED,
	RECENTLY_UPDATED,
	AUTHOR,
}

## Sentinel for "don't filter by classification".
const ANY_CLASSIFICATION: String = "all"


# --- Field accessors -------------------------------------------------------
# itch.io omits fields freely, so every read goes through a default.

static func game_of(entry: Dictionary) -> Dictionary:
	var game: Variant = entry.get("game", null)
	return game if game is Dictionary else {}


static func game_id_of(entry: Dictionary) -> int:
	var game: Dictionary = game_of(entry)
	return int(game.get("id", entry.get("game_id", 0)))


## The owned-key id, which itch.io calls download_key_id everywhere else.
static func download_key_id_of(entry: Dictionary) -> int:
	return int(entry.get("id", 0))


static func title_of(entry: Dictionary) -> String:
	var title: String = str(game_of(entry).get("title", "")).strip_edges()
	return title if not title.is_empty() else "Untitled"


static func author_of(entry: Dictionary) -> String:
	var user: Variant = game_of(entry).get("user", null)
	if not (user is Dictionary):
		return ""
	var author: Dictionary = user as Dictionary
	var display: String = str(author.get("display_name", "")).strip_edges()
	return display if not display.is_empty() else str(author.get("username", "")).strip_edges()


static func classification_of(entry: Dictionary) -> String:
	return str(game_of(entry).get("classification", "")).strip_edges()


static func short_text_of(entry: Dictionary) -> String:
	return str(game_of(entry).get("short_text", ""))


static func traits_of(entry: Dictionary) -> Array:
	var traits: Variant = game_of(entry).get("traits", null)
	return traits if traits is Array else []


## Prefers the still image: itch.io covers are often animated GIFs, which make
## for a noisy grid and decode to a single frame anyway.
static func cover_url_of(entry: Dictionary) -> String:
	var game: Dictionary = game_of(entry)
	var still: String = str(game.get("still_cover_url", "")).strip_edges()
	if not still.is_empty():
		return still
	return str(game.get("cover_url", "")).strip_edges()


static func page_url_of(entry: Dictionary) -> String:
	return str(game_of(entry).get("url", "")).strip_edges()


# --- Filtering -------------------------------------------------------------

## Filters and sorts in one pass. `platforms` is a list of trait ids; empty
## means "any platform", which is the default because most asset packs carry no
## platform traits at all and would otherwise vanish from the grid.
static func apply(entries: Array[Dictionary], query: String, classification: String,
		platforms: Array[String], sort_mode: SortMode) -> Array[Dictionary]:
	var tokens: PackedStringArray = tokenize(query)
	var out: Array[Dictionary] = []

	for entry: Dictionary in entries:
		if classification != ANY_CLASSIFICATION and classification_of(entry) != classification:
			continue
		if not platforms.is_empty() and not _matches_platform(entry, platforms):
			continue
		if not tokens.is_empty() and not _matches_tokens(entry, tokens):
			continue
		out.append(entry)

	return sort_entries(out, sort_mode)


## Splits a query into lowercase tokens. All tokens must match (AND), so
## "tiles pixel" narrows rather than widens.
static func tokenize(query: String) -> PackedStringArray:
	var tokens: PackedStringArray = PackedStringArray()
	for raw: String in query.strip_edges().to_lower().split(" ", false):
		if not raw.is_empty():
			tokens.append(raw)
	return tokens


static func _matches_tokens(entry: Dictionary, tokens: PackedStringArray) -> bool:
	var haystack: String = "%s\n%s\n%s" % [title_of(entry), author_of(entry), short_text_of(entry)]
	haystack = haystack.to_lower()
	for token: String in tokens:
		if not haystack.contains(token):
			return false
	return true


static func _matches_platform(entry: Dictionary, platforms: Array[String]) -> bool:
	var traits: Array = traits_of(entry)
	for wanted: String in platforms:
		if traits.has(wanted):
			return true
	return false


# --- Sorting ---------------------------------------------------------------

static func sort_entries(entries: Array[Dictionary], sort_mode: SortMode) -> Array[Dictionary]:
	var out: Array[Dictionary] = entries.duplicate()
	match sort_mode:
		SortMode.RECENTLY_ADDED:
			out.sort_custom(_compare_recently_added)
		SortMode.RECENTLY_UPDATED:
			out.sort_custom(_compare_recently_updated)
		SortMode.AUTHOR:
			out.sort_custom(_compare_author)
		_:
			out.sort_custom(_compare_title)
	return out


static func _compare_title(a: Dictionary, b: Dictionary) -> bool:
	return title_of(a).naturalnocasecmp_to(title_of(b)) < 0


static func _compare_author(a: Dictionary, b: Dictionary) -> bool:
	var cmp: int = author_of(a).naturalnocasecmp_to(author_of(b))
	if cmp != 0:
		return cmp < 0
	return _compare_title(a, b)


## itch.io timestamps are fixed-width ISO-8601, so a string compare orders them
## correctly without the cost of parsing several hundred dates per keystroke.
static func _compare_recently_added(a: Dictionary, b: Dictionary) -> bool:
	var ta: String = str(a.get("created_at", ""))
	var tb: String = str(b.get("created_at", ""))
	if ta == tb:
		return _compare_title(a, b)
	return ta > tb


static func _compare_recently_updated(a: Dictionary, b: Dictionary) -> bool:
	var ta: String = _updated_stamp(a)
	var tb: String = _updated_stamp(b)
	if ta == tb:
		return _compare_title(a, b)
	return ta > tb


static func _updated_stamp(entry: Dictionary) -> String:
	var game: Dictionary = game_of(entry)
	for key: String in ["published_at", "created_at"]:
		var value: String = str(game.get(key, "")).strip_edges()
		if not value.is_empty():
			return value
	return ""


# --- Aggregates ------------------------------------------------------------

## classification id -> count, for the filter dropdown labels. An empty
## classification is bucketed as "other" so the counts always sum to the total.
static func count_by_classification(entries: Array[Dictionary]) -> Dictionary:
	var counts: Dictionary = {}
	for entry: Dictionary in entries:
		var id: String = classification_of(entry)
		if id.is_empty():
			id = "other"
		counts[id] = int(counts.get(id, 0)) + 1
	return counts
