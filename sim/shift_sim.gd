class_name ShiftSim
extends RefCounted
## One shift, headless: the fire, the aircraft, the crews, the clock and
## the log. The 3D scene ticks this and mirrors it; tests and the shift
## runner drive it directly. No nodes.
##
## A request goes: send -> pilot reads back lines 2 to 4 (sometimes
## wrongly) -> lookout says "readback good" or corrects a line -> run in ->
## on final the lookout calls "line clear" or "wave off" -> drop.

enum Outcome { RUNNING, CONTAINED, LOST, TIME_UP, ENDED_EARLY }

const OUTCOME_NAMES := ["running", "contained", "lost", "time up", "ended early"]
## Fixed simulation step in seconds (10 Hz).
const TICK_S := 0.1
## Unburned cells closer than this to a flame count as "ahead of the
## fire"; further away the water simply missed.
const AHEAD_RANGE_M := 100.0
## A crew this close to a drop can see it and comments on it.
const CREW_SEES_DROP_M := 600.0

## A radio message: {time_s, channel, from, key, text}.
signal radio_message(msg: Dictionary)
## A drop landed. [param result] is the log entry for its request.
signal drop_resolved(result: Dictionary)
signal ended(outcome: int)

var def: ShiftDef
var map: MapDef
var hf: Heightfield
var fire: FireGrid
var aircraft: Array[Scooper] = []
## One entry per crew: {def, position, reported (both Vector2),
## shaken, alerts (how many alert distances reported), pulled_back}.
var crews: Array[Dictionary] = []
var time_s := 0.0
var outcome := Outcome.RUNNING
## Every request with what was sent, what the pilot understood, what was
## true and what happened. The debrief reads this.
var requests: Array[Dictionary] = []
var incidents := 0
var wind_from_deg := 0.0
var wind_speed_ms := 0.0

var _rng := RandomNumberGenerator.new()
var _accum := 0.0
var _crew_check_s := 0.0
## Scheduled one-off events: [time_s, Callable], kept sorted.
var _schedule: Array = []
## The request each aircraft is working, by aircraft index.
var _active_request := {}


func _init(p_def: ShiftDef, p_hf: Heightfield = null) -> void:
	def = p_def
	map = def.map
	GridRef.set_origin(map.origin_easting, map.origin_northing)
	hf = p_hf if p_hf != null else Heightfield.generate_valley(map)
	_rng.seed = def.rng_seed
	wind_from_deg = def.wind_from_deg
	wind_speed_ms = def.wind_speed_ms
	fire = FireGrid.for_map(map, hf, def.fuel, def.rng_seed)
	fire.set_wind(wind_from_deg, wind_speed_ms)
	fire.ignite_at(def.ignition)
	fire.advance(def.preburn_s)
	for c in def.crews:
		crews.append({"def": c, "position": c.position, "reported": c.position,
			"shaken": false, "alerts": 0, "pulled_back": false, "on_air": false})
		_at(c.first_report_s, _crew_first_report.bind(crews.size() - 1))
	var arrival := def.aircraft_check_in_s
	for i in def.aircraft.size():
		if i < def.aircraft_arrivals.size():
			arrival = def.aircraft_arrivals[i]
		elif i > 0:
			arrival += 5.0
		var s := Scooper.new(def.aircraft[i], hf)
		s.radio.connect(_on_aircraft_radio.bind(i))
		s.drop_released.connect(_on_drop_released.bind(i))
		s.went_around.connect(_on_went_around.bind(i))
		aircraft.append(s)
		_at(arrival, _aircraft_check_in.bind(i))
	if def.wind_shift_at_s > 0.0:
		_at(maxf(1.0, def.wind_shift_at_s - def.wind_shift_warning_s), _wind_warning)
		_at(def.wind_shift_at_s, _wind_shift)


func is_running() -> bool:
	return outcome == Outcome.RUNNING


func outcome_name() -> String:
	return OUTCOME_NAMES[outcome]


## Advances real time; the sim itself steps at a fixed 10 Hz.
func advance(dt: float) -> void:
	_accum += dt
	while _accum >= TICK_S and is_running():
		_accum -= TICK_S
		tick(TICK_S)


