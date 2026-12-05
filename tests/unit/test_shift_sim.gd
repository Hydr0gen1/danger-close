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


## Plays the radio calls a careful lookout would make for [param seconds]:
## corrects misheard lines (when [param catch]), confirms, clears on final.
func _run_answering(sim: ShiftSim, seconds: float, catch: bool = true) -> void:
	var end := sim.time_s + seconds
	while sim.time_s < end and sim.is_running():
		for i in sim.aircraft.size():
			var s := sim.aircraft[i]
			if s.state == Scooper.State.READBACK:
				var e := sim.active_request(i)
				if catch and e.readback_error_line != 0 and not e.readback_caught:
					sim.correct_line(e.readback_error_line, i)
				sim.readback_good(i)
			elif s.on_final and not s.cleared:
				sim.line_clear(i)
		sim.tick(ShiftSim.TICK_S)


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
	assert_has(_keys(), "aircraft_readback")
	_run_answering(sim, 90.0)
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
	sim.run_for(11.0)
	# Valid grid on open ground well away from the fire and the crew.
	var far := Vector2(400, 600)
	var entry := sim.send_request(["grass", _grid(far), "090 120", "none", "", "water"])
	assert_true(entry.accepted, entry.refusal)
	_run_answering(sim, 90.0)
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
	sim.run_for(11.0)
	var crew: Vector2 = sim.crews[0].position
	var start := crew + Vector2(-60, 0)
	var entry := sim.send_request(["grass", _grid(start), "090 120", "N 10", "", "water, close work"])
	assert_true(entry.accepted, entry.refusal)
	_run_answering(sim, 90.0)
	assert_eq(sim.incidents, 1)
	assert_has(_keys(), "crew_drop_on_us")
	assert_string_contains(Debrief.build(sim), "SAFETY")


func test_end_early() -> void:
	var sim := _sim()
	sim.end_early()
	assert_eq(sim.outcome, ShiftSim.Outcome.ENDED_EARLY)
	assert_false(sim.is_running())
	assert_string_contains(Debrief.build(sim), "No requests")


func test_second_aircraft_checks_in_later() -> void:
	var sim := _sim()
	sim.run_for(15.0)
	assert_true(sim.aircraft[0].is_present())
	assert_false(sim.aircraft[1].is_present())
	sim.run_for(SHIFT.aircraft_arrivals[1])
	assert_true(sim.aircraft[1].is_present())
	var check_ins := messages.filter(func(m): return m.key == "aircraft_check_in")
	assert_eq(check_ins.size(), 2)


func test_wind_shift_is_warned_then_happens() -> void:
	var sim := _sim()
	sim.run_for(SHIFT.wind_shift_at_s - SHIFT.wind_shift_warning_s + 1.0)
	assert_has(_keys(), "dispatch_wind_warning")
	assert_eq(sim.fire.wind_from_deg, SHIFT.wind_from_deg)
	sim.run_for(SHIFT.wind_shift_warning_s)
	assert_has(_keys(), "dispatch_wind_now")
	assert_eq(sim.fire.wind_from_deg, SHIFT.wind_shift_from_deg)


func test_crew_calls_as_fire_closes() -> void:
	var sim := _sim()
	sim.run_for(240.0)
	var crew_keys := _keys().filter(func(k): return String(k).begins_with("crew_fire_"))
	assert_gt(crew_keys.size(), 0, "The crew calls about the approaching fire")


func test_crew_pulls_back_when_fire_arrives() -> void:
	var sim := _sim()
	var start: Vector2 = sim.crews[0].position
	sim.run_for(SHIFT.duration_s)
	assert_has(_keys(), "crew_pulling_back")
	assert_ne(sim.crews[0].position, start)
	assert_eq(sim.crews[0].reported, sim.crews[0].position, "They tell you where they went")


func test_misheard_readback_flies_the_wrong_line() -> void:
	# Find a seed where the first readback is garbled, then confirm it.
	var def: ShiftDef = SHIFT.duplicate()
	for seed in range(1, 60):
		def.rng_seed = seed
		var sim := ShiftSim.new(def)
		sim.radio_message.connect(func(m): messages.append(m))
		sim.run_for(11.0)
		var start := sim.fire.head_position() + Vector2(-60, -60)
		var entry := sim.send_request(["grass", _grid(start), "090 120", "none", "", "water"])
		if entry.readback_error_line == 0:
			continue
		var understood: DropRequest = entry.understood
		assert_ne(understood.readback(), (entry.request as DropRequest).readback())
		_run_answering(sim, 90.0, false)
		assert_false(entry.readback_caught)
		assert_eq(Debrief.grades(entry).readback, "D")
		assert_string_contains(Debrief.build(sim), "READBACK")
		return
	fail_test("No seed produced a readback error")


func test_correcting_a_readback_fixes_the_line() -> void:
	var def: ShiftDef = SHIFT.duplicate()
	for seed in range(1, 60):
		def.rng_seed = seed
		var sim := ShiftSim.new(def)
		sim.radio_message.connect(func(m): messages.append(m))
		sim.run_for(11.0)
		var start := sim.fire.head_position() + Vector2(-60, -60)
		var entry := sim.send_request(["grass", _grid(start), "090 120", "none", "", "water"])
		if entry.readback_error_line == 0:
			continue
		assert_true(sim.correct_line(entry.readback_error_line))
		assert_true(entry.readback_caught)
		assert_eq((entry.understood as DropRequest).readback(), (entry.request as DropRequest).readback())
		_run_answering(sim, 90.0)
		assert_eq(Debrief.grades(entry).readback, "A")
		return
	fail_test("No seed produced a readback error")


func test_flagging_a_correct_line_costs_a_little() -> void:
	var def: ShiftDef = SHIFT.duplicate()
	for seed in range(1, 60):
		def.rng_seed = seed
		var sim := ShiftSim.new(def)
		sim.radio_message.connect(func(m): messages.append(m))
		sim.run_for(11.0)
		var start := sim.fire.head_position() + Vector2(-60, -60)
		var entry := sim.send_request(["grass", _grid(start), "090 120", "none", "", "water"])
		if entry.readback_error_line != 0:
			continue
		sim.correct_line(2)
		assert_eq(entry.false_flags, 1)
		assert_has(_keys(), "aircraft_line_matches")
		return
	fail_test("Every seed garbled the readback")


func test_debrief_has_grades_and_score() -> void:
	var sim := _sim()
	sim.run_for(20.0)
	var start := sim.fire.head_position() + Vector2(-60, -60)
	sim.send_request(["grass, running", _grid(start), "090 120", "none", "", "water"])
	_run_answering(sim, 90.0)
	sim.end_early()
	var text := Debrief.build(sim)
	assert_string_contains(text, "Shift score:")
	assert_string_contains(text, "Accuracy")
	var score := Debrief.shift_score(sim)
	assert_between(score, 0, 100)


func test_grid_outside_the_valley_is_refused() -> void:
	var sim := _sim()
	sim.run_for(11.0)
	var entry := sim.send_request(["grass", "1413 7299", "090 120", "none", "", "water"])
	assert_false(entry.accepted)
	assert_string_contains(entry.refusal, "outside the valley")
