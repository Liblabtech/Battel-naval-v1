class_name BoardView
extends Node3D
## Scène 3D : la mer, les deux zones de jeu, les navires et les impacts.
## La zone alliée est devant la caméra, la zone ennemie au fond.

signal cell_clicked(enemy: bool, cell: Vector2i)

const GAP := 1.5
const ALLY_COLORS: Array[Color] = [Color(0.25, 0.75, 1.0), Color(0.45, 0.95, 0.5), Color(1.0, 0.85, 0.3)]
const ENEMY_COLORS: Array[Color] = [Color(1.0, 0.38, 0.3), Color(1.0, 0.6, 0.2), Color(0.95, 0.4, 0.8)]

var grid := 10
## Faux pendant les menus : la caméra dérive et la souris est ignorée.
var interactive := false

var _camera := Camera3D.new()
var _environment: Environment
var _ocean: ShaderMaterial
var _ships := {}
var _marks := Node3D.new()
var _pads := Node3D.new()
var _ghost := Node3D.new()
var _labels := Node3D.new()
var _hover_enemy := false
var _hover_cell := Vector2i(-1, -1)
var _zoom := 1.0
var _pan := Vector2.ZERO
var _mouse := Vector2.ZERO
var _time := 0.0


func _ready() -> void:
	for node: Node3D in [_camera, _marks, _pads, _ghost, _labels]:
		add_child(node)
	_camera.fov = 38.0
	_camera.far = 400.0
	_build_environment()
	_build_ocean()
	show_menu_scene()


# --- Mise en place ---------------------------------------------------------

func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -52, 0)
	sun.light_color = Color(1.0, 0.90, 0.76)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.16, 0.34, 0.58)
	sky_material.sky_horizon_color = Color(0.70, 0.75, 0.78)
	sky_material.ground_horizon_color = Color(0.70, 0.75, 0.78)
	sky_material.ground_bottom_color = Color(0.04, 0.10, 0.15)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.72, 0.76)
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	_environment = env
	add_child(world)


func _build_ocean() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	var ripples := NoiseTexture2D.new()
	ripples.noise = noise
	ripples.seamless = true
	ripples.as_normal_map = true
	ripples.bump_strength = 6.0
	ripples.generate_mipmaps = true
	_ocean = ShaderMaterial.new()
	_ocean.shader = preload("res://src/client/ocean.gdshader")
	_ocean.set_shader_parameter("ripples", ripples)
	# Maillage fin près du jeu, grossier au loin.
	for part: Array in [[70.0, 180, 0.0], [600.0, 60, -0.12]]:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * part[0]
		plane.subdivide_width = part[1]
		plane.subdivide_depth = part[1]
		var node := MeshInstance3D.new()
		node.mesh = plane
		node.position.y = part[2]
		node.material_override = _ocean
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


## Décor derrière le menu : une petite escadre, sans quadrillage.
func show_menu_scene() -> void:
	clear()
	interactive = false
	_environment.fog_density = 0.008
	_ocean.set_shader_parameter("own_board", Vector4(0, 5000, 1, 1))
	_ocean.set_shader_parameter("enemy_board", Vector4(0, 5000, 1, 1))
	var squadron := [[4, Vector3(2.4, 0, 0)], [5, Vector3(6.4, 0, -4.5)], [3, Vector3(5.6, 0, 2.6)], [2, Vector3(0.6, 0, -3.2)], [3, Vector3(10.6, 0, -1.0)]]
	for i in squadron.size():
		var node := ShipFactory.build(squadron[i][0], ALLY_COLORS[i % 3])
		add_child(node)
		node.position = squadron[i][1]
		node.rotation.y = deg_to_rad(205.0)
		_ships[-1 - i] = {"node": node, "phase": i * 1.7, "sunk": false, "key": ""}


