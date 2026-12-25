class_name ShipFactory
extends RefCounted
## Construit les navires en 3D par le code : aucun modèle à télécharger, donc
## aucune question de licence. Proue vers +X, longueur en cases, origine au
## centre du navire et au niveau de l'eau.

const GREY := Color(0.30, 0.345, 0.38)
const LIGHT_GREY := Color(0.44, 0.48, 0.51)
const DARK := Color(0.13, 0.15, 0.17)
const DECK := Color(0.30, 0.27, 0.23)
const FLIGHT_DECK := Color(0.20, 0.22, 0.24)
const RED := Color(0.36, 0.09, 0.07)

static var _materials := {}


static func build(length: int, accent: Color) -> Node3D:
	var ship := Node3D.new()
	var half := length * 0.5 - 0.08
	var carrier := length == 5
	var beam := 0.36 if carrier else 0.19 + length * 0.025
	var deck_y := 0.36 if carrier else 0.22 + length * 0.015
	_hull(ship, half, beam, deck_y, carrier)
	match length:
		5:
			_carrier(ship, half, beam, deck_y)
		4:
			_battleship(ship, half, deck_y)
		3:
			_cruiser(ship, half, deck_y)
		_:
			_patrol(ship, deck_y)
	# Pavillon à la couleur du joueur.
	_cylinder(ship, Vector3(-half * 0.92, deck_y + 0.17, 0), 0.010, 0.34, LIGHT_GREY)
	_box(ship, Vector3(-half * 0.92 - 0.10, deck_y + 0.28, 0), Vector3(0.19, 0.11, 0.012), accent)
	return ship


static func _hull(ship: Node3D, half: float, beam: float, deck_y: float, blunt: bool) -> void:
	const STATIONS := 18
	var side := _tool()
	var keel := _tool()
	var deck := _tool()
	var rings: Array = []
	for i in STATIONS + 1:
		var t := float(i) / STATIONS
		var width := beam * minf(1.0, 0.72 + t * 2.0)
		if t > 0.62:
			var k := (t - 0.62) / 0.38
			width *= maxf(0.02, 1.0 - pow(k, 2.6 if blunt else 1.7))
		var sheer := 0.0 if blunt else pow(maxf(t - 0.5, 0.0) * 2.0, 2.0) * 0.10
		var x := lerpf(-half, half, t)
		var rake := pow(maxf(t - 0.8, 0.0) * 5.0, 1.5) * 0.12
		rings.append({
			"top": Vector3(x, deck_y + sheer, width),
			"line": Vector3(x - rake * 0.6, 0.04, width * 0.88),
			"low": Vector3(x - rake, -0.16, width * 0.6),
		})
	for i in STATIONS:
		var a: Dictionary = rings[i]
		var b: Dictionary = rings[i + 1]
		for s: float in [1.0, -1.0]:
			_quad(side, _z(a.line, s), _z(b.line, s), _z(b.top, s), _z(a.top, s), s < 0.0)
			_quad(keel, _z(a.low, s), _z(b.low, s), _z(b.line, s), _z(a.line, s), s < 0.0)
		_quad(deck, _z(a.top, 1), _z(b.top, 1), _z(b.top, -1), _z(a.top, -1), false)
	var stern: Dictionary = rings[0]
	_quad(side, _z(stern.line, -1), _z(stern.line, 1), _z(stern.top, 1), _z(stern.top, -1), false)
	_quad(keel, _z(stern.low, -1), _z(stern.low, 1), _z(stern.line, 1), _z(stern.line, -1), false)
	_commit(ship, side, GREY)
	_commit(ship, keel, RED)
	_commit(ship, deck, FLIGHT_DECK if blunt else DECK)


static func _carrier(ship: Node3D, half: float, beam: float, y: float) -> void:
	for i in 9:
		_box(ship, Vector3(lerpf(-half * 0.85, half * 0.7, i / 8.0), y + 0.004, 0.03), Vector3(0.26, 0.008, 0.022), LIGHT_GREY)
	_box(ship, Vector3(-half * 0.1, y + 0.004, -beam * 0.62), Vector3(half * 1.4, 0.008, 0.015), LIGHT_GREY)
	# Îlot décalé sur tribord.
	var island := Vector3(0.25, y, beam * 0.72)
	_box(ship, island + Vector3(0, 0.13, 0), Vector3(0.75, 0.26, 0.15), LIGHT_GREY)
	_box(ship, island + Vector3(0.1, 0.31, 0), Vector3(0.40, 0.12, 0.16), GREY)
	_box(ship, island + Vector3(0.1, 0.32, 0), Vector3(0.41, 0.035, 0.17), DARK)
	_cylinder(ship, island + Vector3(-0.22, 0.34, 0), 0.055, 0.18, DARK)
	_mast(ship, island + Vector3(0.05, 0.36, 0), 0.36)
	for i in 5:
		_plane(ship, Vector3(-half * 0.8 + i * 0.36, y + 0.05, -beam * 0.52 if i % 2 == 0 else beam * 0.45))


