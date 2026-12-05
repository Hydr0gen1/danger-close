class_name Scooper
extends RefCounted
## One scooper plane as a state machine. Flight paths are straight legs
## built from the request's way in and way out, not flight physics.
##
##   OFF_STATION -> HOLDING -> READBACK -> INBOUND -> DROPPING -> EXIT -> RELOADING -> HOLDING
##                               |            |  \
##                               |            |   +-- no "line clear" by the commit point: go around, INBOUND again
##                               +------------+-- wave off --> RECOVERING -> HOLDING (still loaded)
##
## When its time on station is up it finishes any run, then LEAVING -> GONE.

enum State { OFF_STATION, HOLDING, READBACK, INBOUND, DROPPING, EXIT, RELOADING, RECOVERING, LEAVING, GONE }

const STATE_NAMES := ["off station", "holding", "awaiting readback", "inbound", "dropping",
	"exiting", "reloading", "recovering", "leaving", "gone"]

## A radio call. [param key] names a phrase in Phrases.TABLE.
signal radio(key: String, params: Dictionary)
## The load leaves the aircraft along [param shape].
signal drop_released(shape: DropShape)
## The lookout's clearance did not come in time.
signal went_around

var def: AircraftDef
var hf: Heightfield
var state := State.OFF_STATION
var loaded := true
var position := Vector3.ZERO
## Grid bearing the aircraft is flying.
var heading_deg := 0.0
## Seconds until the current reload or recovery is done.
var timer_s := 0.0
## Seconds left on station, or INF.
var station_left_s := INF
## The strip being flown, from briefing until the drop.
var shape: DropShape
## True from the "on final" call until the drop or a go-around.
var on_final := false
var cleared := false
## Seconds since the readback was given, while waiting for an answer.
var readback_wait_s := 0.0

var _path: Array[Vector3] = []
var _orbit_angle := 0.0
var _final_index := 0
var _way_in_deg := 0.0
var _way_out_deg := 0.0


func _init(p_def: AircraftDef, p_hf: Heightfield) -> void:
	def = p_def
	hf = p_hf
	position = _orbit_position(_orbit_angle)


func state_name() -> String:
	return STATE_NAMES[state]


func callsign() -> String:
	return def.callsign


## True while the aircraft is over or near the valley and visible.
func is_present() -> bool:
	return state != State.OFF_STATION and state != State.GONE


## True when the aircraft can take a request now.
func is_ready() -> bool:
	return state == State.HOLDING and loaded


## Checks in: the aircraft arrives at its holding point.
func arrive() -> void:
	if state != State.OFF_STATION:
		return
	state = State.HOLDING
	station_left_s = def.time_on_station_s if def.time_on_station_s > 0.0 else INF


## Seconds until the aircraft will be ready again, as a rough estimate.
func ready_in_s() -> float:
	match state:
		State.HOLDING, State.READBACK:
			return 0.0
		State.RELOADING, State.RECOVERING:
			return timer_s
		State.OFF_STATION, State.LEAVING, State.GONE:
			return INF
		_:
			return _path_length() / def.speed_ms + def.reload_time_s


## Checks a request as sent. Returns "" when the pilot will take it, or
## the reason the pilot refuses.
func check(req: DropRequest) -> String:
	if not is_ready():
		if state == State.OFF_STATION or state == State.GONE or state == State.LEAVING:
			return "not on station"
		if state == State.READBACK:
			return "still waiting on my last readback"
		return "%s, ready in about %d seconds" % [state_name(), int(ceil(ready_in_s()))]
	if not req.is_valid():
		var first: int = req.errors.keys().min()
		return "line %d, %s" % [first, req.errors[first]]
	if req.crew_stated and req.crew_distance_m < def.close_work_distance_m and not req.close_work_declared:
		return "people inside %d metres of the line, declare close work in line 6" % int(def.close_work_distance_m)
	var turn := absf(angle_difference(deg_to_rad(req.way_in_deg), deg_to_rad(req.line_bearing_deg)))
	if rad_to_deg(turn) > def.max_turn_onto_line_deg:
		return "too tight a turn onto the line, give me a way in near %s" % GridRef.format_bearing(req.line_bearing_deg)
	return ""


## Takes a request as the pilot understood it, and the strip where the
## load will really land, then waits for the lookout to confirm the
## readback. The caller has already run check().
func brief(understood: DropRequest, actual: DropShape) -> void:
	shape = actual
	_way_in_deg = understood.way_in_deg
	_way_out_deg = understood.way_out_deg
	state = State.READBACK
	readback_wait_s = 0.0


## The lookout says "readback good": turn in.
func confirm_readback() -> bool:
	if state != State.READBACK:
		return false
	_build_run()
	state = State.INBOUND
	return true


## The lookout calls "line clear" on final. Returns false when the aircraft
## is not on final or already cleared.
func line_clear() -> bool:
	if state != State.INBOUND or not on_final or cleared:
		return false
	cleared = true
	return true


## The lookout calls "wave off". Returns false when it is too late or
## there is nothing to wave off.
func wave_off() -> bool:
	if state == State.READBACK:
		state = State.HOLDING
		return true
	if state != State.INBOUND:
		return false
	state = State.RECOVERING
	on_final = false
	cleared = false
	timer_s = def.wave_off_recovery_s
	_path.clear()
	var away := GridRef.offset(position, heading_deg, 600.0)
	_path.append(_at_agl(Vector2(away.x, away.z), def.cruise_agl_m))
	radio.emit("aircraft_waved_off", {"callsign": def.callsign, "seconds": int(def.wave_off_recovery_s)})
	return true


