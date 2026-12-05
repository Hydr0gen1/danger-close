class_name FireView
extends Node3D
## Mirrors the FireGrid: paints cell states into a texture the terrain
## shader reads, and keeps a few smoke columns over the most active parts
## of the fire, leaning with the wind.

const UPDATE_INTERVAL_S := 0.2
const SMOKE_COLUMNS := 4

var fire: FireGrid
var hf: Heightfield
var _image: Image
var _texture: ImageTexture
var _bytes := PackedByteArray()
var _timer := 0.0
var _smoke: Array[CPUParticles3D] = []


func setup(p_fire: FireGrid, p_hf: Heightfield, terrain: Terrain) -> void:
	fire = p_fire
	hf = p_hf
	_bytes.resize(fire.cells * fire.cells * 4)
	_image = Image.create_from_data(fire.cells, fire.cells, false, Image.FORMAT_RGBA8, _bytes)
	_texture = ImageTexture.create_from_image(_image)
	terrain.set_fire_texture(_texture)
	for i in SMOKE_COLUMNS:
		var column := _make_smoke_column()
		column.emitting = false
		add_child(column)
		_smoke.append(column)
	refresh()
	# Pre-run the columns where they now stand, so the shift opens with
	# smoke already standing over the fire.
	for column in _smoke:
		if column.emitting:
			column.restart()


func _process(delta: float) -> void:
	if fire == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_INTERVAL_S
		refresh()


func refresh() -> void:
	var n := fire.cells * fire.cells
	for i in n:
		var s := fire.state[i]
		var o := i * 4
		_bytes[o] = 255 if s == FireGrid.State.BURNING else 0
		_bytes[o + 1] = 255 if s == FireGrid.State.BURNED else 0
		_bytes[o + 2] = int(clampf(fire.wetness[i] * 0.6, 0.0, 1.0) * 255.0)
		_bytes[o + 3] = 255
	_image.set_data(fire.cells, fire.cells, false, Image.FORMAT_RGBA8, _bytes)
	_texture.update(_image)
	_place_smoke()


## Puts smoke columns over the head, the centre and the two flanks.
func _place_smoke() -> void:
	var burning := fire.burning_cells()
	var spots: Array[Vector2] = []
	if not burning.is_empty():
		var down3 := GridRef.bearing_to_direction(GridRef.back_bearing_deg(fire.wind_from_deg))
		var down := Vector2(down3.x, down3.z)
		var across := Vector2(-down.y, down.x)
		var head := Vector2.ZERO
		var left := Vector2.ZERO
		var right := Vector2.ZERO
		var best := [-INF, INF, -INF]
		for i in burning:
			var c := fire.cell_centre(fire.cell_of_index(i))
			if c.dot(down) > best[0]:
				best[0] = c.dot(down)
				head = c
			if c.dot(across) < best[1]:
				best[1] = c.dot(across)
				left = c
			if c.dot(across) > best[2]:
				best[2] = c.dot(across)
				right = c
		spots = [fire.burning_centroid(), head, left, right]
	for k in _smoke.size():
		var column := _smoke[k]
		var active := k < spots.size() and (k == 0 or burning.size() > 6 * k)
		column.emitting = active
		if active:
			var p := spots[k]
			column.global_position = Vector3(p.x, hf.height_at(p.x, p.y) + 14.0, p.y)
	var wind := GridRef.bearing_to_direction(GridRef.back_bearing_deg(fire.wind_from_deg)) * fire.wind_speed_ms
	for column in _smoke:
		column.gravity = Vector3(wind.x * 0.3, 1.5, wind.z * 0.3)


func _make_smoke_column() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Smoke"
	p.amount = 70
	p.lifetime = 16.0
	p.preprocess = 8.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 12.0
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 10.0
	p.damping_min = 0.3
	p.damping_max = 0.6
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.15))
	curve.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.45, 0.42, 0.38, 0.0))
	ramp.set_color(1, Color(0.85, 0.84, 0.82, 0.0))
	ramp.add_point(0.06, Color(0.42, 0.4, 0.37, 0.55))
	ramp.add_point(0.5, Color(0.7, 0.69, 0.67, 0.35))
	p.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(36.0, 36.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _soft_dot()
	quad.material = mat
	p.mesh = quad
	return p


## A round soft-edged sprite so smoke puffs are not squares.
static func _soft_dot() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - size * 0.5, y + 0.5 - size * 0.5).length() / (size * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * a))
	return ImageTexture.create_from_image(img)
