Radio: phrase table (`phrases.gd`), the `Radio` autoload (`radio.gd`) that
keeps the transcript, and `RadioAudio` (`radio_audio.gd`), which plays a
generated static burst and a channel tone for every message (air, ground and
lookout each have their own pitch). The drop request model and the readback
logic are plain sim code in `sim/drop_request.gd`, `sim/scooper.gd` and
`sim/shift_sim.gd`. Every message has a phrase key, so voice clips can be
added later without touching the sim.
