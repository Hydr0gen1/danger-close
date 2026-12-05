# The drop request

The request format is invented for this game. Six lines, parsed by
`DropRequest` (`sim/drop_request.gd`). Nothing is checked against the world
before sending: a request can be well formed and wrong.

| Line | Content                       | Example              | Required |
|------|-------------------------------|----------------------|----------|
| 1    | What is burning, behaviour    | `grass, running`     | yes      |
| 2    | Where the line starts         | `4117 7299`          | yes, 6 or 8 figures |
| 3    | Line bearing and length (m)   | `070 120`            | yes      |
| 4    | Nearest crew from the line    | `N 150`, `none`      | yes      |
| 5    | Way in and way out (headings) | `in 070 out 340`     | no: blank flies along the line |
| 6    | Remarks                       | `water, close work`  | no       |

Accepted spellings: line 3 takes any two numbers (`045/120m`,
`045 for 120`). Line 4 takes an 8-point compass direction, short or long
(`E`, `east`, `north-west`), and a distance in either order. Line 5 takes
one or two headings.

## What the pilot refuses

- A line that cannot be read: "say again line N".
- A crew stated closer than the aircraft's `close_work_distance_m` (100 m
  for the scooper) without "close" in line 6.
- A way in more than `max_turn_onto_line_deg` (90) off the line bearing.
- Any request while the aircraft is not holding and loaded.

A line longer than the aircraft can cover (120 m for the scooper) is
accepted and shortened, and the pilot says so.

## The run

`Scooper` (`sim/scooper.gd`) is a state machine: holding, inbound,
dropping, exit, reloading. Inbound flies a straight approach leg on the
way-in heading, descending to drop height at the line start. The lookout
can wave off any time before the drop; the aircraft keeps its load and is
back on station in 30 seconds.

## Outcome

When the drop happens the shift records the cells wetted (ahead of the
fire, burning, already burned), how far the strip landed from where the
pilot aimed, and every crew's distance from it. A crew within 25 m of the
strip is a close-work incident. The debrief also compares line 4 with where
the nearest crew really was when the request was sent.
