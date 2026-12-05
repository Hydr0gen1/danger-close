class_name FireGrid
extends RefCounted
## The fire: a grid of 20 m cells over the map, each with a fuel, a
## dryness, a wetness and a state. Plain data with no nodes, stepped on the
## sim tick and unit tested with a fixed seed. See docs/fire.md.
##
## Cells are stored row by row from north (-Z) to south (+Z), west (-X) to
## east (+X), the same layout as Heightfield. Cell (0, 0) is the north-west
## corner of the map.

enum State { UNBURNED, BURNING, BURNED }

const CELL_M := 20.0
const NEIGHBOURS := [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]

var fuel: FuelDef
var size_m: float
var cells: int  # Cells per side.
var wind_from_deg := 0.0
var wind_speed_ms := 0.0

var state: PackedByteArray
## 0 means the cell has no fuel (river, rock) and never burns.
var dryness: PackedFloat32Array
var wetness: PackedFloat32Array
## Heat gathered from burning neighbours. A cell ignites at 1.
var progress: PackedFloat32Array
## Seconds of burning left for a burning cell.
var burn_left: PackedFloat32Array
var heights: PackedFloat32Array
## Seconds of fire time simulated so far.
var time_s := 0.0

## Indices of burning cells, so a step only visits the fire's edge.
var _burning: Array[int] = []
## Spread multiplier per neighbour, refreshed when the wind changes.
var _wind_factor: PackedFloat32Array


func _init(p_fuel: FuelDef, p_size_m: float = 2000.0) -> void:
	fuel = p_fuel
	size_m = p_size_m
	cells = int(round(size_m / CELL_M))
	var n := cells * cells
	state = PackedByteArray()
	state.resize(n)
	dryness = PackedFloat32Array()
	dryness.resize(n)
	dryness.fill(fuel.dryness)
	wetness = PackedFloat32Array()
	wetness.resize(n)
	progress = PackedFloat32Array()
	progress.resize(n)
	burn_left = PackedFloat32Array()
	burn_left.resize(n)
	heights = PackedFloat32Array()
	heights.resize(n)
	set_wind(0.0, 0.0)


## Builds a grid for a map: heights from the heightfield, ragged dryness
## from the seed, and no fuel in the river.
static func for_map(def: MapDef, hf: Heightfield, p_fuel: FuelDef, rng_seed: int) -> FireGrid:
	var grid := FireGrid.new(p_fuel, def.size_m)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	for iz in grid.cells:
		for ix in grid.cells:
			var i := iz * grid.cells + ix
			var c := grid.cell_centre(Vector2i(ix, iz))
			grid.heights[i] = hf.height_at(c.x, c.y)
			var jitter := rng.randf_range(-p_fuel.dryness_jitter, p_fuel.dryness_jitter)
			grid.dryness[i] = clampf(p_fuel.dryness + jitter, 0.05, 1.0)
			if absf(c.x - Heightfield.river_x_at(def, c.y)) < 16.0:
				grid.dryness[i] = 0.0
	return grid


func set_wind(from_deg: float, speed_ms: float) -> void:
	wind_from_deg = from_deg
	wind_speed_ms = speed_ms
	# The wind blows toward the bearing opposite where it comes from.
	var to_dir := GridRef.bearing_to_direction(GridRef.back_bearing_deg(from_deg))
	var downwind := Vector2(to_dir.x, to_dir.z)
	_wind_factor = PackedFloat32Array()
	for nb in NEIGHBOURS:
		var dir := Vector2(nb).normalized()
		_wind_factor.append(exp(fuel.wind_coeff * speed_ms * dir.dot(downwind)))


# --- Cells and world positions ----------------------------------------------

func index(cell: Vector2i) -> int:
	return cell.y * cells + cell.x


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < cells and cell.y < cells


## The cell under a world position given as (x, z).
func world_to_cell(p: Vector2) -> Vector2i:
	var half := size_m * 0.5
	return Vector2i(int(floor((p.x + half) / CELL_M)), int(floor((p.y + half) / CELL_M)))


## World (x, z) of a cell's centre.
func cell_centre(cell: Vector2i) -> Vector2:
	var half := size_m * 0.5
	return Vector2(-half + (cell.x + 0.5) * CELL_M, -half + (cell.y + 0.5) * CELL_M)


func cell_of_index(i: int) -> Vector2i:
	return Vector2i(i % cells, i / cells)


func get_state(cell: Vector2i) -> int:
	return state[index(cell)] if in_bounds(cell) else State.UNBURNED


func is_burnable(i: int) -> bool:
	return dryness[i] > 0.0 and state[i] == State.UNBURNED


# --- Changing the fire -------------------------------------------------------

