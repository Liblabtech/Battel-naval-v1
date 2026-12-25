class_name GameClient
extends Node
## Chef d'orchestre du client : relie la connexion, la scène 3D et l'interface.

var _link := Connection.new()
var _board := BoardView.new()
var _menus := Menus.new()
var _hud := Hud.new()

var _solo_size := 0
var _view := {}
var _selected := -1
var _seconds := 0.0
var _is_host := false
var _queue: Array[Dictionary] = []
var _busy := false


func _ready() -> void:
	add_child(_link)
	add_child(_board)
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.theme = UiKit.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	root.add_child(_hud)
	root.add_child(_menus)

	_link.opened.connect(func() -> void:
		_link.send({"t": "hello", "version": Protocol.VERSION, "name": _menus.player_name()}))
	_link.closed.connect(func(reason: String) -> void:
		_go_to_menu()
		_menus.show_error(reason))
	_link.received.connect(_on_message)
	_board.cell_clicked.connect(_on_cell_clicked)
	_menus.solo_requested.connect(start_solo)
	_menus.online_requested.connect(func(address: String) -> void:
		_solo_size = 0
		_link.open_online(address))
	_menus.message_sent.connect(_link.send)
	_menus.back_requested.connect(_go_to_menu)
	_hud.shuffle_pressed.connect(func() -> void: _link.send({"t": "shuffle"}))
	_hud.ready_pressed.connect(func() -> void: _link.send({"t": "ready"}))
	_hud.rotate_pressed.connect(_rotate_selected)
	_hud.step_pressed.connect(_move_selected)
	_hud.step_hovered.connect(_preview_step)
	_hud.turn_pressed.connect(_turn_selected)
	_hud.turn_hovered.connect(_preview_turn)
	_hud.quit_pressed.connect(_quit_match)
	_hud.again_pressed.connect(func() -> void: _link.send({"t": "back_to_room"}))
	_go_to_menu()


func start_solo(size: int) -> void:
	_solo_size = size
	_link.open_local()


func _go_to_menu() -> void:
	_link.close()
	_end_match()
	_menus.show_main()


func _quit_match() -> void:
	if _solo_size > 0:
		_go_to_menu()
	else:
		_end_match()
		_link.send({"t": "leave"})


func _end_match() -> void:
	_queue.clear()
	_view = {}
	_selected = -1
	_hud.visible = false
	_board.show_menu_scene()


# --- Messages du serveur ---------------------------------------------------

func _on_message(msg: Dictionary) -> void:
	match Protocol.text_of(msg, "t"):
		"rooms":
			if _solo_size > 0:
				_link.send({"t": "create", "size": _solo_size})
			else:
				_menus.show_rooms(msg.rooms)
		"room":
			if msg.playing:
				return
			if _solo_size > 0:
				_link.send({"t": "start"})
				return
			_end_match()
			_menus.show_room(msg)
		"error":
			_menus.show_error(msg.text)
		"match":
			_queue.append(msg)
			_play_queue()


## Joue les évènements un par un, pour que chaque tir soit vu en entier.
func _play_queue() -> void:
	if _busy:
		return
	_busy = true
	while not _queue.is_empty():
		var msg: Dictionary = _queue.pop_front()
		var received_at := Time.get_ticks_msec()
		var event: Dictionary = msg.event
		if event.type == "started":
			_menus.visible = false
			_hud.visible = true
			_hud.reset()
			_selected = -1
			_board.start_match(msg.view)
		elif event.type == "fired" and not _view.is_empty():
			await _board.play_shot(event, _view)
			if _view.is_empty():
				continue  # Partie quittée pendant l'animation.
		_view = msg.view
		_is_host = msg.host
		_seconds = msg.seconds
		if _seconds > 0.0:
			_seconds = maxf(1.0, _seconds - (Time.get_ticks_msec() - received_at) / 1000.0)
		if _view.turn_seat != _view.seat and _view.phase != NavalMatch.Phase.PLACING:
			_selected = -1
		_hud.log_event(event, _view)
		_refresh()
	_busy = false


func _refresh() -> void:
	_board.show_ghost({})
	_board.refresh(_view, _selected)
	_hud.refresh(_view, _selected_ship(), _seconds, _is_host, _solo_size > 0)


# --- Actions du joueur -----------------------------------------------------

