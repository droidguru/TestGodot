class_name Player
extends CharacterBody3D
## Персонаж с управлением «два стика»:
##   левый стик / WASD — движение;
##   правый стик / мышь — прицел, отпускание — выстрел; тап — автоприцел;
##   супер копится попаданиями и стреляет веером.

signal super_changed(charge: float)
signal hp_changed(hp: int, max_hp: int)
signal died
signal respawned

enum AimKind { NONE, ATTACK, SUPER }

const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const GRAVITY := 25.0
const STICK_AIM_THRESHOLD := 0.35
const AMMO_SEG_W := 0.4
const AMMO_FULL := Color(1.0, 0.6, 0.1)
const AMMO_CHARGING := Color(0.65, 0.42, 0.2)
const FLASH_TIME := 0.15

@export_group("Здоровье")
@export var max_hp := 2400
@export var respawn_time := 3.0
## Через сколько секунд без урона и без стрельбы начинается восстановление.
@export var regen_delay := 3.0
## Доля max_hp, восстанавливаемая за секунду.
@export var regen_per_second := 0.13

@export_group("Движение")
@export var move_speed := 6.0
@export var acceleration := 45.0
@export var turn_speed := 16.0

@export_group("Атака")
@export var max_ammo := 3
## Время перезарядки одного патрона, сек.
@export var reload_time := 1.3
@export var attack_cooldown := 0.3
@export var attack_range := 9.0
@export var bullet_speed := 22.0
@export var bullet_damage := 120
@export var burst_count := 3
@export var burst_interval := 0.07

@export_group("Супер")
## Сколько попаданий обычной атакой нужно, чтобы зарядить супер.
@export var super_hits_needed := 12
@export var super_bullet_count := 9
@export var super_spread_deg := 50.0
@export var super_range := 7.0
@export var super_bullet_speed := 17.0
@export var super_damage := 200

var ammo := 0.0
var super_charge := 0.0
var hp := 0
var alive := true

var _move_joystick: VirtualJoystick
var _attack_joystick: VirtualJoystick
var _super_joystick: VirtualJoystick

var _cooldown := 0.0
var _face_dir := Vector3.FORWARD
var _face_lock := 0.0
var _aim_kind := AimKind.NONE
var _aim_dir := Vector3.FORWARD
var _mouse_attack_held := false
var _mouse_super_held := false
var _gamepad_aiming := false
var _gamepad_dir := Vector3.FORWARD
var _bob_time := 0.0
var _spawn_pos := Vector3.ZERO
var _calm_time := 0.0
var _regen_accum := 0.0
var _flash := 0.0
var _body_mat: StandardMaterial3D
var _body_color := Color.WHITE
var _hp_bar: HealthBar3D

var _attack_indicator: MeshInstance3D
var _super_indicator: MeshInstance3D
var _ammo_fills: Array[MeshInstance3D] = []
var _ammo_mats: Array[StandardMaterial3D] = []
var _ammo_x: Array[float] = []

@onready var _body: Node3D = $Body
@onready var _super_ring: MeshInstance3D = $SuperRing