func tick(dt: float) -> void:
	if not is_running():
		return
	time_s += dt
	while not _schedule.is_empty() and _schedule[0][0] <= time_s:
		var ev: Array = _schedule.pop_front()
		(ev[1] as Callable).call()
	fire.step(dt)
	for s in aircraft:
		s.tick(dt)
	_crew_check_s -= dt
	if _crew_check_s <= 0.0:
		_crew_check_s = 1.0
		_update_crews()
	_check_end()


## Runs until the shift ends or [param seconds] pass.
func run_for(seconds: float) -> void:
	var end := time_s + seconds
	while time_s < end - 0.0001 and is_running():
		tick(TICK_S)


func end_early() -> void:
	if is_running():
		_finish(Outcome.ENDED_EARLY, "shift_ended_early")


## Index of the first aircraft in [param state], or -1.
func aircraft_in(state: int) -> int:
	for i in aircraft.size():
		if aircraft[i].state == state:
			return i
	return -1


## Index of the aircraft on final waiting for "line clear", or -1.
func aircraft_awaiting_clearance() -> int:
	for i in aircraft.size():
		var s := aircraft[i]
		if s.state == Scooper.State.INBOUND and s.on_final and not s.cleared:
			return i
	return -1


## The request aircraft [param index] is working, or {}.
func active_request(index: int) -> Dictionary:
	return _active_request.get(index, {})


# --- Requests ----------------------------------------------------------------

## The player sends a request to aircraft [param index]. Returns the log
## entry, which says whether it was accepted.
func send_request(lines: Array, index: int = 0) -> Dictionary:
	var req := DropRequest.from_lines(lines)
	var s := aircraft[index]
	_say("air", "Lookout", "lookout_request", {"callsign": s.callsign(), "lines": req.as_transcript()})
	var entry := {
		"number": requests.size() + 1,
		"time_s": time_s,
		"aircraft": s.callsign(),
		"lines": req.lines,
		"request": req,
		"understood": null,
		"readback_error_line": 0,
		"readback_caught": false,
		"false_flags": 0,
		"confirmed_at": -1.0,
		"final_at": -1.0,
		"cleared_at": -1.0,
		"go_arounds": 0,
		"cleared_over_crew": "",
		"accepted": false,
		"refusal": "",
		"truth": _truth_for(req),
		"planned": null,
		"actual": null,
		"offset": Vector2.ZERO,
		"result": {},
	}
	requests.append(entry)
	var refusal := s.check(req)
	if refusal == "" and not hf.contains(req.start.x, req.start.y):
		refusal = "line 2, %s is outside the valley" % req.grid
	if refusal != "":
		entry.refusal = refusal
		_say("air", s.callsign(), "aircraft_refuse", {"callsign": s.callsign(), "reason": refusal})
		return entry
	entry.accepted = true
	entry.planned = _shape_for(req, s.def)
	entry.offset = _drop_error(req, s.def)

	# The pilot may mishear lines 2 to 4, more often on a busy channel.
	var understood := req
	var chance := s.def.readback_error_chance
	if _channel_busy(index):
		chance += s.def.busy_channel_error_bonus
	if _rng.randf() < chance:
		var garbled := _garble(req)
		if not garbled.is_empty():
			understood = DropRequest.from_lines(garbled.lines)
			entry.readback_error_line = garbled.line
	entry.understood = understood
	entry.actual = _shape_for(understood, s.def).shifted(entry.offset)
	_active_request[index] = entry
	s.brief(understood, entry.actual)
	var key := "aircraft_readback_short" if req.line_length_m > s.def.max_line_length_m else "aircraft_readback"
	_say("air", s.callsign(), key, {"callsign": s.callsign(), "readback": understood.readback(),
		"length": int(s.def.max_line_length_m)})
	return entry


## "Readback good" to aircraft [param index] (default: whichever is
## waiting): the pilot turns in on what they read back, right or wrong.
func readback_good(index: int = -1) -> bool:
	if index < 0:
		index = aircraft_in(Scooper.State.READBACK)
	if index < 0:
		return false
	var s := aircraft[index]
	if s.state != Scooper.State.READBACK:
		return false
	_say("air", "Lookout", "lookout_readback_good", {"callsign": s.callsign()})
	s.confirm_readback()
	var entry: Dictionary = _active_request.get(index, {})
	if not entry.is_empty():
		entry.confirmed_at = time_s
	_say("air", s.callsign(), "aircraft_turning_in", {"callsign": s.callsign()})
	return true


