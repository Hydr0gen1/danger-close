extends GutTest
## Heightfield sampling, the generated grey-box valley and line of sight.

const MAP: MapDef = preload("res://data/maps/valley_greybox.tres")


func _flat(height: float) -> Heightfield:
	var hf := Heightfield.new(100.0, 10.0)
	hf.heights.fill(height)
	return hf


func test_sample_count() -> void:
	var hf := Heightfield.new(2000.0, 10.0)
	assert_eq(hf.samples, 201)
	assert_eq(hf.heights.size(), 201 * 201)


func test_height_at_interpolates_between_samples() -> void:
	var hf := Heightfield.new(100.0, 10.0)
	# Height equals the sample's x index, so the surface is a ramp to the east.
	for iz in hf.samples:
		for ix in hf.samples:
			hf.heights[iz * hf.samples + ix] = float(ix)
	assert_almost_eq(hf.height_at(-50.0, 0.0), 0.0, 0.001)
	assert_almost_eq(hf.height_at(0.0, 0.0), 5.0, 0.001)
	assert_almost_eq(hf.height_at(5.0, 13.0), 5.5, 0.001)
	assert_almost_eq(hf.height_at(50.0, -50.0), 10.0, 0.001)


func test_rows_run_north_to_south() -> void:
	var hf := Heightfield.new(100.0, 10.0)
	hf.heights[0] = 7.0  # First sample is the north-west corner.
	assert_almost_eq(hf.height_at(-50.0, -50.0), 7.0, 0.001)
	assert_almost_eq(hf.height_at(-50.0, 50.0), 0.0, 0.001)


func test_height_at_clamps_off_the_map() -> void:
	var hf := _flat(12.0)
	assert_almost_eq(hf.height_at(9999.0, -9999.0), 12.0, 0.001)
	assert_false(hf.contains(9999.0, 0.0))
	assert_true(hf.contains(50.0, -50.0))


func test_valley_is_about_two_kilometres_square() -> void:
	var hf := Heightfield.generate_valley(MAP)
	assert_eq(hf.size_m, 2000.0)
	assert_eq(hf.samples, 201)


func test_valley_generation_is_deterministic() -> void:
	var a := Heightfield.generate_valley(MAP)
	var b := Heightfield.generate_valley(MAP)
	assert_eq(a.heights, b.heights)


func test_valley_has_a_low_floor_and_a_high_west_ridge() -> void:
	var hf := Heightfield.generate_valley(MAP)
	for z in [-800.0, -300.0, 0.0, 300.0, 800.0]:
		var floor_h := hf.height_at(Heightfield.river_x_at(MAP, z) + 80.0, z)
		var west_h := hf.height_at(-950.0, z)
		var east_h := hf.height_at(950.0, z)
		assert_lt(floor_h, 15.0, "floor at z=%d" % z)
		assert_gt(west_h, 100.0, "west ridge at z=%d" % z)
		assert_gt(east_h, 50.0, "east hills at z=%d" % z)
		assert_gt(west_h, east_h, "west ridge overlooks the east at z=%d" % z)


func test_observer_stands_well_above_the_floor() -> void:
	var hf := Heightfield.generate_valley(MAP)
	var spawn := hf.ground_point(MAP.observer_spawn.x, MAP.observer_spawn.y)
	assert_true(hf.contains(spawn.x, spawn.z))
	assert_gt(spawn.y, 60.0)


func test_observer_can_see_the_valley_floor() -> void:
	var hf := Heightfield.generate_valley(MAP)
	var eye := hf.ground_point(MAP.observer_spawn.x, MAP.observer_spawn.y) + Vector3.UP * 1.7
	var seen := 0
	var total := 0
	for z in range(-800, 801, 100):
		for dx in [-100.0, 0.0, 100.0, 200.0]:
			var x: float = Heightfield.river_x_at(MAP, z) + dx
			total += 1
			if LOS.has_line_of_sight(hf, eye, hf.ground_point(x, z) + Vector3.UP * 2.0):
				seen += 1
	assert_gt(float(seen) / total, 0.8, "observer sees %d of %d floor points" % [seen, total])


func test_los_clear_over_flat_ground() -> void:
	var hf := _flat(0.0)
	assert_true(LOS.has_line_of_sight(hf, Vector3(-40, 2, 0), Vector3(40, 2, 0)))


func test_los_blocked_by_a_hill() -> void:
	var hf := _flat(0.0)
	for iz in hf.samples:
		hf.heights[iz * hf.samples + 5] = 30.0  # A wall along x = 0.
	assert_false(LOS.has_line_of_sight(hf, Vector3(-40, 2, 0), Vector3(40, 2, 0)))
	assert_true(LOS.has_line_of_sight(hf, Vector3(-40, 60, 0), Vector3(40, 60, 0)))