func tick(dt: float) -> void:
	if is_present() and station_left_s != INF:
		station_left_s -= dt
	match state:
		State.OFF_STATION, State.GONE:
			pass
		State.HOLDING:
			_orbit(dt)
			if station_left_s <= 0.0:
				_leave()
		State.READBACK:
			_orbit(dt)
			readback_wait_s += dt
			if readback_wait_s >= def.readback_prompt_s:
				readback_wait_s = 0.0
				radio.emit("aircraft_confirm_readback", {"callsign": def.callsign})
		State.INBOUND:
			if not on_final and _path.size() <= _final_index:
				on_final = true
				cleared = false
				var secs := int(round(_path_length() / def.speed_ms))
				radio.emit("aircraft_final", {"callsign": def.callsign, "seconds": secs})
			if on_final and not cleared and _path_length() <= def.speed_ms * def.clearance_commit_s:
				_go_around()
				return
			if _fly(dt):
				state = State.DROPPING
				on_final = false
				_path.append(_at_agl(shape.end_point(), def.drop_agl_m))
				loaded = false
				radio.emit("aircraft_drop_away", {"callsign": def.callsign})
				drop_released.emit(shape)
		State.DROPPING:
			if _fly(dt):
				state = State.EXIT
				var out := Vector3(shape.end_point().x, 0.0, shape.end_point().y)
				var far := GridRef.offset(out, _way_out_deg, def.exit_leg_m)
				_path.append(_at_agl(Vector2(far.x, far.z), def.cruise_agl_m))
		State.EXIT:
			if _fly(dt):
				if station_left_s <= 0.0:
					_leave()
				else:
					state = State.RELOADING
					timer_s = def.reload_time_s
					_path.append(_orbit_position(_orbit_angle))
		State.RELOADING, State.RECOVERING:
			timer_s -= dt
			if _path.is_empty():
				_orbit(dt)
			else:
				_fly(dt)
			if timer_s <= 0.0:
				var was_reloading := state == State.RELOADING
				state = State.HOLDING
				loaded = true
				_path.clear()
				radio.emit("aircraft_loaded" if was_reloading else "aircraft_back_on_station", {"callsign": def.callsign})
		State.LEAVING:
			if _fly(dt):
				state = State.GONE


## Seconds until the aircraft reaches the line start, on a run.
func seconds_to_drop() -> float:
	return _path_length() / def.speed_ms if state == State.INBOUND else INF


# --- Paths ---------------------------------------------------------------

## Approach leg flown on the way-in heading, ending at the line start.
func _build_run() -> void:
	_path.clear()
	on_final = false
	cleared = false
	var start := Vector3(shape.start.x, 0.0, shape.start.y)
	var entry := GridRef.offset(start, GridRef.back_bearing_deg(_way_in_deg), def.approach_leg_m)
	_path.append(_at_agl(Vector2(entry.x, entry.z), def.cruise_agl_m))
	# Descend along the approach leg, never closer to the ground than the
	# drop height.
	var steps := 6
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var p := entry.lerp(start, t)
		var agl := lerpf(def.cruise_agl_m, def.drop_agl_m, t)
		_path.append(_at_agl(Vector2(p.x, p.z), agl))
	# "On final" is called when the last leg of the approach begins.
	_final_index = steps


## No clearance by the commit point: climb away, circle and come back in.
func _go_around() -> void:
	var ahead := GridRef.offset(position, heading_deg, 700.0)
	var wide := GridRef.offset(ahead, GridRef.wrap_deg(heading_deg + 120.0), 700.0)
	radio.emit("aircraft_go_around", {"callsign": def.callsign})
	went_around.emit()
	_build_run()
	_path.push_front(_at_agl(Vector2(wide.x, wide.z), def.cruise_agl_m))
	_path.push_front(_at_agl(Vector2(ahead.x, ahead.z), def.cruise_agl_m))


func _leave() -> void:
	state = State.LEAVING
	on_final = false
	_path.clear()
	var dir := def.holding_point.normalized() if def.holding_point.length() > 1.0 else Vector2(0, -1)
	_path.append(_at_agl(def.holding_point + dir * 2500.0, def.holding_agl_m))
	radio.emit("aircraft_bingo", {"callsign": def.callsign})


## A point at [param agl] metres above the ground under (x, z).
func _at_agl(p: Vector2, agl: float) -> Vector3:
	return Vector3(p.x, hf.height_at(p.x, p.y) + agl, p.y)


## Flies toward the next waypoint. Returns true when the path is finished.
func _fly(dt: float) -> bool:
	var budget := def.speed_ms * dt
	while budget > 0.0 and not _path.is_empty():
		var target := _path[0]
		var to := target - position
		var flat := Vector2(to.x, to.z)
		if flat.length() > 0.5:
			heading_deg = GridRef.bearing_deg(position, target)
		var d := to.length()
		if d <= budget:
			position = target
			budget -= d
			_path.pop_front()
		else:
			position += to / d * budget
			budget = 0.0
	return _path.is_empty()


func _orbit(dt: float) -> void:
	_orbit_angle += def.speed_ms / def.holding_radius_m * dt
	var next := _orbit_position(_orbit_angle)
	heading_deg = GridRef.bearing_deg(position, next)
	position = next


func _orbit_position(angle: float) -> Vector3:
	var p := def.holding_point + Vector2(sin(angle), -cos(angle)) * def.holding_radius_m
	return _at_agl(p, def.holding_agl_m)


## Distance left along the current path.
func _path_length() -> float:
	var total := 0.0
	var prev := position
	for p in _path:
		total += prev.distance_to(p)
		prev = p
	return total
