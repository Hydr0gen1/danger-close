extends Node3D
## The shift world: loads a shift, builds the valley from its map, runs
## the headless ShiftSim and mirrors it in 3D. The sim is authoritative;
## everything here reads its state.

const OBSERVER_SCENE := preload("res://player/observer.tscn")
const BOX_COLOUR := Color(0.6, 0.6, 0.58)
const TIME_SCALES := [1.0, 2.0, 4.0, 8.0]

@export var shift: ShiftDef = preload("res://data/shifts/first_smoke.tres")
## Show the briefing card and hold the clock until it is dismissed.
@export var show_briefing := true

var map: MapDef
var heightfield: Heightfield
var sim: ShiftSim
var observer: Observer
## Named places for the map board: [{name, pos (Vector2 world x, z)}].
var landmarks: Array[Dictionary] = []
var time_scale := 1.0
var paused := false

var _scale_index := 0
var _started := false
var _ended_timer := -1.0

@onready var terrain: Terrain = $Terrain
@onready var props: Node3D = $Props
@onready var debug_overlay: CanvasLayer = $DebugOverlay
@onready var ui: CanvasLayer = $UI
@onready var optic_overlay: OpticOverlay = $UI/OpticOverlay
@onready var transcript: Transcript = $UI/Transcript
@onready var hud: ShiftHud = $UI/ShiftHud
@onready var map_board: MapBoard = $UI/MapBoard
@onready var radio_panel: RadioPanel = $UI/RadioPanel
@onready var debrief: DebriefScreen = $UI/Debrief


func _ready() -> void:
	add_to_group("shift_world")
	map = shift.map
	Radio.clear()
	Notebook.clear()
	sim = ShiftSim.new(shift)
	heightfield = sim.hf
	sim.radio_message.connect(Radio.post)
	sim.ended.connect(_on_shift_ended)
	terrain.build(heightfield, map)
	_place_greybox_props()
	_spawn_observer()

	var fire_view := FireView.new()
	fire_view.name = "FireView"
	add_child(fire_view)
	fire_view.setup(sim.fire, heightfield, terrain)
	for s in sim.aircraft:
		var v := ScooperView.new()
		add_child(v)
		v.setup(s)
	for c in sim.crews:
		var cv := CrewView.new()
		add_child(cv)
		cv.setup(c, heightfield)
	var radio_audio := RadioAudio.new()
	radio_audio.name = "RadioAudio"
	add_child(radio_audio)

	optic_overlay.setup(observer)
	hud.world = self
	map_board.world = self
	map_board.build(heightfield, map)
	radio_panel.world = self
	radio_panel.closed.connect(_on_panel_closed)
	debrief.restart_requested.connect(func(): get_tree().reload_current_scene())

	if show_briefing:
		hud.show_briefing(shift)
		paused = true
	else:
		_start()


func _start() -> void:
	_started = true
	paused = false
	hud.show_help(false)
	Radio.post({"time_s": 0.0, "channel": "air", "from": "Lookout", "key": "shift_start",
		"text": Phrases.text("shift_start", {"briefing": shift.briefing})})


func _process(delta: float) -> void:
	if _started and not paused:
		sim.advance(delta * time_scale)
	if _ended_timer > 0.0:
		_ended_timer -= delta
		if _ended_timer <= 0.0:
			_close_panels()
			transcript.visible = false
			debrief.show_debrief(Debrief.build(sim))


