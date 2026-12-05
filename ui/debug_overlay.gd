extends CanvasLayer
## Developer overlay showing ground truth: the observer's own grid and
## where they are looking. Toggle with F3. This is a debugging aid, not
## game UI. In the game proper, numbers come from devices in your hands.

@onready var label: Label = $Label


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		visible = not visible


func _process(_delta: float) -> void:
	if not visible:
		return
	var observer := get_tree().get_first_node_in_group("observer") as Observer
	if observer == null:
		label.text = ""
		return
	var eye := observer.eye_position()
	var bearing := observer.look_bearing_deg()
	label.text = "DEBUG (F3)\nOwn grid  %s\nAltitude  %d m\nBearing   %s deg / %04d mils\nElevation %+.1f deg\n%d fps" % [
		GridRef.world_to_grid(eye, 8),
		int(round(eye.y)),
		GridRef.format_bearing(bearing),
		int(round(GridRef.deg_to_mils(bearing))) % 6400,
		observer.look_elevation_deg(),
		Engine.get_frames_per_second(),
	]
