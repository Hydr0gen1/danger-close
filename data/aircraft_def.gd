class_name AircraftDef
extends Resource
## An invented firefighting aircraft type, defined by its gameplay role.
## Saved as .tres under data/aircraft/. See the design doc, "Assets and
## outcomes".

@export var id := ""
@export var display_name := ""
## Radio callsign, such as "Scooper 41".
@export var callsign := ""
## What it carries, as the pilot says it on the radio.
@export var load_name := "water"

@export_group("Flight")
@export var speed_ms := 60.0
## Height above ground on the way in and out.
@export var cruise_agl_m := 140.0
## Height above ground during the drop.
@export var drop_agl_m := 35.0
## Length of the straight approach leg flown before the start of the line.
@export var approach_leg_m := 900.0
## Length of the exit leg flown after the end of the line.
@export var exit_leg_m := 900.0
## Biggest turn, in degrees, the pilot accepts between the way in and the
## drop line.
@export var max_turn_onto_line_deg := 90.0
## Where the aircraft waits when loaded, in world metres (x east, y south).
@export var holding_point := Vector2(0.0, -1500.0)
@export var holding_radius_m := 250.0
@export var holding_agl_m := 300.0

@export_group("Drop")
## The longest strip one load can cover. A longer request is shortened.
@export var max_line_length_m := 120.0
## Width of the wetted strip.
@export var drop_width_m := 40.0
## Wetness given to each cell under the strip. See FuelDef.water_dry_rate.
@export var drop_amount := 2.0
## Random placement error of the whole strip with a good reference, metres.
@export var base_error_m := 8.0
## Extra placement error per metre per second of crosswind.
@export var crosswind_error_per_ms := 1.2

@export_group("Radio")
## Chance that the pilot's readback of lines 2 to 4 contains an error.
@export_range(0.0, 1.0) var readback_error_chance := 0.25
## Extra chance when another aircraft is on a run and the channel is busy.
@export_range(0.0, 1.0) var busy_channel_error_bonus := 0.15
## Seconds the pilot waits for "readback good" before asking again.
@export var readback_prompt_s := 20.0
## On final, the pilot needs "line clear" before this many seconds from
## the drop, or goes around.
@export var clearance_commit_s := 3.0
## Seconds on station after checking in; 0 means for the whole shift.
@export var time_on_station_s := 0.0

@export_group("Reload")
## Time from the end of the exit leg to being back on station, loaded.
@export var reload_time_s := 60.0
## Time to circle back after a wave off, still loaded.
@export var wave_off_recovery_s := 30.0

@export_group("Safety")
## A crew closer than this to the line needs a "close work" declaration
## in line 6, or the pilot refuses the request.
@export var close_work_distance_m := 100.0
## A crew this close to the actual strip, or inside it, is a close-work
## incident.
@export var danger_margin_m := 25.0
