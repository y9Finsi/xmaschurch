extends RefCounted
## Read-only bridge to this test game's own Runtime MCP endpoint.
var socket: WebSocketPeer
var tree: SceneTree
var _request_id := 0


func open(caller: Node) -> bool:
	tree = caller.get_tree()
	var server = caller.get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		return false
	socket = WebSocketPeer.new()
	socket.inbound_buffer_size = 6*1024*1024
	if socket.connect_to_url("ws://127.0.0.1:%d" % server._transport.get_bound_port()) != OK:
		return false
	for i in 150:
		socket.poll()
		if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
			socket.send_text(JSON.stringify({"auth":server._transport.get_token()}))
			var ack := await _receive()
			return bool(ack.get("authed", false))
		await tree.process_frame
	return false


func _receive() -> Dictionary:
	for i in 220:
		socket.poll()
		if socket.get_available_packet_count() > 0:
			var reply: Variant = JSON.parse_string(socket.get_packet().get_string_from_utf8())
			if reply is Dictionary:
				return reply
		if i % 7 == 0:
			RenderingServer.force_draw(true,0.0)
		await tree.process_frame
	return {}


func _send(method: String, params: Dictionary) -> Dictionary:
	if not socket or socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return {}
	_request_id += 1
	socket.send_text(JSON.stringify({"jsonrpc":"2.0","id":_request_id,"method":method,"params":params}))
	return (await _receive()).get("result",{})


func read_node(node: Node) -> Dictionary:
	return await _send("runtime.get_node_state",{"node_path":str(node.get_path())})


func screenshot() -> Image:
	var result := await _send("runtime.screenshot",{"image_detail":"full","image_response_mode":"inline"})
	var data := str(result.get("image_base64",""))
	var image := Image.new()
	if not data.is_empty() and image.load_png_from_buffer(Marshalls.base64_to_raw(data)) == OK:
		return image
	return null
