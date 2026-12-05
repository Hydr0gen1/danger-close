class_name ShiftSim
extends RefCounted
## One shift, headless: the fire, the aircraft, the crews, the clock and
## the log. The 3D scene ticks this and mirrors it; tests and the shift
## runner drive it directly. No nodes.

enum Outcome { RUNNING, CONTAINED, LOST, TIME_UP, ENDED_EARLY }

const OUTCOME_NAMES := ["running", "contained", "lost", "time up", "ended early"]
## Fixed simulation step in seconds (10 Hz).
const TICK_S := 0.1
## Unburned cells closer than this to a flame count as "ahead of the
## fire"; further away the water simply missed.
const AHEAD_RANGE_M := 100.0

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
## One entry per crew: {def, position (Vector2), reported (Vector2), shaken}.
var crews: Array[Dictionary] = []
var time_s := 0.0
var outcome := Outcome.RUNNING
## Every request with what was sent, what the pilot understood, what was
## true and what happened. The debrief reads this.
var requests: Array[Dictionary] = []
var incidents := 0

var _rng := RandomNumberGenerator.new()
var _accum := 0.0
## Scheduled one-off events: [time_s, Callable], kept sorted.
var _schedule: Array = []
## The request each aircraft is flying, by aircraft index.
var _active_request := {}


func _init(p_def: ShiftDef, p_hf: Heightfield = null) -> void:
	def = p_def
	map = def.map
	GridRef.set_origin(map.origin_easting, map.origin_northing)
	hf = p_hf if p_hf != null else Heightfield.generate_valley(map)
	_rng.seed = def.rng_seed
	fire = FireGrid.for_map(map, hf, def.fuel, def.rng_seed)
	fire.set_wind(def.wind_from_deg, def.wind_speed_ms)
	fire.ignite_at(def.ignition)
	fire.advance(def.preburn_s)
	for c in def.crews:
		crews.append({"def": c, "position": c.position, "reported": c.position, "shaken": false})
		_at(c.first_report_s, _crew_first_report.bind(crews.size() - 1))
	for i in def.aircraft.size():
		var s := Scooper.new(def.aircraft[i], hf)
		s.radio.connect(_on_aircraft_radio.bind(i))
		s.drop_released.connect(_on_drop_released.bind(i))
		aircraft.append(s)
		_at(def.aircraft_check_in_s + i * 5.0, _aircraft_check_in.bind(i))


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
	_check_end()


## Runs until the shift ends or [param seconds] pass.
func run_for(seconds: float) -> void:
	var end := time_s + seconds
	while time_s < end - 0.0001 and is_running():
		tick(TICK_S)


func end_early() -> void:
	if is_running():
		_finish(Outcome.ENDED_EARLY, "shift_ended_early")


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
		"accepted": false,
		"refusal": "",
		"truth": _truth_for(req),
		"planned": null,
		"actual": null,
		"result": {},
	}
	requests.append(entry)
	var planned: DropShape = null
	var actual: DropShape = null
	if req.is_valid():
		planned = DropShape.new(req.start, req.line_bearing_deg,
			minf(req.line_length_m, s.def.max_line_length_m), s.def.drop_width_m)
		actual = planned.shifted(_drop_error(req, s.def))
	var refusal := s.brief(req, actual)
	if refusal != "":
		entry.refusal = refusal
		_say("air", s.callsign(), "aircraft_refuse", {"callsign": s.callsign(), "reason": refusal})
		return entry
	entry.accepted = true
	entry.planned = planned
	entry.actual = actual
	_active_request[index] = entry
	if req.line_length_m > s.def.max_line_length_m:
		_say("air", s.callsign(), "aircraft_accept_short", {"callsign": s.callsign(), "readback": req.readback(), "length": int(s.def.max_line_length_m)})
	else:
		_say("air", s.callsign(), "aircraft_accept", {"callsign": s.callsign(), "readback": req.readback()})
	return entry


## The player calls wave off to aircraft [param index].
func wave_off(index: int = 0) -> bool:
	var s := aircraft[index]
	_say("air", "Lookout", "lookout_wave_off", {"callsign": s.callsign()})
	if s.wave_off():
		if _active_request.has(index):
			_active_request[index].result = {"waved_off": true}
			_active_request.erase(index)
		return true
	if s.state == Scooper.State.DROPPING:
		_say("air", s.callsign(), "aircraft_too_late", {"callsign": s.callsign()})
	return false


## Placement error: a random offset that grows with a coarse reference and
## crosswind. The pilot aims at the centre of the square they were given,
## so a 6-figure reference is already up to 70 m out before this.
func _drop_error(req: DropRequest, ad: AircraftDef) -> Vector2:
	var wind_to := GridRef.bearing_to_direction(GridRef.back_bearing_deg(def.wind_from_deg))
	var line_dir := GridRef.bearing_to_direction(req.line_bearing_deg)
	var crosswind := absf(line_dir.cross(wind_to).y) * def.wind_speed_ms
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
			var bearing := GridRef.bearing_deg(Vector3(foot.x, 0, foot.y), Vector3(p.x, 0, p.y))
			best = {"callsign": c.def.callsign, "distance": d, "direction": DropRequest.compass_point(bearing)}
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
	for c in crews:
		var d := shape.distance_to(c.position)
		if d <= s.def.danger_margin_m:
			result.crew_hits.append(c.def.callsign)
			incidents += 1
			c.shaken = true
			_say("ground", c.def.callsign, "crew_drop_on_us", {"callsign": c.def.callsign})
		elif d <= s.def.close_work_distance_m:
			result.crew_near.append({"callsign": c.def.callsign, "distance": d})
			_say("ground", c.def.callsign, "crew_drop_close", {"callsign": c.def.callsign})
	if not entry.is_empty():
		entry.result = result
	drop_resolved.emit(entry)


# --- Scheduled traffic -------------------------------------------------------

func _at(t: float, fn: Callable) -> void:
	_schedule.append([t, fn])
	_schedule.sort_custom(func(a, b): return a[0] < b[0])


func _crew_first_report(i: int) -> void:
	var c: Dictionary = crews[i]
	var p: Vector2 = c.reported
	_say("ground", c.def.callsign, "crew_first_report", {
		"callsign": c.def.callsign,
		"grid": GridRef.world_to_grid(Vector3(p.x, 0, p.y), 8),
		"report": c.def.smoke_report,
	})


func _aircraft_check_in(i: int) -> void:
	var s := aircraft[i]
	_say("air", s.callsign(), "aircraft_check_in", {"callsign": s.callsign(), "load": s.def.load_name})


func _on_aircraft_radio(key: String, params: Dictionary, index: int) -> void:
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


static func format_time(t: float) -> String:
	var s := int(t)
	return "%02d:%02d" % [s / 60, s % 60]
