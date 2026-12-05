class_name CrewView
extends Node3D
## Grey-box engine crew: a red truck and three people in yellow. Too small
## to see with the naked eye from the ridge; find them with the optics.


func setup(crew: Dictionary, hf: Heightfield) -> void:
	name = String(crew.def.callsign).replace(" ", "")
	var p: Vector2 = crew.position
	position = hf.ground_point(p.x, p.y)
	_add_box(Vector3(2.5, 3.0, 7.5), Vector3(0, 1.5, 0), Color(0.75, 0.12, 0.1), 20.0)
	for k in 3:
		var off := Vector3(4.0 + k * 1.6, 0.9, -2.0 + k * 1.8)
		off.y = hf.height_at(p.x + off.x, p.y + off.z) - position.y + 0.9
		_add_box(Vector3(0.6, 1.8, 0.6), off, Color(0.95, 0.85, 0.15), 0.0)


func _add_box(size: Vector3, pos: Vector3, colour: Color, yaw: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.9
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees.y = yaw
	add_child(mi)
