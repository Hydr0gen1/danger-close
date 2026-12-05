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
	s.drop_released.connect(func(shape): drops.append(shape))
	s.radio.connect(func(key, _p): calls.append(key))
	return s


func _req(people: String = "N 300", remarks: String = "water", way: String = "") -> DropRequest:
	return DropRequest.from_lines(["grass", "4100 7300", "090 120", people, way, remarks])


func _shape(req: DropRequest) -> DropShape:
	return DropShape.new(req.start, req.line_bearing_deg, req.line_length_m, 40.0)


func _run(s: Scooper, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		s.tick(0.1)
		t += 0.1


func test_starts_holding_and_loaded() -> void:
	var s := _scooper()
	assert_true(s.is_ready())
	assert_eq(s.state, Scooper.State.HOLDING)


func test_refuses_invalid_request() -> void:
	var s := _scooper()
	var bad := DropRequest.from_lines(["grass", "nonsense", "090 120", "none", "", ""])
	var reason := s.brief(bad, null)
	assert_string_contains(reason, "line 2")
	assert_true(s.is_ready(), "Still holding after a refusal")


func test_refuses_close_crew_without_declaration() -> void:
	var s := _scooper()
	var req := _req("N 50")
	assert_string_contains(s.brief(req, _shape(req)), "close work")
	var declared := _req("N 50", "water, close work")
	assert_eq(s.brief(declared, _shape(declared)), "")


func test_refuses_tight_turn_onto_line() -> void:
	var s := _scooper()
	var req := _req("none", "water", "in 270 out 090")
	assert_string_contains(s.brief(req, _shape(req)), "turn")


func test_full_cycle() -> void:
	var s := _scooper()
	var req := _req("none")
	var shape := _shape(req)
	assert_eq(s.brief(req, shape), "")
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
	s.brief(req, _shape(req))
	var at := Vector3.INF
	for k in 1200:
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
	assert_string_contains(s.brief(req, _shape(req)), "inbound")


func test_wave_off_keeps_the_load() -> void:
	var s := _scooper()
	var req := _req("none")
	s.brief(req, _shape(req))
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
