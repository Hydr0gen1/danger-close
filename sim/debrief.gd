class_name Debrief
extends RefCounted
## Builds the graded debrief from a shift: every request, what was sent,
## what the pilot understood, what was true and what happened, with a
## grade for accuracy, timing, readback and safety. Errors are traceable to
## a line. Plain text so the shift runner can print it too.

const GRADE_POINTS := {"A": 4, "B": 3, "C": 2, "D": 0}
const OUTCOME_POINTS := {
	ShiftSim.Outcome.CONTAINED: 40,
	ShiftSim.Outcome.TIME_UP: 30,
	ShiftSim.Outcome.ENDED_EARLY: 5,
	ShiftSim.Outcome.LOST: 0,
	ShiftSim.Outcome.RUNNING: 0,
}
const INCIDENT_PENALTY := 15


static func build(sim: ShiftSim) -> String:
	var out := PackedStringArray()
	var score := shift_score(sim)
	out.append("DEBRIEF: %s" % sim.def.display_name)
	out.append("Outcome: %s at %s. Area burned %.1f ha. Drops %d. Close-work incidents %d." % [
		_outcome_line(sim), ShiftSim.format_time(sim.time_s), sim.fire.area_ha(),
		_drop_count(sim), sim.incidents])
	out.append("Shift score: %d / 100  (%s)" % [score, rating(score)])
	out.append("")
	if sim.requests.is_empty():
		out.append("No requests were sent.")
	for e in sim.requests:
		out.append_array(_request_block(e))
		out.append("")
	return "\n".join(out)


## 0 to 100: the outcome, the average grade of every flown request, and a
## penalty for each close-work incident.
static func shift_score(sim: ShiftSim) -> int:
	var total := 0.0
	var n := 0
	for e in sim.requests:
		var g := grades(e)
		if g.is_empty():
			continue
		for k in g:
			total += GRADE_POINTS[g[k]]
		n += g.size()
	var flown := 60.0 * (total / (n * 4.0)) if n > 0 else 0.0
	var score: float = OUTCOME_POINTS[sim.outcome] + flown - INCIDENT_PENALTY * sim.incidents
	return clampi(int(round(score)), 0, 100)


static func rating(score: int) -> String:
	if score >= 85:
		return "excellent"
	if score >= 65:
		return "good"
	if score >= 40:
		return "fair"
	return "poor"


## Letter grades for a request that ended in a drop: {accuracy, timing,
## readback, safety}. Empty for refused, waved off or unflown requests.
static func grades(e: Dictionary) -> Dictionary:
	var r: Dictionary = e.result
	if not e.accepted or not r.has("cells_ahead"):
		return {}
	var g := {}
	# Accuracy: water ahead of the fire, none wasted far away.
	if r.cells_ahead >= 8 and r.get("cells_away", 0) == 0:
		g.accuracy = "A"
	elif r.cells_ahead >= 4:
		g.accuracy = "B"
	elif r.cells_ahead + r.cells_burning > 0:
		g.accuracy = "C"
	else:
		g.accuracy = "D"
	# Timing: how quickly you answered the readback and cleared the run.
	var response := 0.0
	if e.confirmed_at >= 0.0:
		response += e.confirmed_at - e.time_s
	if e.cleared_at >= 0.0 and e.final_at >= 0.0:
		response += e.cleared_at - e.final_at
	if e.go_arounds >= 2:
		g.timing = "D"
	elif e.go_arounds == 1:
		g.timing = "C"
	elif response <= 8.0:
		g.timing = "A"
	elif response <= 16.0:
		g.timing = "B"
	else:
		g.timing = "C"
	# Readback: errors caught, no lines flagged that were right.
	if e.readback_error_line != 0 and not e.readback_caught:
		g.readback = "D"
	elif e.false_flags > 0:
		g.readback = "B"
	else:
		g.readback = "A"
	# Safety: nobody under the water, line 4 true, close work declared.
	g.safety = "A"
	var req: DropRequest = e.request
	if not r.crew_hits.is_empty() or e.cleared_over_crew != "":
		g.safety = "D"
	elif _line4_check(e) != "ok":
		g.safety = "C"
	elif not r.crew_near.is_empty():
		g.safety = "B" if req.close_work_declared else "C"
	return g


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