func start_match(view: Dictionary) -> void:
	clear()
	grid = view.grid
	interactive = true
	_environment.fog_density = 0.002
	_zoom = 1.0
	_pan = Vector2.ZERO
	for enemy: bool in [false, true]:
		var center := _center(enemy)
		_ocean.set_shader_parameter("enemy_board" if enemy else "own_board", Vector4(center.x, center.z, grid * 0.5, grid))
		for i in grid:
			_label(char(65 + i), cell_to_world(enemy, Vector2i(i, 0)) + Vector3(0, 0.1, -0.85), enemy)
			_label(str(i + 1), cell_to_world(enemy, Vector2i(0, i)) + Vector3(-0.9, 0.1, 0), enemy)
	refresh(view, -1)


func clear() -> void:
	for id: int in _ships:
		_ships[id].node.queue_free()
	_ships.clear()
	for holder: Node3D in [_marks, _pads, _ghost, _labels]:
		_empty(holder)
	set_hover(false, Vector2i(-1, -1))


# --- Coordonnées -----------------------------------------------------------

func _center(enemy: bool) -> Vector3:
	var offset := grid * 0.5 + GAP * 0.5
	return Vector3(0, 0, -offset if enemy else offset)


func cell_to_world(enemy: bool, cell: Vector2i) -> Vector3:
	return _center(enemy) + Vector3(cell.x - grid * 0.5 + 0.5, 0, cell.y - grid * 0.5 + 0.5)


func _ship_position(ship: Dictionary, enemy: bool) -> Vector3:
	var cells := NavalMatch.cells_at(ship.x, ship.y, ship.dir, ship.len)
	return (cell_to_world(enemy, cells[0]) + cell_to_world(enemy, cells[-1])) * 0.5


static func seat_color(view: Dictionary, seat: int) -> Color:
	var rank: int = seat % int(view.team_size)
	return ALLY_COLORS[rank] if view.seats[seat].team == view.team else ENEMY_COLORS[rank]


# --- Mise à jour depuis la vue du serveur ----------------------------------

func refresh(view: Dictionary, selected: int) -> void:
	_empty(_pads)
	for ship: Dictionary in view.ships:
		_sync_ship(ship, false, view)
		_pad(ship, view, ship.id == selected)
	for ship: Dictionary in view.enemy_ships:
		_sync_ship(ship, true, view)
	_empty(_marks)
	var wrecks := {}
	for ship: Dictionary in view.enemy_ships:
		for cell in NavalMatch.cells_at(ship.x, ship.y, ship.dir, ship.len):
			wrecks[cell] = true
	for mark: Dictionary in view.marks_enemy:
		if not wrecks.has(Vector2i(mark.x, mark.y)):
			_mark(true, mark, view)
	for mark: Dictionary in view.marks_own:
		if mark.r == "miss" and view.turn_no - mark.t <= view.seats.size() * 2:
			_mark(false, mark, view)


func _sync_ship(ship: Dictionary, enemy: bool, view: Dictionary) -> void:
	var target := _ship_position(ship, enemy)
	var heading: float = ship.dir * PI / 2
	if not _ships.has(ship.id):
		var node := ShipFactory.build(ship.len, seat_color(view, ship.seat))
		add_child(node)
		node.position = target
		node.rotation.y = heading
		_ships[ship.id] = {"node": node, "phase": ship.id * 1.3, "sunk": false, "key": ""}
	var entry: Dictionary = _ships[ship.id]
	var ship_node: Node3D = entry.node
	var turning := absf(angle_difference(ship_node.rotation.y, heading)) > 0.01
	if turning or ship_node.position.distance_to(target) > 0.3:
		if view.phase == NavalMatch.Phase.PLACING:
			ship_node.position = target
			ship_node.rotation.y = heading
		else:
			var tween := ship_node.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tween.tween_property(ship_node, "position:x", target.x, 1.1)
			tween.parallel().tween_property(ship_node, "position:z", target.z, 1.1)
			var final_angle := ship_node.rotation.y + angle_difference(ship_node.rotation.y, heading)
			tween.parallel().tween_property(ship_node, "rotation:y", final_angle, 1.1)
	var key := str(ship.hits)
	if entry.key == key:
		return
	entry.key = key
	for child in ship_node.get_children():
		if child.has_meta("damage"):
			child.queue_free()
	entry.sunk = NavalMatch.is_sunk(ship)
	for i: int in ship.len:
		if not ship.hits[i] or (entry.sunk and i % 2 == 1):
			continue
		var damage: Node3D = Effects.smoke(1.2) if entry.sunk else Effects.fire()
		damage.set_meta("damage", true)
		var along: float = i - (ship.len - 1) * 0.5
		damage.position = Vector3(along, 0.42, 0)
		ship_node.add_child(damage)


