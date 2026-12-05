extends Node
## Autoload "Radio": the transcript of everything said on the channels.
## Messages are pure data: {time_s, channel, from, key, text}. The UI and
## (later) audio listen to [signal message_posted] and never reach into the
## sim.

signal message_posted(msg: Dictionary)
signal cleared

var transcript: Array[Dictionary] = []


func post(msg: Dictionary) -> void:
	transcript.append(msg)
	message_posted.emit(msg)


func clear() -> void:
	transcript.clear()
	cleared.emit()
