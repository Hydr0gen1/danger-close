class_name Observer
extends Node3D
## The player: a forward air controller who looks, and never shoots.
## Milestone 0 is free look only. Optics, laser and relocation come next.

const EYE_HEIGHT_M := 1.7
const MOUSE_SENSITIVITY := 0.12  # Degrees per pixel.
const PITCH_LIMIT_DEG := 80.0

var _yaw_deg := 0.0    # Grid bearing: 0 is north, clockwise.
var _pitch_deg := 0.0  # Positive looks up.

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	add_to_group("observer")
	camera.position.y = EYE_HEIGHT_M
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_look()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw_deg = GridRef.wrap_deg(_yaw_deg + event.relative.x * MOUSE_SENSITIVITY)
		_pitch_deg = clampf(_pitch_deg - event.relative.y * MOUSE_SENSITIVITY, -PITCH_LIMIT_DEG, PITCH_LIMIT_DEG)
		_apply_look()
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Points the observer along a grid bearing with the given pitch.
func set_facing(bearing_deg: float, pitch_deg: float = 0.0) -> void:
	_yaw_deg = GridRef.wrap_deg(bearing_deg)
	_pitch_deg = clampf(pitch_deg, -PITCH_LIMIT_DEG, PITCH_LIMIT_DEG)
	if is_node_ready():
		_apply_look()


## Grid bearing the observer is looking along, in degrees.
func look_bearing_deg() -> float:
	return _yaw_deg


## Look elevation in degrees, positive up.
func look_elevation_deg() -> float:
	return _pitch_deg


## World position of the observer's eyes.
func eye_position() -> Vector3:
	return camera.global_position


func _apply_look() -> void:
	# Godot yaw is anticlockwise about +Y from -Z; bearings run clockwise.
	rotation_degrees.y = -_yaw_deg
	camera.rotation_degrees.x = _pitch_deg
