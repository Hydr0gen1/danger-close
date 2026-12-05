class_name ScooperView
extends Node3D
## Grey-box scooper plane that mirrors a sim Scooper, with a water spray
## while it drops. Yellow so it reads at range.

const BODY_COLOUR := Color(0.92, 0.75, 0.15)

var scooper: Scooper
var _spray: CPUParticles3D


func setup(s: Scooper) -> void:
	scooper = s
	name = s.callsign().replace(" ", "")
	_add_box(Vector3(2.4, 2.4, 16.0), Vector3(0, 0, 0))       # Fuselage, nose to -Z.
	_add_box(Vector3(26.0, 0.5, 3.2), Vector3(0, 1.0, -1.0))  # High wing.
	_add_box(Vector3(8.0, 0.4, 2.0), Vector3(0, 1.0, 7.0))    # Tailplane.
	_add_box(Vector3(0.4, 3.5, 2.5), Vector3(0, 2.6, 7.0))    # Fin.
	_spray = _make_spray()
	add_child(_spray)
	position = s.position
	rotation_degrees.y = -s.heading_deg


func _process(delta: float) -> void:
	if scooper == null:
		return
	visible = scooper.is_present()
	if not visible:
		return
	var target := scooper.position
	if global_position.distance_to(target) > 200.0:
		global_position = target
	else:
		global_position = global_position.lerp(target, clampf(delta * 10.0, 0.0, 1.0))
	var want := deg_to_rad(-scooper.heading_deg)
	rotation.y = lerp_angle(rotation.y, want, clampf(delta * 3.0, 0.0, 1.0))
	_spray.emitting = scooper.state == Scooper.State.DROPPING


func _add_box(size: Vector3, pos: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BODY_COLOUR
	mat.roughness = 0.8
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	add_child(mi)


func _make_spray() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 160
	p.lifetime = 2.5
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(3.0, 0.5, 2.0)
	p.direction = Vector3.DOWN
	p.spread = 25.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 10.0
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.95, 0.97, 1.0, 0.9))
	ramp.set_color(1, Color(0.9, 0.93, 1.0, 0.0))
	p.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(5.0, 5.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = FireView._soft_dot()
	quad.material = mat
	p.mesh = quad
	p.position = Vector3(0, -1.5, 0)
	return p
