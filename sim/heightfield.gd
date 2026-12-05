class_name Heightfield
extends RefCounted
## A square grid of terrain heights centred on the world origin. The sim
## owns this: units, line of sight and the 3D terrain all read from it.
##
## Samples are stored row by row from north (-Z) to south (+Z), and west
## (-X) to east (+X) within a row, which is also the layout
## HeightMapShape3D expects.

var size_m: float
var cell_m: float
var samples: int  # Samples per side.
var heights: PackedFloat32Array


func _init(p_size_m: float = 2000.0, p_cell_m: float = 10.0) -> void:
	size_m = p_size_m
	cell_m = p_cell_m
	samples = int(round(size_m / cell_m)) + 1
	heights = PackedFloat32Array()
	heights.resize(samples * samples)


## Generates the grey-box valley for a map: a river running north to south,
## a flat floor, a high ridge to the west and lower hills to the east.
## The same MapDef always produces the same terrain.
static func generate_valley(def: MapDef) -> Heightfield:
	var hf := Heightfield.new(def.size_m, def.cell_m)
	var noise := FastNoiseLite.new()
	noise.seed = def.terrain_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.frequency = 1.0 / 700.0

	var half := def.size_m * 0.5
	for iz in hf.samples:
		var z := -half + iz * def.cell_m
		var river_x := river_x_at(def, z)
		for ix in hf.samples:
			var x := -half + ix * def.cell_m
			var d := x - river_x
			var west := d < 0.0
			var ridge_h := def.west_ridge_height_m if west else def.east_ridge_height_m
			# 0 on the valley floor, 1 at the map edge.
			var t := smoothstep(def.floor_half_width_m, half * 0.95, absf(d))
			var n := noise.get_noise_2d(x, z)  # -1..1
			var h := ridge_h * t
			h += n * lerpf(2.0, 28.0, t)  # Rolling floor, rougher slopes.
			# Cut a shallow river bed.
			h -= 4.0 * (1.0 - smoothstep(0.0, 30.0, absf(d)))
			hf.heights[iz * hf.samples + ix] = h
	return hf


## X position of the river centre line at world z.
static func river_x_at(def: MapDef, z: float) -> float:
	return def.river_meander_m * sin(z / 330.0) + 0.35 * def.river_meander_m * sin(z / 140.0 + 1.3)


func half_size() -> float:
	return size_m * 0.5


func contains(x: float, z: float) -> bool:
	var h := half_size()
	return x >= -h and x <= h and z >= -h and z <= h


## Height stored at sample (ix, iz), clamped to the map edge.
func sample(ix: int, iz: int) -> float:
	ix = clampi(ix, 0, samples - 1)
	iz = clampi(iz, 0, samples - 1)
	return heights[iz * samples + ix]


## Terrain height at a world position, bilinearly interpolated. Positions
## off the map return the height of the nearest edge.
func height_at(x: float, z: float) -> float:
	var fx := clampf((x + half_size()) / cell_m, 0.0, samples - 1.0)
	var fz := clampf((z + half_size()) / cell_m, 0.0, samples - 1.0)
	var ix := mini(int(fx), samples - 2)
	var iz := mini(int(fz), samples - 2)
	var tx := fx - ix
	var tz := fz - iz
	var north := lerpf(sample(ix, iz), sample(ix + 1, iz), tx)
	var south := lerpf(sample(ix, iz + 1), sample(ix + 1, iz + 1), tx)
	return lerpf(north, south, tz)


## The world position on the ground under (x, z).
func ground_point(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


func min_height() -> float:
	var m := INF
	for h in heights:
		m = minf(m, h)
	return m


func max_height() -> float:
	var m := -INF
	for h in heights:
		m = maxf(m, h)
	return m
