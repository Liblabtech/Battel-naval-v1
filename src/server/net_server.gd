class_name NetServer
extends Node
## Serveur WebSocket. Un seul port TCP à ouvrir ; fonctionne derrière un
## proxy inverse (nginx, Caddy, Traefik) pour avoir du TLS (wss://).

const MAX_CLIENTS := 300
const HANDSHAKE_SECONDS := 10.0
const MAX_MESSAGES_PER_SECOND := 20.0

var lobby: Lobby
var _tcp := TCPServer.new()
## client_id -> {socket, age, budget}
var _peers := {}
var _next_id := 1


func start(port: int) -> Error:
	lobby = Lobby.new(_send)
	var error := _tcp.listen(port)
	if error != OK:
		printerr("Impossible d'écouter sur le port %d : %s" % [port, error_string(error)])
		return error
	Engine.max_fps = 30
	print("Serveur Bataille navale prêt sur le port %d" % port)
	return OK


func _process(delta: float) -> void:
	while _tcp.is_connection_available():
		_accept(_tcp.take_connection())
	for id: int in _peers.keys():
		_poll(id, delta)
	lobby.tick(delta)


func _accept(stream: StreamPeerTCP) -> void:
	if _peers.size() >= MAX_CLIENTS:
		stream.disconnect_from_host()
		return
	var socket := WebSocketPeer.new()
	socket.inbound_buffer_size = Protocol.MAX_MESSAGE_BYTES * 4
	socket.outbound_buffer_size = 1 << 18
	socket.max_queued_packets = 64
	socket.heartbeat_interval = 20.0
	if socket.accept_stream(stream) == OK:
		_peers[_next_id] = {"socket": socket, "age": 0.0, "budget": MAX_MESSAGES_PER_SECOND}
		_next_id += 1


func _poll(id: int, delta: float) -> void:
	var peer: Dictionary = _peers[id]
	var socket: WebSocketPeer = peer.socket
	socket.poll()
	peer.age += delta
	peer.budget = minf(peer.budget + delta * MAX_MESSAGES_PER_SECOND, MAX_MESSAGES_PER_SECOND)
	match socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			while socket.get_available_packet_count() > 0:
				var packet := socket.get_packet()
				peer.budget -= 1.0
				if peer.budget < 0.0 or packet.size() > Protocol.MAX_MESSAGE_BYTES:
					socket.close(1008, "Trop de messages")
					return
				if socket.was_string_packet():
					lobby.handle(id, Protocol.decode(packet.get_string_from_utf8()))
			if peer.age > HANDSHAKE_SECONDS and not lobby.clients.has(id):
				socket.close(1008, "Pas de présentation")
		WebSocketPeer.STATE_CONNECTING:
			if peer.age > HANDSHAKE_SECONDS:
				_peers.erase(id)
		WebSocketPeer.STATE_CLOSED:
			_peers.erase(id)
			lobby.disconnect_client(id)


func _send(id: int, msg: Dictionary) -> void:
	if _peers.has(id) and _peers[id].socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_peers[id].socket.send_text(JSON.stringify(msg))


func _exit_tree() -> void:
	_tcp.stop()
