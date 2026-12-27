class_name NavalMatch
extends RefCounted
## Règles du jeu, sans réseau ni affichage. Le serveur est le seul à en tenir
## une instance ; les joueurs ne reçoivent que `view_for()`.
##
## Chaque équipe partage une mer carrée. À son tour, un joueur fait UNE action :
## avancer ou reculer un navire de 1 ou 2 cases, le faire tourner d'un quart de
## tour, ou tirer sur une case.

enum Phase { PLACING, PLAYING, OVER }

const MAX_STEP := 2
## Réglages par taille d'équipe : côté de la grille et flotte de chaque joueur.
const CONFIGS := {
	1: {"grid": 10, "fleet": [5, 4, 3, 3, 2]},
	2: {"grid": 10, "fleet": [4, 3, 2]},
	3: {"grid": 12, "fleet": [4, 3, 2]},
}

var team_size: int
var grid: int
var phase := Phase.PLACING
## Sièges : {name, team, bot, ready}. L'index est l'identifiant du joueur.
var seats: Array[Dictionary] = []
## Navires : {id, seat, team, len, x, y, dir, hits}. (x, y) est la case de
## la poupe. dir est le cap en quarts de tour vers la gauche : 0 = est (+x),
## 1 = nord (-y), 2 = ouest, 3 = sud. hits va de la poupe à la proue.
var ships: Array[Dictionary] = []
## Impacts reçus par la mer de chaque équipe : Vector2i -> {r, t}.
var marks: Array[Dictionary] = [{}, {}]
var turn_seat := -1
var turn_no := 0
var winner := -1

var _last_in_team: Array[int] = [-1, -1]
var _rng := RandomNumberGenerator.new()


## `players` : tableau de {name, team, bot}, avec `size` joueurs par équipe.
func _init(size: int, players: Array, rng_seed := -1) -> void:
	assert(CONFIGS.has(size))
	team_size = size
	grid = CONFIGS[size].grid
	if rng_seed >= 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()
	for player: Dictionary in players:
		seats.append({
			"name": player.name, "team": player.team,
			"bot": player.bot, "ready": player.bot,
		})
	for seat in seats.size():
		for length: int in CONFIGS[size].fleet:
			ships.append({
				"id": ships.size(), "seat": seat, "team": seats[seat].team,
				"len": length, "x": -1, "y": -1, "dir": 0, "hits": _no_hits(length),
			})
	while not _place_everyone():
		pass


# --- Géométrie -------------------------------------------------------------

## Vecteur « en avant » d'un navire.
static func forward(dir: int) -> Vector2i:
	return [Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN][dir]


## Cases occupées, de la poupe à la proue.
static func cells_at(x: int, y: int, dir: int, length: int) -> Array[Vector2i]:
	var axis := forward(dir)
	var cells: Array[Vector2i] = []
	for i in length:
		cells.append(Vector2i(x, y) + axis * i)
	return cells


static func is_sunk(ship: Dictionary) -> bool:
	return not ship.hits.has(false)


## Vrai si les cases sont dans la grille et libres. `fleet` : navires de la même mer.
static func is_free(cells: Array[Vector2i], fleet: Array, ignored_id: int, size: int) -> bool:
	for cell in cells:
		if cell.x < 0 or cell.y < 0 or cell.x >= size or cell.y >= size:
			return false
	for ship: Dictionary in fleet:
		if ship.id == ignored_id or ship.x < 0:
			continue
		for cell in cells_at(ship.x, ship.y, ship.dir, ship.len):
			if cell in cells:
				return false
	return true


## Vrai si le navire peut se déplacer de `step` cases (négatif = marche arrière).
## Utilisé aussi par l'interface pour griser les boutons.
static func can_move(ship: Dictionary, step: int, fleet: Array, size: int) -> bool:
	if step == 0 or absi(step) > MAX_STEP or is_sunk(ship):
		return false
	for i in range(1, absi(step) + 1):
		var to := Vector2i(ship.x, ship.y) + forward(ship.dir) * signi(step) * i
		if not is_free(cells_at(to.x, to.y, ship.dir, ship.len), fleet, ship.id, size):
			return false
	return true


