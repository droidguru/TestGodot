class_name HealthBar3D
extends Node3D
## Полоска здоровья с числом над головой; всегда повёрнута к камере.

var width := 1.4
var color := Color(0.3, 0.9, 0.3)
## Если true — цвет меняется от красного (мало HP) к зелёному.
var use_gradient := false

var _fill: MeshInstance3D
var _mat: StandardMaterial3D
var _label: Label3D


func _init(bar_width := 1.4, bar_color := Color(0.3, 0.9, 0.3), gradient := false) -> void:
	width = bar_width
	color = bar_color
	use_gradient = gradient

	add_child(Fx.billboard_quad(Vector2(width + 0.06, 0.2), Color(0.08, 0.08, 0.1, 0.9), 0))
	_fill = Fx.billboard_quad(Vector2(width, 0.14), color, 1)
	_mat = _fill.material_override as StandardMaterial3D
	add_child(_fill)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.pixel_size = 0.005
	_label.font_size = 48
	_label.outline_size = 12
	_label.render_priority = 3
	_label.outline_render_priority = 2
	_label.position = Vector3(0, 0.26, 0)
	add_child(_label)


func set_value(hp: int, max_hp: int) -> void:
	var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
	_fill.visible = ratio > 0.0
	_fill.scale.x = maxf(ratio, 0.001)
	_fill.position.x = -(1.0 - ratio) * width * 0.5
	if use_gradient:
		_mat.albedo_color = Color(0.95, 0.25, 0.2).lerp(Color(0.3, 0.9, 0.3), ratio)
	else:
		_mat.albedo_color = color
	_label.text = str(hp)
