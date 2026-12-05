extends GutTest
## ShiftSim: a whole shift run headless, the way the shift runner does it.

const SHIFT: ShiftDef = preload("res://data/shifts/first_smoke.tres")

var messages: Array = []


func _sim() -> ShiftSim:
	messages.clear()
	var sim := ShiftSim.new(SHIFT)
	sim.radio_message.connect(func(m): messages.append(m))
	return sim


func _keys() -> Array:
	return messages.map(func(m): return m.key)


func _grid(p: Vector2) -> String:
	return GridRef.world_to_grid(Vector3(p.x, 0, p.y), 8)


func test_opening_traffic() -> void:
	var sim := _sim()
	sim.run_for(15.0)
	assert_has(_keys(), "crew_first_report")
	assert_has(_keys(), "aircraft_check_in")
	assert_gt(sim.fire.burning_count(), 0, "Pre-burn leaves a fire to find")


func test_unchecked_fire_reaches_town() -> void:
	var sim := _sim()
	sim.run_for(SHIFT.duration_s)
	assert_eq(sim.outcome, ShiftSim.Outcome.LOST, "With no drops the town burns inside the shift")


func test_request_flies_and_wets_cells() -> void:
	var sim := _sim()
	sim.run_for(20.0)
	var head := sim.fire.head_position()
	var start := head + Vector2(-60, -60)
	var entry := sim.send_request(["grass, running", _grid(start), "090 120", "none", "", "water"])
	assert_true(entry.accepted, entry.refusal)
	assert_has(_keys(), "aircraft_accept")
	sim.run_for(90.0)
	assert_true(entry.result.has("cells_ahead"), "The drop resolved")
	assert_gt(entry.result.cells_ahead + entry.result.cells_burning, 5)
	var wet := 0
	for w in sim.fire.wetness:
		if w > 0.0:
			wet += 1
	assert_gt(wet, 5)
	assert_string_contains(Debrief.build(sim), "Request 1")
	assert_string_contains(Debrief.build(sim), "people", "Line 4 is checked against the crew")


func test_drop_far_from_fire_is_a_miss() -> void:
	var sim := _sim()
	# Valid grid on open ground well away from the fire and the crew.
	var far := Vector2(400, 600)
	var entry := sim.send_request(["grass", _grid(far), "090 120", "none", "", "water"])
	assert_true(entry.accepted, entry.refusal)
	sim.run_for(90.0)
	assert_eq(entry.result.cells_ahead, 0)
	assert_gt(entry.result.cells_away, 5)
	assert_string_contains(Debrief.build(sim), "missed the fire")


func test_refusal_is_logged() -> void:
	var sim := _sim()
	var entry := sim.send_request(["grass", "garbage", "090 120", "none", "", ""])
	assert_false(entry.accepted)
	assert_has(_keys(), "aircraft_refuse")
	assert_string_contains(Debrief.build(sim), "Refused")


func test_drop_on_crew_is_an_incident() -> void:
	var sim := _sim()
	var crew: Vector2 = sim.crews[0].position
	var start := crew + Vector2(-60, 0)
	var entry := sim.send_request(["grass", _grid(start), "090 120", "N 10", "", "water, close work"])
	assert_true(entry.accepted, entry.refusal)
	sim.run_for(90.0)
	assert_eq(sim.incidents, 1)
	assert_has(_keys(), "crew_drop_on_us")
	assert_string_contains(Debrief.build(sim), "SAFETY")


func test_end_early() -> void:
	var sim := _sim()
	sim.end_early()
	assert_eq(sim.outcome, ShiftSim.Outcome.ENDED_EARLY)
	assert_false(sim.is_running())
	assert_string_contains(Debrief.build(sim), "No requests")