## Sets a cell burning. Returns false if it cannot burn.
func ignite(cell: Vector2i) -> bool:
	if not in_bounds(cell):
		return false
	var i := index(cell)
	if not is_burnable(i):
		return false
	state[i] = State.BURNING
	burn_left[i] = fuel.burn_time_s
	_burning.append(i)
	return true


## Ignites the cell under a world position (x, z).
func ignite_at(p: Vector2) -> bool:
	return ignite(world_to_cell(p))


## Wets a cell. Wetness stacks up to twice the amount given.
func wet(cell: Vector2i, amount: float) -> void:
	if not in_bounds(cell):
		return
	var i := index(cell)
	wetness[i] = minf(wetness[i] + amount, amount * 2.0)


## Advances the fire by [param dt] seconds.
func step(dt: float) -> void:
	time_s += dt
	# Water dries everywhere it lies.
	var dry := fuel.water_dry_rate * dt
	for i in wetness.size():
		if wetness[i] > 0.0:
			wetness[i] = maxf(0.0, wetness[i] - dry)

	var ignitions: Array[int] = []
	var still_burning: Array[int] = []
	for i in _burning:
		var src := cell_of_index(i)
		var src_factor := fuel.wet_source_factor if wetness[i] > 0.0 else 1.0
		for k in NEIGHBOURS.size():
			var dst: Vector2i = src + NEIGHBOURS[k]
			if not in_bounds(dst):
				continue
			var j := index(dst)
			if not is_burnable(j):
				continue
			var dist := CELL_M * (1.41421356 if (dst.x != src.x and dst.y != src.y) else 1.0)
			var rise := (heights[j] - heights[i]) / dist
			var rate := fuel.base_spread_ms * dryness[j] * _wind_factor[k] \
				* exp(fuel.slope_coeff * clampf(rise, -1.0, 1.0)) \
				* src_factor * clampf(1.0 - wetness[j], 0.0, 1.0)
			if rate <= 0.0:
				continue
			var before := progress[j]
			progress[j] += rate * dt / dist
			if before < 1.0 and progress[j] >= 1.0:
				ignitions.append(j)
		burn_left[i] -= dt
		if burn_left[i] <= 0.0:
			state[i] = State.BURNED
		else:
			still_burning.append(i)
	_burning = still_burning
	for j in ignitions:
		if state[j] == State.UNBURNED:
			state[j] = State.BURNING
			burn_left[j] = fuel.burn_time_s
			_burning.append(j)


## Runs the fire forward [param seconds] in steps of [param dt].
func advance(seconds: float, dt: float = 0.5) -> void:
	var t := 0.0
	while t < seconds - 0.0001:
		var s := minf(dt, seconds - t)
		step(s)
		t += s


# --- Reading the fire --------------------------------------------------------

func burning_count() -> int:
	return _burning.size()


func burning_cells() -> Array[int]:
	return _burning.duplicate()


func count_state(s: int) -> int:
	var n := 0
	for v in state:
		if v == s:
			n += 1
	return n


## Burned and burning area in hectares.
func area_ha() -> float:
	var n := 0
	for v in state:
		if v != State.UNBURNED:
			n += 1
	return n * CELL_M * CELL_M / 10000.0


## World (x, z) of the burning cell furthest downwind: the head of the fire.
## Returns Vector2.INF when nothing is burning.
func head_position() -> Vector2:
	if _burning.is_empty():
		return Vector2.INF
	var to_dir := GridRef.bearing_to_direction(GridRef.back_bearing_deg(wind_from_deg))
	var downwind := Vector2(to_dir.x, to_dir.z)
	var best := Vector2.INF
	var best_d := -INF
	for i in _burning:
		var c := cell_centre(cell_of_index(i))
		var d := c.dot(downwind)
		if d > best_d:
			best_d = d
			best = c
	return best


## Centre of all burning cells. Returns Vector2.INF when nothing is burning.
func burning_centroid() -> Vector2:
	if _burning.is_empty():
		return Vector2.INF
	var sum := Vector2.ZERO
	for i in _burning:
		sum += cell_centre(cell_of_index(i))
	return sum / _burning.size()


## Distance in metres from a world point (x, z) to the nearest burning
## cell centre, or INF when nothing is burning.
func distance_to_fire(p: Vector2) -> float:
	var best := INF
	for i in _burning:
		best = minf(best, p.distance_to(cell_centre(cell_of_index(i))))
	return best


## World (x, z) of the burning cell centre nearest to [param p], or
## Vector2.INF when nothing is burning.
func nearest_burning(p: Vector2) -> Vector2:
	var best := Vector2.INF
	var best_d := INF
	for i in _burning:
		var c := cell_centre(cell_of_index(i))
		var d := p.distance_squared_to(c)
		if d < best_d:
			best_d = d
			best = c
	return best


## True if any burning cell centre lies within [param radius] of [param p].
func fire_within(p: Vector2, radius: float) -> bool:
	return distance_to_fire(p) <= radius
