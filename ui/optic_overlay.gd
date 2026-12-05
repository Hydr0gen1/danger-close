class_name OpticOverlay
extends Control
## What you see through the glass: the eyepiece vignette, a reticle with
## mil ticks, the fire finder's bearing tape, and the rangefinder display
## after a measurement. Without optics, only a small centre mark.

const TAPE_SPAN_DEG := 40.0
const READOUT_TIME_S := 8.0

var observer: Observer
var _last_fix := {}
var _readout_left := 0.0


func setup(p_observer: Observer) -> void:
	observer = p_observer
	observer.fix_taken.connect(_on_fix)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _on_fix(fix: Dictionary) -> void:
	_last_fix = fix
	_readout_left = READOUT_TIME_S


func _process(delta: float) -> void:
	_readout_left = maxf(0.0, _readout_left - delta)
	queue_redraw()


func _draw() -> void:
	if observer == null:
		return
	var size_v := get_viewport_rect().size
	var c := size_v * 0.5
	var font := get_theme_default_font()
	if not observer.input_enabled:
		return
	if not observer.optic_active:
		draw_circle(c, 2.0, Color(1, 1, 1, 0.7))
		_draw_readout(font, Vector2(c.x - 220, size_v.y - 300))
		return

	var binoculars := observer.optic_index == 0
	var r := size_v.y * 0.46
	# Eyepiece mask: dark everywhere except one (scope) or two (binoculars)
	# overlapping circles. Drawn as thick ring arcs for simplicity.
	var ring := Color(0.0, 0.0, 0.0, 0.96)
	if binoculars:
		var off := Vector2(r * 0.42, 0)
		_mask_circles([c - off, c + off], r, size_v, ring)
	else:
		_mask_circles([c], r, size_v, ring)

	# Reticle: a cross with ticks every 10 mils.
	var line := Color(0.05, 0.05, 0.05, 0.9)
	var px_per_mil := _px_per_degree(size_v) * 360.0 / 6400.0
	draw_line(c - Vector2(r * 0.9, 0), c + Vector2(r * 0.9, 0), line, 1.5)
	draw_line(c - Vector2(0, r * 0.9), c + Vector2(0, r * 0.9), line, 1.5)
	var step := 10.0
	var k := 1
	while k * step * px_per_mil < r * 0.85 and k < 60:
		var d := k * step * px_per_mil
		var big := k % 5 == 0
		var t := 8.0 if big else 4.0
		for s in [-1.0, 1.0]:
			draw_line(c + Vector2(s * d, -t), c + Vector2(s * d, t), line, 1.2)
			draw_line(c + Vector2(-t, s * d), c + Vector2(t, s * d), line, 1.2)
		k += 1

	# Fire finder tape along the top of the view.
	_draw_tape(font, Vector2(c.x, c.y - r * 0.78), r * 1.1)
	var label := "%s  %dx" % [observer.optic_name(), int(observer.magnification())]
	draw_string(font, Vector2(c.x - r * 0.5, c.y + r * 0.8), label, HORIZONTAL_ALIGNMENT_CENTER, r, 18, Color(0.9, 0.9, 0.85))
	_draw_readout(font, Vector2(c.x - 220, c.y + r * 0.45))


func _px_per_degree(size_v: Vector2) -> float:
	var fov := observer.camera.fov  # Vertical field of view.
	return size_v.y / (2.0 * tan(deg_to_rad(fov) * 0.5)) * deg_to_rad(1.0)


func _mask_circles(centres: Array, r: float, size_v: Vector2, colour: Color) -> void:
	# Fill the screen in horizontal strips, leaving the circles clear.
	var y := 0.0
	var step := 3.0
	while y < size_v.y:
		var spans: Array = []
		for cc in centres:
			var dy: float = y + step * 0.5 - cc.y
			if absf(dy) < r:
				var hw := sqrt(r * r - dy * dy)
				spans.append(Vector2(cc.x - hw, cc.x + hw))
		spans.sort_custom(func(a, b): return a.x < b.x)
		var x := 0.0
		for s in spans:
			if s.x > x:
				draw_rect(Rect2(x, y, s.x - x, step), colour)
			x = maxf(x, s.y)
		if x < size_v.x:
			draw_rect(Rect2(x, y, size_v.x - x, step), colour)
		y += step


func _draw_tape(font: Font, centre: Vector2, width: float) -> void:
	var bearing := observer.look_bearing_deg()
	var px_per_deg := width / TAPE_SPAN_DEG
	var colour := Color(0.95, 0.9, 0.6)
	draw_rect(Rect2(centre.x - width * 0.5, centre.y - 26, width, 36), Color(0, 0, 0, 0.55))
	var first := int(floor(bearing - TAPE_SPAN_DEG * 0.5))
	for d in range(first, first + int(TAPE_SPAN_DEG) + 2):
		var x := centre.x + (d - bearing) * px_per_deg
		if absf(x - centre.x) > width * 0.5:
			continue
		var wd := int(GridRef.wrap_deg(d))
		var tall := 10.0 if wd % 5 == 0 else 4.0
		draw_line(Vector2(x, centre.y + 8), Vector2(x, centre.y + 8 - tall), colour, 1.0)
		if wd % 10 == 0:
			draw_string(font, Vector2(x - 20, centre.y - 6), "%03d" % wd, HORIZONTAL_ALIGNMENT_CENTER, 40, 13, colour)
	draw_line(Vector2(centre.x, centre.y + 10), Vector2(centre.x, centre.y - 26), Color(1, 0.4, 0.2), 2.0)
	draw_string(font, Vector2(centre.x - 40, centre.y + 28), "%s°" % GridRef.format_bearing(bearing), HORIZONTAL_ALIGNMENT_CENTER, 80, 16, colour)


func _draw_readout(font: Font, pos: Vector2) -> void:
	if _readout_left <= 0.0 or _last_fix.is_empty():
		return
	var text := ""
	if not _last_fix.get("hit", false):
		text = "RANGEFINDER: NO RETURN"
	else:
		text = "FIX %d   BRG %s°   RNG %d m   GRID %s" % [
			_last_fix.number, GridRef.format_bearing(_last_fix.bearing_deg),
			int(round(_last_fix.range_m)), _last_fix.grid]
	draw_rect(Rect2(pos.x, pos.y - 22, 440, 32), Color(0.02, 0.06, 0.02, 0.8))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 440, 17, Color(0.5, 1.0, 0.5))
