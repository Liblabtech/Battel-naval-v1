class_name GameRoom
extends RefCounted
## Un salon : ses membres, puis la partie en cours. Ne connaît pas le réseau :
## les messages sortants passent par `send(client_id, message)`.

const PLACE_SECONDS := 120.0
const TURN_SECONDS := 60.0
const BOT_SECONDS := 1.6

var code: String
var title: String
var team_size: int
var host_id: int
## Membres humains : client_id -> {name, team}.
var members := {}
var naval: NavalMatch
var timed := true
var bot_delay := BOT_SECONDS

var _send: Callable
var _seat_of := {}
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


func _init(room_code: String, size: int, host: int, host_name: String, send: Callable) -> void:
	code = room_code
	team_size = size
	host_id = host
	title = "Salon de " + host_name
	_send = send
	_rng.randomize()
	members[host] = {"name": host_name, "team": 0}


func in_game() -> bool:
	return naval != null


func is_full() -> bool:
	return members.size() >= team_size * 2


func summary() -> Dictionary:
	return {
		"code": code, "title": title, "size": team_size,
		"players": members.size(), "max": team_size * 2, "playing": in_game(),
	}


func join(client_id: int, player_name: String) -> void:
	var team := 0 if _team_count(0) <= _team_count(1) else 1
	members[client_id] = {"name": player_name, "team": team}
	broadcast_room()


func leave(client_id: int) -> void:
	members.erase(client_id)
	if _seat_of.has(client_id):
		# Un bot reprend la place pour que la partie continue.
		var seat: int = _seat_of[client_id]
		_seat_of.erase(client_id)
		if in_game():
			naval.seats[seat].bot = true
			naval.seats[seat].name = ("Bot " + naval.seats[seat].name).left(Protocol.MAX_NAME_LENGTH + 4)
			if naval.phase == NavalMatch.Phase.PLACING:
				_set_ready(seat)
			else:
				if naval.turn_seat == seat:
					_clock = bot_delay
				_broadcast_match({"type": "left", "seat": seat})
	if host_id == client_id and not members.is_empty():
		host_id = members.keys()[0]
	broadcast_room()


func handle(client_id: int, msg: Dictionary) -> void:
	match Protocol.text_of(msg, "t"):
		"switch_team":
			var other: int = 1 - members[client_id].team
			if not in_game() and _team_count(other) < team_size:
				members[client_id].team = other
				broadcast_room()
		"start":
			if client_id == host_id and not in_game():
				_start()
		"back_to_room":
			if client_id == host_id and in_game() and naval.phase == NavalMatch.Phase.OVER:
				naval = null
				_seat_of.clear()
				broadcast_room()
		"place", "shuffle", "ready", "move", "turn", "fire":
			if in_game() and _seat_of.has(client_id):
				_handle_action(client_id, _seat_of[client_id], msg)


func tick(delta: float) -> void:
	if not in_game() or naval.phase == NavalMatch.Phase.OVER:
		return
	var bot_turn: bool = naval.phase == NavalMatch.Phase.PLAYING and naval.seats[naval.turn_seat].bot
	if not timed and not bot_turn:
		return
	_clock -= delta
	if _clock > 0.0:
		return
	if naval.phase == NavalMatch.Phase.PLACING:
		for seat in naval.seats.size():
			_set_ready(seat)
	else:
		# Tour d'un bot, ou joueur trop lent : le jeu joue à sa place.
		_play_for(naval.turn_seat)


func broadcast_room() -> void:
	var players: Array = []
	for id: int in members:
		players.append({"name": members[id].name, "team": members[id].team, "host": id == host_id})
	for id: int in members:
		_send.call(id, {
			"t": "room", "code": code, "title": title, "size": team_size,
			"players": players, "team": members[id].team,
			"host": id == host_id, "playing": in_game(),
		})


func _start() -> void:
	var players: Array = []
	_seat_of.clear()
	for team in 2:
		var count := 0
		for id: int in members:
			if members[id].team == team:
				_seat_of[id] = players.size()
				players.append({"name": members[id].name, "team": team, "bot": false})
				count += 1
		while count < team_size:
			count += 1
			players.append({"name": "Bot %s%d" % ["AB"[team], count], "team": team, "bot": true})
	naval = NavalMatch.new(team_size, players)
	_clock = PLACE_SECONDS
	broadcast_room()
	_broadcast_match({"type": "started"})


func _handle_action(client_id: int, seat: int, msg: Dictionary) -> void:
	var ship := Protocol.int_of(msg, "ship")
	var x := Protocol.int_of(msg, "x")
	var y := Protocol.int_of(msg, "y")
	var accepted := false
	match msg.t:
		"place":
			accepted = naval.place_ship(seat, ship, x, y, Protocol.int_of(msg, "dir"))
			if accepted:
				_broadcast_match({"type": "placed", "seat": seat})
		"shuffle":
			accepted = naval.shuffle(seat)
			if accepted:
				_broadcast_match({"type": "placed", "seat": seat})
		"ready":
			accepted = _set_ready(seat)
		"move":
			accepted = _finish_action(naval.move(seat, ship, Protocol.int_of(msg, "step", 0)))
		"turn":
			accepted = _finish_action(naval.turn(seat, ship, Protocol.int_of(msg, "turn", 0)))
		"fire":
			accepted = _finish_action(naval.fire(seat, x, y))
	if not accepted:
		# L'état renvoyé remet l'affichage du joueur d'accord avec le serveur.
		_send_match(client_id, {"type": "refused"})


func _set_ready(seat: int) -> bool:
	if not naval.set_ready(seat):
		return false
	if naval.phase == NavalMatch.Phase.PLAYING:
		_reset_clock()
		_broadcast_match({"type": "battle"})
	else:
		_broadcast_match({"type": "ready", "seat": seat})
	return true


func _play_for(seat: int) -> void:
	var choice := Bot.choose(naval.view_for(seat), _rng)
	match choice.kind:
		"move":
			_finish_action(naval.move(seat, choice.ship, choice.step))
		"turn":
			_finish_action(naval.turn(seat, choice.ship, choice.turn))
		_:
			_finish_action(naval.fire(seat, choice.x, choice.y))


func _finish_action(event: Dictionary) -> bool:
	if event.is_empty():
		return false
	_reset_clock()
	_broadcast_match(event)
	return true


func _reset_clock() -> void:
	if naval.phase == NavalMatch.Phase.PLAYING:
		_clock = bot_delay if naval.seats[naval.turn_seat].bot else TURN_SECONDS


func _broadcast_match(event: Dictionary) -> void:
	for id: int in _seat_of:
		_send_match(id, event)


func _send_match(client_id: int, event: Dictionary) -> void:
	var seat: int = _seat_of[client_id]
	var visible := event
	if event.type in ["moved", "turned"] and naval.seats[event.seat].team != naval.seats[seat].team:
		# L'adversaire sait qu'un navire a bougé, mais ni lequel, ni où, ni comment.
		visible = {"type": "moved", "seat": event.seat}
	_send.call(client_id, {
		"t": "match", "event": visible, "view": naval.view_for(seat),
		"seconds": ceili(_clock) if timed else 0,
		"host": client_id == host_id,
	})


func _team_count(team: int) -> int:
	var count := 0
	for id: int in members:
		if members[id].team == team:
			count += 1
	return count
