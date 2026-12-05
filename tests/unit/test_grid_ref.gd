extends GutTest
## GridRef: world <-> grid, bearing and range.

const TOL := 0.001


func before_each() -> void:
	GridRef.set_origin(41000.0, 73000.0)


func after_all() -> void:
	GridRef.set_origin(41000.0, 73000.0)


# --- Eastings and northings ---

func test_world_origin_maps_to_false_origin() -> void:
	assert_eq(GridRef.world_to_en(Vector3.ZERO), Vector2(41000, 73000))


func test_east_is_positive_x_and_north_is_negative_z() -> void:
	assert_eq(GridRef.world_to_en(Vector3(250, 0, 0)), Vector2(41250, 73000))
	assert_eq(GridRef.world_to_en(Vector3(0, 0, -250)), Vector2(41000, 73250))


func test_en_round_trip() -> void:
	var world := Vector3(-612.5, 88.0, 431.25)
	var back := GridRef.en_to_world(GridRef.world_to_en(world), world.y)
	assert_almost_eq(back, world, Vector3.ONE * TOL)


# --- World to grid ---

func test_world_to_grid_defaults_to_eight_digits() -> void:
	assert_eq(GridRef.world_to_grid(Vector3.ZERO), "4100 7300")


func test_world_to_grid_precisions() -> void:
	var p := Vector3(123.0, 0.0, -456.0)  # E 41123, N 73456
	assert_eq(GridRef.world_to_grid(p, 4), "41 73")
	assert_eq(GridRef.world_to_grid(p, 6), "411 734")
	assert_eq(GridRef.world_to_grid(p, 8), "4112 7345")
	assert_eq(GridRef.world_to_grid(p, 10), "41123 73456")


func test_world_to_grid_truncates_never_rounds() -> void:
	# E 41199.9, N 73099.9 is still inside 100 m square 411 730.
	assert_eq(GridRef.world_to_grid(Vector3(199.9, 0, -99.9), 6), "411 730")


func test_world_to_grid_south_west_of_origin() -> void:
	# E 40995, N 72995: truncation goes toward the south-west, not zero.
	assert_eq(GridRef.world_to_grid(Vector3(-5, 0, 5), 8), "4099 7299")
	assert_eq(GridRef.world_to_grid(Vector3(-0.5, 0, 0.5), 8), "4099 7299")


func test_world_to_grid_pads_leading_zeros() -> void:
	GridRef.set_origin(500.0, 90.0)
	assert_eq(GridRef.world_to_grid(Vector3.ZERO, 8), "0050 0009")
	assert_eq(GridRef.world_to_grid(Vector3.ZERO, 6), "005 000")


func test_world_to_grid_wraps_at_100_km() -> void:
	GridRef.set_origin(199950.0, 73000.0)
	assert_eq(GridRef.world_to_grid(Vector3(100, 0, 0), 8), "0005 7300")


func test_height_does_not_change_the_grid() -> void:
	assert_eq(GridRef.world_to_grid(Vector3(10, 500, -10)), GridRef.world_to_grid(Vector3(10, 0, -10)))


# --- Grid to world ---

func test_grid_to_world_returns_square_centre() -> void:
	assert_almost_eq(GridRef.grid_to_world("4100 7300"), Vector3(5, 0, -5), Vector3.ONE * TOL)
	assert_almost_eq(GridRef.grid_to_world("410 730"), Vector3(50, 0, -50), Vector3.ONE * TOL)


func test_grid_to_world_south_west_corner() -> void:
	assert_almost_eq(GridRef.grid_to_world("4112 7345", false), Vector3(120, 0, -450), Vector3.ONE * TOL)


func test_grid_to_world_accepts_loose_formatting() -> void:
	var expected := GridRef.grid_to_world("4112 7345")
	assert_eq(GridRef.grid_to_world("41127345"), expected)
	assert_eq(GridRef.grid_to_world(" 4112-7345 "), expected)


