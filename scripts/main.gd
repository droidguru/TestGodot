extends Node3D
## Корень уровня: связывает игрока с HUD.

@onready var _player: Player = $Player
@onready var _hud: Hud = $HUD


func _ready() -> void:
	_hud.bind_player(_player)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
