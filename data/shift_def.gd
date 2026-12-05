class_name ShiftDef
extends Resource
## One shift: the map, the fire plan, the weather, the crews and the
## assets. Shifts are the first modding target, and the built-in ones use
## the same format mods do. Saved as .tres under data/shifts/.

@export var id := ""
@export var display_name := ""
@export_multiline var briefing := ""
@export var map: MapDef
@export var fuel: FuelDef

@export_group("Fire plan")
## Where the fire starts, in world metres (x east, y south).
@export var ignition := Vector2.ZERO
## Seconds the fire burns before the shift starts, so there is smoke to find.
@export var preburn_s := 60.0
## Seed for everything random in the shift: cell dryness, drop error.
@export var rng_seed := 1

@export_group("Weather")
## Grid bearing the wind blows FROM, in degrees.
@export var wind_from_deg := 180.0
@export var wind_speed_ms := 6.0
## Seconds into the shift when the wind shifts; 0 for no shift.
@export var wind_shift_at_s := 0.0
@export var wind_shift_from_deg := 180.0
@export var wind_shift_speed_ms := 6.0
## Dispatch warns of the wind shift this many seconds before it.
@export var wind_shift_warning_s := 60.0

@export_group("Objective")
## The thing to protect. The shift is lost if fire reaches this circle.
@export var protect_name := "the town"
@export var protect_centre := Vector2.ZERO
@export var protect_radius_m := 120.0
## Length of the shift in seconds of game time.
@export var duration_s := 900.0

@export_group("Assets")
@export var crews: Array[CrewDef] = []
@export var aircraft: Array[AircraftDef] = []
## Seconds into the shift when the first aircraft checks in.
@export var aircraft_check_in_s := 10.0
## Arrival time of each aircraft, in the same order. Missing entries
## arrive 5 seconds after the one before.
@export var aircraft_arrivals: PackedFloat32Array = PackedFloat32Array()
## Name of the dispatch voice on the air channel.
@export var dispatch_name := "Valley Dispatch"
