extends SceneTree
## Tests sans affichage : godot --headless --script tests/run_tests.gd

const PORT := 17777

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_placement()
	_test_move_or_fire()
	_test_move_limits()
	_test_damage_follows_ship()
	_test_turn_order()
	_test_hidden_information()
	_test_bots_finish_games()
	_test_lobby()
	_test_bad_messages()
	await _test_network()
	print("%d vérifications, %d échec(s)" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("ÉCHEC : " + label)


func new_match(size: int, rng_seed := 1, bots := false) -> NavalMatch:
	var players: Array = []
	for team in 2:
		for i in size:
			players.append({"name": "J%d%d" % [team, i], "team": team, "bot": bots})
	return NavalMatch.new(size, players, rng_seed)


## Partie 1v1 prête à jouer, avec les navires rangés en lignes connues.
func arranged() -> NavalMatch:
	var game := new_match(1)
	for ship in game.ships:
		ship.x = 2
		ship.y = (ship.id % 5) * 2
		ship.dir = 0
	game.set_ready(0)
	game.set_ready(1)
	return game


func _test_placement() -> void:
	for size: int in NavalMatch.CONFIGS:
		for rng_seed in 30:
			var game := new_match(size, rng_seed)
			for team in 2:
				var seen := {}
				var total := 0
				for ship: Dictionary in game.team_ships(team):
					for cell in NavalMatch.cells_at(ship.x, ship.y, ship.dir, ship.len):
						seen[cell] = true
						total += 1
						if cell.x < 0 or cell.y < 0 or cell.x >= game.grid or cell.y >= game.grid:
							check(false, "navire hors de la grille")
				check(seen.size() == total, "navires superposés en %dv%d" % [size, size])
	var game := new_match(1)
	check(not game.place_ship(0, 0, 8, 0, 0), "placement hors grille refusé")
	check(not game.place_ship(0, 5, 0, 0, 0), "placement d'un navire adverse refusé")
	check(game.shuffle(0), "mélange accepté")
	game.set_ready(0)
	check(not game.shuffle(0), "plus de mélange une fois prêt")


func _test_move_or_fire() -> void:
	var game := arranged()
	var seat := game.turn_seat
	var ship: Dictionary = game.ships[seat * 5]
	check(game.fire(1 - seat, 0, 0).is_empty(), "tir hors de son tour refusé")
	check(not game.move(seat, ship.id, 2).is_empty(), "avancer de 2 accepté")
	check(ship.x == 4, "le navire a avancé de 2")
	check(game.fire(seat, 0, 0).is_empty(), "impossible de tirer après avoir bougé")
	check(game.turn_seat == 1 - seat, "c'est à l'adversaire")
	check(not game.fire(1 - seat, 0, 9).is_empty(), "l'adversaire tire")
	check(game.move(1 - seat, (1 - seat) * 5, 1).is_empty(), "impossible de bouger après avoir tiré")


func _test_move_limits() -> void:
	var game := arranged()
	var seat := game.turn_seat
	var ship: Dictionary = game.ships[seat * 5]
	check(game.move(seat, ship.id, 3).is_empty(), "3 cases refusé")
	check(game.move(seat, ship.id, 0).is_empty(), "0 case refusé")
	check(game.move(seat, (1 - seat) * 5, 1).is_empty(), "navire adverse refusé")
	ship.x = 5
	check(game.move(seat, ship.id, 1).is_empty(), "sortie de grille refusée")
	ship.x = 0
	var blocker: Dictionary = game.ships[seat * 5 + 4]
	blocker.x = 5
	blocker.y = ship.y
	check(game.move(seat, ship.id, 1).is_empty(), "collision refusée")
	blocker.x = 6
	check(game.move(seat, ship.id, 2).is_empty(), "collision à 2 cases refusée")
	check(not game.move(seat, ship.id, 1).is_empty(), "1 case libre acceptée")
	check(NavalMatch.forward(1) == Vector2i(0, -1), "un navire vertical avance vers le haut")


func _test_damage_follows_ship() -> void:
	var game := arranged()
	var shooter := game.turn_seat
	var other := 1 - shooter
	var target: Dictionary = game.ships[other * 5 + 4]  # longueur 2, cases (2,8) (3,8)
	check(game.fire(shooter, 2, 8).result == "hit", "touché")
	check(not game.move(other, target.id, 2).is_empty(), "un navire touché peut bouger")
	check(game.fire(shooter, 3, 8).result == "miss", "il a esquivé")
	game.fire(other, 9, 9)
	check(game.fire(shooter, 4, 8).result == "again", "l'avarie a suivi le navire")
	game.fire(other, 9, 9)
	var event := game.fire(shooter, 5, 8)
	check(event.result == "sunk" and event.len == 2, "coulé")
	check(not NavalMatch.can_move(target, 1, game.team_ships(target.team), 10), "une épave ne bouge plus")


func _test_turn_order() -> void:
	var game := new_match(3)
	for seat in 6:
		game.set_ready(seat)
	var order: Array[int] = []
	for i in 6:
		order.append(game.turn_seat)
		game.fire(game.turn_seat, 0, 0)
	for i in 5:
		check(game.seats[order[i]].team != game.seats[order[i + 1]].team, "les équipes alternent")
	var unique := order.duplicate()
	unique.sort()
	check(str(unique) == "[0, 1, 2, 3, 4, 5]", "chacun joue une fois par tour de table")
	var lost := order[2]
	for ship in game.ships:
		if ship.seat == lost:
			ship.hits.fill(true)
	for i in 12:
		check(game.turn_seat != lost, "un joueur sans navire est sauté")
		game.fire(game.turn_seat, 0, 0)


func _test_hidden_information() -> void:
	var game := new_match(2)
	for seat in 4:
		game.set_ready(seat)
	var view := game.view_for(0)
	check(view.enemy_ships.is_empty(), "aucun navire ennemi visible")
	check(view.ships.all(func(s: Dictionary) -> bool: return s.team == view.team), "seulement son équipe")
	view.ships[0].hits[0] = true
	check(not game.ships[0].hits[0], "la vue est une copie")


func _test_bots_finish_games() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for size: int in NavalMatch.CONFIGS:
		var turns: Array[int] = []
		for rng_seed in 6:
			var game := new_match(size, rng_seed)
			for seat in size * 2:
				game.set_ready(seat)
			while game.phase == NavalMatch.Phase.PLAYING and game.turn_no < 3000:
				var seat := game.turn_seat
				var choice := Bot.choose(game.view_for(seat), rng)
				var event := {}
				if choice.kind == "move":
					event = game.move(seat, choice.ship, choice.step)
				else:
					event = game.fire(seat, choice.x, choice.y)
				if event.is_empty():
					check(false, "un bot a joué un coup interdit : %s" % choice)
					return
			check(game.phase == NavalMatch.Phase.OVER, "partie %dv%d terminée" % [size, size])
			turns.append(game.turn_no)
		print("  %dv%d entre bots, nombre de tours : %s" % [size, size, turns])


func _test_lobby() -> void:
	var inbox := {}
	var lobby := Lobby.new(func(id: int, msg: Dictionary) -> void:
		inbox.get_or_add(id, []).append(msg))
	for id in 5:
		lobby.handle(id, {"t": "hello", "version": Protocol.VERSION, "name": "P%d" % id})
	lobby.handle(0, {"t": "create", "size": 4})
	check(lobby.rooms.is_empty(), "pas de 4 contre 4")
	lobby.handle(0, {"t": "create", "size": 2})
	var code: String = lobby.rooms.keys()[0]
	for id in range(1, 5):
		lobby.handle(id, {"t": "join", "code": code})
	var room: GameRoom = lobby.rooms[code]
	check(room.members.size() == 4, "4 joueurs maximum en 2v2")
	check(inbox[4].back().t == "error", "le 5e est refusé")
	lobby.handle(1, {"t": "start"})
	check(not room.in_game(), "seul l'hôte lance la partie")
	lobby.handle(0, {"t": "start"})
	check(room.in_game(), "partie lancée")
	for id in 4:
		lobby.handle(id, {"t": "ready"})
	check(room.naval.phase == NavalMatch.Phase.PLAYING, "bataille commencée")

	# Un déplacement ne doit rien révéler à l'équipe adverse.
	var mover := -1
	for guard in 40:
		var seat := room.naval.turn_seat
		mover = room._seat_of.find_key(seat)
		var moved := false
		for ship: Dictionary in room.naval.ships:
			if ship.seat == seat and NavalMatch.can_move(ship, 1, room.naval.team_ships(ship.team), room.naval.grid):
				lobby.handle(mover, {"t": "move", "ship": ship.id, "step": 1})
				moved = true
				break
		if moved:
			break
		lobby.handle(mover, {"t": "fire", "x": 0, "y": 0})
	for id in 4:
		var event: Dictionary = inbox[id].back().event
		var ally: bool = room.members[id].team == room.members[mover].team
		check(event.type == "moved" and event.has("ship") == ally, "déplacement ennemi masqué")

	lobby.disconnect_client(0)
	check(room.host_id != 0, "l'hôte est remplacé")
	check(room.naval.seats.filter(func(s: Dictionary) -> bool: return s.bot).size() == 1, "un bot remplace l'absent")
	var before := room.naval.turn_no
	for i in 200:
		lobby.tick(1.0)
	check(room.naval.turn_no > before, "la partie avance même si personne ne joue")
	for id in range(1, 5):
		lobby.disconnect_client(id)
	check(lobby.rooms.is_empty(), "le salon vide est supprimé")


func _test_bad_messages() -> void:
	var lobby := Lobby.new(func(_id: int, _msg: Dictionary) -> void: pass)
	lobby.handle(1, {"t": "create", "size": 1})
	check(lobby.rooms.is_empty(), "il faut se présenter d'abord")
	lobby.handle(1, {"t": "hello", "version": 1.0, "name": ["x"]})
	lobby.handle(1, {"t": "create", "size": 1.0})
	lobby.handle(1, {"t": "start"})
	for bad: Variant in [null, "a", [], {}, 1e300, INF, -1, 2.5, 99999]:
		for type: String in ["place", "move", "fire", "join", "create", "ready", "hello"]:
			lobby.handle(1, {"t": type, "ship": bad, "x": bad, "y": bad, "dir": bad, "step": bad, "size": bad, "code": bad})
		lobby.handle(1, {"t": bad})
	check(lobby.rooms.size() == 1, "les messages absurdes sont ignorés")
	check(Protocol.decode("[1,2").is_empty() and Protocol.decode("[]").is_empty(), "JSON invalide ignoré")
	check(Protocol.clean_name("  \n ") == "Capitaine", "nom vide remplacé")


## Six vrais clients WebSocket jouent un 3v3 complet contre le vrai serveur.
func _test_network() -> void:
	var server := NetServer.new()
	root.add_child(server)
	check(server.start(PORT) == OK, "le serveur écoute")
	Engine.max_fps = 60
	var state := {"code": "", "over": 0, "errors": 0}
	var rng := RandomNumberGenerator.new()
	var links: Array[Connection] = []
	for i in 6:
		var link := Connection.new()
		links.append(link)
		root.add_child(link)
		link.opened.connect(func() -> void:
			link.send({"t": "hello", "version": Protocol.VERSION, "name": "Réseau %d" % i}))
		link.received.connect(func(msg: Dictionary) -> void:
			match msg.t:
				"error":
					state.errors += 1
				"room":
					state.code = msg.code
					if msg.host and msg.players.size() == 6 and not msg.playing:
						link.send({"t": "start"})
				"match":
					var view: Dictionary = msg.view
					if msg.event.type == "started":
						link.send({"t": "ready"})
					elif view.phase == NavalMatch.Phase.OVER:
						state.over += 1
					elif view.phase == NavalMatch.Phase.PLAYING and view.turn_seat == view.seat and msg.event.type != "refused":
						var choice := Bot.choose(view, rng)
						choice.t = choice.kind
						link.send(choice)
		)
		link.open_online("127.0.0.1:%d" % PORT)
		for frame in 200:
			await process_frame
			if server.lobby.clients.size() == i + 1:
				break
		if i == 0:
			link.send({"t": "create", "size": 3})
		else:
			link.send({"t": "join", "code": state.code})
		for frame in 200:
			await process_frame
			if state.code != "":
				break
	var deadline := Time.get_ticks_msec() + 60000
	while state.over < 6 and Time.get_ticks_msec() < deadline:
		await process_frame
	check(state.over == 6, "3v3 en réseau terminé pour les 6 joueurs (%d)" % state.over)
	check(state.errors == 0, "aucune erreur réseau")
	for link in links:
		link.close()
	for frame in 30:
		await process_frame
	check(server.lobby.rooms.is_empty(), "salon fermé après les départs")
	server.queue_free()
