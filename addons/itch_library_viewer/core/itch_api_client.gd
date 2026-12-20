@tool
extends Node
## Typed async wrapper over the itch.io server-side API.
##
## Every method awaits and returns an ItchApiResult, so callers never touch
## HTTP status codes directly. Uses no editor APIs, so the headless smoke test
## can drive it.

const ItchConst = preload("res://addons/itch_library_viewer/core/itch_const.gd")
const ItchApiResult = preload("res://addons/itch_library_viewer/core/itch_api_result.gd")
const ItchHttpQueue = preload("res://addons/itch_library_viewer/core/itch_http_queue.gd")
const ItchSettings = preload("res://addons/itch_library_viewer/core/itch_settings.gd")

## Emitted after each page of a fetch_all_owned_keys() run, for progress copy.
signal owned_keys_page_loaded(page: int, loaded_so_far: int)

var _queue: ItchHttpQueue = null
var _settings: ItchSettings = null


## Wired by ItchServices once its children are ready.
func configure(queue: ItchHttpQueue, settings: ItchSettings) -> void:
	_queue = queue
	_settings = settings


# --- Public API ------------------------------------------------------------

## GET /profile — validates the key and yields the authenticated user.
func fetch_profile() -> ItchApiResult:
	var res: ItchApiResult = await _get_json(ItchConst.EP_PROFILE)
	if not res.ok:
		return res
	var user: Variant = (res.data as Dictionary).get("user", null)
	if not (user is Dictionary):
		return _fail(ItchApiResult.ErrorKind.PARSE, "Profile response had no 'user' object.", res.http_code)
	return _ok(user)


## GET /credentials/info — the key's scopes, used to explain a 403.
func fetch_credentials_info() -> ItchApiResult:
	return await _get_json(ItchConst.EP_CREDENTIALS_INFO)


## GET /profile/owned-keys?page=N — one page of the library.
func fetch_owned_keys_page(page: int) -> ItchApiResult:
	var res: ItchApiResult = await _get_json(ItchConst.EP_OWNED_KEYS, {"page": page})
	if not res.ok:
		return res
	var keys: Variant = (res.data as Dictionary).get("owned_keys", null)
	if not (keys is Array):
		return _fail(ItchApiResult.ErrorKind.PARSE, "Owned-keys response had no 'owned_keys' array.", res.http_code)
	return _ok(keys)


## Walks every page of the library. Each iteration awaits one queued request,
## so the editor keeps rendering between pages. Returns an Array[Dictionary].
##
## If a page fails after some have loaded, the partial result is returned with
## `is_partial` set rather than throwing away what we already have.
func fetch_all_owned_keys() -> ItchApiResult:
	var all: Array[Dictionary] = []
	var page: int = 1

	while page <= ItchConst.MAX_PAGES:
		var res: ItchApiResult = await fetch_owned_keys_page(page)
		if not is_instance_valid(self):
			return _fail(ItchApiResult.ErrorKind.CANCELLED, "Cancelled.", 0)
		if not res.ok:
			if all.is_empty():
				return res
			res.data = all
			res.is_partial = true
			return res

		var batch: Array = res.data as Array
		if batch.is_empty():
			break
		for entry: Variant in batch:
			if entry is Dictionary:
				all.append(entry)

		owned_keys_page_loaded.emit(page, all.size())

		# A short page means this was the last one; saves a wasted round trip.
		if batch.size() < ItchConst.PER_PAGE:
			break
		page += 1

	return _ok(all)


## GET /games/{id}/uploads?download_key_id=… — the downloadable files.
func fetch_uploads(game_id: int, download_key_id: int) -> ItchApiResult:
	var path: String = ItchConst.EP_GAME_UPLOADS % game_id
	var res: ItchApiResult = await _get_json(path, {"download_key_id": download_key_id})
	if not res.ok:
		return res
	var uploads: Variant = (res.data as Dictionary).get("uploads", null)
	if not (uploads is Array):
		return _fail(ItchApiResult.ErrorKind.PARSE, "Uploads response had no 'uploads' array.", res.http_code)
	return _ok(uploads)


## Builds the download URL for an upload.
##
## The API key goes in the query string and NO Authorization header is sent:
## this endpoint 302s to a third-party CDN host (*.itch.zone), and HTTPRequest
## re-sends its headers to the redirect target, which would hand the user's
## personal key to that CDN's access logs. itch.io drops the query string when
## building the redirect, so the key stops at api.itch.io.
##
## Never log the return value — run it through ItchSettings.redact() first.
func build_download_url(upload_id: int, download_key_id: int) -> String:
	var query: Dictionary = {
		"download_key_id": download_key_id,
		"api_key": _api_key(),
	}
	return ItchConst.API_BASE + (ItchConst.EP_UPLOAD_DOWNLOAD % upload_id) + _query_string(query)