## The lookout flags line [param line] (2, 3 or 4) of the readback as
## wrong and repeats it as sent.
func correct_line(line: int, index: int = -1) -> bool:
	if index < 0:
		index = aircraft_in(Scooper.State.READBACK)
	if index < 0:
		return false
	var s := aircraft[index]
	var entry: Dictionary = _active_request.get(index, {})
	if s.state != Scooper.State.READBACK or entry.is_empty():
		return false
	var sent: DropRequest = entry.request
	_say("air", "Lookout", "lookout_correction", {"callsign": s.callsign(), "line": line, "text": sent.line(line)})
	var understood: DropRequest = entry.understood
	if understood.line(line) == sent.line(line):
		entry.false_flags += 1
		_say("air", s.callsign(), "aircraft_line_matches", {"callsign": s.callsign(), "line": line})
		return true
	var fixed := understood.lines.duplicate()
	fixed[line - 1] = sent.lines[line - 1]
	understood = DropRequest.from_lines(Array(fixed))
	entry.understood = understood
	if entry.readback_error_line == line:
		entry.readback_caught = true
	entry.actual = _shape_for(understood, s.def).shifted(entry.offset)
	s.brief(understood, entry.actual)
	_say("air", s.callsign(), "aircraft_readback_corrected", {"callsign": s.callsign(), "readback": understood.readback()})
	return true


## "Line clear" to aircraft [param index] (default: whichever is on final).
func line_clear(index: int = -1) -> bool:
	if index < 0:
		index = aircraft_awaiting_clearance()
	if index < 0:
		index = aircraft_in(Scooper.State.INBOUND)
	if index < 0:
		return false
	var s := aircraft[index]
	_say("air", "Lookout", "lookout_line_clear", {"callsign": s.callsign()})
	if not s.line_clear():
		_say("air", s.callsign(), "aircraft_not_on_final", {"callsign": s.callsign()})
		return false
	var entry: Dictionary = _active_request.get(index, {})
	if not entry.is_empty():
		entry.cleared_at = time_s
		for c in crews:
			if (entry.actual as DropShape).distance_to(c.position) <= s.def.danger_margin_m:
				entry.cleared_over_crew = c.def.callsign
	_say("air", s.callsign(), "aircraft_cleared", {"callsign": s.callsign()})
	return true


## "Wave off" to aircraft [param index] (default: the one working a request).
func wave_off(index: int = -1) -> bool:
	if index < 0:
		for st in [Scooper.State.INBOUND, Scooper.State.READBACK, Scooper.State.DROPPING]:
			index = aircraft_in(st)
			if index >= 0:
				break
	if index < 0:
		return false
	var s := aircraft[index]
	_say("air", "Lookout", "lookout_wave_off", {"callsign": s.callsign()})
	var was_readback := s.state == Scooper.State.READBACK
	if s.wave_off():
		if was_readback:
			_say("air", s.callsign(), "aircraft_cancelled", {"callsign": s.callsign()})
		if _active_request.has(index):
			_active_request[index].result = {"waved_off": true}
			_active_request.erase(index)
		return true
	if s.state == Scooper.State.DROPPING:
		_say("air", s.callsign(), "aircraft_too_late", {"callsign": s.callsign()})
	return false


func _shape_for(req: DropRequest, ad: AircraftDef) -> DropShape:
	return DropShape.new(req.start, req.line_bearing_deg, minf(req.line_length_m, ad.max_line_length_m), ad.drop_width_m)


func _channel_busy(index: int) -> bool:
	for i in aircraft.size():
		if i != index and aircraft[i].state in [Scooper.State.READBACK, Scooper.State.INBOUND, Scooper.State.DROPPING]:
			return true
	return false