## Copie du navire après un quart de tour autour de sa case centrale
## (1 = vers la gauche, -1 = vers la droite).
static func turned(ship: Dictionary, turn_by: int) -> Dictionary:
	var result := ship.duplicate(true)
	var middle: int = ship.len / 2
	result.dir = posmod(ship.dir + turn_by, 4)
	var stern := Vector2i(ship.x, ship.y) + (forward(ship.dir) - forward(result.dir)) * middle
	result.x = stern.x
	result.y = stern.y
	return result


## Seules les cases d'arrivée doivent être libres.
static func can_turn(ship: Dictionary, turn_by: int, fleet: Array, size: int) -> bool:
	if absi(turn_by) != 1 or is_sunk(ship):
		return false
	var after := turned(ship, turn_by)
	return is_free(cells_at(after.x, after.y, after.dir, after.len), fleet, ship.id, size)


# --- Placement -------------------------------------------------------------

func place_ship(seat: int, ship_id: int, x: int, y: int, dir: int) -> bool:
	if phase != Phase.PLACING or seats[seat].ready or dir < 0 or dir > 3:
		return false
	var ship := _own_ship(seat, ship_id)
	if ship.is_empty():
		return false
	if not is_free(cells_at(x, y, dir, ship.len), team_ships(ship.team), ship_id, grid):
		return false
	ship.x = x
	ship.y = y
	ship.dir = dir
	return true


## Replace au hasard les navires d'un joueur, sans toucher à ceux de ses équipiers.
func shuffle(seat: int) -> bool:
	if phase != Phase.PLACING or seats[seat].ready:
		return false
	var backup := ships.duplicate(true)
	for attempt in 50:
		if _place_seat(seat):
			return true
	ships = backup
	return false


func set_ready(seat: int) -> bool:
	if phase != Phase.PLACING or seats[seat].ready:
		return false
	seats[seat].ready = true
	for other in seats:
		if not other.ready:
			return true
	phase = Phase.PLAYING
	turn_no = 1
	turn_seat = _next_in_team(_rng.randi_range(0, 1))
	_last_in_team[seats[turn_seat].team] = turn_seat
	return true


# --- Actions ---------------------------------------------------------------
# Chaque action renvoie un évènement, ou un dictionnaire vide si elle est refusée.

func move(seat: int, ship_id: int, step: int) -> Dictionary:
	if phase != Phase.PLAYING or seat != turn_seat:
		return {}
	var ship := _own_ship(seat, ship_id)
	if ship.is_empty() or not can_move(ship, step, team_ships(ship.team), grid):
		return {}
	var delta := forward(ship.dir) * step
	ship.x += delta.x
	ship.y += delta.y
	_advance_turn()
	return {"type": "moved", "seat": seat, "ship": ship_id, "step": step}


func turn(seat: int, ship_id: int, turn_by: int) -> Dictionary:
	if phase != Phase.PLAYING or seat != turn_seat:
		return {}
	var ship := _own_ship(seat, ship_id)
	if ship.is_empty() or not can_turn(ship, turn_by, team_ships(ship.team), grid):
		return {}
	var after := turned(ship, turn_by)
	ship.x = after.x
	ship.y = after.y
	ship.dir = after.dir
	_advance_turn()
	return {"type": "turned", "seat": seat, "ship": ship_id, "turn": turn_by}


func fire(seat: int, x: int, y: int) -> Dictionary:
	if phase != Phase.PLAYING or seat != turn_seat:
		return {}
	if x < 0 or y < 0 or x >= grid or y >= grid:
		return {}
	var target_team: int = 1 - seats[seat].team
	var cell := Vector2i(x, y)
	var event := {"type": "fired", "seat": seat, "x": x, "y": y, "result": "miss"}
	for ship in team_ships(target_team):
		var index := cells_at(ship.x, ship.y, ship.dir, ship.len).find(cell)
		if index < 0:
			continue
		if ship.hits[index]:
			event.result = "again"
		else:
			ship.hits[index] = true
			event.result = "sunk" if is_sunk(ship) else "hit"
		if event.result == "sunk":
			event.len = ship.len
			event.victim = ship.seat
	marks[target_team][cell] = {"r": event.result, "t": turn_no}
	if _alive_seats(target_team).is_empty():
		phase = Phase.OVER
		winner = 1 - target_team
		turn_seat = -1
	else:
		_advance_turn()
	return event


