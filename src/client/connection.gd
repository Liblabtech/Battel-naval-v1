class_name Connection
extends Node
## Lien du joueur avec un serveur : en ligne (WebSocket) ou local (entraînement).
## Le reste du client ne voit pas la différence.

signal opened
signal closed(reason: String)
signal received(msg: Dictionary)

const CONNECT_SECONDS := 8.0

var _socket: WebSocketPeer
var _local: Lobby
var _is_open := false
var _age := 0.0


func open_online(address: String) -> void:
	close()
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 1 << 18
	_socket.max_queued_packets = 1024
	_socket.heartbeat_interval = 20.0
	_age = 0.0
	if _socket.connect_to_url(to_url(address)) != OK:
		_socket = null
		closed.emit("Adresse de serveur invalide.")


func open_local() -> void:
	close()
	_local = Lobby.new(func(_id: int, msg: Dictionary) -> void: _emit_later.call_deferred(msg))
	_local.timed = false
	opened.emit()


func close() -> void:
	if _socket != null:
		_socket.close()
	_socket = null
	_local = null
	_is_open = false


func is_active() -> bool:
	return _socket != null or _local != null


func send(msg: Dictionary) -> void:
	if _local != null:
		_local.handle(1, Protocol.decode(JSON.stringify(msg)))
	elif _is_open:
		_socket.send_text(JSON.stringify(msg))


## Accepte « exemple.fr », « 1.2.3.4:7777 » ou une URL ws:// / wss:// complète.
static func to_url(address: String) -> String:
	var text := address.strip_edges()
	if "://" in text:
		return text
	if ":" not in text:
		text += ":%d" % Protocol.DEFAULT_PORT
	return "ws://" + text


func _emit_later(msg: Dictionary) -> void:
	if _local != null:
		received.emit(Protocol.decode(JSON.stringify(msg)))


func _process(delta: float) -> void:
	if _local != null:
		_local.tick(delta)
	if _socket == null:
		return
	var socket := _socket
	socket.poll()
	match socket.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_age += delta
			if _age > CONNECT_SECONDS:
				close()
				closed.emit("Le serveur ne répond pas.")
		WebSocketPeer.STATE_OPEN:
			if not _is_open:
				_is_open = true
				opened.emit()
			while _socket == socket and socket.get_available_packet_count() > 0:
				received.emit(Protocol.decode(socket.get_packet().get_string_from_utf8()))
		WebSocketPeer.STATE_CLOSED:
			var was_open := _is_open
			close()
			closed.emit("Connexion au serveur perdue." if was_open else "Impossible de joindre le serveur.")