func test_grid_to_world_rejects_bad_input() -> void:
	for bad in ["", "abc", "411 73", "12345", "4112 734x", "411273451234"]:
		assert_eq(GridRef.grid_to_world(bad), Vector3.INF, "'%s' should be invalid" % bad)


func test_grid_round_trip_lands_in_the_same_square() -> void:
	var points := [Vector3(0, 0, 0), Vector3(-987.6, 0, 543.2), Vector3(999.9, 0, -999.9), Vector3(-1000, 0, 1000)]
	for digits in [4, 6, 8, 10]:
		for p in points:
			var grid := GridRef.world_to_grid(p, digits)
			var back := GridRef.grid_to_world(grid)
			assert_eq(GridRef.world_to_grid(back, digits), grid, "%s at %d digits" % [p, digits])
			# The square centre is never further than half a diagonal away.
			var max_error := GridRef.precision_m(digits) * sqrt(2.0) / 2.0
			assert_lt(GridRef.range_m(p, back), max_error + TOL)


func test_grid_to_world_resolves_100_km_wrap_near_origin() -> void:
	GridRef.set_origin(199950.0, 73000.0)
	# "0005" easting is 200050 here, not 100050.
	assert_almost_eq(GridRef.grid_to_world("0005 7300", false), Vector3(100, 0, 0), Vector3.ONE * TOL)


func test_precision() -> void:
	assert_eq(GridRef.precision_m(4), 1000.0)
	assert_eq(GridRef.precision_m(6), 100.0)
	assert_eq(GridRef.precision_m(8), 10.0)
	assert_eq(GridRef.precision_m(10), 1.0)


func test_is_valid_grid() -> void:
	assert_true(GridRef.is_valid_grid("411 734"))
	assert_true(GridRef.is_valid_grid("41127345"))
	assert_false(GridRef.is_valid_grid("4112 734"))
	assert_false(GridRef.is_valid_grid("north of the bridge"))


func test_format_grid() -> void:
	assert_eq(GridRef.format_grid("41127345"), "4112 7345")
	assert_eq(GridRef.format_grid("411-734"), "411 734")
	assert_eq(GridRef.format_grid("nope"), "")


# --- Bearing ---

func test_cardinal_bearings() -> void:
	var o := Vector3.ZERO
	assert_almost_eq(GridRef.bearing_deg(o, Vector3(0, 0, -100)), 0.0, TOL, "north")
	assert_almost_eq(GridRef.bearing_deg(o, Vector3(100, 0, 0)), 90.0, TOL, "east")
	assert_almost_eq(GridRef.bearing_deg(o, Vector3(0, 0, 100)), 180.0, TOL, "south")
	assert_almost_eq(GridRef.bearing_deg(o, Vector3(-100, 0, 0)), 270.0, TOL, "west")


func test_intercardinal_bearings() -> void:
	var o := Vector3(40, 10, -70)
	assert_almost_eq(GridRef.bearing_deg(o, o + Vector3(100, 0, -100)), 45.0, TOL)
	assert_almost_eq(GridRef.bearing_deg(o, o + Vector3(100, 0, 100)), 135.0, TOL)
	assert_almost_eq(GridRef.bearing_deg(o, o + Vector3(-100, 0, 100)), 225.0, TOL)
	assert_almost_eq(GridRef.bearing_deg(o, o + Vector3(-100, 0, -100)), 315.0, TOL)


func test_bearing_ignores_height() -> void:
	assert_almost_eq(GridRef.bearing_deg(Vector3(0, 170, 0), Vector3(100, 0, 0)), 90.0, TOL)


func test_bearing_stays_in_range_just_west_of_north() -> void:
	var b := GridRef.bearing_deg(Vector3.ZERO, Vector3(-0.001, 0, -1000))
	assert_between(b, 359.0, 360.0)
	assert_lt(b, 360.0)


