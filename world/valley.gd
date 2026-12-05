extends Node3D
## The mission world for Milestone 0: loads a map definition, generates
## the valley, dresses it with grey boxes and puts the observer on the
## ridge.

const OBSERVER_SCENE := preload("res://player/observer.tscn")
const BOX_COLOUR := Color(0.6, 0.6, 0.58)

@export var map: MapDef = preload("res://data/maps/valley_greybox.tres")

var heightfield: Heightfield
var observer: Observer

@onready var terrain: Terrain = $Terrain
@onready var props: Node3D = $Props


func _ready() -> void:
	GridRef.set_origin(map.origin_easting, map.origin_northing)
	heightfield = Heightfield.generate_valley(map)
	terrain.build(heightfield, map)
	_place_greybox_props()
	_spawn_observer()


func _spawn_observer() -> void:
	observer = OBSERVER_SCENE.instantiate()
	add_child(observer)
	observer.global_position = heightfield.ground_point(map.observer_spawn.x, map.observer_spawn.y)
	observer.set_facing(map.observer_facing_deg, -6.0)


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

	var bridge_z := 150.0
	_add_box("Bridge", Heightfield.river_x_at(map, bridge_z), bridge_z, Vector3(70, 3, 8), 0.0, 1.0)

	var farm_z := 520.0
	var farm_x := Heightfield.river_x_at(map, farm_z) - 120.0
	_add_box("Farmhouse", farm_x, farm_z, Vector3(12, 6, 9), 20.0)
	_add_box("Barn", farm_x + 30.0, farm_z + 12.0, Vector3(22, 8, 12), 20.0)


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
