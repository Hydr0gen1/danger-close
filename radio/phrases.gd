class_name Phrases
extends RefCounted
## Every radio message carries a phrase key, and its text comes from this
## table. Voice clips and translations can be attached to the same keys
## later without touching the radio system. Placeholders use
## String.format: "{callsign}".

const TABLE := {
	# Ground crews
	"crew_first_report": "Lookout, {callsign}. We're at {grid}. {report}.",
	"crew_fire_far": "Lookout, {callsign}. Fire's about {distance} metres {dir} of us and still running.",
	"crew_fire_closing": "Lookout, {callsign}. It's closing on us, {distance} metres {dir} now. We could use some water in front of it.",
	"crew_fire_close": "Lookout, {callsign}! Fire inside {distance} metres, {dir} of us. We need a line between us and the head, now!",
	"crew_pulling_back": "Lookout, {callsign}. Too hot here, we're pulling back to {grid}.",
	"crew_drop_on_us": "Lookout, {callsign}! That drop came right over us! We're pulling back.",
	"crew_drop_close": "Lookout, {callsign}. That one was close to us. Watch where you put them.",
	"crew_good_drop": "Lookout, {callsign}. Good drop, that's knocked the head down.",
	"crew_good_drop_close": "Lookout, {callsign}. Good drop, that's knocked the head down. Bit close to us, mind.",
	"crew_drop_missed": "Lookout, {callsign}. That water missed, it went in about {distance} metres {dir} of the fire.",
	"crew_drop_on_flames": "Lookout, {callsign}. That landed on the flames, it's just steaming. Needs to go ahead of it.",
	"crew_wind_shift": "Lookout, {callsign}. Wind's come round, the head's turning {to}.",
	"crew_fire_at_protect": "Lookout, {callsign}. Fire's into {place}. We've lost it here.",
	# Dispatch
	"dispatch_wind_warning": "All units, {dispatch}. Wind expected to swing round to the {dir}, {speed} metres a second, in about {seconds} seconds.",
	"dispatch_wind_now": "All units, {dispatch}. Wind now from the {dir}, {speed} metres a second.",
	# Aircraft
	"aircraft_check_in": "Lookout, {callsign}. Checking in from the {from}, {load}, one load ready, {time}.",
	"aircraft_readback": "{callsign}, reading back: {readback}.",
	"aircraft_readback_short": "{callsign}, reading back: {readback}. I can only give you {length} metres of it.",
	"aircraft_readback_corrected": "{callsign}, correction copied. Reading back: {readback}.",
	"aircraft_line_matches": "{callsign}, line {line} is what I read back. Confirm readback good?",
	"aircraft_confirm_readback": "{callsign}, still holding. Confirm readback?",
	"aircraft_turning_in": "{callsign}, turning in.",
	"aircraft_refuse": "{callsign}, unable, {reason}.",
	"aircraft_final": "{callsign}, on final, {seconds} seconds. Request line clear.",
	"aircraft_cleared": "{callsign}, cleared.",
	"aircraft_not_on_final": "{callsign}, not on final yet, stand by.",
	"aircraft_go_around": "{callsign}, no clearance, going around.",
	"aircraft_drop_away": "{callsign}, drop away.",
	"aircraft_waved_off": "{callsign}, breaking off. Still loaded, back on station in {seconds} seconds.",
	"aircraft_cancelled": "{callsign}, copy, cancelling. Holding, still loaded.",
	"aircraft_too_late": "{callsign}, too late, drop's away.",
	"aircraft_loaded": "{callsign}, reloaded and back on station.",
	"aircraft_back_on_station": "{callsign}, back on station, still loaded.",
	"aircraft_bingo": "{callsign}, that's my time. Heading home, good luck.",
	# The lookout (the player)
	"lookout_request": "{callsign}, Lookout, drop request:   {lines}",
	"lookout_readback_good": "{callsign}, Lookout, readback good.",
	"lookout_correction": "{callsign}, Lookout, correction, line {line}: {text}.",
	"lookout_line_clear": "{callsign}, Lookout, line clear.",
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