func _pad(ship: Dictionary, view: Dictionary, selected: bool) -> void:
	var color := seat_color(view, ship.seat)
	if NavalMatch.is_sunk(ship):
		color = Color(0.1, 0.1, 0.1)
	color.a = 0.75 if selected else (0.34 if ship.seat == view.seat else 0.16)
	_tile(_pads, _ship_position(ship, false), ship.dir, ship.len, color)


## Montre où irait un navire (déplacement ou placement).
func show_ghost(ship: Dictionary, valid := true) -> void:
	_empty(_ghost)
	if not ship.is_empty():
		_tile(_ghost, _ship_position(ship, false) + Vector3.UP * 0.02, ship.dir, ship.len,
			Color(0.5, 1.0, 0.7, 0.6) if valid else Color(1.0, 0.25, 0.2, 0.5))


func _tile(parent: Node3D, at: Vector3, dir: int, length: int, color: Color) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(length - 0.08, 0.92) if dir % 2 == 0 else Vector2(0.92, length - 0.08)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _flat_material(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	node.position = at + Vector3.UP * 0.09


func _mark(enemy: bool, mark: Dictionary, view: Dictionary) -> void:
	var rounds: float = float(view.turn_no - mark.t) / view.seats.size()
	var fresh := clampf(1.0 - rounds / 10.0, 0.22, 1.0)
	var at := cell_to_world(enemy, Vector2i(mark.x, mark.y))
	var torus := TorusMesh.new()
	torus.inner_radius = 0.20
	torus.outer_radius = 0.29
	torus.rings = 24
	torus.ring_segments = 8
	var node := MeshInstance3D.new()
	node.mesh = torus
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hit: bool = mark.r != "miss"
	node.material_override = _flat_material(Color(1.0, 0.28, 0.12, fresh) if hit else Color(0.92, 0.97, 1.0, fresh * 0.8))
	_marks.add_child(node)
	node.position = at + Vector3.UP * 0.1
	if hit and rounds < 2.0:
		var flames := Effects.fire(1.2)
		_marks.add_child(flames)
		flames.position = at + Vector3.UP * 0.12


# --- Animations ------------------------------------------------------------

## Trajectoire de l'obus puis impact. À attendre avant d'afficher la nouvelle vue.
func play_shot(event: Dictionary, view: Dictionary) -> void:
	var at_enemy: bool = view.seats[event.seat].team == view.team
	var target := cell_to_world(at_enemy, Vector2i(event.x, event.y)) + Vector3.UP * 0.1
	# Tir ennemi : départ neutre, pour ne rien révéler de sa position.
	var origin := _center(true) + Vector3(0, 0.5, -grid * 0.5 - 3.0)
	if at_enemy:
		for ship: Dictionary in view.ships:
			if ship.seat == event.seat and not NavalMatch.is_sunk(ship):
				origin = _ship_position(ship, false) + Vector3.UP * 0.5
				break
		Effects.explosion(self, origin, 0.5)
	var shell := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.09
	ball.height = 0.18
	shell.mesh = ball
	shell.material_override = _flat_material(Color(1.0, 0.8, 0.4))
	add_child(shell)
	shell.position = origin
	var peak := 2.0 + origin.distance_to(target) * 0.22
	var tween := shell.create_tween()
	tween.tween_method(func(t: float) -> void:
		shell.position = origin.lerp(target, t) + Vector3.UP * peak * 4.0 * t * (1.0 - t), 0.0, 1.0, 0.85)
	await tween.finished
	shell.queue_free()
	match event.result:
		"miss":
			Effects.splash(self, target)
		"sunk":
			Effects.explosion(self, target + Vector3.UP * 0.2, 1.8)
		_:
			Effects.explosion(self, target + Vector3.UP * 0.2, 1.0)


func _process(delta: float) -> void:
	_time += delta
	for id: int in _ships:
		var entry: Dictionary = _ships[id]
		var node: Node3D = entry.node
		var t: float = _time + entry.phase
		var depth := -0.24 if entry.sunk else 0.0
		node.position.y = lerpf(node.position.y, depth + sin(t * 1.1) * 0.025, minf(delta * 2.0, 1.0))
		node.rotation.x = lerpf(node.rotation.x, 0.42 if entry.sunk else sin(t * 0.9) * 0.035, minf(delta * 2.0, 1.0))
		node.rotation.z = sin(t * 0.7) * 0.012
	_place_camera(delta)
	if interactive:
		_update_hover()


func _place_camera(delta: float) -> void:
	var eye: Vector3
	var look: Vector3
	if interactive:
		var focus := Vector3(_pan.x, 0, _pan.y + grid * 0.07)
		var distance := (grid * 2.0 + GAP) * 1.50 * _zoom
		eye = focus + Vector3(0, 0.84, 0.54).normalized() * distance
		look = focus
	else:
		var angle := sin(_time * 0.06) * 0.12
		eye = Vector3(-7.5 + angle * 6.0, 3.0, 10.5)
		look = Vector3(1.0, 0.6, 0)
	var weight := 1.0 if _time < 0.1 else minf(delta * 3.5, 1.0)
	_camera.position = _camera.position.lerp(eye, weight)
	var wanted := Transform3D(Basis(), _camera.position).looking_at(look)
	_camera.basis = _camera.basis.orthonormalized().slerp(wanted.basis, weight)


# --- Souris ----------------------------------------------------------------

func _update_hover() -> void:
	if get_viewport().gui_get_hovered_control() != null:
		set_hover(false, Vector2i(-1, -1))
		return
	var direction := _camera.project_ray_normal(_mouse)
	if direction.y > -0.01:
		return
	var hit := _camera.position + direction * (-_camera.position.y / direction.y)
	for enemy: bool in [false, true]:
		var local := hit - _center(enemy) + Vector3(grid * 0.5, 0, grid * 0.5)
		var cell := Vector2i(floori(local.x), floori(local.z))
		if cell.x >= 0 and cell.y >= 0 and cell.x < grid and cell.y < grid:
			set_hover(enemy, cell)
			return
	set_hover(false, Vector2i(-1, -1))


func set_hover(enemy: bool, cell: Vector2i) -> void:
	_hover_enemy = enemy
	_hover_cell = cell
	var at := cell_to_world(enemy, cell)
	_ocean.set_shader_parameter("hover", Vector4(at.x, at.z, 1.0 if cell.x >= 0 else 0.0, 1.0 if enemy else 0.0))


## Case alliée sous la souris, ou (-1, -1).
func hovered_own_cell() -> Vector2i:
	return Vector2i(-1, -1) if _hover_enemy else _hover_cell


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = event.position


func _unhandled_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_update_hover()
				if _hover_cell.x >= 0:
					cell_clicked.emit(_hover_enemy, _hover_cell)
			MOUSE_BUTTON_WHEEL_UP:
				_zoom = maxf(0.45, _zoom * 0.92)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom = minf(1.2, _zoom / 0.92)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_pan = (_pan - event.relative * 0.022 * _zoom).clamp(Vector2(-grid, -grid) * 0.6, Vector2(grid, grid) * 0.6)


# --- Outils ----------------------------------------------------------------

func _label(text: String, at: Vector3, enemy: bool) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = 0.0075
	label.outline_size = 16
	label.no_depth_test = true
	label.modulate = Color(1, 0.78, 0.7) if enemy else Color(0.75, 0.93, 1)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_labels.add_child(label)
	label.position = at


static func _flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


static func _empty(holder: Node) -> void:
	for child in holder.get_children():
		child.queue_free()
