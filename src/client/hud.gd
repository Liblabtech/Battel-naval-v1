class_name Hud
extends Control
## Interface pendant la partie : équipes, tour, journal et commandes.

signal step_pressed(step: int)
signal step_hovered(step: int)
## 1 = à gauche, -1 = à droite.
signal turn_pressed(turn_by: int)
signal turn_hovered(turn_by: int)
signal shuffle_pressed
signal rotate_pressed
signal ready_pressed
signal quit_pressed
signal again_pressed

const RESULT_TEXT := {"miss": "à l'eau", "hit": "touché !", "again": "déjà endommagé"}

var _banner := UiKit.label("", 24)
var _timer := UiKit.label("", 24, UiKit.MUTED)
var _teams := UiKit.column(4)
var _enemy_fleet := UiKit.label("", 15, UiKit.MUTED)
var _log := RichTextLabel.new()
var _hint := UiKit.label("", 17, UiKit.MUTED)
var _actions := UiKit.row()
var _steps := {}
var _turns := {}
var _bottom := PanelContainer.new()
var _placing := UiKit.column()
var _moving := GridContainer.new()
var _end := PanelContainer.new()
var _end_title := UiKit.label("", 40)
var _end_text := UiKit.label("", 18, UiKit.MUTED)
var _again: Button
var _seconds := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

	var top := PanelContainer.new()
	var top_row := UiKit.row(18)
	top_row.add_child(_banner)
	top_row.add_child(_timer)
	top.add_child(top_row)
	_dock(top, PRESET_CENTER_TOP, Vector2(0, 14))

	var left := PanelContainer.new()
	left.custom_minimum_size.x = 215
	left.add_child(_teams)
	_dock(left, PRESET_TOP_LEFT, Vector2(14, 14))

	var right := PanelContainer.new()
	right.custom_minimum_size.x = 250
	var right_column := UiKit.column()
	right_column.add_child(UiKit.label("Flotte ennemie à flot", 15))
	right_column.add_child(_enemy_fleet)
	right_column.add_child(UiKit.label("Journal", 15))
	_log.custom_minimum_size = Vector2(230, 210)
	_log.scroll_following = true
	_log.bbcode_enabled = false
	_log.add_theme_font_size_override("normal_font_size", 14)
	right_column.add_child(_log)
	right_column.add_child(UiKit.button("Quitter la partie", quit_pressed.emit))
	right.add_child(right_column)
	_dock(right, PRESET_TOP_RIGHT, Vector2(-14, 14))

	_bottom.custom_minimum_size.x = 340
	var bottom_column := UiKit.column(12)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom_column.add_child(_hint)
	bottom_column.add_child(_actions)
	_bottom.add_child(bottom_column)
	_dock(_bottom, PRESET_BOTTOM_LEFT, Vector2(14, -14))

	_placing.add_child(UiKit.button("Mélanger mes navires", shuffle_pressed.emit))
	_placing.add_child(UiKit.button("Tourner (R)", rotate_pressed.emit))
	_placing.add_child(UiKit.button("Prêt au combat", ready_pressed.emit, true))
	for group: Control in [_placing, _moving]:
		group.size_flags_horizontal = SIZE_EXPAND_FILL
	_moving.columns = 2
	_actions.add_child(_placing)
	for option: Array in [[1, "Avancer de 1"], [2, "Avancer de 2"], [-1, "Reculer de 1"], [-2, "Reculer de 2"]]:
		var step: int = option[0]
		var node := UiKit.button(option[1], step_pressed.emit.bind(step), true)
		node.mouse_entered.connect(step_hovered.emit.bind(step))
		node.mouse_exited.connect(step_hovered.emit.bind(0))
		node.size_flags_horizontal = SIZE_EXPAND_FILL
		_steps[step] = node
		_moving.add_child(node)
	for option: Array in [[1, "Tourner à gauche"], [-1, "Tourner à droite"]]:
		var turn_by: int = option[0]
		var node := UiKit.button(option[1], turn_pressed.emit.bind(turn_by), true)
		node.mouse_entered.connect(turn_hovered.emit.bind(turn_by))
		node.mouse_exited.connect(turn_hovered.emit.bind(0))
		node.size_flags_horizontal = SIZE_EXPAND_FILL
		_turns[turn_by] = node
		_moving.add_child(node)
	_actions.add_child(_moving)

	var end_column := UiKit.column(14)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_column.add_child(_end_title)
	end_column.add_child(_end_text)
	var end_row := UiKit.row()
	end_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_again = UiKit.button("Revenir au salon", again_pressed.emit, true)
	end_row.add_child(_again)
	end_row.add_child(UiKit.button("Menu principal", quit_pressed.emit))
	end_column.add_child(end_row)
	_end.add_child(end_column)
	_end.custom_minimum_size.x = 340
	_dock(_end, PRESET_BOTTOM_LEFT, Vector2(14, -14))


func _process(delta: float) -> void:
	if _seconds > 0.0:
		_seconds = maxf(0.0, _seconds - delta)
		_timer.text = "%d s" % ceili(_seconds)
		_timer.modulate = UiKit.DANGER if _seconds < 10.0 else Color.WHITE
	_timer.visible = _seconds > 0.0


func reset() -> void:
	_log.clear()


