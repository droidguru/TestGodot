class_name Fx
extends RefCounted
## Вспомогательные визуальные эффекты: полоски над головой и всплывающие цифры урона.


## Плоский прямоугольник, всегда повёрнутый к камере (для полосок HP/патронов).
static func billboard_quad(size: Vector2, color: Color, priority := 0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	mi.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.no_depth_test = true
	mat.render_priority = priority
	mat.albedo_color = color
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Всплывающее число урона, которое поднимается вверх и исчезает.
static func damage_number(parent: Node, pos: Vector3, text: String, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.008
	label.font_size = 56
	label.outline_size = 14
	label.modulate = color
	label.outline_modulate = Color.BLACK
	label.render_priority = 10
	label.outline_render_priority = 9
	parent.add_child(label)
	label.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0.0, 0.0)

	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y + 1.0, 0.6) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.3).set_delay(0.3)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.3).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)


## Плоский индикатор на земле (прицел). Создаётся скрытым; добавить в дерево самому.
static func ground_indicator(mesh: Mesh, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.04
	mi.visible = false
	return mi


## Прямоугольник на земле вдоль -Z (линия прицела).
static func rect_mesh(width: float, length: float, start := 0.4) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var p0 := Vector3(-hw, 0, -start)
	var p1 := Vector3(hw, 0, -start)
	var p2 := Vector3(hw, 0, -length)
	var p3 := Vector3(-hw, 0, -length)
	for v in [p0, p1, p2, p0, p2, p3]:
		st.add_vertex(v)
	return st.commit()


## Сектор на земле вдоль -Z (прицел для веерной атаки).
static func wedge_mesh(radius: float, angle_deg: float, segments := 20) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := deg_to_rad(angle_deg) * 0.5
	for i in segments:
		var a0 := -half + 2.0 * half * i / segments
		var a1 := -half + 2.0 * half * (i + 1) / segments
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(sin(a0), 0, -cos(a0)) * radius)
		st.add_vertex(Vector3(sin(a1), 0, -cos(a1)) * radius)
	return st.commit()


## Угол поворота по Y, при котором узел смотрит (своим -Z) в направлении dir.
static func yaw(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
