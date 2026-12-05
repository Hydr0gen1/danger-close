class_name Transcript
extends PanelContainer
## The radio transcript: traffic scrolls as it is said, so a request reads
## like radio, not a form. Air and ground channels have their own colours.

const CHANNEL_COLOURS := {
	"air": Color(0.65, 0.85, 1.0),
	"ground": Color(1.0, 0.8, 0.45),
}
const LOOKOUT_COLOUR := Color(0.92, 0.92, 0.88)

var _text: RichTextLabel


func _ready() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = 16
	offset_top = -216
	offset_right = 760
	offset_bottom = -16
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.42)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.scroll_following = true
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("normal_font_size", 15)
	add_child(_text)
	Radio.message_posted.connect(_on_message)
	Radio.cleared.connect(func(): _text.clear())
	for m in Radio.transcript:
		_on_message(m)


func _on_message(m: Dictionary) -> void:
	var colour: Color = LOOKOUT_COLOUR if m.from == "Lookout" else CHANNEL_COLOURS.get(m.channel, LOOKOUT_COLOUR)
	var body := String(m.text).replace("[", "[lb]").replace("\n", "\n        ")
	_text.append_text("[color=#888]%s[/color] [color=#%s]%s[/color]\n" % [
		ShiftSim.format_time(m.time_s), colour.to_html(false), body])