# --- Vue d'un joueur -------------------------------------------------------

## Tout ce qu'un joueur a le droit de savoir. Les navires ennemis à flot n'y
## figurent jamais avant la fin de la partie.
func view_for(seat: int) -> Dictionary:
	var team: int = seats[seat].team
	var seat_infos: Array = []
	for i in seats.size():
		var info := seats[i].duplicate()
		info.afloat = afloat_count(i)
		seat_infos.append(info)
	var enemy_ships: Array = []
	var enemy_afloat: Array = []
	for ship in team_ships(1 - team):
		if is_sunk(ship) or phase == Phase.OVER:
			enemy_ships.append(ship.duplicate(true))
		if not is_sunk(ship):
			enemy_afloat.append(ship.len)
	enemy_afloat.sort()
	enemy_afloat.reverse()
	return {
		"phase": phase, "grid": grid, "team_size": team_size,
		"seat": seat, "team": team, "seats": seat_infos,
		"turn_seat": turn_seat, "turn_no": turn_no, "winner": winner,
		"ships": team_ships(team).duplicate(true),
		"enemy_ships": enemy_ships, "enemy_afloat": enemy_afloat,
		"marks_own": _marks_list(team), "marks_enemy": _marks_list(1 - team),
	}


func team_ships(team: int) -> Array:
	return ships.filter(func(ship: Dictionary) -> bool: return ship.team == team)


func afloat_count(seat: int) -> int:
	var count := 0
	for ship in ships:
		if ship.seat == seat and not is_sunk(ship):
			count += 1
	return count


# --- Interne ---------------------------------------------------------------

func _advance_turn() -> void:
	turn_no += 1
	turn_seat = _next_in_team(1 - seats[turn_seat].team)
	_last_in_team[seats[turn_seat].team] = turn_seat


## Joueur suivant de l'équipe, en sautant ceux qui n'ont plus de navire.
func _next_in_team(team: int) -> int:
	var alive := _alive_seats(team)
	for seat in alive:
		if seat > _last_in_team[team]:
			return seat
	return alive[0]


func _alive_seats(team: int) -> Array[int]:
	var result: Array[int] = []
	for seat in seats.size():
		if seats[seat].team == team and afloat_count(seat) > 0:
			result.append(seat)
	return result


func _own_ship(seat: int, ship_id: int) -> Dictionary:
	if ship_id < 0 or ship_id >= ships.size() or ships[ship_id].seat != seat:
		return {}
	return ships[ship_id]


func _marks_list(team: int) -> Array:
	var list: Array = []
	for cell: Vector2i in marks[team]:
		list.append({"x": cell.x, "y": cell.y, "r": marks[team][cell].r, "t": marks[team][cell].t})
	return list


func _place_everyone() -> bool:
	for ship in ships:
		ship.x = -1
	for seat in seats.size():
		if not _place_seat(seat):
			return false
	return true


func _place_seat(seat: int) -> bool:
	var own := ships.filter(func(ship: Dictionary) -> bool: return ship.seat == seat)
	for ship: Dictionary in own:
		ship.x = -1
	for ship: Dictionary in own:
		var placed := false
		for attempt in 200:
			var dir := _rng.randi_range(0, 3)
			var x := _rng.randi_range(0, grid - 1)
			var y := _rng.randi_range(0, grid - 1)
			if is_free(cells_at(x, y, dir, ship.len), team_ships(ship.team), ship.id, grid):
				ship.x = x
				ship.y = y
				ship.dir = dir
				placed = true
				break
		if not placed:
			return false
	return true


func _no_hits(length: int) -> Array:
	var hits: Array = []
	hits.resize(length)
	hits.fill(false)
	return hits
