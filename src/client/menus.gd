class_name Menus
extends Control
## Menu principal, liste des salons et salon d'attente.

signal solo_requested(size: int)
signal online_requested(address: String)
signal message_sent(msg: Dictionary)
signal back_requested

const SETTINGS_PATH := "user://reglages.cfg"

var _panel := PanelContainer.new()
var _content := UiKit.column(12)
var _status := UiKit.label("", 16, UiKit.DANGER)
var _name_field := LineEdit.new()
var _address_field := LineEdit.new()
var _code_field: LineEdit
var _settings := ConfigFile.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_settings.load(SETTINGS_PATH)
	_name_field.text = _settings.get_value("joueur", "nom", "")
	_name_field.placeholder_text = "Ton pseudo"
	_name_field.max_length = Protocol.MAX_NAME_LENGTH
	_address_field.text = _settings.get_value("reseau", "serveur", "")
	_address_field.placeholder_text = "Adresse, ex. 192.168.1.20"
	_panel.custom_minimum_size.x = 430
	_panel.add_child(_content)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	_panel.grow_vertical = GROW_DIRECTION_BOTH
	_panel.offset_left = 60
	_panel.offset_right = 490


func player_name() -> String:
	return Protocol.clean_name(_name_field.text)


func show_error(text: String) -> void:
	_status.text = text


func show_main() -> void:
	_reset("Bataille navale", "Les navires bougent. À chaque tour : tirer ou manœuvrer.")
	_content.add_child(_name_field)
	_content.add_child(UiKit.label("Entraînement contre des bots", 16, UiKit.MUTED))
	var solo := UiKit.row()
	for size: int in [1, 2, 3]:
		var node := UiKit.button("%d contre %d" % [size, size], func() -> void:
			_save()
			solo_requested.emit(size))
		node.size_flags_horizontal = SIZE_EXPAND_FILL
		solo.add_child(node)
	_content.add_child(solo)
	_content.add_child(UiKit.label("Multijoueur en ligne", 16, UiKit.MUTED))
	_content.add_child(_address_field)
	_content.add_child(UiKit.button("Se connecter au serveur", func() -> void:
		if _address_field.text.strip_edges() == "":
			show_error("Indique l'adresse du serveur.")
			return
		_save()
		show_error("Connexion…")
		online_requested.emit(_address_field.text), true))
	_content.add_child(_status)
	_content.add_child(UiKit.button("Quitter", get_tree().quit))


func show_rooms(rooms: Array) -> void:
	_reset("Salons", "Crée un salon ou rejoins tes amis avec leur code.")
	var create := UiKit.row()
	for size: int in [2, 3, 1]:
		var node := UiKit.button("Créer un %dv%d" % [size, size], message_sent.emit.bind({"t": "create", "size": size}), size != 1)
		node.size_flags_horizontal = SIZE_EXPAND_FILL
		create.add_child(node)
	_content.add_child(create)
	var by_code := UiKit.row()
	_code_field = LineEdit.new()
	_code_field.placeholder_text = "Code du salon"
	_code_field.max_length = 4
	_code_field.size_flags_horizontal = SIZE_EXPAND_FILL
	var join := func(_text := "") -> void:
		message_sent.emit({"t": "join", "code": _code_field.text})
	_code_field.text_submitted.connect(join)
	by_code.add_child(_code_field)
	by_code.add_child(UiKit.button("Rejoindre", join))
	_content.add_child(by_code)
	_content.add_child(UiKit.label("Salons ouverts" if not rooms.is_empty() else "Aucun salon ouvert pour l'instant.", 16, UiKit.MUTED))
	var list := UiKit.column(6)
	for room: Dictionary in rooms:
		var node := UiKit.button("%s   %dv%d   %d/%d" % [room.title, room.size, room.size, room.players, room.max],
			message_sent.emit.bind({"t": "join", "code": room.code}))
		node.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(node)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = mini(rooms.size(), 4) * 52
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(list)
	_content.add_child(scroll)
	_content.add_child(_status)
	var bottom := UiKit.row()
	bottom.add_child(UiKit.button("Actualiser", message_sent.emit.bind({"t": "list"})))
	bottom.add_child(UiKit.button("Se déconnecter", back_requested.emit))
	_content.add_child(bottom)


func show_room(room: Dictionary) -> void:
	_reset(room.title, "Code à donner à tes amis : %s" % room.code)
	for team in 2:
		_content.add_child(UiKit.label("Équipe %s" % ["A", "B"][team] + (" (la tienne)" if team == room.team else ""), 16,
			BoardView.ALLY_COLORS[0] if team == room.team else BoardView.ENEMY_COLORS[0]))
		var count := 0
		for player: Dictionary in room.players:
			if player.team == team:
				count += 1
				_content.add_child(UiKit.label("   " + player.name + ("  (hôte)" if player.host else "")))
		for i in range(count, room.size):
			_content.add_child(UiKit.label("   Place libre (un bot jouera)", 17, UiKit.MUTED))
	_content.add_child(_status)
	var bottom := UiKit.row()
	if room.host:
		bottom.add_child(UiKit.button("Lancer la partie", message_sent.emit.bind({"t": "start"}), true))
	else:
		bottom.add_child(UiKit.label("L'hôte va lancer la partie.", 16, UiKit.MUTED))
	bottom.add_child(UiKit.button("Changer d'équipe", message_sent.emit.bind({"t": "switch_team"})))
	bottom.add_child(UiKit.button("Sortir", message_sent.emit.bind({"t": "leave"})))
	_content.add_child(bottom)


func _reset(title: String, subtitle: String) -> void:
	for keep: Control in [_name_field, _address_field, _status]:
		if keep.get_parent() != null:
			keep.get_parent().remove_child(keep)
	UiKit.clear(_content)
	_status.text = ""
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(UiKit.label(title, 34))
	var line := UiKit.label(subtitle, 16, UiKit.MUTED)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(line)
	visible = true


func _save() -> void:
	_settings.set_value("joueur", "nom", _name_field.text)
	_settings.set_value("reseau", "serveur", _address_field.text)
	_settings.save(SETTINGS_PATH)
