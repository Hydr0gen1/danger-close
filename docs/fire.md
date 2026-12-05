# The fire grid

`FireGrid` (`sim/fire_grid.gd`) divides the map into 20 m cells. It is
plain data with no nodes, stepped on the 10 Hz sim tick.

Each cell has:

| Field      | Meaning                                                  |
|------------|----------------------------------------------------------|
| state      | unburned, burning or burned                              |
| dryness    | 0 (no fuel, never burns) to 1. River cells are 0         |
| wetness    | water on the cell; dries at `water_dry_rate` per second  |
| progress   | heat gathered from burning neighbours; ignites at 1      |
| burn_left  | seconds a burning cell has left before it burns out      |
| height     | terrain height at the cell centre, for slope             |

Cells are stored row by row from north to south, west to east, the same as
`Heightfield`. Cell (0, 0) is the north-west corner.

## Spread

Every step, each burning cell adds heat to its eight neighbours:

```
rate = base_spread_ms * dryness(target)
     * exp(wind_coeff * wind_speed * cos(angle between step and downwind))
     * exp(slope_coeff * rise / run)
     * (wet_source_factor if the burning cell is wet, else 1)
     * clamp(1 - wetness(target), 0, 1)
progress(target) += rate * dt / distance
```

So fire runs fast downwind and uphill, slowly into the wind and downhill,
and water both blocks cells ahead of the fire and weakens (but does not
stop) cells already burning. Dryness gets a seeded random jitter per cell
so edges look ragged, and the same seed always gives the same fire.

All the numbers are in a `FuelDef` resource (`data/fuels/*.tres`).

## Drops

A drop paints a `DropShape` (a strip: start, bearing, length, width) on the
grid. Every fuelled cell whose centre lies inside is wetted by the
aircraft's `drop_amount`. Wetness of 1 or more blocks fire completely, and
wetness stacks to twice one drop. With the scooper's 2.0 and dry rate
1/240 per second, a strip blocks fire fully for about 4 minutes and is dry
after 8.

The pilot aims at the centre of the grid square in line 2, so a 6-figure
reference can be up to 70 m out. On top of that the whole strip is shifted
by a random error that grows with crosswind and with a coarse reference.
