class_name Effects
extends RefCounted
## Feu, fumée, gerbes d'eau et explosions.

static var _dot: GradientTexture2D


static func fire(size := 1.0) -> Node3D:
	var node := Node3D.new()
	var flames := _particles(14, 0.6, Vector3.UP * 0.7, 0.10 * size, true)
	flames.color_ramp = _ramp([Color(1, 0.85, 0.35, 0.9), Color(1, 0.35, 0.05, 0.7), Color(0.3, 0.05, 0, 0)])
	node.add_child(flames)
	node.add_child(smoke(size))
	return node


static func smoke(size := 1.0) -> CPUParticles3D:
	var puffs := _particles(16, 2.2, Vector3(0.25, 0.8, 0), 0.16 * size, false)
	puffs.color_ramp = _ramp([Color(0.1, 0.1, 0.1, 0.0), Color(0.12, 0.12, 0.13, 0.55), Color(0.35, 0.35, 0.37, 0.0)])
	puffs.scale_amount_curve = _curve(0.5, 1.8)
	return puffs


static func splash(parent: Node3D, at: Vector3) -> void:
	var drops := _burst(parent, at, 46, 1.1, 3.6, 0.09, false)
	drops.gravity = Vector3.DOWN * 7.0
	drops.spread = 16.0
	drops.color_ramp = _ramp([Color(1, 1, 1, 0.95), Color(0.8, 0.92, 1, 0.8), Color(0.8, 0.9, 1, 0)])
	drops.emitting = true


static func explosion(parent: Node3D, at: Vector3, power := 1.0) -> void:
	var flash := _burst(parent, at, int(40 * power), 0.7, 2.4 * power, 0.22, true)
	flash.spread = 90.0
	flash.color_ramp = _ramp([Color(1, 0.95, 0.7, 1), Color(1, 0.45, 0.08, 0.9), Color(0.2, 0.05, 0.02, 0)])
	flash.emitting = true
	var cloud := _burst(parent, at, int(24 * power), 1.8, 1.0 * power, 0.30, false)
	cloud.spread = 70.0
	cloud.gravity = Vector3.UP * 0.6
	cloud.color_ramp = _ramp([Color(0.1, 0.09, 0.08, 0.8), Color(0.2, 0.2, 0.2, 0.5), Color(0.4, 0.4, 0.4, 0)])
	cloud.scale_amount_curve = _curve(0.6, 2.0)
	cloud.emitting = true
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.6, 0.25)
	light.light_energy = 5.0 * power
	light.omni_range = 5.0
	parent.add_child(light)
	light.position = at + Vector3.UP * 0.6
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.7)
	tween.tween_callback(light.queue_free)


static func _burst(parent: Node3D, at: Vector3, amount: int, life: float, speed: float, size: float, additive: bool) -> CPUParticles3D:
	var burst := _particles(amount, life, Vector3.ZERO, size, additive)
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.9
	burst.direction = Vector3.UP
	burst.initial_velocity_min = speed * 0.35
	burst.initial_velocity_max = speed
	parent.add_child(burst)
	burst.position = at
	burst.finished.connect(burst.queue_free)
	return burst


static func _particles(amount: int, life: float, gravity: Vector3, size: float, additive: bool) -> CPUParticles3D:
	var node := CPUParticles3D.new()
	node.amount = amount
	node.lifetime = life
	node.gravity = gravity
	node.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	node.emission_sphere_radius = 0.07
	node.initial_velocity_min = 0.1
	node.initial_velocity_max = 0.35
	node.direction = Vector3.UP
	node.spread = 25.0
	node.scale_amount_min = 0.7
	node.scale_amount_max = 1.4
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size * 2.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_dot()
	quad.material = mat
	node.mesh = quad
	return node


static func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		_dot = GradientTexture2D.new()
		_dot.width = 64
		_dot.height = 64
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.gradient = _ramp([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	return _dot


static func _ramp(colors: Array) -> Gradient:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	gradient.colors = PackedColorArray(colors)
	return gradient


static func _curve(from: float, to: float) -> Curve:
	var curve := Curve.new()
	curve.max_value = maxf(from, to)
	curve.add_point(Vector2(0, from))
	curve.add_point(Vector2(1, to))
	return curve
