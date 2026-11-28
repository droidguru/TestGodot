extends SceneTree
## Автотест игровой механики (без экрана):
##   godot --headless -s res://tests/smoke_test.gd
## Загружает главную сцену, разыгрывает ситуации и проверяет результат.
## Код выхода 0 — всё прошло, 1 — есть провалы.

var _failures := 0
var _main: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(5)

	var player := _main.get_node("Player") as Player
	var dummy := _main.get_node("Enemies/Dummy1") as TrainingDummy
	var shooter := _main.get_node("Enemies/Shooter1") as EnemyShooter
	# Для воспроизводимости оставляем одного врага и отключаем его до нужного шага.
	for other in ["Enemies/Shooter2", "Enemies/Shooter3"]:
		_main.get_node(other).free()
	shooter.process_mode = Node.PROCESS_MODE_DISABLED

	# 1. Игрок стреляет в манекен.
	player.global_position = dummy.global_position + Vector3(0, 0, 4)
	await _frames(2)
	var dummy_hp := dummy.hp
	player.try_attack(Vector3(0, 0, -1))
	await _seconds(0.8)
	_check(dummy.hp < dummy_hp, "пули игрока наносят урон манекену (%d -> %d)" % [dummy_hp, dummy.hp])
	_check(player.ammo < player.max_ammo, "выстрел тратит патрон")
	_check(player.super_charge > 0.0, "попадания заряжают супер (%.2f)" % player.super_charge)

	# 1б. Стена останавливает пули (Block1: x от -8 до -4, z=-5; Dummy2 за ней).
	var wall_test_dummy := _main.get_node("Enemies/Dummy4") as TrainingDummy
	wall_test_dummy.move_offset = Vector3.ZERO
	wall_test_dummy.global_position = Vector3(-6, 0, -8)
	wall_test_dummy._origin = wall_test_dummy.global_position
	player.global_position = Vector3(-6, 0, -2)
	await _seconds(1.5)  # даём перезарядиться
	var behind_hp := wall_test_dummy.hp
	player.try_attack(Vector3(0, 0, -1))
	await _seconds(0.8)
	_check(wall_test_dummy.hp == behind_hp, "стена останавливает пули (манекен за стеной цел)")

	# 2. Автоприцел находит ближайшую цель.
	player.global_position = dummy.global_position + Vector3(3, 0, 0)
	await _frames(2)
	var auto_dir: Vector3 = player._auto_aim_dir(player.attack_range)
	_check(auto_dir.dot(Vector3(-1, 0, 0)) > 0.95, "автоприцел направлен на манекен")

	# 2б. Автоприцел не выбирает цель за стеной (Dummy4 стоит за Block1).
	player.global_position = Vector3(-6, 0, -2)
	await _frames(2)
	auto_dir = player._auto_aim_dir(player.attack_range)
	_check(auto_dir.dot(Vector3(0, 0, -1)) < 0.9, "автоприцел игнорирует цель за стеной")

	# 3. Враг замечает игрока и стреляет в ответ (открытое место у старта).
	shooter.process_mode = Node.PROCESS_MODE_INHERIT
	shooter.global_position = Vector3(0, 0, 10)
	shooter._spawn = shooter.global_position
	player.global_position = Vector3(0, 0, 4)
	await _frames(2)
	_check(shooter._can_see_player(), "враг видит игрока на открытом месте")
	var player_hp := player.hp
	await _seconds(4.0)
	_check(player.hp < player_hp, "враг стреляет в ответ и наносит урон (%d -> %d)" % [player_hp, player.hp])

	# 3б. Пули игрока попадают по врагу-стрелку (его ИИ на паузе).
	shooter.set_physics_process(false)
	shooter.global_position = Vector3(0, 0, 0)
	player.global_position = Vector3(0, 0, 4)
	player.ammo = player.max_ammo
	player._cooldown = 0.0
	await _frames(2)
	var shooter_hp := shooter.hp
	player.try_attack(player._auto_aim_dir(player.attack_range))
	await _seconds(0.8)
	_check(shooter.hp < shooter_hp, "пули игрока попадают по врагу (%d -> %d)" % [shooter_hp, shooter.hp])
	shooter.set_physics_process(true)

	# 4. Стена закрывает обзор (Block2: x=6, z от -8 до -4).
	player.global_position = Vector3(4.5, 0, -6)
	shooter.global_position = Vector3(8, 0, -6)
	shooter._chase_timer = 0.0
	await _frames(2)
	_check(not shooter._can_see_player(), "враг не видит игрока через стену")

	# 5. Восстановление здоровья вне боя: врага отключаем.
	shooter.process_mode = Node.PROCESS_MODE_DISABLED
	player.global_position = Vector3(0, 0, 12)
	player.hp = player.max_hp / 2
	player._calm_time = 0.0
	await _seconds(4.0)
	_check(player.hp > player.max_hp / 2, "здоровье восстанавливается вне боя (%d)" % player.hp)

	# 6. Смерть и возрождение игрока.
	player.take_damage(player.max_hp, Vector3.FORWARD)
	_check(not player.alive, "игрок погибает при нулевом HP")
	await _seconds(player.respawn_time + 0.5)
	_check(player.alive and player.hp == player.max_hp, "игрок возрождается с полным HP")

	# 7. Смерть и возрождение врага.
	shooter.process_mode = Node.PROCESS_MODE_INHERIT
	shooter.take_damage(shooter.max_hp, Vector3.FORWARD)
	_check(not shooter.alive, "враг погибает при нулевом HP")
	await _seconds(shooter.respawn_time + 0.5)
	_check(shooter.alive and shooter.hp == shooter.max_hp, "враг возрождается с полным HP")

	# 8. Супер.
	player.global_position = dummy.global_position + Vector3(0, 0, 3)
	await _frames(2)
	player.super_charge = 1.0
	var hp_before_super := dummy.hp
	player.try_super(Vector3(0, 0, -1))
	_check(player.super_charge == 0.0, "супер тратит заряд")
	await _seconds(0.6)
	_check(dummy.hp < hp_before_super or not dummy.alive, "супер наносит урон")

	print("")
	if _failures == 0:
		print("ALL TESTS PASSED")
	else:
		print("FAILED: %d" % _failures)
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	print(("  [OK]   " if ok else "  [FAIL] ") + what)
	if not ok:
		_failures += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _seconds(t: float) -> void:
	await create_timer(t).timeout
