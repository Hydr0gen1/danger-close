class_name DebriefScreen
extends PanelContainer
## End-of-shift text debrief: what you sent next to what was true. Also
## saved under user://debriefs/ so you can compare runs.

signal restart_requested

var _text: RichTextLabel


func _ready() -> void:
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 80
	offset_right = -80
	offset_top = 50
	offset_bottom = -50
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.05, 0.96)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(22)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	add_child(box)
	_text = RichTextLabel.new()
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.selection_enabled = true
	_text.add_theme_font_size_override("normal_font_size", 15)
	box.add_child(_text)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	var restart := Button.new()
	restart.text = "Restart shift"
	restart.pressed.connect(func(): restart_requested.emit())
	buttons.add_child(restart)
	var quit := Button.new()
	quit.text = "Quit"
	quit.pressed.connect(func(): get_tree().quit())
	buttons.add_child(quit)


func show_debrief(text: String) -> void:
	_text.text = text
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var dir := "user://debriefs"
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var f := FileAccess.open("%s/%s.txt" % [dir, stamp], FileAccess.WRITE)
	if f != null:
		f.store_string(text)
