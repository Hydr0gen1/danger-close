extends Node
## Plays the first shift with scripted inputs and saves screenshots, so a
## change to the view can be checked without a person at the keyboard.
## Needs a display (use xvfb-run on a server):
##
##   xvfb-run -a godot --rendering-driver opengl3 res://tools/capture_playthrough.tscn -- out_dir

var out_dir := "user://captures"
var world: Node
var frame := 0
var step := 0
var wait := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: PackedScene = load("res://world/valley.tscn")
	world = scene.instantiate()
	world.show_briefing = false
	add_child(world)


func _process(_delta: float) -> void:
	frame += 1
	if wait > 0:
		wait -= 1
		return
	match step:
		0:
			# Wait for the first aircraft to check in.
			if not world.sim.aircraft[0].is_present():
				return
		1:
			_shot("01_ridge_naked_eye")
		2:
			_aim_at(world.sim.fire.head_position())
			_optic(true, 0)
			wait = 6
		3:
			_shot("02_binoculars_fire")
			_optic(true, 1)
			wait = 6
		4:
			world.observer.lase()
			wait = 4
		5:
			_shot("03_scope_rangefinder")
			# Second fix: the far end of a line across the head.
			var head: Vector2 = world.sim.fire.head_position()
			var a := head + Vector2(-60, -40)
			_aim_at(a)
			wait = 3
		6:
			world.observer.lase()
			_aim_at(world.sim.fire.head_position() + Vector2(60, -40))
			wait = 3
		7:
			world.observer.lase()
			_optic(false, 0)
			world._open_radio()
			var panel: RadioPanel = world.radio_panel
			panel._fixes.select(1)
			panel._fill_where()
			panel._fixes.select(0)
			panel._fill_line()
			panel._fill_people()
			panel._edits[5].text = "water, close work"
			world.map_board.toggle()
			world._sync_mouse()
			wait = 6
		8:
			_shot("04_radio_panel_and_map")
			world.radio_panel._send()
			world.radio_panel.close()
			world.map_board.visible = false
			world._sync_mouse()
			wait = 4
		9:
			_shot("04b_readback_prompt")
			var e: Dictionary = world.sim.active_request(0)
			if e.is_empty():
				push_error("Request was not accepted")
				get_tree().quit(1)
				return
			if e.readback_error_line != 0:
				world.sim.correct_line(e.readback_error_line, 0)
			world.sim.readback_good(0)
			world.time_scale = 8.0
			wait = 2
		10:
			var s: Scooper = world.sim.aircraft[0]
			if s.on_final and not s.cleared:
				world.time_scale = 1.0
				_shot("04c_final_prompt")
				world.sim.line_clear(0)
				world.time_scale = 8.0
			if s.state == Scooper.State.DROPPING:
				world.time_scale = 1.0
				_aim_at(Vector2(s.position.x, s.position.z), s.position.y)
				_optic(true, 0)
				wait = 4
			else:
				return
		11:
			_shot("05_drop_binoculars")
			world.time_scale = 8.0
			wait = 60
		12:
			world.time_scale = 1.0
			_aim_at(world.sim.fire.head_position())
			_optic(true, 1)
			wait = 6
		13:
			_shot("06_after_drop_scope")
			_optic(false, 0)
			world.debug_overlay.visible = true
			world.map_board.toggle()
			world._sync_mouse()
			wait = 4
		14:
			_shot("07_map_debug_truth")
			world.map_board.visible = false
			world._sync_mouse()
			world.debug_overlay.visible = false
			world.sim.end_early()
			wait = 4
		15:
			world._ended_timer = 0.01
			wait = 6
		16:
			_shot("08_debrief")
			get_tree().quit()
	step += 1


func _aim_at(p: Vector2, y: float = INF) -> void:
	var eye: Vector3 = world.observer.eye_position()
	var target := Vector3(p.x, world.heightfield.height_at(p.x, p.y) + 2.0 if y == INF else y, p.y)
	world.observer.set_facing(GridRef.bearing_deg(eye, target), GridRef.elevation_deg(eye, target))


func _optic(on: bool, index: int) -> void:
	world.observer.optic_index = index
	world.observer._set_optic(on)


func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, name])
	print("saved ", name)