func _unhandled_input(event: InputEvent) -> void:
	if debrief.visible:
		return
	if not _started:
		if event.is_action_pressed("help") or event.is_action_pressed("ui_accept"):
			_start()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("radio_panel") and not radio_panel.visible:
		_open_radio()
	elif event.is_action_pressed("map_board"):
		map_board.toggle()
		_sync_mouse()
	elif event.is_action_pressed("wave_off"):
		sim.wave_off()
	elif event.is_action_pressed("readback_good"):
		sim.readback_good()
	elif event.is_action_pressed("line_clear"):
		sim.line_clear()
	elif event.is_action_pressed("flag_line_2"):
		sim.correct_line(2)
	elif event.is_action_pressed("flag_line_3"):
		sim.correct_line(3)
	elif event.is_action_pressed("flag_line_4"):
		sim.correct_line(4)
	elif event.is_action_pressed("time_scale"):
		_scale_index = (_scale_index + 1) % TIME_SCALES.size()
		time_scale = TIME_SCALES[_scale_index]
	elif event.is_action_pressed("pause"):
		paused = not paused
	elif event.is_action_pressed("help"):
		hud.show_help(not hud.is_help_visible())
	elif event.is_action_pressed("end_shift"):
		sim.end_early()
	elif event.is_action_pressed("ui_cancel") and map_board.visible:
		map_board.visible = false
		_sync_mouse()
		get_viewport().set_input_as_handled()


## True when the F3 ground-truth overlay is on.
func debug_visible() -> bool:
	return debug_overlay.visible


func _open_radio() -> void:
	radio_panel.open()
	_sync_mouse()


func _on_panel_closed() -> void:
	_sync_mouse()


func _close_panels() -> void:
	radio_panel.close()
	map_board.visible = false
	_sync_mouse()


## Panels need the mouse; free look needs it captured.
func _sync_mouse() -> void:
	var panel_open := radio_panel.visible or map_board.visible
	observer.input_enabled = not panel_open
	if panel_open and observer.optic_active:
		observer._set_optic(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if panel_open else Input.MOUSE_MODE_CAPTURED


func _on_shift_ended(_outcome: int) -> void:
	_ended_timer = 3.0


func _spawn_observer() -> void:
	observer = OBSERVER_SCENE.instantiate()
	add_child(observer)
	observer.global_position = heightfield.ground_point(map.observer_spawn.x, map.observer_spawn.y)
	observer.set_facing(map.observer_facing_deg, -6.0)
	observer.set_clock(func(): return sim.time_s)


## A few boxes for scale: a small town on the valley floor, a bridge over
## the river and a farm. Placement is fixed by the map seed.
func _place_greybox_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map.terrain_seed

	var town_z := -250.0
	var town_x := Heightfield.river_x_at(map, town_z) + 160.0
	for i in 14:
		var size := Vector3(rng.randf_range(8, 16), rng.randf_range(5, 11), rng.randf_range(8, 16))
		var x := town_x + rng.randf_range(-90, 90)
		var z := town_z + rng.randf_range(-90, 90)
		_add_box("Building%d" % i, x, z, size, rng.randf_range(0, 90))
	landmarks.append({"name": "Town", "pos": Vector2(town_x, town_z)})

	var bridge_z := 150.0
	_add_box("Bridge", Heightfield.river_x_at(map, bridge_z), bridge_z, Vector3(70, 3, 8), 0.0, 1.0)
	landmarks.append({"name": "Bridge", "pos": Vector2(Heightfield.river_x_at(map, bridge_z), bridge_z)})

	var farm_z := 520.0
	var farm_x := Heightfield.river_x_at(map, farm_z) - 120.0
	_add_box("Farmhouse", farm_x, farm_z, Vector3(12, 6, 9), 20.0)
	_add_box("Barn", farm_x + 30.0, farm_z + 12.0, Vector3(22, 8, 12), 20.0)
	landmarks.append({"name": "Farm", "pos": Vector2(farm_x, farm_z)})


func _add_box(box_name: String, x: float, z: float, size: Vector3, yaw_deg: float, lift: float = 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = BOX_COLOUR
	material.roughness = 1.0
	mesh.material = material
	var box := MeshInstance3D.new()
	box.name = box_name
	box.mesh = mesh
	props.add_child(box)
	box.position = Vector3(x, heightfield.height_at(x, z) + size.y * 0.5 + lift, z)
	box.rotation_degrees.y = yaw_deg
