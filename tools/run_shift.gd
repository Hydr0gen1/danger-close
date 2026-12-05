extends SceneTree
## Headless shift runner. Plays a shift with a scripted or automatic player
## and prints the radio transcript and the debrief. Used to tune balance
## and catch regressions.
##
##   godot --headless -s tools/run_shift.gd -- [shift.tres] [script.json]
##
## A script is a JSON object (or just the "steps" array):
##   {
##     "auto": {"catch": true, "clear": true, "attack": true, "delay": 3},
##     "steps": [
##       {"at": 60, "aircraft": 0, "lines": ["grass", "{aim}", "070 120", "N 150", "", "water"],
##        "ahead": 40, "across": -60},
##       {"at": 75, "wave_off": true}
##     ]
##   }
## auto.catch: answer readbacks, correcting a misheard line (false: always
## say "readback good"). auto.clear: call "line clear" on final.
## auto.attack: whenever an aircraft is ready, send it a line across the
## head of the fire, from auto.start seconds into the shift, after
## auto.think seconds of building the request. auto.target "head" aims
## across the downwind edge; "town" across the edge nearest the town. auto.delay: seconds before
## each answer.
## Lines may use {head} for the 8-figure grid of the fire head, or {aim}
## for a point "ahead" metres downwind of the head and "across" metres to
## the right of the wind. The runner cheats so scripts can aim.

const DEFAULT_SHIFT := "res://data/shifts/first_smoke.tres"

var sim: ShiftSim


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var shift_path := args[0] if args.size() > 0 else DEFAULT_SHIFT
	var script: Variant = {}
	if args.size() > 1:
		script = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	if script is Array:
		script = {"steps": script}
	var auto: Dictionary = {"catch": true, "clear": true, "attack": false, "delay": 3.0, "start": 0.0, "think": 0.0, "target": "head"}
	auto.merge(script.get("auto", {}), true)
	var steps: Array = script.get("steps", [])
	var def: ShiftDef = load(shift_path)
	sim = ShiftSim.new(def)
	sim.radio_message.connect(func(m): print("[%s] %-15s %s" % [ShiftSim.format_time(m.time_s), m.from, String(m.text).replace("\n", " | ")]))
	var next_report := 60.0
	var waiting := {}  # Aircraft index -> seconds it has waited for us.
	var idle := {}  # Aircraft index -> seconds it has been ready.
	while sim.is_running():
		while not steps.is_empty() and steps[0].at <= sim.time_s:
			var step: Dictionary = steps.pop_front()
			var index := int(step.get("aircraft", 0))
			if step.has("lines"):
				sim.send_request(_lines(step), index)
			elif step.get("wave_off", false):
				sim.wave_off()
		if auto.attack and sim.time_s >= float(auto.start):
			for i in sim.aircraft.size():
				if not sim.aircraft[i].is_ready():
					idle.erase(i)
					continue
				idle[i] = idle.get(i, 0.0) + ShiftSim.TICK_S
				if idle[i] >= float(auto.think) and sim.fire.burning_count() > 0:
					idle.erase(i)
					sim.send_request(_attack_lines(auto.target == "town"), i)
		for i in sim.aircraft.size():
			var s := sim.aircraft[i]
			var asking := s.state == Scooper.State.READBACK or (s.on_final and not s.cleared and s.state == Scooper.State.INBOUND)
			if not asking:
				waiting.erase(i)
				continue
			waiting[i] = waiting.get(i, 0.0) + ShiftSim.TICK_S
			if waiting[i] < float(auto.delay):
				continue
			waiting.erase(i)
			if s.state == Scooper.State.READBACK:
				var e := sim.active_request(i)
				if auto.catch and e.readback_error_line != 0 and not e.readback_caught:
					sim.correct_line(e.readback_error_line, i)
				else:
					sim.readback_good(i)
			elif auto.clear:
				sim.line_clear(i)
		sim.tick(ShiftSim.TICK_S)
		if sim.time_s >= next_report:
			next_report += 60.0
			var head := sim.fire.head_position()
			print("  .. %s burning %d cells, %.1f ha, head %s, to town %.0f m" % [
				ShiftSim.format_time(sim.time_s), sim.fire.burning_count(), sim.fire.area_ha(),
				_grid(head) if head != Vector2.INF else "-",
				sim.fire.distance_to_fire(def.protect_centre)])
	print("")
	print(Debrief.build(sim))
	quit()


func _grid(p: Vector2) -> String:
	return GridRef.world_to_grid(Vector3(p.x, 0, p.y), 8)


func _aim(ahead: float, across: float) -> Vector2:
	var head := sim.fire.head_position()
	var down3 := GridRef.bearing_to_direction(GridRef.back_bearing_deg(sim.wind_from_deg))
	var down := Vector2(down3.x, down3.z)
	return head + down * ahead + Vector2(-down.y, down.x) * across


func _lines(step: Dictionary) -> Array:
	var head := sim.fire.head_position()
	var aim := _aim(float(step.get("ahead", 0.0)), float(step.get("across", 0.0)))
	var out: Array = []
	for l in step.lines:
		out.append(String(l).replace("{head}", _grid(head)).replace("{aim}", _grid(aim)))
	return out


## A line across the head, 40 m downwind of it, with honest line 4. With
## [param town], across the edge of the fire nearest the town instead.
func _attack_lines(town: bool = false) -> Array:
	var start := _aim(40.0, -60.0)
	var bearing := GridRef.wrap_deg(GridRef.back_bearing_deg(sim.wind_from_deg) + 90.0)
	if town:
		var edge := sim.fire.nearest_burning(sim.def.protect_centre)
		var toward := (sim.def.protect_centre - edge).normalized()
		var across := Vector2(-toward.y, toward.x)
		start = edge + toward * 40.0 - across * 60.0
		bearing = GridRef.bearing_deg(Vector3.ZERO, Vector3(across.x, 0, across.y))
	var line := DropShape.new(start, bearing, 120.0, 0.0)
	var people := "none"
	var close := false
	for c in sim.crews:
		var d := line.distance_to_line(c.position)
		var along := clampf((c.position - start).dot(line.direction()), 0.0, 120.0)
		var foot := start + line.direction() * along
		people = "%s %d" % [ShiftSim._compass(foot, c.position), int(d)]
		close = d < 100.0
	return ["grass, running", _grid(start), "%s 120" % GridRef.format_bearing(bearing), people, "",
		"water, close work" if close else "water"]
