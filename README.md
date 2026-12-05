# Danger Close

A single-player, first-person sim where you are a forward air controller on a
ridge. Your only weapons are optics, a map and a radio. You find targets in a
valley, work out where they are, and talk aircraft and artillery onto them
before the friendly platoon below is overrun.

Built with Godot 4 and GDScript. Open source, with mod support as a design
goal from the start: all content is data loaded from folders.

## Status

**Milestone 0, Foundations.** There is no game yet. What exists:

- The Godot project and folder layout.
- `GridRef`, the one grid system: world metres to and from 6 and 8-digit
  grids, bearings, mils and range. See [docs/grid.md](docs/grid.md).
- A generated 2 by 2 km grey-box valley with a river, a town, a bridge and a
  ridge, and an observer camera standing on the ridge.
- Unit tests for the grid maths, the heightfield and line of sight.

Next is Milestone 1: spot a target, lase it, send a brief, and watch a jet
hit or miss.

## Running it

1. Install [Godot 4.7](https://godotengine.org/download) (standard build,
   not .NET).
2. Open `project.godot` in the editor and press F5.

Move the mouse to look around. Esc frees the mouse, a click captures it
again. F3 toggles the debug overlay, which shows your own grid and the
bearing you are looking along.

## Running the tests

Tests use the [GUT](https://github.com/bitwes/Gut) addon, which is vendored
in `addons/gut`. In the editor, open the GUT panel at the bottom and press
Run All. From a terminal:

```sh
godot --headless --import          # first time only
godot --headless -s addons/gut/gut_cmdln.gd -gexit
```

The same command runs on every push through GitHub Actions.

## Layout

```
data/        Definitions: maps now; units, aircraft, missions, phrases later
sim/         Headless simulation: grid_ref.gd, heightfield.gd, los.gd
radio/       Brief, messages, readbacks, the Radio autoload (Milestone 1)
world/       Terrain, unit visuals, effects, sky and weather
player/      The observer, optics, laser, relocation
ui/          Map board, radio panel, notebook, debrief, debug overlay
campaign/    Campaign state, sectors, save and load (Milestone 6)
audio/       Buses, phrase clips, ambience
tests/       GUT unit tests for sim and radio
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
