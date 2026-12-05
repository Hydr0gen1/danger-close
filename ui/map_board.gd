class_name MapBoard
extends Control
## The map board: a 2 by 2 km map with 100 m grid squares, landmarks,
## your fixes, crews' reported positions and the line you requested.
## Hover to read a grid reference. It shows only what you know: the fire
## itself appears only with the debug overlay (F3).

const GRID_COLOUR := Color(0.1, 0.12, 0.2, 0.35)
const GRID_MAJOR := Color(0.1, 0.12, 0.2, 0.7)
const INK := Color(0.08, 0.08, 0.1)

var world: Node  # Shift world: .sim, .observer, .landmarks, .debug_visible()
var _terrain_tex: ImageTexture
var _rect := Rect2()


func _ready() -> void:
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS


func build(hf: Heightfield, def: MapDef) -> void:
	var n := 250
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var low := hf.min_height()
	var high := hf.max_height()
	var half := hf.half_size()
	for py in n:
		for px in n:
			var x := -half + (px + 0.5) / n * hf.size_m
			var z := -half + (py + 0.5) / n * hf.size_m
			var h := hf.height_at(x, z)
			# Hill shading from the north-west.
			var dx := hf.height_at(x + 8, z) - hf.height_at(x - 8, z)
			var dz := hf.height_at(x, z + 8) - hf.height_at(x, z - 8)
			var shade := clampf(0.5 - (dx + dz) * 0.02, 0.0, 1.0)
			var t := inverse_lerp(low, high, h)
			var base := Color(0.86, 0.84, 0.74).lerp(Color(0.7, 0.66, 0.55), t)
			var c := base.darkened((1.0 - shade) * 0.35)
			if absf(x - Heightfield.river_x_at(def, z)) < 14.0:
				c = Color(0.55, 0.68, 0.8)
			# Contour every 20 m: the band changes between this pixel and
			# the next one east or south.
			var step := hf.size_m / n
			var band := floori(h / 20.0)
			if t > 0.03 and (band != floori(hf.height_at(x + step, z) / 20.0) \
					or band != floori(hf.height_at(x, z + step) / 20.0)):
				c = c.darkened(0.3)
			img.set_pixel(px, py, c)
	_terrain_tex = ImageTexture.create_from_image(img)


func toggle() -> void:
	visible = not visible


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _to_screen(p: Vector2) -> Vector2:
	var half: float = world.sim.map.size_m * 0.5
	return _rect.position + (p + Vector2(half, half)) / world.sim.map.size_m * _rect.size.x


func _to_world(s: Vector2) -> Vector2:
	var half: float = world.sim.map.size_m * 0.5
	return (s - _rect.position) / _rect.size.x * world.sim.map.size_m - Vector2(half, half)


