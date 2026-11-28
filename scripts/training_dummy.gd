class_name TrainingDummy
extends StaticBody3D
## Тренировочный манекен: получает урон, показывает HP, возрождается.

const FLASH_TIME := 0.12

@export var max_hp := 1200
@export var respawn_time := 3.0
## Если не ноль — манекен ходит туда-обратно на это смещение.
@export var move_offset := Vector3.ZERO
@export var move_period := 4.0

var hp := 0
var alive := true

var _origin := Vector3.ZERO
var _time := 0.0
var _flash := 0.0
var _layer := 0
var _materials: Array[StandardMaterial3D] = []
var _base_colors: Array[Color] = []
var _hp_bar: HealthBar3D
var _tilt_tween: Tween

@onready var _body: Node3D = $Body


func _ready() -> void:
	add_to_group("enemies")
	_origin = global_position
	_layer = collision_layer
	for mi: MeshInstance3D in [$Body/Mesh, $Body/Head]:
		var mat := (mi.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		mi.material_override = mat
		_materials.append(mat)
		_base_colors.append(mat.albedo_color)
	_hp_bar = HealthBar3D.new(1.4, Color.WHITE, true)
	_hp_bar.position = Vector3(0, 2.35, 0)
	add_child(_hp_bar)
	hp = max_hp
	_update_bar()


func _physics_process(delta: float) -> void:
	if move_offset != Vector3.ZERO:
		_time += delta
		global_position = _origin + move_offset * sin(_time * TAU / move_period)

	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		var k := _flash / FLASH_TIME
		for i in _materials.size():
			_materials[i].albedo_color = _base_colors[i].lerp(Color.WHITE, k)


func take_damage(amount: int, from_dir: Vector3) -> void:
	if not alive:
		return
	hp = maxi(hp - amount, 0)
	_flash = FLASH_TIME
	_update_bar()
	Fx.damage_number(get_parent(), global_position + Vector3(0, 2.0, 0), str(amount), Color(1.0, 0.9, 0.3))

	# Покачивание от попадания.
	if _tilt_tween:
		_tilt_tween.kill()
	_body.rotation = Vector3(from_dir.z, 0.0, -from_dir.x) * 0.3
	_tilt_tween = create_tween()
	_tilt_tween.tween_property(_body, "rotation", Vector3.ZERO, 0.45) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	if hp == 0:
		_die()


func _die() -> void:
	alive = false
	visible = false
	set_deferred("collision_layer", 0)
	get_tree().create_timer(respawn_time).timeout.connect(_respawn)


func _respawn() -> void:
	hp = max_hp
	alive = true
	visible = true
	collision_layer = _layer
	_update_bar()
	_body.scale = Vector3.ONE * 0.2
	create_tween().tween_property(_body, "scale", Vector3.ONE, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_bar() -> void:
	_hp_bar.set_value(hp, max_hp)