func _ready() -> void:
	add_to_group("player")
	_spawn_pos = global_position
	ammo = max_ammo
	hp = max_hp

	var body_mesh := $Body/Mesh as MeshInstance3D
	_body_mat = (body_mesh.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	body_mesh.material_override = _body_mat
	_body_color = _body_mat.albedo_color

	_attack_indicator = Fx.ground_indicator(Fx.rect_mesh(0.55, attack_range), Color(1, 1, 1, 0.35))
	add_child(_attack_indicator)
	_super_indicator = Fx.ground_indicator(Fx.wedge_mesh(super_range, super_spread_deg), Color(1.0, 0.85, 0.1, 0.35))
	add_child(_super_indicator)
	_build_ammo_bar()
	_hp_bar = HealthBar3D.new(1.3, Color(0.3, 0.9, 0.3))
	_hp_bar.position = Vector3(0, 2.35, 0)
	add_child(_hp_bar)
	_hp_bar.set_value(hp, max_hp)


## Подключение экранных джойстиков (вызывается из HUD).
func bind_joysticks(move: VirtualJoystick, attack: VirtualJoystick, super_stick: VirtualJoystick) -> void:
	_move_joystick = move
	_attack_joystick = attack
	_super_joystick = super_stick
	_attack_joystick.released.connect(_on_attack_stick_released)
	_super_joystick.released.connect(_on_super_stick_released)


func is_super_ready() -> bool:
	return super_charge >= 1.0


# --- Основной цикл -----------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not alive:
		return
	_update_regen(delta)
	_cooldown = maxf(_cooldown - delta, 0.0)
	_face_lock = maxf(_face_lock - delta, 0.0)
	if ammo < max_ammo:
		ammo = minf(ammo + delta / reload_time, max_ammo)

	# Движение
	var move_input := _get_move_input()
	var target := Vector3(move_input.x, 0.0, move_input.y) * move_speed
	velocity.x = move_toward(velocity.x, target.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * delta)
	velocity.y -= GRAVITY * delta
	move_and_slide()

	_update_gamepad_aim()
	_update_aim_state()
	_update_facing(delta, move_input)
	_update_visuals(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not alive:
		return
	# Игнорируем мышь, эмулированную из касаний (на телефоне стики обрабатываются отдельно).
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	# Мышь: зажал — видно прицел, отпустил — выстрел в сторону курсора.
	if event.is_action_pressed("attack"):
		_mouse_attack_held = true
	elif event.is_action_released("attack") and _mouse_attack_held:
		_mouse_attack_held = false
		try_attack(_mouse_dir())

	if event.is_action_pressed("super") and is_super_ready():
		_mouse_super_held = true
	elif event.is_action_released("super") and _mouse_super_held:
		_mouse_super_held = false
		try_super(_mouse_dir())

	# Клавиши/кнопки «автоприцела».
	if event.is_action_pressed("auto_attack"):
		try_attack(_auto_aim_dir(attack_range))
	if event.is_action_pressed("auto_super"):
		if _gamepad_aiming:
			try_super(_gamepad_dir)
		else:
			try_super(_auto_aim_dir(super_range))


# --- Ввод ---------------------------------------------------------------------

func _get_move_input() -> Vector2:
	if _move_joystick and _move_joystick.is_held:
		return _move_joystick.output
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


## Правый стик геймпада: отклонил — целишься, отпустил — выстрел.
func _update_gamepad_aim() -> void:
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down", 0.2)
	if stick.length() > STICK_AIM_THRESHOLD:
		_gamepad_aiming = true
		_gamepad_dir = _stick_to_world(stick)
	elif _gamepad_aiming:
		_gamepad_aiming = false
		try_attack(_gamepad_dir)


func _update_aim_state() -> void:
	_aim_kind = AimKind.NONE
	if _attack_joystick and _attack_joystick.is_held and _attack_joystick.output != Vector2.ZERO:
		_aim_kind = AimKind.ATTACK
		_aim_dir = _stick_to_world(_attack_joystick.output)
	elif _super_joystick and _super_joystick.is_held and _super_joystick.output != Vector2.ZERO:
		_aim_kind = AimKind.SUPER
		_aim_dir = _stick_to_world(_super_joystick.output)
	elif _mouse_attack_held:
		_aim_kind = AimKind.ATTACK
		_aim_dir = _mouse_dir()
	elif _mouse_super_held:
		_aim_kind = AimKind.SUPER
		_aim_dir = _mouse_dir()
	elif _gamepad_aiming:
		_aim_kind = AimKind.ATTACK
		_aim_dir = _gamepad_dir


func _on_attack_stick_released(output: Vector2) -> void:
	if output == Vector2.ZERO:
		try_attack(_auto_aim_dir(attack_range))  # тап — автоприцел
	else:
		try_attack(_stick_to_world(output))


func _on_super_stick_released(output: Vector2) -> void:
	if output == Vector2.ZERO:
		try_super(_auto_aim_dir(super_range))
	else:
		try_super(_stick_to_world(output))


# --- Атака ----------------------------------------------------------------------

func try_attack(dir: Vector3) -> void:
	if not alive or _cooldown > 0.0 or ammo < 1.0:
		return
	ammo -= 1.0
	_cooldown = attack_cooldown
	_calm_time = 0.0
	_look_now(dir)
	_recoil()
	for i in burst_count:
		if not alive:
			return
		var spread := randf_range(-0.035, 0.035)
		_spawn_bullet(dir.rotated(Vector3.UP, spread), bullet_speed, attack_range, bullet_damage, false)
		if i < burst_count - 1:
			await get_tree().create_timer(burst_interval, false).timeout


func try_super(dir: Vector3) -> void:
	if not alive or not is_super_ready():
		return
	super_charge = 0.0
	_calm_time = 0.0
	super_changed.emit(super_charge)
	_look_now(dir)
	_recoil()
	var spread := deg_to_rad(super_spread_deg)
	for i in super_bullet_count:
		var t := float(i) / float(maxi(super_bullet_count - 1, 1)) - 0.5
		_spawn_bullet(dir.rotated(Vector3.UP, t * spread), super_bullet_speed, super_range, super_damage, true)


## Вызывается снарядом при попадании.
func on_bullet_hit(was_super: bool) -> void:
	if was_super or is_super_ready():
		return
	super_charge = minf(super_charge + 1.0 / super_hits_needed, 1.0)
	super_changed.emit(super_charge)


func _spawn_bullet(dir: Vector3, speed: float, distance: float, damage: int, is_super: bool) -> void:
	var bullet := BULLET_SCENE.instantiate() as Bullet
	bullet.direction = dir
	bullet.speed = speed
	bullet.max_distance = distance
	bullet.damage = damage
	bullet.is_super = is_super
	bullet.shooter = self
	bullet.collision_mask = Bullet.MASK_HITS_ENEMIES
	get_parent().add_child(bullet)
	bullet.global_position = global_position + Vector3(0, 0.8, 0) + dir * 0.5


## Направление на ближайшую живую цель в радиусе, которую не закрывает стена.
func _auto_aim_dir(max_range: float) -> Vector3:
	var best: Node3D = null
	var best_dist := max_range * 1.15
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Node3D
		if enemy == null or not enemy.get("alive"):
			continue
		var d := _flat(enemy.global_position - global_position).length()
		if d < best_dist and _has_line_of_sight(enemy):
			best_dist = d
			best = enemy
	if best:
		var v := _flat(best.global_position - global_position)
		if v.length() > 0.01:
			return v.normalized()
	return _face_dir


func _has_line_of_sight(target: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0, 0.8, 0), target.global_position + Vector3(0, 0.8, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _mouse_dir() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return _face_dir
	var mouse := get_viewport().get_mouse_position()
	var plane := Plane(Vector3.UP, global_position.y)
	var hit = plane.intersects_ray(cam.project_ray_origin(mouse), cam.project_ray_normal(mouse))
	if hit == null:
		return _face_dir
	var v := _flat((hit as Vector3) - global_position)
	return v.normalized() if v.length() > 0.05 else _face_dir


# --- Здоровье -------------------------------------------------------------------

## Вызывается вражеским снарядом.
func take_damage(amount: int, _from_dir: Vector3) -> void:
	if not alive:
		return
	hp = maxi(hp - amount, 0)
	_calm_time = 0.0
	_regen_accum = 0.0
	_flash = FLASH_TIME
	_hp_bar.set_value(hp, max_hp)
	hp_changed.emit(hp, max_hp)
	Fx.damage_number(get_parent(), global_position + Vector3(0, 2.0, 0), str(amount), Color(1.0, 0.3, 0.3))
	if hp == 0:
		_die()


func _update_regen(delta: float) -> void:
	_calm_time += delta
	if _calm_time < regen_delay or hp >= max_hp:
		_regen_accum = 0.0
		return
	_regen_accum += max_hp * regen_per_second * delta
	var add := int(_regen_accum)
	if add > 0:
		_regen_accum -= add
		hp = mini(hp + add, max_hp)
		_hp_bar.set_value(hp, max_hp)
		hp_changed.emit(hp, max_hp)


func _die() -> void:
	alive = false
	visible = false
	velocity = Vector3.ZERO
	_mouse_attack_held = false
	_mouse_super_held = false
	_gamepad_aiming = false
	set_deferred("collision_layer", 0)
	died.emit()
	get_tree().create_timer(respawn_time, false).timeout.connect(_respawn)


func _respawn() -> void:
	global_position = _spawn_pos
	hp = max_hp
	ammo = max_ammo
	_calm_time = 0.0
	_flash = 0.0
	_body_mat.albedo_color = _body_color
	alive = true
	visible = true
	collision_layer = 2
	_hp_bar.set_value(hp, max_hp)
	hp_changed.emit(hp, max_hp)
	respawned.emit()
	_body.scale = Vector3.ONE * 0.2
	create_tween().tween_property(_body, "scale", Vector3.ONE, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Визуал ---------------------------------------------------------------------

func _update_facing(delta: float, move_input: Vector2) -> void:
	if _aim_kind != AimKind.NONE:
		_face_dir = _aim_dir
	elif _face_lock <= 0.0 and move_input.length() > 0.1:
		_face_dir = _stick_to_world(move_input)
	_body.rotation.y = lerp_angle(_body.rotation.y, Fx.yaw(_face_dir), 1.0 - exp(-turn_speed * delta))


func _look_now(dir: Vector3) -> void:
	_face_dir = dir
	_face_lock = 0.35
	_body.rotation.y = Fx.yaw(dir)


func _recoil() -> void:
	_body.scale = Vector3(1.15, 0.85, 1.15)
	create_tween().tween_property(_body, "scale", Vector3.ONE, 0.15)


func _update_visuals(delta: float) -> void:
	# Покачивание при ходьбе.
	if _flat(velocity).length() > 0.5:
		_bob_time += delta
		_body.position.y = absf(sin(_bob_time * 14.0)) * 0.08
	else:
		_body.position.y = lerpf(_body.position.y, 0.0, 1.0 - exp(-20.0 * delta))

	_attack_indicator.visible = _aim_kind == AimKind.ATTACK
	_super_indicator.visible = _aim_kind == AimKind.SUPER and is_super_ready()
	_attack_indicator.rotation.y = Fx.yaw(_aim_dir)
	_super_indicator.rotation.y = Fx.yaw(_aim_dir)

	# Вспышка при получении урона.
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		_body_mat.albedo_color = _body_color.lerp(Color(1, 0.3, 0.3), _flash / FLASH_TIME)

	_super_ring.visible = is_super_ready()
	_super_ring.rotate_y(delta * 2.0)

	_update_ammo_bar()


func _build_ammo_bar() -> void:
	var holder := Node3D.new()
	holder.position = Vector3(0, 2.05, 0)
	add_child(holder)
	var gap := 0.05
	var total := max_ammo * AMMO_SEG_W + (max_ammo - 1) * gap
	for i in max_ammo:
		var x := -total * 0.5 + AMMO_SEG_W * 0.5 + i * (AMMO_SEG_W + gap)
		var back := Fx.billboard_quad(Vector2(AMMO_SEG_W + 0.03, 0.15), Color(0.08, 0.08, 0.1, 0.85), 0)
		back.position.x = x
		holder.add_child(back)
		var fill := Fx.billboard_quad(Vector2(AMMO_SEG_W, 0.11), AMMO_FULL, 1)
		fill.position.x = x
		holder.add_child(fill)
		_ammo_fills.append(fill)
		_ammo_mats.append(fill.material_override as StandardMaterial3D)
		_ammo_x.append(x)


func _update_ammo_bar() -> void:
	for i in _ammo_fills.size():
		var f := clampf(ammo - i, 0.0, 1.0)
		var fill := _ammo_fills[i]
		fill.visible = f > 0.01
		fill.scale.x = maxf(f, 0.01)
		fill.position.x = _ammo_x[i] - (1.0 - f) * AMMO_SEG_W * 0.5
		_ammo_mats[i].albedo_color = AMMO_FULL if f >= 1.0 else AMMO_CHARGING


# --- Утилиты --------------------------------------------------------------------

## Экранный стик (x вправо, y вниз) → направление в мире. Камера смотрит вдоль -Z.
static func _stick_to_world(v: Vector2) -> Vector3:
	return Vector3(v.x, 0.0, v.y).normalized()


static func _flat(v: Vector3) -> Vector3:
	return Fx.flat(v)
