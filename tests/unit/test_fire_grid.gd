extends GutTest
## FireGrid: cells and positions, spread by wind and slope, water, burn out.


func _fuel() -> FuelDef:
	var f := FuelDef.new()
	f.base_spread_ms = 0.2
	f.wind_coeff = 0.12
	f.slope_coeff = 3.0
	f.dryness = 1.0
	f.dryness_jitter = 0.0
	f.burn_time_s = 600.0
	f.water_dry_rate = 1.0 / 240.0
	return f


## A flat 400 m grid (20 by 20 cells) with no wind.
func _flat(fuel: FuelDef = null) -> FireGrid:
	return FireGrid.new(fuel if fuel != null else _fuel(), 400.0)


## Furthest burning or burned cell from the centre cell along a step.
func _reach(g: FireGrid, origin: Vector2i, dir: Vector2i) -> int:
	var n := 0
	var c := origin + dir
	while g.in_bounds(c) and g.get_state(c) != FireGrid.State.UNBURNED:
		n += 1
		c += dir
	return n


func test_grid_size_and_cells() -> void:
	var g := _flat()
	assert_eq(g.cells, 20)
	assert_eq(g.world_to_cell(Vector2(-200, -200)), Vector2i(0, 0), "North-west corner is cell 0, 0")
	assert_eq(g.world_to_cell(Vector2(199, 199)), Vector2i(19, 19))
	assert_eq(g.cell_centre(Vector2i(0, 0)), Vector2(-190, -190))
	assert_eq(g.world_to_cell(g.cell_centre(Vector2i(7, 12))), Vector2i(7, 12))


func test_full_map_uses_20_m_cells() -> void:
	var g := FireGrid.new(_fuel(), 2000.0)
	assert_eq(g.cells, 100)
	assert_eq(g.state.size(), 10000)


func test_ignite_and_burn_out() -> void:
	var fuel := _fuel()
	fuel.burn_time_s = 10.0
	fuel.base_spread_ms = 0.0
	var g := _flat(fuel)
	assert_true(g.ignite(Vector2i(10, 10)))
	assert_false(g.ignite(Vector2i(10, 10)), "A burning cell cannot be ignited again")
	assert_eq(g.burning_count(), 1)
	g.advance(11.0)
	assert_eq(g.get_state(Vector2i(10, 10)), FireGrid.State.BURNED)
	assert_eq(g.burning_count(), 0)


func test_no_fuel_never_burns() -> void:
	var g := _flat()
	g.dryness[g.index(Vector2i(3, 3))] = 0.0
	assert_false(g.ignite(Vector2i(3, 3)))


func test_spread_is_symmetric_without_wind_or_slope() -> void:
	var g := _flat()
	var o := Vector2i(10, 10)
	g.ignite(o)
	g.advance(200.0)
	var east := _reach(g, o, Vector2i(1, 0))
	assert_gt(east, 0, "Fire spreads")
	assert_eq(_reach(g, o, Vector2i(-1, 0)), east)
	assert_eq(_reach(g, o, Vector2i(0, 1)), east)
	assert_eq(_reach(g, o, Vector2i(0, -1)), east)


func test_wind_pushes_fire_downwind() -> void:
	var g := _flat()
	g.set_wind(180.0, 8.0)  # From the south, so it runs north (-Z, up the rows).
	var o := Vector2i(10, 12)
	g.ignite(o)
	g.advance(150.0)
	var north := _reach(g, o, Vector2i(0, -1))
	var south := _reach(g, o, Vector2i(0, 1))
	assert_gt(north, south + 1, "Runs further downwind (north %d, south %d)" % [north, south])
	var head := g.head_position()
	assert_lt(head.y, g.cell_centre(o).y, "The head is the downwind (north) edge")


func test_fire_runs_faster_uphill() -> void:
	var g := _flat()
	# Ground rises to the east: 0.2 m per metre.
	for iz in g.cells:
		for ix in g.cells:
			g.heights[g.index(Vector2i(ix, iz))] = g.cell_centre(Vector2i(ix, iz)).x * 0.2
	var o := Vector2i(10, 10)
	g.ignite(o)
	g.advance(150.0)
	assert_gt(_reach(g, o, Vector2i(1, 0)), _reach(g, o, Vector2i(-1, 0)) + 1)


func test_water_stops_fire_entering_cells() -> void:
	var g := _flat()
	# A wet wall across the grid, three cells north of the fire.
	for ix in g.cells:
		g.wet(Vector2i(ix, 7), 2.0)
	g.set_wind(180.0, 8.0)
	g.ignite(Vector2i(10, 10))
	g.advance(150.0)
	for ix in g.cells:
		assert_eq(g.get_state(Vector2i(ix, 7)), FireGrid.State.UNBURNED, "Wet cell %d held" % ix)
		assert_eq(g.get_state(Vector2i(ix, 6)), FireGrid.State.UNBURNED)


func test_water_dries_out() -> void:
	var g := _flat()
	g.wet(Vector2i(1, 1), 1.0)
	g.advance(120.0)
	assert_almost_eq(g.wetness[g.index(Vector2i(1, 1))], 0.5, 0.01)
	g.advance(200.0)
	assert_eq(g.wetness[g.index(Vector2i(1, 1))], 0.0)


func test_wetness_stacks_to_a_limit() -> void:
	var g := _flat()
	for k in 5:
		g.wet(Vector2i(2, 2), 1.0)
	assert_eq(g.wetness[g.index(Vector2i(2, 2))], 2.0)


func test_same_seed_same_fire() -> void:
	var map: MapDef = load("res://data/maps/valley_greybox.tres")
	var hf := Heightfield.generate_valley(map)
	var fuel: FuelDef = load("res://data/fuels/dry_grass.tres")
	var runs: Array[PackedByteArray] = []
	for k in 2:
		var g := FireGrid.for_map(map, hf, fuel, 5)
		g.set_wind(160.0, 8.0)
		g.ignite_at(Vector2(200, 100))
		g.advance(120.0)
		runs.append(g.state)
	assert_eq(runs[0], runs[1])


func test_river_has_no_fuel() -> void:
	var map: MapDef = load("res://data/maps/valley_greybox.tres")
	var hf := Heightfield.generate_valley(map)
	var g := FireGrid.for_map(map, hf, load("res://data/fuels/dry_grass.tres"), 1)
	var z := 0.0
	var river := Vector2(Heightfield.river_x_at(map, z), z)
	assert_false(g.ignite_at(river))


func test_distance_to_fire_and_area() -> void:
	var fuel := _fuel()
	fuel.base_spread_ms = 0.0
	var g := _flat(fuel)
	g.ignite(Vector2i(10, 10))
	assert_almost_eq(g.distance_to_fire(g.cell_centre(Vector2i(13, 10))), 60.0, 0.01)
	assert_true(g.fire_within(g.cell_centre(Vector2i(10, 12)), 40.0))
	assert_almost_eq(g.area_ha(), 0.04, 0.0001)
	assert_eq(_flat().distance_to_fire(Vector2.ZERO), INF)