## A plausible mishearing of line 2, 3 or 4. Returns {lines, line} or {}.
func _garble(req: DropRequest) -> Dictionary:
	var choices := [2, 3]
	if req.crew_stated:
		choices.append(4)
	var line: int = choices[_rng.randi() % choices.size()]
	var lines := Array(req.lines.duplicate())
	match line:
		2:
			var g := GridRef.normalise(req.line(2))
			var half := g.length() / 2
			var chars := g.split("")
			var start := (_rng.randi() % 2) * half
			var swapped := false
			# Never the leading figure: misheard figures put the drop a
			# few hundred metres out, not off the map.
			for k in range(start + 1, start + half - 1):
				if chars[k] != chars[k + 1]:
					var t := chars[k]
					chars[k] = chars[k + 1]
					chars[k + 1] = t
					swapped = true
					break
			if not swapped:
				var k := start + half - 1
				chars[k] = str((chars[k].to_int() + 1) % 10)
			var out := "".join(chars)
			lines[1] = "%s %s" % [out.substr(0, half), out.substr(half)]
		3:
			if _rng.randf() < 0.6:
				lines[2] = "%s %d" % [GridRef.format_bearing(req.line_bearing_deg + 180.0), int(req.line_length_m)]
			else:
				lines[2] = "%s %d" % [GridRef.format_bearing(req.line_bearing_deg), int(req.line_length_m * 2.0)]
		4:
			if _rng.randf() < 0.5:
				lines[3] = "%s %d" % [DropRequest.compass_point(req.crew_bearing_deg + 180.0), int(req.crew_distance_m)]
			else:
				lines[3] = "%s %d" % [req.crew_direction, int(req.crew_distance_m * 2.0)]
	var misheard := DropRequest.from_lines(lines)
	if misheard.readback() == req.readback() or not hf.contains(misheard.start.x, misheard.start.y):
		return {}
	return {"lines": lines, "line": line}


## Placement error: a random offset that grows with a coarse reference and
## crosswind. The pilot aims at the centre of the grid square they were
## given, so a 6-figure reference is already up to 70 m out before this.
func _drop_error(req: DropRequest, ad: AircraftDef) -> Vector2:
	var wind_to := GridRef.bearing_to_direction(GridRef.back_bearing_deg(wind_from_deg))
	var line_dir := GridRef.bearing_to_direction(req.line_bearing_deg)
	var crosswind := absf(line_dir.cross(wind_to).y) * wind_speed_ms
	var sigma := ad.base_error_m + crosswind * ad.crosswind_error_per_ms
	if req.grid_digits < 8:
		sigma += ad.base_error_m
	return Vector2(_rng.randfn(0.0, sigma), _rng.randfn(0.0, sigma))


## What was true on the ground when the request was sent.
func _truth_for(req: DropRequest) -> Dictionary:
	var truth := {"head": fire.head_position(), "burning": fire.burning_count()}
	if req.is_valid():
		var line := DropShape.new(req.start, req.line_bearing_deg, req.line_length_m, 0.0)
		truth["start_to_fire_m"] = fire.distance_to_fire(req.start)
		var nearest := _nearest_crew(line)
		if not nearest.is_empty():
			truth["crew"] = nearest.callsign
			truth["crew_distance_m"] = nearest.distance
			truth["crew_direction"] = nearest.direction
	return truth


## The crew nearest to a line: {callsign, distance, direction from line}.
func _nearest_crew(line: DropShape) -> Dictionary:
	var best := {}
	for c in crews:
		var p: Vector2 = c.position
		var d := line.distance_to_line(p)
		if best.is_empty() or d < best.distance:
			var along := clampf((p - line.start).dot(line.direction()), 0.0, line.length_m)
			var foot := line.start + line.direction() * along
			best = {"callsign": c.def.callsign, "distance": d, "direction": _compass(foot, p)}
	return best


func _on_drop_released(shape: DropShape, index: int) -> void:
	var entry: Dictionary = _active_request.get(index, {})
	_active_request.erase(index)
	var s := aircraft[index]
	var counts := [0, 0, 0]  # Unburned, burning, burned.
	var away := 0
	for i in shape.cells_in(fire):
		if fire.dryness[i] <= 0.0:
			continue
		var cell := fire.cell_of_index(i)
		if fire.state[i] == FireGrid.State.UNBURNED \
				and fire.distance_to_fire(fire.cell_centre(cell)) > AHEAD_RANGE_M:
			away += 1
		else:
			counts[fire.state[i]] += 1
		fire.wet(cell, s.def.drop_amount)
	var result := {
		"time_s": time_s,
		"cells_ahead": counts[FireGrid.State.UNBURNED],
		"cells_burning": counts[FireGrid.State.BURNING],
		"cells_burned": counts[FireGrid.State.BURNED],
		"cells_away": away,
		"miss_m": 0.0,
		"crew_hits": [],
		"crew_near": [],
	}
	if entry.get("planned") != null:
		result.miss_m = (entry.planned as DropShape).centre().distance_to(shape.centre())
	var spoke := false
	for c in crews:
		var d := shape.distance_to(c.position)
		if d <= s.def.danger_margin_m:
			result.crew_hits.append(c.def.callsign)
			incidents += 1
			c.shaken = true
			spoke = true
			_say("ground", c.def.callsign, "crew_drop_on_us", {"callsign": c.def.callsign})
			_pull_back(c, shape.centre(), false)
		elif d <= s.def.close_work_distance_m:
			result.crew_near.append({"callsign": c.def.callsign, "distance": d})
	if not entry.is_empty():
		entry.result = result
	if not spoke:
		# The crew watches the water settle before it says anything.
		_at(time_s + 5.0, _crew_comment_on_drop.bind(shape, result))
	drop_resolved.emit(entry)