func _draw() -> void:
	if world == null or world.sim == null:
		return
	var sim: ShiftSim = world.sim
	var vp := get_viewport_rect().size
	var side := minf(vp.y - 60.0, vp.x - 680.0)
	_rect = Rect2(Vector2(40, (vp.y - side) * 0.5), Vector2(side, side))
	var font := get_theme_default_font()
	draw_rect(_rect.grow(28), Color(0.25, 0.2, 0.14, 0.97))
	draw_texture_rect(_terrain_tex, _rect, false)

	# Grid: lines every 100 m, labels every 200 m in 3-figure eastings and
	# northings (the first figures of each half of a grid reference).
	var half := sim.map.size_m * 0.5
	var e0 := GridRef.world_to_en(Vector3(-half, 0, half))  # SW corner.
	var x := ceilf(e0.x / 100.0) * 100.0
	while x <= e0.x + sim.map.size_m + 0.1:
		var wx := x - sim.map.origin_easting
		var a := _to_screen(Vector2(wx, -half))
		var b := _to_screen(Vector2(wx, half))
		var major := int(x) % 1000 == 0
		draw_line(a, b, GRID_MAJOR if major else GRID_COLOUR, 1.0)
		if int(x) % 200 == 0:
			draw_string(font, b + Vector2(-14, 18), "%03d" % (int(x / 100.0) % 1000), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.9, 0.8))
		x += 100.0
	var y := ceilf(e0.y / 100.0) * 100.0
	while y <= e0.y + sim.map.size_m + 0.1:
		var wz := sim.map.origin_northing - y
		var a := _to_screen(Vector2(-half, wz))
		var b := _to_screen(Vector2(half, wz))
		var major := int(y) % 1000 == 0
		draw_line(a, b, GRID_MAJOR if major else GRID_COLOUR, 1.0)
		if int(y) % 200 == 0:
			draw_string(font, a + Vector2(-26, 4), "%03d" % (int(y / 100.0) % 1000), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.9, 0.8))
		y += 100.0

	if world.debug_visible():
		_draw_truth(sim)

	for lm in world.landmarks:
		var p := _to_screen(lm.pos)
		draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), INK)
		draw_string(font, p + Vector2(8, 4), lm.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)

	# Protected area.
	draw_arc(_to_screen(sim.def.protect_centre), sim.def.protect_radius_m / sim.map.size_m * side, 0, TAU, 48, Color(0.6, 0.1, 0.1, 0.8), 2.0)

	# Your position and look direction.
	var obs: Observer = world.observer
	var op := obs.eye_position()
	var os := _to_screen(Vector2(op.x, op.z))
	var look := GridRef.bearing_to_direction(obs.look_bearing_deg())
	draw_line(os, os + Vector2(look.x, look.z) * 40.0, Color(0.1, 0.3, 0.1), 2.0)
	draw_circle(os, 6.0, Color(0.1, 0.45, 0.15))
	draw_string(font, os + Vector2(8, -8), "Lookout", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.05, 0.3, 0.1))

	for c in sim.crews:
		var cp := _to_screen(c.reported)
		draw_rect(Rect2(cp - Vector2(6, 6), Vector2(12, 12)), Color(0.15, 0.3, 0.85))
		draw_string(font, cp + Vector2(9, 14), "%s (reported)" % c.def.callsign, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.1, 0.2, 0.6))

	for f in Notebook.fixes:
		var w: Vector3 = f.world
		var fp := _to_screen(Vector2(w.x, w.z))
		var col := Color(0.75, 0.1, 0.05)
		draw_line(fp - Vector2(5, 5), fp + Vector2(5, 5), col, 2.0)
		draw_line(fp - Vector2(5, -5), fp + Vector2(5, -5), col, 2.0)
		draw_string(font, fp + Vector2(6, -6), str(f.number), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)

	# Your last accepted request, as you asked for it.
	for e in sim.requests:
		if e.accepted and e.planned != null:
			_draw_shape(e.planned, Color(1, 1, 1, 0.9), 2.0)

	# Hover readout.
	var mouse := get_local_mouse_position()
	if _rect.has_point(mouse):
		var wp := _to_world(mouse)
		var w3 := Vector3(wp.x, 0, wp.y)
		var own := Vector3(op.x, 0, op.z)
		var text := "%s   brg %s° from lookout, %d m" % [GridRef.world_to_grid(w3, 8),
			GridRef.format_bearing(GridRef.bearing_deg(own, w3)), int(GridRef.range_m(own, w3))]
		draw_rect(Rect2(mouse + Vector2(14, 8), Vector2(330, 26)), Color(1, 1, 0.9, 0.9))
		draw_string(font, mouse + Vector2(20, 27), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)

	draw_string(font, _rect.position + Vector2(0, -8), "MAP  ·  100 m squares  ·  north up  ·  M to close", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.95, 0.9, 0.8))


func _draw_shape(s: DropShape, colour: Color, width: float) -> void:
	var d := s.direction()
	var n := Vector2(-d.y, d.x) * s.width_m * 0.5
	var pts := PackedVector2Array([
		_to_screen(s.start + n), _to_screen(s.end_point() + n),
		_to_screen(s.end_point() - n), _to_screen(s.start - n), _to_screen(s.start + n)])
	draw_polyline(pts, colour, width)
	draw_line(_to_screen(s.start), _to_screen(s.end_point()), colour, 1.0)


## Ground truth for debugging: fire cells and where drops really landed.
func _draw_truth(sim: ShiftSim) -> void:
	var fire := sim.fire
	var cell_px := FireGrid.CELL_M / sim.map.size_m * _rect.size.x
	for i in fire.state.size():
		var s := fire.state[i]
		var wet := fire.wetness[i] > 0.0
		if s == FireGrid.State.UNBURNED and not wet:
			continue
		var c := fire.cell_centre(fire.cell_of_index(i))
		var col := Color(0.9, 0.2, 0.05, 0.85) if s == FireGrid.State.BURNING else Color(0.1, 0.1, 0.1, 0.6)
		if s == FireGrid.State.UNBURNED:
			col = Color(0.2, 0.4, 0.95, 0.5)
		draw_rect(Rect2(_to_screen(c) - Vector2(cell_px, cell_px) * 0.5, Vector2(cell_px, cell_px)), col)
	for e in sim.requests:
		if e.accepted and e.actual != null:
			_draw_shape(e.actual, Color(0.2, 0.5, 1.0, 0.9), 1.5)
	for c in sim.crews:
		var cp := _to_screen(c.position)
		draw_circle(cp, 4.0, Color(1, 0.9, 0.1))
