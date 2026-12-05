class_name Scooper
extends RefCounted
## One scooper plane as a state machine. Flight paths are straight legs
## built from the request's way in and way out, not flight physics.
##
##   HOLDING -> INBOUND -> DROPPING -> EXIT -> RELOADING -> HOLDING
##                 |
##                 +-- wave off --> RECOVERING -> HOLDING (still loaded)

enum State { HOLDING, INBOUND, DROPPING, EXIT, RELOADING, RECOVERING }

const STATE_NAMES := ["holding", "inbound", "dropping", "exiting", "reloading", "recovering"]

## A radio call. [param key] names a phrase in Phrases.TABLE.
signal radio(key: String, params: Dictionary)
## The load leaves the aircraft along [param shape].
signal drop_released(shape: DropShape)

var def: AircraftDef
var hf: Heightfield
var state := State.HOLDING
var loaded := true
var position := Vector3.ZERO
## Grid bearing the aircraft is flying.
var heading_deg := 0.0
## Seconds until the current reload or recovery is done.
var timer_s := 0.0
## The strip being flown, in the air, from briefing until the drop.
var shape: DropShape

var _path: Array[Vector3] = []
var _orbit_angle := 0.0
var _final_called := false
var _final_index := 0
var _way_out_deg := 0.0


func _init(p_def: AircraftDef, p_hf: Heightfield) -> void:
	def = p_def
	hf = p_hf
	_orbit_angle = 0.0
	position = _orbit_position(_orbit_angle)


func state_name() -> String:
	return STATE_NAMES[state]


func callsign() -> String:
	return def.callsign


## True when the aircraft can take a request now.
func is_ready() -> bool:
	return state == State.HOLDING and loaded


## Seconds until the aircraft will be ready again, as a rough estimate.
func ready_in_s() -> float:
	match state:
		State.HOLDING:
			return 0.0
		State.RELOADING, State.RECOVERING:
			return timer_s
		_:
			return _path_length() / def.speed_ms + def.reload_time_s


## Checks a request and, if the pilot accepts it, starts the run along
## [param actual]: the strip where the load will really land. Returns ""
## when accepted, or the reason the pilot refuses.
func brief(req: DropRequest, actual: DropShape) -> String:
	if not is_ready():
		return "%s, ready in about %d seconds" % [state_name(), int(ceil(ready_in_s()))]
	if not req.is_valid():
		var first: int = req.errors.keys().min()
		return "line %d, %s" % [first, req.errors[first]]
	if req.crew_stated and req.crew_distance_m < def.close_work_distance_m and not req.close_work_declared:
		return "people inside %d metres of the line, declare close work in line 6" % int(def.close_work_distance_m)
	var turn := absf(angle_difference(deg_to_rad(req.way_in_deg), deg_to_rad(req.line_bearing_deg)))
	if rad_to_deg(turn) > def.max_turn_onto_line_deg:
		return "too tight a turn onto the line, give me a way in near %s" % GridRef.format_bearing(req.line_bearing_deg)
	shape = actual
	_way_out_deg = req.way_out_deg
	_build_run(req.way_in_deg)
	state = State.INBOUND
	_final_called = false
	return ""


## The lookout calls "wave off". Returns false when it is too late.
func wave_off() -> bool:
	if state != State.INBOUND:
		return false
	state = State.RECOVERING
	timer_s = def.wave_off_recovery_s
	_path.clear()
	var away := GridRef.offset(position, heading_deg, 600.0)
	_path.append(_at_agl(Vector2(away.x, away.z), def.cruise_agl_m))
	radio.emit("aircraft_waved_off", {"callsign": def.callsign, "seconds": int(def.wave_off_recovery_s)})
	return true


func tick(dt: float) -> void:
	match state:
		State.HOLDING:
			_orbit(dt)
		State.INBOUND:
			if not _final_called and _path.size() <= _final_index:
				_final_called = true
				var secs := int(round(_path_length() / def.speed_ms))
				radio.emit("aircraft_final", {"callsign": def.callsign, "seconds": secs})
			if _fly(dt):
				state = State.DROPPING
				_path.append(_at_agl(shape.end_point(), def.drop_agl_m))
				loaded = false
				drop_released.emit(shape)
				radio.emit("aircraft_drop_away", {"callsign": def.callsign})
		State.DROPPING:
			if _fly(dt):
				state = State.EXIT
				var out := Vector3(shape.end_point().x, 0.0, shape.end_point().y)
				var far := GridRef.offset(out, _way_out_deg, def.exit_leg_m)
				_path.append(_at_agl(Vector2(far.x, far.z), def.cruise_agl_m))
		State.EXIT:
			if _fly(dt):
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


# --- Paths ---------------------------------------------------------------

## Approach leg flown on the way-in heading, ending at the line start.
func _build_run(way_in_deg: float) -> void:
	_path.clear()
	var start := Vector3(shape.start.x, 0.0, shape.start.y)
	var entry := GridRef.offset(start, GridRef.back_bearing_deg(way_in_deg), def.approach_leg_m)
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


func _path_length() -> float:
	var total := 0.0
	var prev := position
	for p in _path:
		total += prev.distance_to(p)
		prev = p
	return total