## The nearest crew that can see the drop says how it looked.
func _crew_comment_on_drop(shape: DropShape, result: Dictionary) -> void:
	for c in crews:
		if c.shaken or (c.position as Vector2).distance_to(shape.centre()) > CREW_SEES_DROP_M:
			continue
		var crew_name: String = c.def.callsign
		var close: bool = not result.crew_near.is_empty() and result.crew_near[0].callsign == crew_name
		if result.cells_ahead >= 6:
			_say("ground", crew_name, "crew_good_drop_close" if close else "crew_good_drop", {"callsign": crew_name})
			return
		elif result.cells_ahead + result.cells_burning == 0:
			var near := fire.nearest_burning(shape.centre())
			if near != Vector2.INF:
				_say("ground", crew_name, "crew_drop_missed", {"callsign": crew_name,
					"distance": int(round(near.distance_to(shape.centre()) / 10.0) * 10),
					"dir": _compass_word(near, shape.centre())})
		elif result.cells_ahead == 0:
			_say("ground", crew_name, "crew_drop_on_flames", {"callsign": crew_name})
		if close:
			_say("ground", crew_name, "crew_drop_close", {"callsign": crew_name})
		return


func _on_went_around(index: int) -> void:
	var entry: Dictionary = _active_request.get(index, {})
	if not entry.is_empty():
		entry.go_arounds += 1


# --- Crews ---------------------------------------------------------------------

## Crews call in as the fire closes on them, and pull back when it is on
## top of them.
func _update_crews() -> void:
	if fire.burning_count() == 0:
		return
	for c in crews:
		if not c.on_air:
			continue
		var p: Vector2 = c.position
		var near := fire.nearest_burning(p)
		if near == Vector2.INF:
			continue
		var d := p.distance_to(near)
		var cd: CrewDef = c.def
		if d <= cd.pull_back_distance_m:
			_pull_back(c, near, true)
			continue
		var alerts: PackedFloat32Array = cd.alert_distances_m
		var k: int = c.alerts
		if k < alerts.size() and d <= alerts[k]:
			# Skip alerts the fire has already passed: say only the nearest.
			while k + 1 < alerts.size() and d <= alerts[k + 1]:
				k += 1
			c.alerts = k + 1
			var key := "crew_fire_close" if k == alerts.size() - 1 else ("crew_fire_far" if k == 0 else "crew_fire_closing")
			_say("ground", cd.callsign, key, {"callsign": cd.callsign,
				"distance": int(round(d / 10.0) * 10), "dir": _compass_word(p, near)})


## Moves a crew away from [param threat] and has it report where it went.
func _pull_back(c: Dictionary, threat: Vector2, say: bool) -> void:
	var p: Vector2 = c.position
	var away := (p - threat).normalized() if p.distance_to(threat) > 1.0 else Vector2(0, -1)
	var to := p + away * (c.def as CrewDef).pull_back_step_m
	var half := map.size_m * 0.5 - 20.0
	to = Vector2(clampf(to.x, -half, half), clampf(to.y, -half, half))
	c.position = to
	c.reported = to
	c.pulled_back = true
	_skip_passed_alerts(c)
	if say:
		_say("ground", c.def.callsign, "crew_pulling_back", {"callsign": c.def.callsign,
			"grid": GridRef.world_to_grid(Vector3(to.x, 0, to.y), 8)})


# --- Scheduled traffic -------------------------------------------------------

func _at(t: float, fn: Callable) -> void:
	_schedule.append([t, fn])
	_schedule.sort_custom(func(a, b): return a[0] < b[0])


