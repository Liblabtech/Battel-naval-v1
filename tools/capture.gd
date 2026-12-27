extends SceneTree
## Captures d'écran automatiques (documentation et contrôle visuel) :
## xvfb-run godot --script tools/capture.gd -- <dossier> [taille d'équipe]

var game: GameClient
var folder := "/tmp"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		folder = args[0]
	var size := int(args[1]) if args.size() > 1 else 2
	root.size = Vector2i(1280, 720)
	game = GameClient.new()
	root.add_child(game)
	await _wait(2.5)
	_save("menu")
	game.start_solo(size)
	await _wait(2.5)
	_save("placement")
	game._link.send({"t": "ready"})
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	game._link._local.rooms.values()[0].bot_delay = 0.05
	var played := 0
	while played < 8:
		await process_frame
		var view := game._view
		if view.is_empty() or game._busy or view.phase != NavalMatch.Phase.PLAYING or view.turn_seat != view.seat:
			continue
		if played == 6:
			game._link._local.rooms.values()[0].bot_delay = 2.0
			for ship: Dictionary in view.ships:
				if ship.seat == view.seat and (NavalMatch.can_turn(ship, 1, view.ships, view.grid) or NavalMatch.can_turn(ship, -1, view.ships, view.grid)):
					_click(false, Vector2i(ship.x, ship.y))
					if game._selected != ship.id:
						printerr("ERREUR : le clic n'a pas choisi le navire")
					game._preview_turn(1 if NavalMatch.can_turn(ship, 1, view.ships, view.grid) else -1)
					break
			await _wait(1.0)
			_save("bouger")
		# Triche assumée pour la capture : on vise un vrai navire une fois sur deux.
		var room: GameRoom = game._link._local.rooms.values()[0]
		var target: Dictionary = room.naval.team_ships(1)[played % 3]
		var cell := NavalMatch.cells_at(target.x, target.y, target.dir, target.len)[(played / 3) % target.len]
		var shot := {"t": "fire", "x": cell.x, "y": cell.y} if played % 2 == 0 else {"t": "fire", "x": rng.randi() % view.grid, "y": rng.randi() % view.grid}
		var before := view.duplicate()
		_click(true, Vector2i(shot.x, shot.y))
		await _wait(0.05)
		if not game._busy and game._view.turn_no == before.turn_no:
			printerr("ERREUR : le clic n'a pas tiré")
		played += 1
		if played == 7:
			await _wait(1.0)
			_save("tir")
		else:
			await _wait(0.1)
	room_over()
	await _wait(3.0)
	_save("fin")
	quit()


func room_over() -> void:
	var room: GameRoom = game._link._local.rooms.values()[0]
	for ship: Dictionary in room.naval.team_ships(1):
		ship.hits.fill(true)
	var last: Dictionary = room.naval.team_ships(1)[0]
	last.hits[0] = false
	room.naval.turn_seat = 0
	room.handle(1, {"t": "fire", "x": last.x, "y": last.y})


## Vrai clic de souris au centre d'une case.
func _click(enemy: bool, cell: Vector2i) -> void:
	var at := game._board._camera.unproject_position(game._board.cell_to_world(enemy, cell))
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		root.push_input(click)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _save(label: String) -> void:
	root.get_texture().get_image().save_png(folder.path_join(label + ".png"))
	print("capture : " + label)