static func _battleship(ship: Node3D, half: float, y: float) -> void:
	_turret(ship, Vector3(half * 0.60, y, 0), 1.0, 1.15, 3)
	_turret(ship, Vector3(half * 0.36, y + 0.09, 0), 1.0, 1.15, 3)
	_turret(ship, Vector3(-half * 0.62, y, 0), -1.0, 1.15, 3)
	_box(ship, Vector3(-0.08, y + 0.09, 0), Vector3(1.05, 0.18, 0.34), GREY)
	_box(ship, Vector3(0.24, y + 0.28, 0), Vector3(0.34, 0.24, 0.26), LIGHT_GREY)
	_box(ship, Vector3(0.25, y + 0.35, 0), Vector3(0.35, 0.04, 0.27), DARK)
	_box(ship, Vector3(0.20, y + 0.48, 0), Vector3(0.18, 0.18, 0.16), LIGHT_GREY)
	_funnel(ship, Vector3(-0.18, y + 0.30, 0), 0.095, 0.30)
	_funnel(ship, Vector3(-0.44, y + 0.27, 0), 0.080, 0.26)
	_mast(ship, Vector3(0.18, y + 0.55, 0), 0.34)
	for i in 3:
		for s: float in [1.0, -1.0]:
			_turret(ship, Vector3(-0.42 + i * 0.28, y + 0.14, s * 0.18), 1.0, 0.4, 2)


static func _cruiser(ship: Node3D, half: float, y: float) -> void:
	_turret(ship, Vector3(half * 0.58, y, 0), 1.0, 0.85, 2)
	_turret(ship, Vector3(-half * 0.60, y, 0), -1.0, 0.85, 2)
	_box(ship, Vector3(0.0, y + 0.07, 0), Vector3(0.95, 0.14, 0.28), GREY)
	_box(ship, Vector3(0.26, y + 0.21, 0), Vector3(0.26, 0.18, 0.23), LIGHT_GREY)
	_box(ship, Vector3(0.27, y + 0.25, 0), Vector3(0.27, 0.035, 0.24), DARK)
	_funnel(ship, Vector3(-0.06, y + 0.23, 0), 0.075, 0.22)
	_mast(ship, Vector3(0.18, y + 0.28, 0), 0.32)
	for s: float in [1.0, -1.0]:
		_box(ship, Vector3(-0.34, y + 0.17, s * 0.08), Vector3(0.24, 0.05, 0.06), LIGHT_GREY)


static func _patrol(ship: Node3D, y: float) -> void:
	_turret(ship, Vector3(0.45, y, 0), 1.0, 0.65, 1)
	_box(ship, Vector3(0.0, y + 0.08, 0), Vector3(0.46, 0.16, 0.24), LIGHT_GREY)
	_box(ship, Vector3(0.03, y + 0.13, 0), Vector3(0.42, 0.035, 0.25), DARK)
	_box(ship, Vector3(-0.02, y + 0.19, 0), Vector3(0.24, 0.07, 0.18), GREY)
	_mast(ship, Vector3(-0.06, y + 0.20, 0), 0.26)
	_box(ship, Vector3(-0.48, y + 0.05, 0), Vector3(0.24, 0.09, 0.14), GREY)


# --- Pièces ----------------------------------------------------------------

static func _turret(ship: Node3D, at: Vector3, facing: float, scale: float, barrels: int) -> void:
	_cylinder(ship, at + Vector3(0, 0.035, 0) * scale, 0.12 * scale, 0.09 * scale, GREY)
	_box(ship, at + Vector3(0.01 * facing, 0.10, 0) * scale, Vector3(0.24, 0.09, 0.20) * scale, LIGHT_GREY)
	for i in barrels:
		var z := (i - (barrels - 1) * 0.5) * 0.06 * scale
		var barrel := _cylinder(ship, at + Vector3(0.23 * facing * scale, 0.115 * scale, z), 0.013 * scale + 0.002, 0.26 * scale, DARK)
		barrel.rotation.z = PI / 2 + 0.10 * facing


static func _funnel(ship: Node3D, at: Vector3, radius: float, tall: float) -> void:
	_cylinder(ship, at, radius, tall, GREY)
	_cylinder(ship, at + Vector3(0, tall * 0.5, 0), radius * 1.06, 0.05, DARK)


static func _mast(ship: Node3D, base: Vector3, tall: float) -> void:
	_cylinder(ship, base + Vector3(0, tall * 0.5, 0), 0.012, tall, DARK)
	_box(ship, base + Vector3(0, tall * 0.72, 0), Vector3(0.02, 0.012, 0.20), DARK)
	_box(ship, base + Vector3(0, tall * 0.5, 0), Vector3(0.03, 0.05, 0.13), LIGHT_GREY)


static func _plane(ship: Node3D, at: Vector3) -> void:
	_box(ship, at, Vector3(0.20, 0.03, 0.035), LIGHT_GREY)
	_box(ship, at, Vector3(0.06, 0.012, 0.22), GREY)
	_box(ship, at + Vector3(-0.09, 0.02, 0), Vector3(0.03, 0.04, 0.08), GREY)


static func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _instance(parent, mesh, at, color)


static func _cylinder(parent: Node3D, at: Vector3, radius: float, tall: float, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = tall
	mesh.radial_segments = 12
	mesh.rings = 1
	return _instance(parent, mesh, at, color)


static func _instance(parent: Node3D, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material(color)
	parent.add_child(node)
	return node


static func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.62
		mat.metallic = 0.25
		_materials[color] = mat
	return _materials[color]


static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	return tool


static func _z(point: Vector3, side: float) -> Vector3:
	return Vector3(point.x, point.y, point.z * side)


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, flip: bool) -> void:
	var order := [a, b, c, a, c, d] if flip else [a, c, b, a, d, c]
	for point: Vector3 in order:
		tool.add_vertex(point)


static func _commit(parent: Node3D, tool: SurfaceTool, color: Color) -> void:
	tool.generate_normals()
	_instance(parent, tool.commit(), Vector3.ZERO, color)
