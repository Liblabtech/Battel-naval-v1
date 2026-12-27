class_name Bot
extends RefCounted
## Adversaire automatique simple. Il ne voit que `view_for()`, comme un humain :
## il ne triche pas.

const FLEE_CHANCE := 0.35


## Renvoie {kind: "move", ship, step} ou {kind: "fire", x, y}.
static func choose(view: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if rng.randf() < FLEE_CHANCE:
		var escape := _escape(view, rng)
		if not escape.is_empty():
			return escape
	return _shot(view, rng)


## Déplace un navire touché pendant le dernier tour de table.
static func _escape(view: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var recent: Array[Vector2i] = []
	for mark: Dictionary in view.marks_own:
		if mark.r == "hit" and view.turn_no - mark.t <= view.seats.size():
			recent.append(Vector2i(mark.x, mark.y))
	for ship: Dictionary in view.ships:
		if ship.seat != view.seat or NavalMatch.is_sunk(ship):
			continue
		for cell in NavalMatch.cells_at(ship.x, ship.y, ship.dir, ship.len):
			if cell not in recent:
				continue
			var steps := [-2, -1, 1, 2].filter(func(step: int) -> bool:
				return NavalMatch.can_move(ship, step, view.ships, view.grid))
			if not steps.is_empty():
				return {"kind": "move", "ship": ship.id, "step": steps[rng.randi() % steps.size()]}
	return {}


static func _shot(view: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var wrecks := {}
	for ship: Dictionary in view.enemy_ships:
		for cell in NavalMatch.cells_at(ship.x, ship.y, ship.dir, ship.len):
			wrecks[cell] = true
	var shot_at := {}
	for mark: Dictionary in view.marks_enemy:
		shot_at[Vector2i(mark.x, mark.y)] = mark
	var best: Array[Vector2i] = []
	var best_score := -INF
	for x: int in view.grid:
		for y: int in view.grid:
			var cell := Vector2i(x, y)
			if wrecks.has(cell):
				continue
			var score := 0.0
			if shot_at.has(cell):
				# Une case déjà visée redevient intéressante avec le temps.
				score = -20.0 + minf(view.turn_no - shot_at[cell].t, 60.0) * 0.25
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var near: Dictionary = shot_at.get(cell + side, {})
				if near.get("r", "") in ["hit", "again"] and not wrecks.has(cell + side):
					score += maxf(1.0, 10.0 - (view.turn_no - near.t) * 0.5)
			if score > best_score + 0.001:
				best_score = score
				best = [cell]
			elif absf(score - best_score) <= 0.001:
				best.append(cell)
	var pick := best[rng.randi() % best.size()]
	return {"kind": "fire", "x": pick.x, "y": pick.y}
