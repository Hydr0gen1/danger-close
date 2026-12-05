class_name RadioPanel
extends PanelContainer
## Radio panel v0: the six-line drop request builder. Each line is a slot
## you type into or fill from a source: a rangefinder fix, the line
## between two points, or a crew's last reported position. Nothing is
## checked before sending: the pilot tells you what they cannot use.

signal closed

const LINE_NAMES := [
	"1  What is burning",
	"2  Where (line start)",
	"3  Line: bearing, length",
	"4  People from line",
	"5  Way in / out",
	"6  Remarks",
]
const PLACEHOLDERS := [
	"grass, running",
	"8-figure grid, e.g. 4117 7299",
	"bearing length, e.g. 070 120",
	"direction metres, e.g. N 150, or none",
	"in 340 out 340 (blank: along the line)",
	"water, close work",
]

var world: Node  # The shift world: has .sim (ShiftSim).
var _edits: Array[LineEdit] = []
var _fixes: ItemList
var _status: Label
var _hint: Label
var _aircraft: OptionButton
var _call_row: HFlowContainer


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(600, 0)
	set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -620
	offset_right = -16
	offset_top = 16
	offset_bottom = -16
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.08, 0.92)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(14)
	add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)

	var title := Label.new()
	title.text = "RADIO  ·  DROP REQUEST"
	title.add_theme_font_size_override("font_size", 20)
	box.add_child(title)
	var to_row := HBoxContainer.new()
	box.add_child(to_row)
	var to_label := Label.new()
	to_label.text = "To:"
	to_row.add_child(to_label)
	_aircraft = OptionButton.new()
	_aircraft.focus_mode = Control.FOCUS_NONE
	_aircraft.custom_minimum_size = Vector2(160, 0)
	to_row.add_child(_aircraft)
	_status = Label.new()
	_status.add_theme_color_override("font_color", Color(0.6, 0.85, 1.0))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)

	var fixes_label := Label.new()
	fixes_label.text = "Rangefinder fixes (select one, then use a Fill button)"
	box.add_child(fixes_label)
	_fixes = ItemList.new()
	_fixes.custom_minimum_size = Vector2(0, 130)
	_fixes.focus_mode = Control.FOCUS_NONE
	box.add_child(_fixes)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	var fills := {
		1: ["Fill: fix", _fill_where],
		2: ["Fill: to fix", _fill_line],
		3: ["Fill: crew", _fill_people],
		4: ["Fill: along", _fill_way],
	}
	for i in LINE_NAMES.size():
		var l := Label.new()
		l.text = LINE_NAMES[i]
		l.custom_minimum_size = Vector2(190, 0)
		grid.add_child(l)
		var e := LineEdit.new()
		e.placeholder_text = PLACEHOLDERS[i]
		e.custom_minimum_size = Vector2(260, 0)
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		e.text_submitted.connect(_on_submitted.bind(i))
		grid.add_child(e)
		_edits.append(e)
		if fills.has(i):
			var b := Button.new()
			b.text = fills[i][0]
			b.focus_mode = Control.FOCUS_NONE
			b.pressed.connect(fills[i][1])
			grid.add_child(b)
		else:
			grid.add_child(Control.new())
	_edits[0].text = "grass, running"
	_edits[5].text = "water"

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)
	for spec in [["Send", _send], ["Clear", _clear], ["Close (Esc)", close]]:
		var b := Button.new()
		b.text = spec[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(spec[1])
		buttons.add_child(b)

	var calls_label := Label.new()
	calls_label.text = "Calls to the selected aircraft (keys work with the panel closed too)"
	box.add_child(calls_label)
	_call_row = HFlowContainer.new()
	_call_row.add_theme_constant_override("separation", 6)
	box.add_child(_call_row)
	for spec in [["Readback good (G)", _readback_good], ["Wrong line 2", _flag.bind(2)],
			["Wrong 3", _flag.bind(3)], ["Wrong 4", _flag.bind(4)],
			["Line clear (C)", _line_clear], ["Wave off (X)", _wave_off]]:
		var b := Button.new()
		b.text = spec[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(spec[1])
		_call_row.add_child(b)

	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_color_override("font_color", Color(0.75, 0.75, 0.7))
	_hint.text = "Tab or Enter moves to the next line. Enter on line 6 sends. " \
		+ "Line 2 is where the drop starts; the strip runs from there along line 3. " \
		+ "Put it ahead of the fire's head, across the way it is running. " \
		+ "Listen to the readback: the pilot flies what they read back, not what you sent."
	box.add_child(_hint)

	Notebook.fix_added.connect(func(_f): _refresh_fixes())
	Notebook.cleared.connect(_refresh_fixes)


func open() -> void:
	visible = true
	_refresh_fixes()
	_refresh_aircraft(true)
	var target := _edits[1] if _edits[1].text == "" else _edits[0]
	target.grab_focus()
	if target.has_method("edit"):
		target.call("edit")


func close() -> void:
	if not visible:
		return
	visible = false
	for e in _edits:
		e.release_focus()
	closed.emit()


func _process(_delta: float) -> void:
	if not visible or world == null or world.sim == null:
		return
	_refresh_aircraft(false)
	var parts := PackedStringArray()
	for s in world.sim.aircraft:
		if not s.is_present():
			continue
		var text := "%s: %s, %s" % [s.callsign(), s.state_name(), "loaded" if s.loaded else "empty"]
		if s.state in [Scooper.State.RELOADING, Scooper.State.RECOVERING]:
			text += ", ready in %d s" % int(ceil(s.ready_in_s()))
		parts.append(text)
	_status.text = "   ".join(parts) if not parts.is_empty() else "No aircraft on station yet."


## Keeps the aircraft list in step with who is on station. With
## [param pick_ready], selects the first aircraft that is ready.
func _refresh_aircraft(pick_ready: bool) -> void:
	var present: Array[int] = []
	for i in world.sim.aircraft.size():
		if world.sim.aircraft[i].is_present():
			present.append(i)
	var current := _selected_aircraft()
	if _aircraft.item_count != present.size():
		_aircraft.clear()
		for i in present:
			_aircraft.add_item(world.sim.aircraft[i].callsign(), i)
		if current >= 0 and present.has(current):
			_aircraft.select(present.find(current))
	if pick_ready:
		for k in present.size():
			if world.sim.aircraft[present[k]].is_ready():
				_aircraft.select(k)
				break


func _selected_aircraft() -> int:
	if _aircraft.item_count == 0 or _aircraft.selected < 0:
		return -1
	return _aircraft.get_item_id(_aircraft.selected)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _on_submitted(_text: String, i: int) -> void:
	if i == _edits.size() - 1:
		_send()
	else:
		_edits[i + 1].grab_focus()
		if _edits[i + 1].has_method("edit"):
			_edits[i + 1].call("edit")


func _refresh_fixes() -> void:
	if _fixes == null:
		return
	_fixes.clear()
	for k in range(Notebook.fixes.size() - 1, -1, -1):
		var f: Dictionary = Notebook.fixes[k]
		_fixes.add_item("Fix %d  %s   brg %s°  %d m   at %s" % [
			f.number, f.grid, GridRef.format_bearing(f.bearing_deg), int(round(f.range_m)),
			ShiftSim.format_time(f.time_s)])
		_fixes.set_item_metadata(_fixes.item_count - 1, k)
	if _fixes.item_count > 0:
		_fixes.select(0)


func _selected_fix() -> Dictionary:
	var sel := _fixes.get_selected_items()
	if sel.is_empty():
		return {}
	return Notebook.fixes[_fixes.get_item_metadata(sel[0])]


func _line_start() -> Vector2:
	var w := GridRef.grid_to_world(_edits[1].text)
	return Vector2.INF if w == Vector3.INF else Vector2(w.x, w.z)


func _fill_where() -> void:
	var f := _selected_fix()
	if f.is_empty():
		_flash("Take a fix first: hold right mouse, centre the reticle, press F.")
		return
	_edits[1].text = f.grid


func _fill_line() -> void:
	var f := _selected_fix()
	var start := _line_start()
	if f.is_empty() or start == Vector2.INF:
		_flash("Fill line 2 first, then select the fix where the line should end.")
		return
	var a := Vector3(start.x, 0, start.y)
	var b: Vector3 = f.world
	var length := GridRef.range_m(a, b)
	if length < 10.0:
		_flash("That fix is the line start. Select the fix where the line should end.")
		return
	_edits[2].text = "%s %d" % [GridRef.format_bearing(GridRef.bearing_deg(a, b)), int(round(length / 10.0) * 10)]


func _fill_people() -> void:
	var req := DropRequest.from_lines(_lines())
	if req.errors.has(2) or req.errors.has(3):
		_flash("Fill lines 2 and 3 first so the crew's distance from the line can be worked out.")
		return
	var line := DropShape.new(req.start, req.line_bearing_deg, req.line_length_m, 0.0)
	var best := {}
	for c in world.sim.crews:
		var p: Vector2 = c.reported
		var d := line.distance_to_line(p)
		if best.is_empty() or d < best.d:
			var along := clampf((p - line.start).dot(line.direction()), 0.0, line.length_m)
			var foot := line.start + line.direction() * along
			best = {"d": d, "dir": DropRequest.compass_point(GridRef.bearing_deg(Vector3(foot.x, 0, foot.y), Vector3(p.x, 0, p.y)))}
	if best.is_empty():
		_edits[3].text = "none"
	else:
		_edits[3].text = "%s %d" % [best.dir, int(round(best.d / 10.0) * 10)]


func _fill_way() -> void:
	var req := DropRequest.from_lines(_lines())
	if req.errors.has(3):
		_flash("Fill line 3 first.")
		return
	var b := GridRef.format_bearing(req.line_bearing_deg)
	_edits[4].text = "in %s out %s" % [b, b]


func _lines() -> Array:
	var out: Array = []
	for e in _edits:
		out.append(e.text)
	return out


func _send() -> void:
	var i := _selected_aircraft()
	if world == null or i < 0:
		_flash("No aircraft on station to send to.")
		return
	world.sim.send_request(_lines(), i)


func _clear() -> void:
	for i in range(1, _edits.size()):
		_edits[i].text = ""


func _wave_off() -> void:
	if world != null:
		world.sim.wave_off(_selected_aircraft())


func _readback_good() -> void:
	if world != null:
		world.sim.readback_good(_selected_aircraft())


func _flag(line: int) -> void:
	if world != null:
		world.sim.correct_line(line, _selected_aircraft())


func _line_clear() -> void:
	if world != null:
		world.sim.line_clear(_selected_aircraft())


func _flash(text: String) -> void:
	_hint.text = text
	_hint.add_theme_color_override("font_color", Color(1.0, 0.7, 0.4))
