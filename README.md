# Danger Close

A single-player, first-person game where you are a wildfire lookout on a
ridge. Your only tools are optics, a map and a radio. You find fires in a
valley, work out where they are, and talk firefighting aircraft onto them
before the fire reaches the town below. You never fly a plane or hold a
hose. "Danger Close" is a working title.

Built with Godot 4 and GDScript. Open source, with mod support as a design
goal from the start: all content is data loaded from folders.

## Status

**Milestone 1, one ridge, one fire, one plane.** The core loop is playable
in grey box: spot a grass fire, fix its position with the rangefinder, build
a six-line drop request, watch the scooper fly it, and read a text debrief
of what you sent against what was true.

What exists:

- `GridRef`, the one grid system (Milestone 0). See [docs/grid.md](docs/grid.md).
- A generated 2 by 2 km grey-box valley with a river, a town, a bridge and
  a farm, and a lookout on the west ridge.
- Optics: binoculars (8x) and a spotting scope (20x, 40x) with a mil
  reticle and a bearing tape.
- Rangefinder: bearing, range and a worked-out 8-figure grid, written to a
  numbered fix.
- `FireGrid`: 20 m cells, one fuel type, spread by wind and slope, water
  that dries out. See [docs/fire.md](docs/fire.md).
- The six-line drop request, a radio panel to build it, and a scooper plane
  that flies it. See [docs/drop_request.md](docs/drop_request.md).
- A map board, a radio transcript, and an end-of-shift text debrief.
- One shift, "First Smoke", defined entirely in data.

Next is Milestone 2, the radio game: readback errors, line clear and wave
off timing, and a graded debrief.

## Running it

1. Install [Godot 4.7](https://godotengine.org/download) (standard build,
   not .NET).
2. Open `project.godot` in the editor and press F5.

### How to play "First Smoke"

A grass fire is burning on the valley floor south of town, and the wind is
pushing it north. Keep it out of town until the end of the shift.

1. Look east across the valley for smoke. Hold **right mouse** for
   binoculars; scroll while holding for the spotting scope.
2. Put the reticle on the ground just ahead of the fire's head (the edge
   moving toward town) and press **F** (or left click) to take a fix. Take a
   second fix where you want the drop line to end. A good line crosses the
   path of the head.
3. Press **R** for the radio. Select the first fix and press *Fill: fix* for
   line 2, select the second fix and press *Fill: to fix* for line 3, then
   *Fill: crew* for line 4. Press **Send**.
4. Watch the scooper run in. Press **X** to wave it off if the line is
   wrong. The water shows as a dark strip on the ground.
5. The scooper is ready again about two minutes after a drop. Keep laying lines until the
   shift ends. **T** speeds time up, **M** opens the map, **F1** lists keys.

Crew Engine 3 stands between the fire and town. A drop line within 100 m of
them needs "close work" in line 6, and a drop on them is a close-work
incident in your debrief. Debriefs are also saved to `user://debriefs/`.

F3 shows ground truth, including the real fire and real drop positions on
the map board.

## Running the tests

Tests use the [GUT](https://github.com/bitwes/Gut) addon, which is vendored
in `addons/gut`. In the editor, open the GUT panel at the bottom and press
Run All. From a terminal:

```sh
godot --headless --import          # first time only
godot --headless -s addons/gut/gut_cmdln.gd -gexit
```

The same command runs on every push through GitHub Actions.

Two developer tools:

```sh
# Play a shift headless with a scripted request sequence; prints the debrief.
godot --headless -s tools/run_shift.gd -- res://data/shifts/first_smoke.tres tools/scripts/first_smoke_hold.json

# Scripted playthrough that saves screenshots (needs a display or xvfb-run).
godot --rendering-driver opengl3 res://tools/capture_playthrough.tscn -- /tmp/shots
```

## Layout

```
data/        Definitions: maps, fuels, aircraft, crews, shifts
sim/         Headless simulation: grid, heightfield, fire, request, scooper, shift, debrief
radio/       Phrase table and the Radio transcript autoload
world/       Terrain and fire shader, fire and smoke, aircraft and crew visuals
player/      The observer, optics and rangefinder, the Notebook of fixes
ui/          Radio panel, map board, transcript, optic overlay, HUD, debrief
campaign/    Campaign state, sectors, save and load (Milestone 6)
audio/       Buses, phrase clips, ambience
tests/       GUT unit tests for sim and radio
tools/       Headless shift runner and screenshot playthrough
addons/      Third-party addons (GUT)
docs/        Data formats and conventions
```

The rule that shapes the code: `sim/` has no node dependencies. It is plain
GDScript that can be ticked and tested without rendering. The 3D scene reads
simulation state and mirrors it.

## Licence

Code is under the [MIT licence](LICENSE). Art and audio will carry a Creative
Commons licence once there is any. GUT is MIT licensed by its authors, see
`addons/gut/LICENSE.md`.

Binary assets (audio, textures, models) are tracked with Git LFS. Run
`git lfs install` once before adding any.
