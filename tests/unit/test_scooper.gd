extends GutTest
## Scooper: briefing checks and the holding, inbound, drop, exit, reload cycle.

var hf: Heightfield
var drops: Array = []
var calls: Array = []


func before_each() -> void:
	GridRef.set_origin(41000.0, 73000.0)
	hf = Heightfield.new(2000.0, 10.0)  # Flat at 0.
	drops.clear()
	calls.clear()


func _def() -> AircraftDef:
	var d: AircraftDef = load("res://data/aircraft/scooper.tres").duplicate()
	return d


func _scooper() -> Scooper:
	var s := Scooper.new(_def(), hf)
	s.arrive()
	s.drop_released.connect(func(shape): drops.append(shape))
	s.radio.connect(func(key, _p): calls.append(key))
	return s


func _req(people: String = "N 300", remarks: String = "water", way: String = "") -> DropRequest:
	return DropRequest.from_lines(["grass", "4100 7300", "090 120", people, way, remarks])


func _shape(req: DropRequest) -> DropShape:
	return DropShape.new(req.start, req.line_bearing_deg, req.line_length_m, 40.0)


## Runs the aircraft, calling "line clear" on final when [param clear].
func _run(s: Scooper, seconds: float, clear: bool = true) -> void:
	var t := 0.0
	while t < seconds:
		if clear and s.on_final and not s.cleared:
			s.line_clear()
		s.tick(0.1)
		t += 0.1


## Checks, briefs and confirms a request the way ShiftSim does.
func _fly(s: Scooper, req: DropRequest) -> String:
	var reason := s.check(req)
	if reason == "":
		s.brief(req, _shape(req))
		s.confirm_readback()
	return reason


func test_off_station_until_arrival() -> void:
	var s := Scooper.new(_def(), hf)
	assert_eq(s.state, Scooper.State.OFF_STATION)
	assert_false(s.is_ready())
	assert_string_contains(s.check(_req()), "not on station")
	s.arrive()
	assert_true(s.is_ready())
	assert_eq(s.state, Scooper.State.HOLDING)


func test_refuses_invalid_request() -> void:
	var s := _scooper()
	var bad := DropRequest.from_lines(["grass", "nonsense", "090 120", "none", "", ""])
	var reason := s.check(bad)
	assert_string_contains(reason, "line 2")
	assert_true(s.is_ready(), "Still holding after a refusal")


func test_refuses_close_crew_without_declaration() -> void:
	var s := _scooper()
	assert_string_contains(s.check(_req("N 50")), "close work")
	assert_eq(s.check(_req("N 50", "water, close work")), "")


func test_refuses_tight_turn_onto_line() -> void:
	var s := _scooper()
	assert_string_contains(s.check(_req("none", "water", "in 270 out 090")), "turn")


func test_full_cycle() -> void:
	var s := _scooper()
	var req := _req("none")
	var shape := _shape(req)
	assert_eq(s.check(req), "")
	s.brief(req, shape)
	assert_eq(s.state, Scooper.State.READBACK, "Waits for the readback to be confirmed")
	_run(s, 30.0)
	assert_eq(s.state, Scooper.State.READBACK)
	assert_has(calls, "aircraft_confirm_readback", "Asks again when nobody answers")
	assert_true(s.confirm_readback())
	assert_eq(s.state, Scooper.State.INBOUND)
	assert_false(s.is_ready())
	_run(s, 120.0)
	assert_eq(drops.size(), 1, "Exactly one drop")
	assert_eq(drops[0], shape)
	assert_has(calls, "aircraft_final")
	assert_has(calls, "aircraft_drop_away")
	_run(s, 200.0)
	assert_eq(s.state, Scooper.State.HOLDING)
	assert_true(s.loaded)
	assert_has(calls, "aircraft_loaded")


func test_drop_happens_at_drop_height_over_the_line_start() -> void:
	var s := _scooper()
	var req := _req("none")
	_fly(s, req)
	var at := Vector3.INF
	for k in 1200:
		if s.on_final and not s.cleared:
			s.line_clear()
		s.tick(0.1)
		if drops.size() == 1:
			at = s.position
			break
	assert_almost_eq(at.x, req.start.x, 1.0)
	assert_almost_eq(at.z, req.start.y, 1.0)
	assert_almost_eq(at.y, s.def.drop_agl_m, 1.0)


func test_refuses_while_busy() -> void:
	var s := _scooper()
	var req := _req("none")
	s.brief(req, _shape(req))
	assert_string_contains(s.check(req), "readback")
	s.confirm_readback()
	assert_string_contains(s.check(req), "inbound")


func test_wave_off_keeps_the_load() -> void:
	var s := _scooper()
	_fly(s, _req("none"))
	_run(s, 5.0)
	assert_true(s.wave_off())
	assert_eq(s.state, Scooper.State.RECOVERING)
	_run(s, 120.0)
	assert_eq(drops.size(), 0, "No drop after a wave off")
	assert_true(s.is_ready())
	assert_has(calls, "aircraft_back_on_station")


func test_wave_off_too_late_once_dropping() -> void:
	var s := _scooper()
	assert_false(s.wave_off(), "Nothing to wave off while holding")


func test_no_clearance_means_go_around() -> void:
	var s := _scooper()
	var arounds := [0]
	s.went_around.connect(func(): arounds[0] += 1)
	_fly(s, _req("none"))
	_run(s, 60.0, false)
	assert_eq(drops.size(), 0, "No drop without line clear")
	assert_gt(arounds[0], 0)
	assert_has(calls, "aircraft_go_around")
	assert_eq(s.state, Scooper.State.INBOUND, "Comes round for another run")
	_run(s, 120.0, true)
	assert_eq(drops.size(), 1, "Drops once cleared")


func test_line_clear_only_on_final() -> void:
	var s := _scooper()
	_fly(s, _req("none"))
	assert_false(s.line_clear(), "Not on final yet")
	while not s.on_final:
		s.tick(0.1)
	assert_true(s.line_clear())
	assert_false(s.line_clear(), "Already cleared")


func test_wave_off_during_readback_cancels() -> void:
	var s := _scooper()
	var req := _req("none")
	s.brief(req, _shape(req))
	assert_true(s.wave_off())
	assert_true(s.is_ready())


func test_leaves_when_time_on_station_is_up() -> void:
	var d := _def()
	d.time_on_station_s = 30.0
	var s := Scooper.new(d, hf)
	s.radio.connect(func(key, _p): calls.append(key))
	s.arrive()
	_run(s, 31.0)
	assert_eq(s.state, Scooper.State.LEAVING)
	assert_has(calls, "aircraft_bingo")
	_run(s, 200.0)
	assert_eq(s.state, Scooper.State.GONE)
	assert_false(s.is_present())
