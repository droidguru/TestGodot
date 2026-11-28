extends Camera3D
## Камера сверху под углом, плавно следует за целью. Поворот фиксирован.

@export var target_path: NodePath
@export var offset := Vector3(0, 14, 9)
@export var smoothing := 8.0

var _target: Node3D


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D
	if _target:
		global_position = _target.global_position + offset
		look_at(_target.global_position, Vector3.UP)


func _process(delta: float) -> void:
	if _target:
		var wanted := _target.global_position + offset
		global_position = global_position.lerp(wanted, 1.0 - exp(-smoothing * delta))