## Marks the alert distances the fire is already inside as said, so a
## crew only calls when the fire comes closer than it is now.
func _skip_passed_alerts(c: Dictionary) -> void:
	var d := (c.position as Vector2).distance_to(fire.nearest_burning(c.position))
	var alerts: PackedFloat32Array = (c.def as CrewDef).alert_distances_m
	c.alerts = 0
	while c.alerts < alerts.size() and d <= alerts[c.alerts]:
		c.alerts += 1


func _crew_first_report(i: int) -> void:
	var c: Dictionary = crews[i]
	c.on_air = true
	_skip_passed_alerts(c)
	var p: Vector2 = c.reported
	_say("ground", c.def.callsign, "crew_first_report", {
		"callsign": c.def.callsign,
		"grid": GridRef.world_to_grid(Vector3(p.x, 0, p.y), 8),
		"report": c.def.smoke_report,
	})


func _aircraft_check_in(i: int) -> void:
	var s := aircraft[i]
	s.arrive()
	var minutes := "on station for the shift" if s.def.time_on_station_s <= 0.0 \
		else "%d minutes on station" % int(round(s.def.time_on_station_s / 60.0))
	_say("air", s.callsign(), "aircraft_check_in", {"callsign": s.callsign(), "load": s.def.load_name,
		"time": minutes, "from": _compass_word(Vector2.ZERO, s.def.holding_point)})


func _wind_warning() -> void:
	_say("air", def.dispatch_name, "dispatch_wind_warning", {"dispatch": def.dispatch_name,
		"dir": _compass_name(def.wind_shift_from_deg), "speed": int(def.wind_shift_speed_ms),
		"seconds": int(def.wind_shift_warning_s)})


func _wind_shift() -> void:
	wind_from_deg = def.wind_shift_from_deg
	wind_speed_ms = def.wind_shift_speed_ms
	fire.set_wind(wind_from_deg, wind_speed_ms)
	_say("air", def.dispatch_name, "dispatch_wind_now", {"dispatch": def.dispatch_name,
		"dir": _compass_name(wind_from_deg), "speed": int(wind_speed_ms)})
	for c in crews:
		_say("ground", c.def.callsign, "crew_wind_shift", {"callsign": c.def.callsign,
			"to": _compass_name(GridRef.back_bearing_deg(wind_from_deg))})
		break


func _on_aircraft_radio(key: String, params: Dictionary, index: int) -> void:
	if key == "aircraft_final" and _active_request.has(index):
		_active_request[index].final_at = time_s
	_say("air", aircraft[index].callsign(), key, params)


func _say(channel: String, from: String, key: String, params: Dictionary = {}) -> void:
	radio_message.emit({
		"time_s": time_s,
		"channel": channel,
		"from": from,
		"key": key,
		"text": Phrases.text(key, params),
	})


# --- Ending ------------------------------------------------------------------

func _check_end() -> void:
	if fire.fire_within(def.protect_centre, def.protect_radius_m):
		for c in crews:
			_say("ground", c.def.callsign, "crew_fire_at_protect", {"callsign": c.def.callsign, "place": def.protect_name})
			break
		_finish(Outcome.LOST, "shift_lost")
	elif fire.burning_count() == 0:
		_finish(Outcome.CONTAINED, "shift_contained")
	elif time_s >= def.duration_s:
		_finish(Outcome.TIME_UP, "shift_time_up")


func _finish(o: int, key: String) -> void:
	outcome = o
	_say("air", "Lookout", key, {"place": def.protect_name})
	ended.emit(o)


# --- Words -------------------------------------------------------------------

## Eight-point compass from [param a] to [param b] (world x, z): "NE".
static func _compass(a: Vector2, b: Vector2) -> String:
	return DropRequest.compass_point(GridRef.bearing_deg(Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y)))


## The same as a spoken word: "north-east".
static func _compass_word(a: Vector2, b: Vector2) -> String:
	return _compass_name(GridRef.bearing_deg(Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y)))


static func _compass_name(bearing: float) -> String:
	const NAMES := {"N": "north", "NE": "north-east", "E": "east", "SE": "south-east",
		"S": "south", "SW": "south-west", "W": "west", "NW": "north-west"}
	return NAMES[DropRequest.compass_point(bearing)]


static func format_time(t: float) -> String:
	var s := int(t)
	return "%02d:%02d" % [s / 60, s % 60]
