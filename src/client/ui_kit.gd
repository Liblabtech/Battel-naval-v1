class_name UiKit
extends RefCounted
## Style commun de l'interface.

const INK := Color(0.90, 0.95, 0.98)
const MUTED := Color(0.62, 0.72, 0.78)
const ACCENT := Color(0.20, 0.62, 0.86)
const DANGER := Color(0.98, 0.50, 0.40)


static func theme() -> Theme:
	var result := Theme.new()
	result.default_font_size = 17
	result.set_color("font_color", "Label", INK)
	result.set_stylebox("panel", "PanelContainer", box(Color(0.03, 0.08, 0.12, 0.84), 10, 16))
	for state: Array in [["normal", 0.0], ["hover", 0.12], ["pressed", -0.2], ["focus", 0.0]]:
		var style := box(Color(0.10, 0.22, 0.30).lightened(maxf(state[1], 0.0)).darkened(maxf(-state[1], 0.0)), 7, 10)
		style.content_margin_left = 16
		style.content_margin_right = 16
		if state[0] == "focus":
			style.draw_center = false
			style.border_color = ACCENT
			style.set_border_width_all(2)
		result.set_stylebox(state[0], "Button", style)
	var off := box(Color(0.08, 0.13, 0.17, 0.7), 7, 10)
	off.content_margin_left = 16
	off.content_margin_right = 16
	result.set_stylebox("disabled", "Button", off)
	result.set_color("font_color", "Button", INK)
	result.set_color("font_disabled_color", "Button", Color(0.45, 0.52, 0.57))
	var field := box(Color(0.01, 0.04, 0.06, 0.9), 7, 10)
	field.border_color = Color(0.22, 0.36, 0.44)
	field.set_border_width_all(1)
	result.set_stylebox("normal", "LineEdit", field)
	result.set_color("font_color", "LineEdit", INK)
	return result


static func box(color: Color, radius: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


static func label(text: String, size := 17, color := INK) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	return node


static func button(text: String, action: Callable, primary := false) -> Button:
	var node := Button.new()
	node.text = text
	node.pressed.connect(action)
	if primary:
		for state: Array in [["normal", 0.0], ["hover", 0.15]]:
			var style := box(Color(0.08, 0.46, 0.68).lightened(state[1]), 7, 10)
			style.content_margin_left = 18
			style.content_margin_right = 18
			node.add_theme_stylebox_override(state[0], style)
	return node


static func column(gap := 10) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	return node


static func row(gap := 10) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	return node


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