func refresh(view: Dictionary, selected: Dictionary, seconds: float, is_host: bool, solo: bool) -> void:
	_seconds = seconds
	var placing: bool = view.phase == NavalMatch.Phase.PLACING
	var over: bool = view.phase == NavalMatch.Phase.OVER
	var my_turn: bool = view.turn_seat == view.seat
	var ready: bool = view.seats[view.seat].ready

	if placing:
		_banner.text = "Place ta flotte" if not ready else "En attente des autres joueurs"
	elif over:
		_banner.text = "Partie terminée"
	elif my_turn:
		_banner.text = "À toi de jouer !"
	else:
		_banner.text = "Tour de %s" % view.seats[view.turn_seat].name
	_banner.modulate = Color(0.55, 1.0, 0.75) if my_turn else Color.WHITE

	UiKit.clear(_teams)
	for team: int in [view.team, 1 - view.team]:
		_teams.add_child(UiKit.label("Ton équipe" if team == view.team else "Adversaires", 15, UiKit.MUTED))
		for seat: int in view.seats.size():
			var info: Dictionary = view.seats[seat]
			if info.team != team:
				continue
			var line := UiKit.row(8)
			var color := BoardView.seat_color(view, seat)
			line.add_child(UiKit.label("▶" if seat == view.turn_seat else "●", 15, color))
			var name_label := UiKit.label(info.name + (" (toi)" if seat == view.seat else ""), 16)
			name_label.size_flags_horizontal = SIZE_EXPAND_FILL
			line.add_child(name_label)
			var status := "%d à flot" % info.afloat
			if placing:
				status = "prêt" if info.ready else "place…"
			elif info.afloat == 0:
				status = "coulé"
				line.modulate.a = 0.5
			line.add_child(UiKit.label(status, 14, UiKit.MUTED))
			_teams.add_child(line)

	var fleet: PackedStringArray = []
	for length: int in view.enemy_afloat:
		fleet.append("■".repeat(length))
	_enemy_fleet.text = "\n".join(_pair(fleet))

	_placing.visible = placing and not ready
	_moving.visible = my_turn and not selected.is_empty()
	for step: int in _steps:
		_steps[step].disabled = selected.is_empty() or not NavalMatch.can_move(selected, step, view.ships, view.grid)
	for turn_by: int in _turns:
		_turns[turn_by].disabled = selected.is_empty() or not NavalMatch.can_turn(selected, turn_by, view.ships, view.grid)
	if placing and not ready:
		_hint.text = "Clique sur un de tes navires, puis sur la case où le poser."
	elif my_turn and selected.is_empty():
		_hint.text = "Clique sur la mer ennemie pour TIRER, ou sur un de tes navires pour BOUGER."
	elif my_turn:
		_hint.text = "Choisis le déplacement, ou clique sur la mer ennemie pour tirer à la place."
	else:
		_hint.text = "Molette : zoom.  Clic droit maintenu : déplacer la vue."
	_actions.visible = _placing.visible or _moving.visible

	_bottom.visible = not over
	_end.visible = over
	if over:
		var won: bool = view.winner == view.team
		_end_title.text = "Victoire !" if won else "Défaite"
		_end_title.modulate = Color(0.55, 1.0, 0.75) if won else UiKit.DANGER
		_end_text.text = "Bataille terminée en %d tours.\nLa flotte ennemie est maintenant visible." % view.turn_no
		_again.disabled = not is_host
		_again.text = "Rejouer" if solo else ("Revenir au salon" if is_host else "L'hôte peut relancer")


func log_event(event: Dictionary, view: Dictionary) -> void:
	var who: String = view.seats[event.seat].name if event.has("seat") else ""
	var color := BoardView.seat_color(view, event.seat) if event.has("seat") else UiKit.INK
	var text := ""
	match event.type:
		"battle":
			text = "La bataille commence !"
		"fired":
			var cell := char(65 + event.x) + str(event.y + 1)
			if event.result == "sunk":
				text = "%s tire en %s : navire de %d cases coulé !" % [who, cell, event.len]
			else:
				text = "%s tire en %s : %s" % [who, cell, RESULT_TEXT[event.result]]
		"moved":
			text = "%s déplace un navire" % who
		"turned":
			text = "%s fait tourner un navire" % who
		"left":
			text = "%s a pris la relève" % who
	if text != "":
		_log.push_color(color)
		_log.add_text(text + "\n")
		_log.pop()


func _pair(items: PackedStringArray) -> PackedStringArray:
	var lines: PackedStringArray = []
	for i in range(0, items.size(), 3):
		lines.append("   ".join(items.slice(i, i + 3)))
	return lines


func _dock(node: Control, preset: LayoutPreset, offset: Vector2) -> void:
	add_child(node)
	node.set_anchors_and_offsets_preset(preset)
	node.grow_horizontal = GROW_DIRECTION_BOTH if preset in [PRESET_CENTER_TOP] \
		else (GROW_DIRECTION_BEGIN if preset == PRESET_TOP_RIGHT else GROW_DIRECTION_END)
	node.grow_vertical = GROW_DIRECTION_BEGIN if preset == PRESET_BOTTOM_LEFT else GROW_DIRECTION_END
	node.offset_left += offset.x
	node.offset_right += offset.x
	node.offset_top += offset.y
	node.offset_bottom += offset.y


func seconds_left() -> float:
	return _seconds
