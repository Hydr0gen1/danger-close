class_name DropShape
extends RefCounted
## The shape a drop paints on the fire grid: a strip that starts at a
## point and runs along a bearing for a length, with a width centred on
## the line. Positions are world (x, z).

var start: Vector2
var bearing_deg: float
var length_m: float
var width_m: float


func _init(p_start: Vector2 = Vector2.ZERO, p_bearing: float = 0.0, p_length: float = 100.0, p_width: float = 40.0) -> void:
	start = p_start
	bearing_deg = p_bearing
	length_m = p_length
	width_m = p_width


## Unit vector along the line, in world (x, z).
func direction() -> Vector2:
	var d := GridRef.bearing_to_direction(bearing_deg)
	return Vector2(d.x, d.z)


func end_point() -> Vector2:
	return start + direction() * length_m


func centre() -> Vector2:
	return start + direction() * length_m * 0.5


## A copy moved by [param offset] metres.
func shifted(offset: Vector2) -> DropShape:
	return DropShape.new(start + offset, bearing_deg, length_m, width_m)


## Distance from a point to the strip: 0 inside, otherwise to its edge.
func distance_to(p: Vector2) -> float:
	var d := direction()
	var rel := p - start
	var along := rel.dot(d)
	var across := absf(rel.dot(Vector2(-d.y, d.x)))
	var da := maxf(0.0, maxf(-along, along - length_m))
	var dc := maxf(0.0, across - width_m * 0.5)
	return Vector2(da, dc).length()


func contains(p: Vector2) -> bool:
	return distance_to(p) <= 0.0


## Distance from a point to the centre line of the drop (a segment).
func distance_to_line(p: Vector2) -> float:
	var d := direction()
	var along := clampf((p - start).dot(d), 0.0, length_m)
	return p.distance_to(start + d * along)


## Indices of fire grid cells whose centres lie inside the strip.
func cells_in(grid: FireGrid) -> Array[int]:
	var out: Array[int] = []
	var reach := length_m + width_m
	var lo := grid.world_to_cell(start - Vector2(reach, reach))
	var hi := grid.world_to_cell(start + Vector2(reach, reach))
	for iz in range(maxi(lo.y, 0), mini(hi.y, grid.cells - 1) + 1):
		for ix in range(maxi(lo.x, 0), mini(hi.x, grid.cells - 1) + 1):
			var cell := Vector2i(ix, iz)
			if contains(grid.cell_centre(cell)):
				out.append(grid.index(cell))
	return out