## "ok", or what was wrong with line 4 compared to the truth.
static func _line4_check(e: Dictionary) -> String:
	var truth: Dictionary = e.truth
	var req: DropRequest = e.request
	if not truth.has("crew"):
		return "ok"
	if not req.crew_stated:
		return "WRONG, there were people"
	if absf(req.crew_distance_m - truth.crew_distance_m) > maxf(50.0, truth.crew_distance_m * 0.5):
		return "WRONG distance"
	if req.crew_direction != truth.crew_direction:
		return "WRONG direction"
	return "ok"


static func _request_block(e: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var req: DropRequest = e.request
	var g := grades(e)
	var head_line := "Request %d at %s to %s" % [e.number, ShiftSim.format_time(e.time_s), e.aircraft]
	if not g.is_empty():
		head_line += "   Accuracy %s  Timing %s  Readback %s  Safety %s" % [g.accuracy, g.timing, g.readback, g.safety]
	out.append(head_line)
	var sent := PackedStringArray()
	for i in DropRequest.LINE_COUNT:
		var l := String(e.lines[i]).strip_edges()
		sent.append("%d) %s" % [i + 1, l if l != "" else "-"])
	out.append("  Sent:       " + "  ".join(sent))
	if not e.accepted:
		out.append("  Refused:    %s" % e.refusal)
		return out
	var understood: DropRequest = e.understood
	out.append("  Flown:      %s" % understood.readback())
	if e.readback_error_line != 0:
		if e.readback_caught:
			out.append("  Readback:   the pilot misheard line %d and you caught it." % e.readback_error_line)
		else:
			var what: String = ["", "", "location", "line", "crew position"][e.readback_error_line]
			out.append("  READBACK:   the pilot misheard line %d (\"%s\" as \"%s\") and you confirmed it. The drop flew the wrong %s." % [
				e.readback_error_line, req.line(e.readback_error_line), understood.line(e.readback_error_line), what])
	if e.false_flags > 0:
		out.append("  Readback:   you flagged %d line(s) that were read back correctly." % e.false_flags)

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
		out.append("  Line 4:     %s was %s %d m from the line, you said %s (%s)" % [
			truth.crew, truth.crew_direction, int(truth.crew_distance_m), stated, _line4_check(e)])

	if e.final_at >= 0.0 and e.cleared_at >= 0.0:
		out.append("  Run:        readback answered in %ds, line clear %ds after the final call%s." % [
			int(e.confirmed_at - e.time_s), int(e.cleared_at - e.final_at),
			", %d go-around(s)" % e.go_arounds if e.go_arounds > 0 else ""])
	elif e.go_arounds > 0:
		out.append("  Run:        %d go-around(s) waiting for line clear." % e.go_arounds)

	var r: Dictionary = e.result
	if r.get("waved_off", false):
		out.append("  Result:     waved off, no drop")
	elif r.has("cells_ahead"):
		out.append("  Result:     drop at %s landed %d m from your line. Cells wetted: %d ahead of the fire, %d burning, %d already burned, %d far from any flame." % [
			ShiftSim.format_time(r.time_s), int(r.miss_m), r.cells_ahead, r.cells_burning, r.cells_burned, r.get("cells_away", 0)])
		if r.cells_ahead + r.cells_burning == 0:
			out.append("              The drop missed the fire.")
		elif r.cells_ahead == 0:
			out.append("              All on burning ground: water on a hot fire does little. Put the line ahead of the head.")
		if e.cleared_over_crew != "":
			out.append("  SAFETY:     you cleared the run with %s under the line." % e.cleared_over_crew)
		for c in r.crew_hits:
			out.append("  SAFETY:     drop came down on %s. Close-work incident." % c)
		for c in r.crew_near:
			out.append("  Safety:     %s was %d m from the strip%s." % [c.callsign, int(c.distance),
				"" if req.close_work_declared else ", and close work was not declared"])
	else:
		out.append("  Result:     no drop before the shift ended")
	return out