func test_bearing_to_self_is_zero() -> void:
	assert_eq(GridRef.bearing_deg(Vector3(5, 0, 5), Vector3(5, 9, 5)), 0.0)


func test_back_bearing() -> void:
	assert_almost_eq(GridRef.back_bearing_deg(45.0), 225.0, TOL)
	assert_almost_eq(GridRef.back_bearing_deg(270.0), 90.0, TOL)
	var a := Vector3(-300, 0, 120)
	var b := Vector3(410, 0, -80)
	assert_almost_eq(GridRef.bearing_deg(b, a), GridRef.back_bearing_deg(GridRef.bearing_deg(a, b)), TOL)


func test_mils() -> void:
	assert_almost_eq(GridRef.deg_to_mils(360.0), 6400.0, TOL)
	assert_almost_eq(GridRef.deg_to_mils(90.0), 1600.0, TOL)
	assert_almost_eq(GridRef.mils_to_deg(3200.0), 180.0, TOL)
	assert_almost_eq(GridRef.bearing_mils(Vector3.ZERO, Vector3(100, 0, 0)), 1600.0, TOL)


func test_wrap_deg() -> void:
	assert_almost_eq(GridRef.wrap_deg(-90.0), 270.0, TOL)
	assert_almost_eq(GridRef.wrap_deg(725.0), 5.0, TOL)
	assert_eq(GridRef.wrap_deg(360.0), 0.0)


func test_format_bearing() -> void:
	assert_eq(GridRef.format_bearing(45.2), "045")
	assert_eq(GridRef.format_bearing(359.7), "000")
	assert_eq(GridRef.format_bearing(-90.0), "270")


# --- Range and elevation ---

func test_range_is_horizontal() -> void:
	assert_almost_eq(GridRef.range_m(Vector3(0, 0, 0), Vector3(300, 999, -400)), 500.0, TOL)


func test_slant_range_includes_height() -> void:
	assert_almost_eq(GridRef.slant_range_m(Vector3(0, 120, 0), Vector3(300, 0, -400)), 514.198, 0.01)


func test_elevation() -> void:
	assert_almost_eq(GridRef.elevation_deg(Vector3(0, 100, 0), Vector3(100, 0, 0)), -45.0, TOL)
	assert_almost_eq(GridRef.elevation_deg(Vector3.ZERO, Vector3(0, 100, -100)), 45.0, TOL)


# --- Polar plot ---

func test_offset_cardinals() -> void:
	var o := Vector3(10, 5, 20)
	assert_almost_eq(GridRef.offset(o, 0.0, 100.0), Vector3(10, 5, -80), Vector3.ONE * TOL)
	assert_almost_eq(GridRef.offset(o, 90.0, 100.0), Vector3(110, 5, 20), Vector3.ONE * TOL)


func test_offset_inverts_bearing_and_range() -> void:
	var from := Vector3(-620, 150, 0)
	var to := Vector3(233, 0, -417)
	var plotted := GridRef.offset(from, GridRef.bearing_deg(from, to), GridRef.range_m(from, to))
	assert_almost_eq(plotted.x, to.x, 0.01)
	assert_almost_eq(plotted.z, to.z, 0.01)


func test_bearing_to_direction() -> void:
	assert_almost_eq(GridRef.bearing_to_direction(0.0), Vector3(0, 0, -1), Vector3.ONE * TOL)
	assert_almost_eq(GridRef.bearing_to_direction(90.0), Vector3(1, 0, 0), Vector3.ONE * TOL)


func test_lase_to_grid_workflow() -> void:
	# What the laser will do in Milestone 1: bearing and range from a known
	# position give the target's grid.
	var own := GridRef.grid_to_world("4038 7300", false)
	var target := GridRef.offset(own, 90.0, 1000.0)
	assert_eq(GridRef.world_to_grid(target, 8), "4138 7300")
