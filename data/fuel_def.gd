class_name FuelDef
extends Resource
## A fuel type for the FireGrid: how fast fire runs through it and how it
## reacts to wind, slope and water. Saved as .tres under data/fuels/.
## Every number that shapes fire behaviour lives here, so balance changes
## and mods never touch code. See docs/fire.md.

@export var id := ""
@export var display_name := ""

@export_group("Spread")
## Rate of spread in metres per second on flat ground with no wind.
@export var base_spread_ms := 0.12
## Strength of the wind effect. Spread is multiplied by
## exp(wind_coeff * wind speed * cos(angle to the downwind direction)).
@export var wind_coeff := 0.12
## Strength of the slope effect. Spread is multiplied by
## exp(slope_coeff * rise over run), so fire runs fast uphill.
@export var slope_coeff := 3.0
## Starting dryness of every cell, 0 (will not burn) to 1 (tinder dry).
@export_range(0.0, 1.0) var dryness := 0.9
## Random variation of dryness between cells, so fire edges look ragged.
@export_range(0.0, 0.5) var dryness_jitter := 0.15

@export_group("Burning")
## How long a cell burns before it is burned out, in seconds.
@export var burn_time_s := 110.0

@export_group("Water")
## How fast water on a cell dries, in wetness units per second.
## A wetness of 1 or more stops fire entering the cell completely.
@export var water_dry_rate := 1.0 / 240.0
## Spread out of a burning cell that is wet is multiplied by this.
## Water on a fire that is already burning hard does little.
@export_range(0.0, 1.0) var wet_source_factor := 0.45
