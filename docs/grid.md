# The grid

Everything that needs a location uses `GridRef` (`sim/grid_ref.gd`). Do not
do grid or bearing maths anywhere else.

## Axes

| Direction | World axis |
|-----------|------------|
| East      | +X         |
| North     | -Z         |
| Up        | +Y         |

One world unit is one metre. The map is centred on the world origin.

## Eastings and northings

Each map gives the easting and northing of its centre (`origin_easting` and
`origin_northing` in its `MapDef`). For the grey-box valley that is
E 41000, N 73000, so the 2 km map spans eastings 40000 to 42000 and
northings 72000 to 74000.

```
easting  = origin_easting  + world.x
northing = origin_northing - world.z
```

## Grid references

A grid reference is the easting digits followed by the northing digits, each
within a 100 km square, written with a space between the halves.

| Digits | Example       | Square size |
|--------|---------------|-------------|
| 4      | `41 73`       | 1 km        |
| 6      | `411 734`     | 100 m       |
| 8      | `4112 7345`   | 10 m        |
| 10     | `41123 73456` | 1 m         |

- Values truncate, never round. A reference names the square whose
  south-west corner it is, the same as on a paper map.
- `grid_to_world` returns the centre of the square by default, or the
  south-west corner on request.
- Spaces and dashes are ignored on input, so `4112 7345`, `4112-7345` and
  `41127345` are the same grid.

## Bearings

Bearings are grid bearings in degrees, clockwise from north, in the range
0 up to but not including 360. Mils are NATO mils, 6400 to the circle.
There is no magnetic declination: grid north, true north and magnetic north
are the same in this world.

`range_m` is horizontal map distance. `slant_range_m` is the straight line a
laser rangefinder measures.
