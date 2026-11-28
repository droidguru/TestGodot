class_name Bullet
extends Area3D
## Снаряд: летит по прямой до max_distance, наносит урон первому задетому телу.
## В кого он может попасть, задаёт стреляющий через collision_mask.

## Маски столкновений: мир (слой 1) + враги (слой 3) или мир + игрок (слой 2).
const MASK_HITS_ENEMIES := 1 | 4
const MASK_HITS_PLAYER := 1 | 2

var direction := Vector3.FORWARD
var speed := 20.0
var max_distance := 9.0
var damage := 100
var is_super := false
var is_enemy := false
var shooter: Node = null

var _travelled := 0.0
var _done := false

static var _super_material: StandardMaterial3D
static var _enemy_material: StandardMaterial3D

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
	elif is_enemy:
		if _enemy_material == null:
			_enemy_material = StandardMaterial3D.new()
			_enemy_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_enemy_material.albedo_color = Color(1.0, 0.2, 0.5)
		_mesh.material_override = _enemy_material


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