# --- Internals -------------------------------------------------------------

func _api_key() -> String:
	if not is_instance_valid(_settings):
		return ""
	return _settings.get_api_key()


func _auth_headers() -> PackedStringArray:
	return PackedStringArray([
		"Authorization: Bearer %s" % _api_key(),
		"Accept: application/json",
		"User-Agent: %s" % ItchConst.USER_AGENT,
	])


func _query_string(params: Dictionary) -> String:
	if params.is_empty():
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for key: Variant in params:
		parts.append("%s=%s" % [str(key).uri_encode(), str(params[key]).uri_encode()])
	return "?" + "&".join(parts)


## Issues an authenticated GET and demultiplexes the outcome. This is the one
## place transport results, status codes and JSON parsing are interpreted.
func _get_json(path: String, params: Dictionary = {}) -> ItchApiResult:
	if not is_instance_valid(_queue):
		return _fail(ItchApiResult.ErrorKind.NETWORK, "HTTP queue unavailable.", 0)
	if _api_key().is_empty():
		return _fail(ItchApiResult.ErrorKind.NO_KEY, "No itch.io API key configured.", 0)

	var url: String = ItchConst.API_BASE + path + _query_string(params)
	var task: RefCounted = _queue.enqueue(url, _auth_headers())
	await task.finished

	if task.cancelled:
		return _fail(ItchApiResult.ErrorKind.CANCELLED, "Request cancelled.", 0)

	if task.result != HTTPRequest.RESULT_SUCCESS:
		return _fail(ItchApiResult.ErrorKind.NETWORK, _transport_message(task.result), 0)

	var code: int = task.response_code
	if code < 200 or code >= 300:
		return _fail(_kind_for_status(code), _status_message(code, task), code)

	var parsed: Variant = task.json()
	if not (parsed is Dictionary):
		var excerpt: String = task.body_excerpt()
		if is_instance_valid(_settings):
			excerpt = _settings.redact(excerpt)
		push_error("[itch] Malformed JSON from %s: %s" % [path, excerpt])
		return _fail(ItchApiResult.ErrorKind.PARSE, "itch.io returned a response we couldn't read.", code)

	return _ok(parsed, code)


func _kind_for_status(code: int) -> ItchApiResult.ErrorKind:
	match code:
		401:
			return ItchApiResult.ErrorKind.UNAUTHORIZED
		403:
			return ItchApiResult.ErrorKind.FORBIDDEN
		404:
			return ItchApiResult.ErrorKind.NOT_FOUND
		429:
			return ItchApiResult.ErrorKind.RATE_LIMITED
	if code >= 500:
		return ItchApiResult.ErrorKind.SERVER
	return ItchApiResult.ErrorKind.NETWORK


func _status_message(code: int, task: RefCounted) -> String:
	match code:
		401:
			return "itch.io rejected that API key (401). Make sure it is a personal API key from %s — OAuth tokens are not accepted." % ItchConst.API_KEYS_URL
		403:
			return "That key exists but lacks the required scope (403)."
		404:
			return "Not found (404). The game or upload may no longer be available."
		429:
			return "itch.io is rate limiting us (429). Try again shortly."
	if code >= 500:
		return "itch.io is having trouble (%d). Try again shortly." % code
	var detail: String = task.body_excerpt().strip_edges()
	if is_instance_valid(_settings):
		detail = _settings.redact(detail)
	if detail.is_empty():
		return "Unexpected response from itch.io (%d)." % code
	return "Unexpected response from itch.io (%d): %s" % [code, detail]


func _transport_message(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "Couldn't resolve api.itch.io — check your internet connection."
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Couldn't reach api.itch.io — check your internet connection."
		HTTPRequest.RESULT_TIMEOUT:
			return "The request to itch.io timed out."
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "TLS handshake with itch.io failed."
	return "Network request failed (code %d)." % result


func _ok(data: Variant, code: int = 200) -> ItchApiResult:
	var res: ItchApiResult = ItchApiResult.new()
	res.ok = true
	res.data = data
	res.http_code = code
	return res


func _fail(kind: ItchApiResult.ErrorKind, message: String, code: int) -> ItchApiResult:
	var res: ItchApiResult = ItchApiResult.new()
	res.ok = false
	res.error_kind = kind
	res.message = message
	res.http_code = code
	return res
