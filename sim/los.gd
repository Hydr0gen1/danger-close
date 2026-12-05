class_name LOS
extends RefCounted
## Line of sight over a Heightfield by ray marching. This is what the sim
## uses to decide who can see whom. The player's optics use physics
## raycasts against the terrain collider instead.


## True if nothing in the terrain blocks the straight line between two
## world positions. [param clearance_m] lets the line graze the ground by
## that much without counting as blocked.
static func has_line_of_sight(hf: Heightfield, from: Vector3, to: Vector3, clearance_m: float = 0.1) -> bool:
	var horizontal := Vector2(to.x - from.x, to.z - from.z).length()
	var steps := int(ceil(horizontal / (hf.cell_m * 0.5)))
	for i in range(1, steps):
		var p := from.lerp(to, float(i) / steps)
		if hf.height_at(p.x, p.z) > p.y + clearance_m:
			return false
	return true
