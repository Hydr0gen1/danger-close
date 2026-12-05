class_name CrewView
extends Node3D
## Grey-box engine crew: a red truck and three people in yellow. Too small
## to see with the naked eye from the ridge; find them with the optics.


var crew: Dictionary
var hf: Heightfield
var _at := Vector2.INF


func setup(p_crew: Dictionary, p_hf: Heightfield) -> void:
	crew = p_crew
	hf = p_hf
	name = String(crew.def.callsign).replace(" ", "")
	var p: Vector2 = crew.position
	_at = p
	position = hf.ground_point(p.x, p.y)
	_add_box(Vector3(2.5, 3.0, 7.5), Vector3(0, 1.5, 0), Color(0.75, 0.12, 0.1), 20.0)
	for k in 3:
		var off := Vector3(4.0 + k * 1.6, 0.9, -2.0 + k * 1.8)
		off.y = hf.height_at(p.x + off.x, p.y + off.z) - position.y + 0.9
		_add_box(Vector3(0.6, 1.8, 0.6), off, Color(0.95, 0.85, 0.15), 0.0)


## Crews drive to a new spot when they pull back.
func _process(delta: float) -> void:
	if crew.is_empty():
		return
	var target: Vector2 = crew.position
	if _at.distance_to(target) < 0.5:
		return
	_at = _at.move_toward(target, 8.0 * delta)
	position = hf.ground_point(_at.x, _at.y)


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
