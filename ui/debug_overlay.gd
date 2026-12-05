extends CanvasLayer
## Developer overlay showing ground truth: the observer's own grid, where
## they are looking, and the fire's true state. While it is on, the map
## board also shows the real fire and where drops really landed. Toggle
## with F3. In the game proper, numbers come from devices in your hands.

@onready var label: Label = $Label


func _ready() -> void:
	visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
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
	var text := "DEBUG (F3)\nOwn grid  %s\nAltitude  %d m\nBearing   %s deg\nElevation %+.1f deg\n%d fps" % [
		GridRef.world_to_grid(eye, 8),
		int(round(eye.y)),
		GridRef.format_bearing(bearing),
		observer.look_elevation_deg(),
		Engine.get_frames_per_second(),
	]
	var world := get_tree().get_first_node_in_group("shift_world")
	if world != null and world.sim != null:
		var sim: ShiftSim = world.sim
		var head := sim.fire.head_position()
		text += "\nFire: %d burning, %.1f ha, head %s, %d m from %s" % [
			sim.fire.burning_count(), sim.fire.area_ha(),
			GridRef.world_to_grid(Vector3(head.x, 0, head.y), 8) if head != Vector2.INF else "-",
			int(sim.fire.distance_to_fire(sim.def.protect_centre)), sim.def.protect_name]
		for s in sim.aircraft:
			text += "\n%s: %s at %s" % [s.callsign(), s.state_name(), GridRef.world_to_grid(s.position, 6)]
	label.text = text
