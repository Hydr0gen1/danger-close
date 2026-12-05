class_name DropRequest
extends RefCounted
## The six-line drop request as the player typed it, and what the pilot
## understands from it. Nothing is checked against the world here: a
## request can be perfectly formed and completely wrong. See
## docs/drop_request.md.
##
##   1  What is burning     "grass, running"
##   2  Where (line start)  "4123 7305"         6 or 8-digit grid
##   3  Line                "045 120"           bearing, then length in m
##   4  People              "W 300" or "none"   nearest crew from the line
##   5  Way in and out      "in 180 out 360"    headings flown before/after
##   6  Remarks             "water, close work"

const LINE_COUNT := 6
const COMPASS := {
	"n": 0.0, "north": 0.0,
	"ne": 45.0, "northeast": 45.0, "north-east": 45.0,
	"e": 90.0, "east": 90.0,
	"se": 135.0, "southeast": 135.0, "south-east": 135.0,
	"s": 180.0, "south": 180.0,
	"sw": 225.0, "southwest": 225.0, "south-west": 225.0,
	"w": 270.0, "west": 270.0,
	"nw": 315.0, "northwest": 315.0, "north-west": 315.0,
}
const BEHAVIOURS := ["creeping", "running", "spotting"]
const COMPASS_POINTS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

## The six lines as typed, index 0 is line 1.
var lines: PackedStringArray

# What the pilot understood. Valid only where parse() found no error.
var behaviour := ""
var grid := ""
var grid_digits := 0
## World (x, z) the pilot aims for: the centre of the line 2 square.
var start := Vector2.INF
var line_bearing_deg := 0.0
var line_length_m := 0.0
var crew_stated := false
var crew_direction := ""
var crew_bearing_deg := 0.0
var crew_distance_m := 0.0
var way_in_deg := 0.0
var way_out_deg := 0.0
var close_work_declared := false

## Line number (1 to 6) to a message the pilot would say about it.
var errors := {}


func _init(p_lines: PackedStringArray = PackedStringArray()) -> void:
	lines = p_lines.duplicate()
	lines.resize(LINE_COUNT)


static func from_lines(p_lines: Array) -> DropRequest:
	var req := DropRequest.new(PackedStringArray(p_lines))
	req.parse()
	return req


func is_valid() -> bool:
	return errors.is_empty()


func line(n: int) -> String:
	return lines[n - 1].strip_edges()


## Reads every line. Fills [member errors] for the lines the pilot cannot
## use. Returns true when the request can be flown.
func parse() -> bool:
	errors.clear()
	_parse_what()
	_parse_where()
	_parse_line()
	_parse_people()
	_parse_way()
	_parse_remarks()
	return is_valid()


func _parse_what() -> void:
	var text := line(1).to_lower()
	behaviour = ""
	for b in BEHAVIOURS:
		if b in text:
			behaviour = b
	if text == "":
		errors[1] = "say what is burning"


func _parse_where() -> void:
	var text := line(2)
	if not GridRef.is_valid_grid(text) or GridRef.normalise(text).length() < 6:
		errors[2] = "say again the location, 6 or 8 figures"
		return
	grid = GridRef.format_grid(text)
	grid_digits = GridRef.normalise(text).length()
	var w := GridRef.grid_to_world(text)
	start = Vector2(w.x, w.z)


func _parse_line() -> void:
	var nums := numbers_in(line(3))
	if nums.size() < 2:
		errors[3] = "say again the line, bearing and length"
		return
	if nums[0] < 0.0 or nums[0] > 360.0 or nums[1] <= 0.0:
		errors[3] = "line does not make sense, bearing then length"
		return
	line_bearing_deg = GridRef.wrap_deg(nums[0])
	line_length_m = nums[1]


func _parse_people() -> void:
	var text := line(4).to_lower()
	crew_stated = false
	if text == "":
		errors[4] = "say people, or none"
		return
	if text.begins_with("none") or text.begins_with("no "):
		return
	var nums := numbers_in(text)
	var dir := ""
	for word in text.replace(",", " ").split(" ", false):
		var w := word.trim_suffix("m")
		if w in COMPASS:
			dir = w
	if dir == "":
		# Allow "300e" style with no space.
		for key in ["ne", "nw", "se", "sw", "n", "e", "s", "w"]:
			if text.ends_with(key):
				dir = key
				break
	if nums.is_empty() or dir == "":
		errors[4] = "say again people, direction and distance"
		return
	crew_stated = true
	crew_bearing_deg = COMPASS[dir]
	crew_direction = compass_point(crew_bearing_deg)
	crew_distance_m = nums[0]


func _parse_way() -> void:
	var nums := numbers_in(line(5))
	way_in_deg = line_bearing_deg
	way_out_deg = line_bearing_deg
	if line(5) == "":
		return  # Default: run in along the line, carry straight on.
	if nums.is_empty():
		errors[5] = "say again way in and way out"
		return
	way_in_deg = GridRef.wrap_deg(nums[0])
	way_out_deg = GridRef.wrap_deg(nums[1]) if nums.size() > 1 else way_in_deg


func _parse_remarks() -> void:
	close_work_declared = "close" in line(6).to_lower()


## All numbers in a string, in order. "045/120m" gives [45, 120].
static func numbers_in(text: String) -> Array[float]:
	var out: Array[float] = []
	var regex := RegEx.create_from_string("\\d+(\\.\\d+)?")
	for m in regex.search_all(text):
		out.append(m.get_string().to_float())
	return out


## The eight-point compass name for a bearing: 100 gives "E".
static func compass_point(bearing: float) -> String:
	return COMPASS_POINTS[int(round(GridRef.wrap_deg(bearing) / 45.0)) % 8]


## The request as one block of radio text.
func as_transcript() -> String:
	var out := PackedStringArray()
	for i in LINE_COUNT:
		out.append("%d. %s" % [i + 1, lines[i].strip_edges() if lines[i].strip_edges() != "" else "(blank)"])
	return "\n".join(out)


## The pilot's readback of lines 2, 3 and 4, as understood.
func readback() -> String:
	var people := "people %s %d" % [crew_direction, int(crew_distance_m)] if crew_stated else "no people"
	return "line from %s, heading %s for %d, %s" % [
		grid, GridRef.format_bearing(line_bearing_deg), int(line_length_m), people]
