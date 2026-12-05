extends SceneTree
## Headless shift runner. Plays a shift with an optional scripted request
## sequence and prints the radio transcript and the debrief. Used to tune
## balance and catch regressions.
##
##   godot --headless -s tools/run_shift.gd -- [shift.tres] [script.json]
##
## A script is a JSON array of steps:
##   {"at": 60, "lines": ["grass, running", "4120 7290", "270 120", "N 150", "", "water"]}
##   {"at": 75, "wave_off": true}
## Lines may use {head} for the 8-figure grid of the fire head at that moment,
## or {aim} for a point "ahead" metres downwind of the head and "across"
## metres to the right of the wind (step keys). The runner cheats so
## scripts can aim.

const DEFAULT_SHIFT := "res://data/shifts/first_smoke.tres"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var shift_path := args[0] if args.size() > 0 else DEFAULT_SHIFT
	var steps: Array = []
	if args.size() > 1:
		steps = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var def: ShiftDef = load(shift_path)
	var sim := ShiftSim.new(def)
	sim.radio_message.connect(func(m): print("[%s] %-10s %s" % [ShiftSim.format_time(m.time_s), m.from, m.text]))
	var next_report := 60.0
	while sim.is_running():
		while not steps.is_empty() and steps[0].at <= sim.time_s:
			var step: Dictionary = steps.pop_front()
			if step.has("lines"):
				var head := sim.fire.head_position()
				var grid := GridRef.world_to_grid(Vector3(head.x, 0, head.y), 8)
				var down := GridRef.bearing_to_direction(GridRef.back_bearing_deg(def.wind_from_deg))
				var aim := Vector3(head.x, 0, head.y) + down * float(step.get("ahead", 0.0)) \
					+ Vector3(-down.z, 0, down.x) * float(step.get("across", 0.0))
				var lines: Array = []
				for l in step.lines:
					lines.append(String(l).replace("{head}", grid).replace("{aim}", GridRef.world_to_grid(aim, 8)))
				sim.send_request(lines)
			elif step.get("wave_off", false):
				sim.wave_off()
		sim.tick(ShiftSim.TICK_S)
		if sim.time_s >= next_report:
			next_report += 60.0
			var head := sim.fire.head_position()
			print("  .. %s burning %d cells, %.1f ha, head %s, to town %.0f m" % [
				ShiftSim.format_time(sim.time_s), sim.fire.burning_count(), sim.fire.area_ha(),
				GridRef.world_to_grid(Vector3(head.x, 0, head.y), 8) if head != Vector2.INF else "-",
				sim.fire.distance_to_fire(def.protect_centre)])
	print("")
	print(Debrief.build(sim))
	quit()
