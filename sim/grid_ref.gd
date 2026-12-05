class_name GridRef
extends RefCounted
## The one grid system. Converts between world metres, grid references,
## bearings and mils. Every system that needs a location goes through here.
##
## World axes (Godot): +X is east, -Z is north, +Y is up.
## Grid: eastings and northings in metres, offset from the world origin by a
## per-map false origin so references read like real ones ("410 730").
## A reference names the square whose south-west corner it truncates to, as
## on a real map: 6 digits is a 100 m square, 8 digits is a 10 m square.
## See docs/grid.md.

const MILS_PER_CIRCLE := 6400.0
const SQUARE_SIZE_M := 100000.0  # Digits repeat every 100 km.

## Easting and northing (metres) of the world origin. Set per map.
static var origin_easting := 41000.0
static var origin_northing := 73000.0


static func set_origin(easting: float, northing: float) -> void:
	origin_easting = easting
	origin_northing = northing


# --- World <-> easting/northing ---------------------------------------------

## World position to (easting, northing) in metres.
static func world_to_en(world: Vector3) -> Vector2:
	return Vector2(origin_easting + world.x, origin_northing - world.z)


## (easting, northing) in metres to a world position at height [param y].
static func en_to_world(en: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(en.x - origin_easting, y, origin_northing - en.y)


# --- World <-> grid reference -----------------------------------------------

## World position to a grid reference string such as "4105 7302".
## [param digits] is the total digit count: 4 (1 km), 6 (100 m), 8 (10 m)
## or 10 (1 m). Values truncate to the square's south-west corner.
static func world_to_grid(world: Vector3, digits: int = 8) -> String:
	assert(is_valid_digits(digits), "Grid digits must be 4, 6, 8 or 10.")
	var half := digits / 2
	var precision := precision_m(digits)
	var en := world_to_en(world)
	var e := int(floor(fposmod(en.x, SQUARE_SIZE_M) / precision))
	var n := int(floor(fposmod(en.y, SQUARE_SIZE_M) / precision))
	return "%s %s" % [str(e).pad_zeros(half), str(n).pad_zeros(half)]


## Grid reference string to a world position (y = 0). By default returns the
## centre of the square, which is the best guess for where a target is. Pass
## [param centre] = false for the south-west corner.
## Returns Vector3.INF if the string is not a valid grid.
static func grid_to_world(grid: String, centre: bool = true) -> Vector3:
	var clean := normalise(grid)
	if not is_valid_grid(clean):
		return Vector3.INF
	var half := clean.length() / 2
	var precision := precision_m(clean.length())
	var e := float(clean.substr(0, half).to_int()) * precision
	var n := float(clean.substr(half, half).to_int()) * precision
	if centre:
		e += precision * 0.5
		n += precision * 0.5
	# Resolve the 100 km ambiguity to the square nearest the map origin.
	e = _nearest_in_square(e, origin_easting)
	n = _nearest_in_square(n, origin_northing)
	return en_to_world(Vector2(e, n))


## Size in metres of the square a grid with this many digits names.
static func precision_m(digits: int) -> float:
	return SQUARE_SIZE_M / pow(10.0, digits / 2)


static func is_valid_digits(digits: int) -> bool:
	return digits in [4, 6, 8, 10]


## Strips spaces and separators so "410 730", "410-730" and "410730" match.
static func normalise(grid: String) -> String:
	var out := ""
	for c in grid:
		if c >= "0" and c <= "9":
			out += c
		elif c not in [" ", "-", "\t"]:
			return ""  # Any other character makes the grid invalid.
	return out


## True for 4, 6, 8 or 10 digits, with optional spaces or dashes.
static func is_valid_grid(grid: String) -> bool:
	var clean := normalise(grid)
	return clean != "" and is_valid_digits(clean.length())


## Reformats a grid as two space-separated halves, or "" if invalid.
static func format_grid(grid: String) -> String:
	var clean := normalise(grid)
	if not is_valid_grid(clean):
		return ""
	var half := clean.length() / 2
	return "%s %s" % [clean.substr(0, half), clean.substr(half, half)]


# --- Bearing and range --------------------------------------------------------

## Grid bearing in degrees from [param from] to [param to]: 0 is north,
## 90 is east, range [0, 360). Returns 0 when the points coincide.
static func bearing_deg(from: Vector3, to: Vector3) -> float:
	var dx := to.x - from.x
	var dn := from.z - to.z  # North is -Z.
	if is_zero_approx(dx) and is_zero_approx(dn):
		return 0.0
	return wrap_deg(rad_to_deg(atan2(dx, dn)))


## Grid bearing in mils (6400 to the circle).
static func bearing_mils(from: Vector3, to: Vector3) -> float:
	return deg_to_mils(bearing_deg(from, to))


## Horizontal (map) range in metres.
static func range_m(from: Vector3, to: Vector3) -> float:
	return Vector2(to.x - from.x, to.z - from.z).length()


## Straight-line range in metres, as a laser rangefinder reads it.
static func slant_range_m(from: Vector3, to: Vector3) -> float:
	return from.distance_to(to)


## Elevation angle in degrees from [param from] up (+) or down (-) to
## [param to].
static func elevation_deg(from: Vector3, to: Vector3) -> float:
	return rad_to_deg(atan2(to.y - from.y, range_m(from, to)))


## Polar plot: the world position [param distance] metres from [param from]
## along [param bearing] degrees. Height is kept from [param from].
static func offset(from: Vector3, bearing: float, distance: float) -> Vector3:
	var b := deg_to_rad(bearing)
	return Vector3(from.x + sin(b) * distance, from.y, from.z - cos(b) * distance)


## The world direction (unit vector, level) for a grid bearing.
static func bearing_to_direction(bearing: float) -> Vector3:
	var b := deg_to_rad(bearing)
	return Vector3(sin(b), 0.0, -cos(b))


## The bearing looking back the other way.
static func back_bearing_deg(bearing: float) -> float:
	return wrap_deg(bearing + 180.0)


# --- Angle units --------------------------------------------------------------

static func deg_to_mils(deg: float) -> float:
	return deg * MILS_PER_CIRCLE / 360.0


static func mils_to_deg(mils: float) -> float:
	return mils * 360.0 / MILS_PER_CIRCLE


## Wraps any angle into [0, 360).
static func wrap_deg(deg: float) -> float:
	var w := fposmod(deg, 360.0)
	return 0.0 if w >= 360.0 else w


## Formats a bearing as three digits, the way it is spoken: "045".
static func format_bearing(deg: float) -> String:
	return str(int(round(wrap_deg(deg))) % 360).pad_zeros(3)


static func _nearest_in_square(value: float, reference: float) -> float:
	var base: float = floor(reference / SQUARE_SIZE_M) * SQUARE_SIZE_M
	var best := base + value
	for candidate in [base + value - SQUARE_SIZE_M, base + value + SQUARE_SIZE_M]:
		if abs(candidate - reference) < abs(best - reference):
			best = candidate
	return best
