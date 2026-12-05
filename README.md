# Danger Close

A single-player, first-person game where you are a wildfire lookout on a
ridge. Your only tools are optics, a map and a radio. You find fires in a
valley, work out where they are, and talk firefighting aircraft onto them
before the fire reaches the town below. You never fly a plane or hold a
hose. "Danger Close" is a working title.

Built with Godot 4 and GDScript. Open source, with mod support as a design
goal from the start: all content is data loaded from folders.

## Status

**Milestone 2, the radio game.** The core loop is playable in grey box:
spot a grass fire, fix its position with the rangefinder, build a six-line
drop request, catch the pilot's readback mistakes, clear the run on final,
and read a graded debrief of what you sent against what was true.

What exists:

- `GridRef`, the one grid system. See [docs/grid.md](docs/grid.md).
- A generated 2 by 2 km grey-box valley with a river, a town, a bridge and
  a farm, and a lookout on the west ridge.
- Optics: binoculars (8x) and a spotting scope (20x, 40x) with a mil
  reticle and a bearing tape. A rangefinder that writes numbered fixes.
- `FireGrid`: 20 m cells, spread by wind and slope, water that dries out,
  and a scripted wind shift. See [docs/fire.md](docs/fire.md).
- The six-line drop request and a radio panel to build it. Pilots read
  back lines 2 to 4, sometimes wrongly, and fly what they read back. On
  final they need "line clear" or they go around. See
  [docs/drop_request.md](docs/drop_request.md).
- Two scooper planes with check-ins and time on station, a ground crew
  that calls as the fire closes and pulls back when it arrives, dispatch
  warnings, and radio tones on every message.
- A map board, a radio transcript, and a graded debrief with a shift score.
- One shift, "First Smoke", defined entirely in data.

Next is Milestone 3, a living valley: spot fires, crews with fatigue and
escape routes, a second asset type and hazard zones.

## Running it

1. Install [Godot 4.7](https://godotengine.org/download) (standard build,
   not .NET).
2. Open `project.godot` in the editor and press F5.

### How to play "First Smoke"

A grass fire is burning on the valley floor south of town. Wind from the
south pushes it north, and dispatch will warn you when it swings round
toward town. Keep the fire out of town until the end of the 11-minute
shift.

1. Look east across the valley for smoke. Hold **right mouse** for
   binoculars; scroll while holding for the spotting scope.
2. Put the reticle on the ground just ahead of the fire's head (the edge
   moving toward town) and press **F** (or left click) to take a fix. Take a
   second fix where you want the drop line to end. A good line crosses the
   path of the head.
3. Press **R** for the radio. Pick the aircraft in "To:". Select the first
   fix and press *Fill: fix* for line 2, select the second fix and press
   *Fill: to fix* for line 3, then *Fill: crew* for line 4. Press **Send**.
4. **Listen to the readback.** The pilot reads back lines 2, 3 and 4. If
   it matches, press **G** (readback good). If a line is wrong, press **2**,
   **3** or **4** and the pilot reads it back again. The pilot flies what
   they read back, not what you sent.
5. **On final** the pilot asks for line clear. Check the line is still
   right and nobody is under it, then press **C**. No call in time and they
   go around; **X** waves them off.
6. Scooper 41 is with you all shift. Scooper 42 checks in at 3:00 for
   8 minutes. Each is ready again about two minutes after a drop. **T**
   speeds time up, **M** opens the map, **F1** lists keys.

Crew Engine 3 stands between the fire and town and will call you as the
fire closes. A drop line within 100 m of them needs "close work" in line
6, and a drop on them is a close-work incident. Debriefs are also saved to
`user://debriefs/`.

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
# Play a shift headless with a scripted or automatic player; prints the
# transcript and the debrief. See the comment at the top of the file.
godot --headless -s tools/run_shift.gd -- res://data/shifts/first_smoke.tres tools/scripts/auto_attack.json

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
