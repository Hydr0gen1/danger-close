extends Node
## Autoload "Notebook": fixes taken with the rangefinder, numbered in
## order. The radio panel fills request lines from them and the map board
## plots them. A fix is {number, time_s, grid, world, bearing_deg,
## range_m, elevation_deg}.

signal fix_added(fix: Dictionary)
signal cleared

var fixes: Array[Dictionary] = []


func add_fix(fix: Dictionary) -> Dictionary:
	fix["number"] = fixes.size() + 1
	fixes.append(fix)
	fix_added.emit(fix)
	return fix


func last_fix() -> Dictionary:
	return {} if fixes.is_empty() else fixes[-1]


func clear() -> void:
	fixes.clear()
	cleared.emit()
