class_name EnemyShooter
extends CharacterBody3D
## Враг-стрелок.
## Бродит возле точки появления. Заметив игрока (в радиусе и не за стеной) — держит
## дистанцию, ходит боком и стреляет очередями. Перед выстрелом на земле на
## мгновение появляется красная линия, чтобы от выстрела можно было увернуться.
## Потеряв игрока из виду, какое-то время идёт туда, где видел его в последний раз.

const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const GRAVITY := 25.0
const FLASH_TIME := 0.12

@export_group("Здоровье")
@export var max_hp := 1400
@export var respawn_time := 5.0

@export_group("Движение")
@export var move_speed := 3.8
@export var acceleration := 30.0
@export var turn_speed := 10.0
## Радиус блуждания вокруг точки появления, пока игрок не замечен.
@export var wander_radius := 2.5

@export_group("Поведение")
@export var aggro_range := 11.0
@export var preferred_distance := 6.0
## Сколько секунд враг ищет игрока после того, как потерял его из виду.
@export var chase_memory := 3.0

@export_group("Атака")
@export var attack_range := 8.5
@export var max_ammo := 3
@export var reload_time := 1.8
## Сколько длится «наводка» (красная линия) перед выстрелом.
@export var windup_time := 0.4
@export var bullet_damage := 140
@export var bullet_speed := 15.0
@export var burst_count := 3
@export var burst_interval := 0.1
## Случайный разброс прицела в градусах.
@export var spread_deg := 5.0
@export var attack_pause_min := 0.5
@export var attack_pause_max := 1.3

var hp := 0
var alive := true

var _player: Player
var _spawn := Vector3.ZERO
var _layer := 0
var _mask := 0
var _ammo := 0.0
var _attack_timer := 1.0
var _windup := 0.0
var _aim_dir := Vector3.FORWARD
var _face_dir := Vector3.BACK
var _strafe := 1.0
var _think := 0.0
var _wall_cooldown := 0.0
var _chase_timer := 0.0
var _last_seen := Vector3.ZERO
var _wander_target := Vector3.ZERO
var _flash := 0.0
var _body_mat: StandardMaterial3D
var _body_color := Color.WHITE
var _hp_bar: HealthBar3D
var _indicator: MeshInstance3D

@onready var _body: Node3D = $Body


