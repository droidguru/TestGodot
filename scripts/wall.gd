@tool
class_name Wall
extends StaticBody3D
## Прямоугольное препятствие. Размер и цвет настраиваются в инспекторе,
## меш и коллизия создаются автоматически (видно и в редакторе).

@export var size := Vector3(2, 1.4, 2):
	set(value):
		size = value
		_rebuild()
@export var color := Color(0.62, 0.42, 0.28):
	set(value):
		color = value
		_rebuild()

var _mesh_instance: MeshInstance3D
var _shape: CollisionShape3D


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _mesh_instance == null:
		_mesh_instance = MeshInstance3D.new()
		add_child(_mesh_instance, false, INTERNAL_MODE_FRONT)
		_shape = CollisionShape3D.new()
		add_child(_shape, false, INTERNAL_MODE_FRONT)

	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh.material = mat
	_mesh_instance.mesh = mesh
	_mesh_instance.position = Vector3(0, size.y * 0.5, 0)

	var box := BoxShape3D.new()
	box.size = size
	_shape.shape = box
	_shape.position = Vector3(0, size.y * 0.5, 0)
