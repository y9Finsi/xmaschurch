@tool
extends RefCounted
## The single shape every ItchApiClient call returns.
##
## Collapsing transport errors, HTTP status codes and JSON parse failures into
## one classified value means the UI has exactly one thing to branch on.

enum ErrorKind {
	NONE,
	NO_KEY,
	UNAUTHORIZED,
	FORBIDDEN,
	NOT_FOUND,
	RATE_LIMITED,
	SERVER,
	NETWORK,
	PARSE,
	CANCELLED,
}

var ok: bool = false
var http_code: int = 0
var data: Variant = null
var error_kind: ErrorKind = ErrorKind.NONE
var message: String = ""
## Set when a paginated fetch failed partway but still has usable results.
var is_partial: bool = false


## True when the problem is the API key rather than the request.
func is_auth_problem() -> bool:
	return error_kind == ErrorKind.NO_KEY \
		or error_kind == ErrorKind.UNAUTHORIZED \
		or error_kind == ErrorKind.FORBIDDEN
