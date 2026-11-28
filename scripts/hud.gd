class_name Hud
extends CanvasLayer
## Интерфейс: экранные джойстики (на сенсорных устройствах), полоска супера, подсказки.

const DESKTOP_HINT := "WASD — движение\nЛКМ (зажать/отпустить) — прицел и выстрел\nПробел — выстрел с автоприцелом\nПКМ — супер в сторону курсора, E — супер с автоприцелом\nГеймпад: левый стик, правый стик (отпустить = выстрел), R1, L1\nR — перезапуск\nМалиновые враги стреляют в ответ: уворачивайтесь от красной линии!"
const TOUCH_HINT := "Левый стик — движение\nПравый стик — прицел, отпустить — выстрел, тап — автоприцел\nЖёлтый стик — супер\nМалиновые враги стреляют в ответ: уворачивайтесь от красной линии!"

@onready var move_joystick: VirtualJoystick = $Root/MoveJoystick
@onready var attack_joystick: VirtualJoystick = $Root/AttackJoystick
@onready var super_joystick: VirtualJoystick = $Root/SuperJoystick
@onready var _hint: Label = $Root/Hint
@onready var _fps: Label = $Root/Fps
@onready var _super_bar: ProgressBar = $Root/SuperBar
@onready var _super_label: Label = $Root/SuperBar/Label
@onready var _death_label: Label = $Root/DeathLabel


func _ready() -> void:
	var touch := DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	for stick in [move_joystick, attack_joystick, super_joystick]:
		stick.visible = touch
	_hint.text = TOUCH_HINT if touch else DESKTOP_HINT


func bind_player(player: Player) -> void:
	player.bind_joysticks(move_joystick, attack_joystick, super_joystick)
	player.super_changed.connect(_on_super_changed)
	player.died.connect(func() -> void: _death_label.visible = true)
	player.respawned.connect(func() -> void: _death_label.visible = false)
	_on_super_changed(player.super_charge)


func _process(_delta: float) -> void:
	_fps.text = "FPS: %d" % Engine.get_frames_per_second()


func _on_super_changed(charge: float) -> void:
	var is_ready := charge >= 1.0
	_super_bar.value = charge
	_super_bar.modulate = Color(1.3, 1.2, 0.6) if is_ready else Color.WHITE
	_super_label.text = "СУПЕР ГОТОВ!" if is_ready else "Супер: %d%%" % int(charge * 100.0)
	super_joystick.active = is_ready
	super_joystick.progress = charge
