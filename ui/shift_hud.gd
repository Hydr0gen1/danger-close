class_name ShiftHud
extends Control
## The lookout's watch and the help card: shift clock, time remaining,
## time compression, and a key list on F1. Also the briefing card at the
## start of the shift.

var world: Node
var _clock: Label
var _prompt: Label
var _help: PanelContainer
var _help_text: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock = Label.new()
	_clock.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_clock.offset_left = -300
	_clock.offset_right = 300
	_clock.offset_top = 8
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.add_theme_font_size_override("font_size", 18)
	_clock.add_theme_color_override("font_outline_color", Color.BLACK)
	_clock.add_theme_constant_override("outline_size", 6)
	add_child(_clock)

	# What the radio is waiting on you for: readbacks and clearances.
	_prompt = Label.new()
	_prompt.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_prompt.offset_left = -420
	_prompt.offset_right = 420
	_prompt.offset_top = 38
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 18)
	_prompt.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 6)
	add_child(_prompt)

	_help = PanelContainer.new()
	_help.set_anchors_preset(Control.PRESET_CENTER)
	_help.offset_left = -360
	_help.offset_right = 360
	_help.offset_top = -280
	_help.offset_bottom = 280
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.06, 0.94)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(22)
	_help.add_theme_stylebox_override("panel", style)
	_help_text = Label.new()
	_help_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help_text.add_theme_font_size_override("font_size", 16)
	_help.add_child(_help_text)
	add_child(_help)
	_help.visible = false


func show_briefing(def: ShiftDef) -> void:
	_help_text.text = "%s\n\n%s\n\nWind from %s° at %d m/s. Shift length %s.\n\n%s\n\nPress F1 or Enter to start." % [
		def.display_name.to_upper(), def.briefing, GridRef.format_bearing(def.wind_from_deg),
		int(def.wind_speed_ms), ShiftSim.format_time(def.duration_s), _keys_text()]
	_help.visible = true


func show_help(on: bool) -> void:
	if on:
		_help_text.text = "KEYS\n\n%s\n\nPress F1 to close." % _keys_text()
	_help.visible = on


func is_help_visible() -> bool:
	return _help.visible


func _keys_text() -> String:
	return "\n".join([
		"Mouse: look around",
		"Hold right mouse: binoculars 8x. Scroll while holding: spotting scope 20x and 40x",
		"F, or left click in optics: rangefinder. Gives bearing, range and a grid fix",
		"R: radio panel, to build and send a drop request",
		"M: map board",
		"G: readback good.  2, 3, 4: that line of the readback is wrong",
		"C: line clear (on final).  X: wave off",
		"T: time compression 1x, 2x, 4x, 8x.  P: pause",
		"F10: end the shift now.  Esc: close a panel or free the mouse",
		"",
		"How a drop works: line 2 is where the strip starts and line 3 is the bearing and "
		+ "length it runs. Water stops fire entering cells for a few minutes; on open flame "
		+ "it does little, so lay it ahead of the head. Keep it off crews, or declare close "
		+ "work in line 6. The pilot reads back lines 2 to 4 and flies what they read "
		+ "back, so listen for mistakes. On final they need \"line clear\" or they go around.",
	])


func _process(_delta: float) -> void:
	if world == null or world.sim == null:
		return
	var sim: ShiftSim = world.sim
	var left := maxf(0.0, sim.def.duration_s - sim.time_s)
	var speed := "PAUSED" if world.paused else "x%d" % int(world.time_scale)
	_clock.text = "Shift %s   left %s   %s   F1 help" % [
		ShiftSim.format_time(sim.time_s), ShiftSim.format_time(left), speed]
	var asks := PackedStringArray()
	for s in sim.aircraft:
		if s.state == Scooper.State.READBACK:
			asks.append("%s waiting on readback:  G good,  2 / 3 / 4 wrong line" % s.callsign())
		elif s.state == Scooper.State.INBOUND and s.on_final and not s.cleared:
			var left_s := maxf(0.0, s.seconds_to_drop() - s.def.clearance_commit_s)
			asks.append("%s on final, %d s to clear:  C line clear,  X wave off" % [s.callsign(), int(ceil(left_s))])
	_prompt.text = "\n".join(asks)
