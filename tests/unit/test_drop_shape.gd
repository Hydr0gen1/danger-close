extends GutTest
## DropShape: the strip a drop paints.


func test_end_point_follows_bearing() -> void:
	var s := DropShape.new(Vector2.ZERO, 90.0, 120.0, 40.0)
	assert_almost_eq(s.end_point().x, 120.0, 0.001)
	assert_almost_eq(s.end_point().y, 0.0, 0.001)
	var n := DropShape.new(Vector2.ZERO, 0.0, 100.0, 40.0)
	assert_almost_eq(n.end_point().y, -100.0, 0.001, "North is -Z")


func test_contains_and_distance() -> void:
	var s := DropShape.new(Vector2.ZERO, 90.0, 120.0, 40.0)
	assert_true(s.contains(Vector2(60, 0)))
	assert_true(s.contains(Vector2(119, 19)))
	assert_false(s.contains(Vector2(60, 25)))
	assert_almost_eq(s.distance_to(Vector2(60, 50)), 30.0, 0.001)
	assert_almost_eq(s.distance_to(Vector2(-30, 0)), 30.0, 0.001)
	assert_almost_eq(s.distance_to(Vector2(150, 60)), 50.0, 0.001, "Corner distance")
	assert_almost_eq(s.distance_to_line(Vector2(60, 50)), 50.0, 0.001)


func test_cells_in_grid() -> void:
	var fuel := FuelDef.new()
	var g := FireGrid.new(fuel, 400.0)
	# 120 by 40 m aligned with the 20 m cells: 6 by 2 cells.
	var s := DropShape.new(Vector2(-60, 0), 90.0, 120.0, 40.0)
	assert_eq(s.cells_in(g).size(), 12)
	var diagonal := DropShape.new(Vector2(-40, 40), 45.0, 120.0, 40.0)
	assert_between(diagonal.cells_in(g).size(), 9, 15)


func test_shifted() -> void:
	var s := DropShape.new(Vector2(10, 10), 45.0, 100.0, 30.0).shifted(Vector2(5, -5))
	assert_eq(s.start, Vector2(15, 5))
	assert_eq(s.bearing_deg, 45.0)