func _ready() -> void:
	add_to_group("enemies")
	_spawn = global_position
	_wander_target = _spawn
	_layer = collision_layer
	_mask = collision_mask
	hp = max_hp
	_ammo = max_ammo
	_attack_timer = randf_range(attack_pause_min, attack_pause_max)

	var body_mesh := $Body/Mesh as MeshInstance3D
	_body_mat = (body_mesh.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	body_mesh.material_override = _body_mat
	_body_color = _body_mat.albedo_color

	_hp_bar = HealthBar3D.new(1.4, Color(0.95, 0.25, 0.25))
	_hp_bar.position = Vector3(0, 2.35, 0)
	add_child(_hp_bar)
	_hp_bar.set_value(hp, max_hp)

	_indicator = Fx.ground_indicator(Fx.rect_mesh(0.5, attack_range), Color(1.0, 0.15, 0.15, 0.45))
	add_child(_indicator)


func _physics_process(delta: float) -> void:
	if not alive:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Player
	if _ammo < max_ammo:
		_ammo = minf(_ammo + delta / reload_time, max_ammo)
	_wall_cooldown = maxf(_wall_cooldown - delta, 0.0)

	var move := Vector3.ZERO
	if _can_see_player():
		_chase_timer = chase_memory
		_last_seen = _player.global_position
		move = _combat(delta)
	else:
		_windup = 0.0
		_chase_timer = maxf(_chase_timer - delta, 0.0)
		if _chase_timer > 0.0 and _player and _player.alive:
			var to_last := Fx.flat(_last_seen - global_position)
			if to_last.length() > 0.5:
				move = to_last.normalized()
		else:
			move = _wander(delta)
		if move.length() > 0.1:
			_face_dir = move.normalized()

	var target := move.limit_length(1.0) * move_speed
	velocity.x = move_toward(velocity.x, target.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * delta)
	velocity.y -= GRAVITY * delta
	move_and_slide()

	# Упёрся в стену — меняем направление шага в сторону.
	if is_on_wall() and _wall_cooldown <= 0.0:
		_strafe = -_strafe
		_wall_cooldown = 0.6

	_body.rotation.y = lerp_angle(_body.rotation.y, Fx.yaw(_face_dir), 1.0 - exp(-turn_speed * delta))
	_indicator.visible = _windup > 0.0
	_indicator.rotation.y = Fx.yaw(_aim_dir)

	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		_body_mat.albedo_color = _body_color.lerp(Color.WHITE, _flash / FLASH_TIME)


func _combat(delta: float) -> Vector3:
	var to := Fx.flat(_player.global_position - global_position)
	var dist := to.length()
	var dir := to / dist if dist > 0.01 else _face_dir
	_face_dir = _aim_dir if _windup > 0.0 else dir

	_think -= delta
	if _think <= 0.0:
		_think = randf_range(0.7, 1.8)
		_strafe = [-1.0, 1.0].pick_random()

	var move := dir.cross(Vector3.UP) * _strafe * 0.7
	if dist > preferred_distance + 1.0:
		move += dir
	elif dist < preferred_distance - 1.0:
		move -= dir

	if _windup > 0.0:
		_windup -= delta
		move *= 0.25  # во время наводки почти стоит
		if _windup <= 0.0:
			_fire(_aim_dir)
	else:
		_attack_timer -= delta
		if _attack_timer <= 0.0 and dist <= attack_range and _ammo >= 1.0:
			_windup = windup_time
			_aim_dir = _lead_direction(dist)
	return move


func _wander(delta: float) -> Vector3:
	_think -= delta
	var to := Fx.flat(_wander_target - global_position)
	if to.length() < 0.4 or _think <= 0.0:
		_think = randf_range(1.5, 3.5)
		var angle := randf() * TAU
		var radius := randf() * wander_radius
		_wander_target = _spawn + Vector3(cos(angle), 0.0, sin(angle)) * radius
		return Vector3.ZERO
	return to.normalized() * 0.45


func _can_see_player() -> bool:
	if _player == null or not _player.alive:
		return false
	var see_range := aggro_range * (1.4 if _chase_timer > 0.0 else 1.0)
	if Fx.flat(_player.global_position - global_position).length() > see_range:
		return false
	# Луч только по слою «мир»: стены закрывают обзор.
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0, 0.8, 0), _player.global_position + Vector3(0, 0.8, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Направление выстрела с небольшим упреждением и случайным разбросом.
func _lead_direction(dist: float) -> Vector3:
	var flight_time := dist / bullet_speed
	var predicted := _player.global_position + _player.velocity * flight_time * 0.5
	var d := Fx.flat(predicted - global_position)
	if d.length() < 0.01:
		d = _face_dir
	return d.normalized().rotated(Vector3.UP, deg_to_rad(randf_range(-spread_deg, spread_deg)))


func _fire(dir: Vector3) -> void:
	_ammo -= 1.0
	_attack_timer = randf_range(attack_pause_min, attack_pause_max)
	_body.scale = Vector3(1.15, 0.85, 1.15)
	create_tween().tween_property(_body, "scale", Vector3.ONE, 0.15)
	for i in burst_count:
		if not alive:
			return
		_spawn_bullet(dir.rotated(Vector3.UP, randf_range(-0.04, 0.04)))
		if i < burst_count - 1:
			await get_tree().create_timer(burst_interval, false).timeout


func _spawn_bullet(dir: Vector3) -> void:
	var bullet := BULLET_SCENE.instantiate() as Bullet
	bullet.direction = dir
	bullet.speed = bullet_speed
	bullet.max_distance = attack_range
	bullet.damage = bullet_damage
	bullet.is_enemy = true
	bullet.shooter = self
	bullet.collision_mask = Bullet.MASK_HITS_PLAYER
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = global_position + Vector3(0, 0.8, 0) + dir * 0.5


## Вызывается снарядом игрока.
func take_damage(amount: int, _from_dir: Vector3) -> void:
	if not alive:
		return
	hp = maxi(hp - amount, 0)
	_flash = FLASH_TIME
	_hp_bar.set_value(hp, max_hp)
	Fx.damage_number(get_parent(), global_position + Vector3(0, 2.0, 0), str(amount), Color(1.0, 0.9, 0.3))
	# Получив урон, враг идёт искать стрелявшего.
	if _player and _player.alive:
		_chase_timer = chase_memory
		_last_seen = _player.global_position
	if hp == 0:
		_die()


func _die() -> void:
	alive = false
	visible = false
	_windup = 0.0
	velocity = Vector3.ZERO
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	get_tree().create_timer(respawn_time, false).timeout.connect(_respawn)


func _respawn() -> void:
	global_position = _spawn
	hp = max_hp
	_ammo = max_ammo
	_chase_timer = 0.0
	_flash = 0.0
	_body_mat.albedo_color = _body_color
	alive = true
	visible = true
	collision_layer = _layer
	collision_mask = _mask
	_hp_bar.set_value(hp, max_hp)
	_body.scale = Vector3.ONE * 0.2
	create_tween().tween_property(_body, "scale", Vector3.ONE, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
