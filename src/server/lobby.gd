class_name Lobby
extends RefCounted
## Accueil des joueurs et gestion des salons. Indépendant du transport : le
## serveur en ligne et le mode entraînement local utilisent la même classe.

const MAX_ROOMS := 200
const CODE_LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ"

## client_id -> {name, room} ; room vaut "" hors salon.
var clients := {}
## code -> GameRoom
var rooms := {}
var timed := true
var bot_delay := GameRoom.BOT_SECONDS

var _send: Callable


func _init(send: Callable) -> void:
	_send = send


func disconnect_client(client_id: int) -> void:
	if clients.has(client_id):
		_leave_room(client_id)
		clients.erase(client_id)


func tick(delta: float) -> void:
	for room: GameRoom in rooms.values():
		room.tick(delta)


func handle(client_id: int, msg: Dictionary) -> void:
	var type := Protocol.text_of(msg, "t")
	if type == "hello":
		if Protocol.int_of(msg, "version") != Protocol.VERSION:
			_error(client_id, "Version du jeu différente de celle du serveur.")
		elif not clients.has(client_id):
			var player_name := Protocol.clean_name(Protocol.text_of(msg, "name"))
			clients[client_id] = {"name": player_name, "room": ""}
			_send.call(client_id, {"t": "welcome", "name": player_name})
			_send_rooms(client_id)
		return
	if not clients.has(client_id):
		return
	var room: GameRoom = rooms.get(clients[client_id].room)
	match type:
		"list":
			_send_rooms(client_id)
		"create":
			if room == null:
				_create(client_id, Protocol.int_of(msg, "size"))
		"join":
			if room == null:
				_join(client_id, Protocol.text_of(msg, "code").to_upper().strip_edges())
		"leave":
			_leave_room(client_id)
			_send_rooms(client_id)
		_:
			if room != null:
				room.handle(client_id, msg)


func _create(client_id: int, size: int) -> void:
	if not NavalMatch.CONFIGS.has(size):
		return _error(client_id, "Taille d'équipe inconnue.")
	if rooms.size() >= MAX_ROOMS:
		return _error(client_id, "Le serveur est plein, réessaie plus tard.")
	var code := _new_code()
	var room := GameRoom.new(code, size, client_id, clients[client_id].name, _send)
	room.timed = timed
	room.bot_delay = bot_delay
	rooms[code] = room
	clients[client_id].room = code
	room.broadcast_room()


func _join(client_id: int, code: String) -> void:
	var room: GameRoom = rooms.get(code)
	if room == null:
		return _error(client_id, "Ce salon n'existe pas.")
	if room.in_game():
		return _error(client_id, "La partie a déjà commencé.")
	if room.is_full():
		return _error(client_id, "Ce salon est complet.")
	clients[client_id].room = code
	room.join(client_id, clients[client_id].name)


func _leave_room(client_id: int) -> void:
	var code: String = clients[client_id].room
	clients[client_id].room = ""
	if not rooms.has(code):
		return
	rooms[code].leave(client_id)
	if rooms[code].members.is_empty():
		rooms.erase(code)


func _send_rooms(client_id: int) -> void:
	var list: Array = []
	for room: GameRoom in rooms.values():
		if not room.in_game() and not room.is_full() and list.size() < 50:
			list.append(room.summary())
	_send.call(client_id, {"t": "rooms", "rooms": list})


func _error(client_id: int, text: String) -> void:
	_send.call(client_id, {"t": "error", "text": text})


func _new_code() -> String:
	while true:
		var code := ""
		for i in 4:
			code += CODE_LETTERS[randi() % CODE_LETTERS.length()]
		if not rooms.has(code):
			return code
	return ""
