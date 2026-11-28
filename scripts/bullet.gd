class_name Bullet
extends Area3D
## Снаряд: летит по прямой до max_distance, наносит урон первому задетому телу.

var direction := Vector3.FORWARD
var speed := 20.0
var max_distance := 9.0
var damage := 100
var is_super := false
var shooter: Node = null

var _travelled := 0.0
var _done := false

static var _super_material: StandardMaterial3D

@onready var _mesh: MeshInstance3D = $Mesh


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	if is_super:
		if _super_material == null:
			_super_material = StandardMaterial3D.new()
			_super_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_super_material.albedo_color = Color(1.0, 0.9, 0.2)
		_mesh.material_override = _super_material
		_mesh.scale = Vector3.ONE * 1.5


func _physics_process(delta: float) -> void:
	if _done:
		return
	var step := speed * delta
	global_position += direction * step
	_travelled += step
	# Ближе к концу дальности снаряд уменьшается.
	var left := max_distance - _travelled
	if left < 1.0:
		scale = Vector3.ONE * maxf(left, 0.2)
	if _travelled >= max_distance:
		_finish()


func _on_body_entered(body: Node3D) -> void:
	if _done:
		return
	if body.has_method("take_damage"):
		body.take_damage(damage, direction)
		if is_instance_valid(shooter) and shooter.has_method("on_bullet_hit"):
			shooter.on_bullet_hit(is_super)
	_finish()


func _finish() -> void:
	_done = true
	set_deferred("monitoring", false)
	queue_free()
