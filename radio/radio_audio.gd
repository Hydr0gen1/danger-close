class_name RadioAudio
extends Node
## Radio tones: a squelch click and a short tone at the start of every
## message, pitched by channel, so traffic is heard as well as read. Text
## only for now; voice clips can hang off the same phrase keys later.

const RATE := 22050
const TONES := {"air": 1250.0, "ground": 820.0}

var _players: Array[AudioStreamPlayer] = []
var _streams := {}
var _next := 0


func _ready() -> void:
	for key in TONES:
		_streams[key] = _make_chirp(TONES[key])
	_streams["lookout"] = _make_chirp(1600.0, 0.05)
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.volume_db = -12.0
		add_child(p)
		_players.append(p)
	Radio.message_posted.connect(_on_message)


func _on_message(m: Dictionary) -> void:
	var key: String = "lookout" if m.from == "Lookout" else m.channel
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams.get(key, _streams["air"])
	p.play()


## A burst of static, then a short beep that fades out.
static func _make_chirp(freq: float, beep_s: float = 0.09) -> AudioStreamWAV:
	var noise_s := 0.05
	var n := int((noise_s + beep_s) * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(freq)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		if t < noise_s:
			v = rng.randf_range(-0.35, 0.35) * (1.0 - t / noise_s)
		else:
			var bt := t - noise_s
			v = 0.5 * sin(TAU * freq * bt) * (1.0 - bt / beep_s)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
