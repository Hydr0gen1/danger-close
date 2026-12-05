class_name MapDef
extends Resource
## Definition of a map: its size, where it sits on the grid, how the
## grey-box terrain is generated and where the observer starts.
## Saved as .tres under data/maps/. Mods can add or override maps by id.

@export var id := ""
@export var display_name := ""

@export_group("Extent")
## Side length of the square map in metres.
@export var size_m := 2000.0
## Spacing between height samples in metres.
@export var cell_m := 10.0

@export_group("Grid")
## Easting and northing of the map centre (the world origin), in metres.
@export var origin_easting := 41000.0
@export var origin_northing := 73000.0

@export_group("Generated terrain")
@export var terrain_seed := 1
## Height of the west ridge (the observer's side) above the valley floor.
@export var west_ridge_height_m := 170.0
## Height of the east hills above the valley floor.
@export var east_ridge_height_m := 110.0
## Half-width of the flat valley floor, measured from the river.
@export var floor_half_width_m := 180.0
## How far the river wanders east and west of the centre line.
@export var river_meander_m := 120.0

@export_group("Observer")
## Observer start position in world metres (x east, y is -north).
@export var observer_spawn := Vector2(-620.0, 0.0)
## Grid bearing the observer faces at the start, in degrees.
@export var observer_facing_deg := 90.0
