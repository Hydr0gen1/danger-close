class_name Debrief
extends RefCounted
## Builds the text debrief from a shift: every request, what was sent,
## what the pilot understood, what was true and what happened. Errors are
## traceable to a line. Plain text so the shift runner can print it too.


static func build(sim: ShiftSim) -> String:
	var out := PackedStringArray()
	out.append("DEBRIEF: %s" % sim.def.display_name)
	out.append("Outcome: %s at %s. Area burned %.1f ha. Drops %d. Close-work incidents %d." % [
		_outcome_line(sim), ShiftSim.format_time(sim.time_s), sim.fire.area_ha(),
		_drop_count(sim), sim.incidents])
	out.append("")
	if sim.requests.is_empty():
		out.append("No requests were sent.")
	for e in sim.requests:
		out.append_array(_request_block(e))
		out.append("")
	return "\n".join(out)


static func _outcome_line(sim: ShiftSim) -> String:
	match sim.outcome:
		ShiftSim.Outcome.CONTAINED:
			return "Contained"
		ShiftSim.Outcome.LOST:
			return "Lost, fire reached %s" % sim.def.protect_name
		ShiftSim.Outcome.TIME_UP:
			return "Held, fire still burning at end of shift"
		ShiftSim.Outcome.ENDED_EARLY:
			return "Ended early"
	return "Running"


static func _drop_count(sim: ShiftSim) -> int:
	var n := 0
	for e in sim.requests:
		if e.result.has("cells_ahead"):
			n += 1
	return n


static func _request_block(e: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var req: DropRequest = e.request
	out.append("Request %d at %s to %s" % [e.number, ShiftSim.format_time(e.time_s), e.aircraft])
	var sent := PackedStringArray()
	for i in DropRequest.LINE_COUNT:
		var l := String(e.lines[i]).strip_edges()
		sent.append("%d) %s" % [i + 1, l if l != "" else "-"])
	out.append("  Sent:       " + "  ".join(sent))
	if not e.accepted:
		out.append("  Refused:    %s" % e.refusal)
		return out
	out.append("  Understood: %s" % req.readback())

	var truth: Dictionary = e.truth
	var t := PackedStringArray()
	var head: Vector2 = truth.head
	if head != Vector2.INF:
		t.append("fire head at %s" % GridRef.world_to_grid(Vector3(head.x, 0, head.y), 8))
	if truth.has("start_to_fire_m"):
		t.append("your line started %d m from the nearest flame" % int(truth.start_to_fire_m))
	out.append("  True:       " + ", ".join(t))
	if truth.has("crew"):
		var stated := "%s %d" % [req.crew_direction, int(req.crew_distance_m)] if req.crew_stated else "none"
		var check := "ok"
		if not req.crew_stated:
			check = "WRONG, there were people"
		elif absf(req.crew_distance_m - truth.crew_distance_m) > maxf(50.0, truth.crew_distance_m * 0.5):
			check = "WRONG distance"
		elif req.crew_direction != truth.crew_direction:
			check = "WRONG direction"
		out.append("  Line 4:     %s was %s %d m from the line, you said %s (%s)" % [
			truth.crew, truth.crew_direction, int(truth.crew_distance_m), stated, check])

	var r: Dictionary = e.result
	if r.get("waved_off", false):
		out.append("  Result:     waved off, no drop")
	elif r.has("cells_ahead"):
		out.append("  Result:     drop at %s landed %d m from where the pilot aimed. Cells wetted: %d ahead of the fire, %d burning, %d already burned, %d far from any flame." % [
			ShiftSim.format_time(r.time_s), int(r.miss_m), r.cells_ahead, r.cells_burning, r.cells_burned, r.get("cells_away", 0)])
		if r.cells_ahead + r.cells_burning == 0:
			out.append("              The drop missed the fire.")
		elif r.cells_ahead == 0:
			out.append("              All on burning ground: water on a hot fire does little. Put the line ahead of the head.")
		for c in r.crew_hits:
			out.append("  SAFETY:     drop came down on %s. Close-work incident." % c)
		for c in r.crew_near:
			out.append("  Safety:     %s was %d m from the strip." % [c.callsign, int(c.distance)])
	else:
		out.append("  Result:     no drop before the shift ended")
	return out
