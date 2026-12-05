class_name Observer
extends Node3D
## The player: a wildfire lookout on the ridge. Looks, measures and talks;
## never touches the fire.
##
## Hold the optic button to raise binoculars or the spotting scope, and
## scroll to change magnification. The rangefinder (lase) measures bearing
## and range to whatever is under the centre of the view and writes a fix
## in the Notebook with a worked-out grid reference.

signal fix_taken(fix: Dictionary)
signal optic_changed(active: bool, magnification: float, name: String)

const EYE_HEIGHT_M := 1.7
const MOUSE_SENSITIVITY := 0.12  # Degrees per pixel at 1x.
const PITCH_LIMIT_DEG := 80.0
const BASE_FOV_DEG := 70.0
const RANGEFINDER_MAX_M := 5000.0
## Magnifications and the instrument each one belongs to.
const OPTICS := [
	{"name": "Binoculars", "mag": 8.0},
	{"name": "Spotting scope", "mag": 20.0},
	{"name": "Spotting scope", "mag": 40.0},
]
## Hand sway with binoculars, in degrees at the eyepiece.
const SWAY_DEG := 0.04

var optic_active := false
var optic_index := 0
## When false the observer ignores look input (a panel has the mouse).
var input_enabled := true

var _yaw_deg := 0.0    # Grid bearing: 0 is north, clockwise.
var _pitch_deg := 0.0  # Positive looks up.
var _lase_requested := false
var _sway_t := 0.0
var _sim_time_fn: Callable = func(): return 0.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	add_to_group("observer")
	camera.position.y = EYE_HEIGHT_M
	camera.fov = BASE_FOV_DEG
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_look()


## Lets fixes carry the shift clock.
func set_clock(fn: Callable) -> void:
	_sim_time_fn = fn


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENSITIVITY / magnification()
		_yaw_deg = GridRef.wrap_deg(_yaw_deg + event.relative.x * sens)
		_pitch_deg = clampf(_pitch_deg - event.relative.y * sens, -PITCH_LIMIT_DEG, PITCH_LIMIT_DEG)
		_apply_look()
	elif event.is_action_pressed("optic"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_set_optic(true)
	elif event.is_action_released("optic"):
		_set_optic(false)
	elif optic_active and event.is_action_pressed("optic_zoom_in"):
		optic_index = mini(optic_index + 1, OPTICS.size() - 1)
		_set_optic(true)
	elif optic_active and event.is_action_pressed("optic_zoom_out"):
		optic_index = maxi(optic_index - 1, 0)
		_set_optic(true)
	elif event.is_action_pressed("lase") or (optic_active and event is InputEventMouseButton \
			and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		_lase_requested = true
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	_sway_t += delta
	if optic_active and optic_index == 0:
		_apply_look()


func _physics_process(_delta: float) -> void:
	if _lase_requested:
		_lase_requested = false
		lase()


## Current magnification: 1 with the naked eye.
func magnification() -> float:
	return OPTICS[optic_index].mag if optic_active else 1.0


func optic_name() -> String:
	return OPTICS[optic_index].name if optic_active else "Naked eye"


func _set_optic(active: bool) -> void:
	optic_active = active
	var mag := magnification()
	# Magnification narrows the view: tan(fov/2) shrinks by the power.
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(BASE_FOV_DEG) * 0.5) / mag))
	_apply_look()
	optic_changed.emit(active, mag, optic_name())


## Measures bearing and range to the point under the centre of the view
## and writes a fix. Returns the fix, or {} when nothing was hit.
func lase() -> Dictionary:
	var from := camera.global_position
	var dir := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * RANGEFINDER_MAX_M)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var fix := {"time_s": _sim_time_fn.call(), "hit": not hit.is_empty()}
	if hit.is_empty():
		fix_taken.emit(fix)
		return {}
	var p: Vector3 = hit.position
	fix["world"] = p
	fix["grid"] = GridRef.world_to_grid(p, 8)
	fix["bearing_deg"] = GridRef.bearing_deg(from, p)
	fix["range_m"] = GridRef.slant_range_m(from, p)
	fix["elevation_deg"] = GridRef.elevation_deg(from, p)
	Notebook.add_fix(fix)
	fix_taken.emit(fix)
	return fix


## Points the observer along a grid bearing with the given pitch.
func set_facing(bearing_deg: float, pitch_deg: float = 0.0) -> void:
	_yaw_deg = GridRef.wrap_deg(bearing_deg)
	_pitch_deg = clampf(pitch_deg, -PITCH_LIMIT_DEG, PITCH_LIMIT_DEG)
	if is_node_ready():
		_apply_look()


## Grid bearing the observer is looking along, in degrees.
func look_bearing_deg() -> float:
	return GridRef.wrap_deg(-camera.global_rotation_degrees.y)


## Look elevation in degrees, positive up.
func look_elevation_deg() -> float:
	return camera.rotation_degrees.x


## World position of the observer's eyes.
func eye_position() -> Vector3:
	return camera.global_position


func _apply_look() -> void:
	var sway_yaw := 0.0
	var sway_pitch := 0.0
	if optic_active and optic_index == 0:
		sway_yaw = SWAY_DEG * sin(_sway_t * 1.3) + SWAY_DEG * 0.5 * sin(_sway_t * 3.1)
		sway_pitch = SWAY_DEG * 0.8 * sin(_sway_t * 1.7 + 1.0)
	# Godot yaw is anticlockwise about +Y from -Z; bearings run clockwise.
	rotation_degrees.y = -(_yaw_deg + sway_yaw)
	camera.rotation_degrees.x = _pitch_deg + sway_pitch
