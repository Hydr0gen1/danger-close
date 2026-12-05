class_name Phrases
extends RefCounted
## Every radio message carries a phrase key, and its text comes from this
## table. Voice clips and translations can be attached to the same keys
## later without touching the radio system. Placeholders use
## String.format: "{callsign}".

const TABLE := {
	# Ground crews
	"crew_first_report": "Lookout, {callsign}. We're at {grid}. {report}.",
	"crew_drop_on_us": "Lookout, {callsign}! That drop came right over us. We're pulling back to the road.",
	"crew_drop_close": "Lookout, {callsign}. That one was close. Watch where you put them.",
	"crew_fire_at_protect": "Lookout, {callsign}. Fire's into {place}. We've lost it here.",
	# Aircraft
	"aircraft_check_in": "Lookout, {callsign}. On station north of the valley, {load}, one load ready.",
	"aircraft_accept": "{callsign}, copy, {readback}. Turning in.",
	"aircraft_accept_short": "{callsign}, copy, {readback}. I can give you {length} metres of it. Turning in.",
	"aircraft_refuse": "{callsign}, unable, {reason}.",
	"aircraft_final": "{callsign}, on final, {seconds} seconds.",
	"aircraft_drop_away": "{callsign}, drop away.",
	"aircraft_waved_off": "{callsign}, breaking off. Still loaded, back on station in {seconds} seconds.",
	"aircraft_too_late": "{callsign}, too late, drop's away.",
	"aircraft_loaded": "{callsign}, reloaded and back on station.",
	"aircraft_back_on_station": "{callsign}, back on station, still loaded.",
	# The lookout (the player)
	"lookout_request": "{callsign}, Lookout, drop request:\n{lines}",
	"lookout_wave_off": "{callsign}, Lookout, wave off, wave off.",
	# Shift
	"shift_start": "Shift start. {briefing}",
	"shift_contained": "All units, Lookout. No open flame showing. Fire is contained.",
	"shift_lost": "All units, Lookout. Fire has reached {place}. Pull back to safety areas.",
	"shift_time_up": "All units, Lookout. End of shift. Handing over to the next lookout.",
	"shift_ended_early": "All units, Lookout. Ending shift.",
}


static func text(key: String, params: Dictionary = {}) -> String:
	if not TABLE.has(key):
		push_warning("Missing phrase key: %s" % key)
		return key
	return String(TABLE[key]).format(params)