func _on_cell_clicked(enemy: bool, cell: Vector2i) -> void:
	if _view.is_empty() or _busy:
		return
	var my_turn: bool = _view.turn_seat == _view.seat
	if enemy:
		if my_turn:
			_link.send({"t": "fire", "x": cell.x, "y": cell.y})
		return
	var placing: bool = _view.phase == NavalMatch.Phase.PLACING and not _view.seats[_view.seat].ready
	if not placing and not my_turn:
		return
	var clicked := _own_ship_at(cell)
	if not clicked.is_empty() and clicked.id != _selected:
		_selected = clicked.id
	elif placing and _selected >= 0:
		_place_selected(_selected_ship(), cell)
		return
	else:
		_selected = -1
	_keep_seconds()
	_refresh()


func _place_selected(ship: Dictionary, cell: Vector2i) -> void:
	var spot := _centered(ship, cell, ship.dir)
	_link.send({"t": "place", "ship": ship.id, "x": spot.x, "y": spot.y, "dir": ship.dir})


func _rotate_selected() -> void:
	var ship := _selected_ship()
	if ship.is_empty() or _view.phase != NavalMatch.Phase.PLACING:
		return
	var middle := NavalMatch.cells_at(ship.x, ship.y, ship.dir, ship.len)[ship.len / 2]
	var dir := posmod(ship.dir - 1, 4)
	var spot := _centered(ship, middle, dir)
	_link.send({"t": "place", "ship": ship.id, "x": spot.x, "y": spot.y, "dir": dir})


## Case de la poupe pour que le navire soit centré sur `cell` sans sortir de la grille.
func _centered(ship: Dictionary, cell: Vector2i, dir: int) -> Vector2i:
	var ahead := NavalMatch.forward(dir)
	var reach: Vector2i = ahead * (ship.len - 1)
	var last := Vector2i.ONE * (int(_view.grid) - 1)
	return (cell - ahead * (ship.len / 2)).clamp((-reach).max(Vector2i.ZERO), last - reach.max(Vector2i.ZERO))


func _move_selected(step: int) -> void:
	if _selected >= 0 and not _busy:
		_link.send({"t": "move", "ship": _selected, "step": step})


func _turn_selected(turn_by: int) -> void:
	if _selected >= 0 and not _busy:
		_link.send({"t": "turn", "ship": _selected, "turn": turn_by})


func _preview_turn(turn_by: int) -> void:
	var ship := _selected_ship()
	if ship.is_empty() or not NavalMatch.can_turn(ship, turn_by, _view.ships, _view.grid):
		_board.show_ghost({})
		return
	_board.show_ghost(NavalMatch.turned(ship, turn_by))


func _preview_step(step: int) -> void:
	var ship := _selected_ship().duplicate()
	if ship.is_empty() or not NavalMatch.can_move(ship, step, _view.ships, _view.grid):
		_board.show_ghost({})
		return
	var delta := NavalMatch.forward(ship.dir) * step
	ship.x += delta.x
	ship.y += delta.y
	_board.show_ghost(ship)


func _process(_delta: float) -> void:
	# Aperçu du navire sous la souris pendant le placement.
	if _view.is_empty() or _view.phase != NavalMatch.Phase.PLACING or _selected < 0:
		return
	var cell := _board.hovered_own_cell()
	var ship := _selected_ship().duplicate()
	if cell.x < 0 or ship.is_empty() or _view.seats[_view.seat].ready:
		_board.show_ghost({})
		return
	var spot := _centered(ship, cell, ship.dir)
	ship.x = spot.x
	ship.y = spot.y
	_board.show_ghost(ship, NavalMatch.is_free(
		NavalMatch.cells_at(ship.x, ship.y, ship.dir, ship.len), _view.ships, ship.id, _view.grid))


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		_rotate_selected()


func _selected_ship() -> Dictionary:
	for ship: Dictionary in _view.get("ships", []):
		if ship.id == _selected:
			return ship
	return {}


func _own_ship_at(cell: Vector2i) -> Dictionary:
	for ship: Dictionary in _view.ships:
		if ship.seat == _view.seat and not NavalMatch.is_sunk(ship) \
				and cell in NavalMatch.cells_at(ship.x, ship.y, ship.dir, ship.len):
			return ship
	return {}


## Le chrono de l'interface continue pendant une simple sélection.
func _keep_seconds() -> void:
	_seconds = _hud.seconds_left()
