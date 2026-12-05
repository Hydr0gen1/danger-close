class_name CrewDef
extends Resource
## A ground crew placed by a shift. Crews are people to keep safe: you
## cannot order them around.

@export var callsign := ""
## Position in world metres (x east, y south, the same as MapDef).
@export var position := Vector2.ZERO
## Seconds into the shift when the crew calls in its first report.
@export var first_report_s := 4.0
## What the crew says it can see, as distance and compass direction from
## the crew to the smoke. Reports may be wrong; this one is what they say.
@export var smoke_report := "smoke south-east of us, maybe 300 metres"
## The crew calls the lookout as the fire closes to each of these
## distances, nearest last.
@export var alert_distances_m: PackedFloat32Array = PackedFloat32Array([300.0, 180.0, 100.0])
## Fire this close makes the crew pull back.
@export var pull_back_distance_m := 45.0
## How far the crew moves when it pulls back, away from the fire.
@export var pull_back_step_m := 140.0
