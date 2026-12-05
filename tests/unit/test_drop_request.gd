extends GutTest
## DropRequest: reading the six lines the way a pilot would.


func before_each() -> void:
	GridRef.set_origin(41000.0, 73000.0)


func _req(lines: Array) -> DropRequest:
	return DropRequest.from_lines(lines)


func _good() -> Array:
	return ["grass, running", "4117 7299", "070 120", "N 150", "", "water"]


func test_good_request_parses() -> void:
	var r := _req(_good())
	assert_true(r.is_valid(), str(r.errors))
	assert_eq(r.behaviour, "running")
	assert_eq(r.grid, "4117 7299")
	assert_eq(r.grid_digits, 8)
	# Centre of the 10 m square 41170 72990: x = 175, z = 5.
	assert_almost_eq(r.start.x, 175.0, 0.001)
	assert_almost_eq(r.start.y, 5.0, 0.001)
	assert_eq(r.line_bearing_deg, 70.0)
	assert_eq(r.line_length_m, 120.0)
	assert_true(r.crew_stated)
	assert_eq(r.crew_direction, "N")
	assert_eq(r.crew_distance_m, 150.0)
	assert_eq(r.way_in_deg, 70.0, "Blank way in runs along the line")
	assert_eq(r.way_out_deg, 70.0)
	assert_false(r.close_work_declared)


func test_bad_grid_is_line_2_error() -> void:
	var lines := _good()
	lines[1] = "41x 73"
	assert_true(_req(lines).errors.has(2))
	lines[1] = "41 73"  # 4 figures is a 1 km square: too coarse to fly.
	assert_true(_req(lines).errors.has(2))
	lines[1] = "411 729"
	var r := _req(lines)
	assert_false(r.errors.has(2))
	assert_eq(r.grid_digits, 6)


func test_line_3_formats() -> void:
	for text in ["045 120", "045/120m", "045 for 120", "brg 45 len 120"]:
		var lines := _good()
		lines[2] = text
		var r := _req(lines)
		assert_false(r.errors.has(3), text)
		assert_eq(r.line_bearing_deg, 45.0, text)
		assert_eq(r.line_length_m, 120.0, text)
	var bad := _good()
	bad[2] = "045"
	assert_true(_req(bad).errors.has(3))
	bad[2] = "400 120"
	assert_true(_req(bad).errors.has(3), "Bearing over 360")


func test_line_4_formats() -> void:
	var cases := {
		"E 300": ["E", 300.0],
		"east 300": ["E", 300.0],
		"300 e": ["E", 300.0],
		"300m NW": ["NW", 300.0],
		"north-west 120": ["NW", 120.0],
		"sw, 80m": ["SW", 80.0],
	}
	for text in cases:
		var lines := _good()
		lines[3] = text
		var r := _req(lines)
		assert_false(r.errors.has(4), text)
		assert_true(r.crew_stated, text)
		assert_eq(r.crew_direction, cases[text][0], text)
		assert_eq(r.crew_distance_m, cases[text][1], text)


func test_line_4_none_and_errors() -> void:
	var lines := _good()
	lines[3] = "none"
	var r := _req(lines)
	assert_true(r.is_valid())
	assert_false(r.crew_stated)
	lines[3] = ""
	assert_true(_req(lines).errors.has(4), "People line must not be blank")
	lines[3] = "over there"
	assert_true(_req(lines).errors.has(4))


func test_line_5_way_in_and_out() -> void:
	var lines := _good()
	lines[4] = "in 060 out 340"
	var r := _req(lines)
	assert_eq(r.way_in_deg, 60.0)
	assert_eq(r.way_out_deg, 340.0)
	lines[4] = "080"
	r = _req(lines)
	assert_eq(r.way_in_deg, 80.0)
	assert_eq(r.way_out_deg, 80.0, "One heading means carry straight on")


func test_close_work_declaration() -> void:
	var lines := _good()
	lines[5] = "water, CLOSE WORK"
	assert_true(_req(lines).close_work_declared)


func test_blank_line_1_is_an_error() -> void:
	var lines := _good()
	lines[0] = ""
	assert_true(_req(lines).errors.has(1))


func test_compass_point() -> void:
	assert_eq(DropRequest.compass_point(0.0), "N")
	assert_eq(DropRequest.compass_point(100.0), "E")
	assert_eq(DropRequest.compass_point(200.0), "S")
	assert_eq(DropRequest.compass_point(337.6), "N")
	assert_eq(DropRequest.compass_point(-45.0), "NW")


func test_readback() -> void:
	assert_eq(_req(_good()).readback(), "line from 4117 7299, heading 070 for 120, people N 150")
	var lines := _good()
	lines[3] = "none"
	assert_eq(_req(lines).readback(), "line from 4117 7299, heading 070 for 120, no people")
