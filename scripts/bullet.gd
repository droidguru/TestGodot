class_name Bullet
extends Node3D
## Снаряд: летит по прямой до max_distance, наносит урон первому задетому телу.
## Попадания проверяются «протягиванием» сферы по пути за каждый шаг физики
## (shape cast) — так пуля не пролетает сквозь цели и надёжно цепляет стены.
## В кого он может попасть, задаёт стреляющий через collision_mask.

## Маски столкновений: мир (слой 1) + враги (слой 3) или мир + игрок (слой 2).
const MASK_HITS_ENEMIES := 1 | 4
const MASK_HITS_PLAYER := 1 | 2
const RADIUS := 0.18

var direction := Vector3.FORWARD
var speed := 20.0
var max_distance := 9.0
var damage := 100
var is_super := false
var is_enemy := false
var shooter: Node = null
var collision_mask := MASK_HITS_ENEMIES

var _travelled := 0.0
var _done := false
var _query := PhysicsShapeQueryParameters3D.new()

static var _super_material: StandardMaterial3D
static var _enemy_material: StandardMaterial3D
static var _sphere: SphereShape3D

@onready var _mesh: MeshInstance3D = $Mesh


func _ready() -> void:
	if _sphere == null:
		_sphere = SphereShape3D.new()
		_sphere.radius = RADIUS
	_query.shape = _sphere
	_query.collision_mask = collision_mask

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
	var step := minf(speed * delta, max_distance - _travelled)
	var space := get_world_3d().direct_space_state

	# Протягиваем сферу от текущей позиции на длину шага.
	_query.transform = Transform3D(Basis.IDENTITY, global_position)
	_query.motion = direction * step
	var fractions := space.cast_motion(_query)
	if fractions.size() == 2 and fractions[1] < 1.0:
		var hit_pos := global_position + direction * step * fractions[1]
		_query.transform = Transform3D(Basis.IDENTITY, hit_pos)
		_query.motion = Vector3.ZERO
		var hits := space.intersect_shape(_query, 1)
		global_position = hit_pos
		_hit(hits[0]["collider"] if not hits.is_empty() else null)
		return

	global_position += direction * step
	_travelled += step
	# Ближе к концу дальности снаряд уменьшается.
	var left := max_distance - _travelled
	if left < 1.0:
		scale = Vector3.ONE * maxf(left, 0.2)
	if _travelled >= max_distance - 0.001:
		_finish()


func _hit(body: Object) -> void:
	if body != null and body.has_method("take_damage"):
		body.take_damage(damage, direction)
		if is_instance_valid(shooter) and shooter.has_method("on_bullet_hit"):
			shooter.on_bullet_hit(is_super)
	_finish()


func _finish() -> void:
	_done = true
	queue_free()
