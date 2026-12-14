@tool
extends RefCounted
## One queued HTTP request.
##
## Handed back by ItchHttpQueue.enqueue(); callers `await task.finished`. It is
## a RefCounted rather than a Node so it stays alive even if the node that
## requested it is freed mid-flight — which happens whenever the user disables
## the plugin during a download.

## Emitted exactly once, whether the request succeeded, failed or was cancelled.
signal finished(task: RefCounted)
## Emitted while a body is streaming in. `total` is -1 when the server sent no
## Content-Length (chunked transfer), which the UI renders as an indeterminate bar.
signal progress(downloaded: int, total: int)

# --- Request ---------------------------------------------------------------

var url: String = ""
var headers: PackedStringArray = PackedStringArray()
var method: int = HTTPClient.METHOD_GET
## When non-empty the body is streamed to this absolute path instead of memory.
var download_path: String = ""
## Higher runs first. Used to let a user-initiated action jump a cover-art backlog.
var priority: int = 0
var attempt: int = 0

# --- Result ----------------------------------------------------------------

var result: int = -1
var response_code: int = 0
var response_headers: PackedStringArray = PackedStringArray()
var body: PackedByteArray = PackedByteArray()
var cancelled: bool = false
var is_done: bool = false


func cancel() -> void:
	cancelled = true


## True when the transport succeeded and the server returned a 2xx.
func is_ok() -> bool:
	return not cancelled and result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300


## Parses the body as JSON. Returns null on malformed input.
func json() -> Variant:
	var text: String = body.get_string_from_utf8()
	if text.is_empty():
		return null
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK:
		return null
	return parser.data


## First 200 characters of the body, for error logging. Callers must still run
## the result through ItchSettings.redact().
func body_excerpt() -> String:
	return body.get_string_from_utf8().substr(0, 200)
