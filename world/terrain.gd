class_name Terrain
extends StaticBody3D
## Grey-box terrain: a flat-shaded mesh and a collider, both built from a
## sim Heightfield so what you see always matches what the sim knows. The
## fire grid is painted on through a shader (terrain.gdshader).

const FLOOR_COLOUR := Color(0.42, 0.44, 0.40)
const RIDGE_COLOUR := Color(0.66, 0.66, 0.62)
const RIVER_COLOUR := Color(0.30, 0.36, 0.42)

const TERRAIN_SHADER := preload("res://world/terrain.gdshader")

var heightfield: Heightfield
var material: ShaderMaterial


func build(hf: Heightfield, def: MapDef) -> void:
	heightfield = hf
	for child in get_children():
		child.queue_free()
	add_child(_build_mesh(hf, def))
	add_child(_build_collider(hf))


func _build_mesh(hf: Heightfield, def: MapDef) -> MeshInstance3D:
	var low := hf.min_height()
	var high := hf.max_height()
	var half := hf.half_size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)  # Flat shading: every triangle gets its own normal.
	for iz in hf.samples - 1:
		for ix in hf.samples - 1:
			var corners: Array[Vector3] = []
			for offset in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var cx: int = ix + offset.x
				var cz: int = iz + offset.y
				corners.append(Vector3(-half + cx * hf.cell_m, hf.sample(cx, cz), -half + cz * hf.cell_m))
			# Two triangles per cell, wound so the normals face up.
			for i in [0, 1, 2, 1, 3, 2]:
				var v: Vector3 = corners[i]
				st.set_color(_colour_at(v, low, high, def))
				st.add_vertex(v)
	st.generate_normals()

	material = ShaderMaterial.new()
	material.shader = TERRAIN_SHADER
	material.set_shader_parameter("map_size", hf.size_m)

	var instance := MeshInstance3D.new()
	instance.name = "TerrainMesh"
	instance.mesh = st.commit()
	instance.material_override = material
	return instance


## Paints the fire grid over the terrain. See FireView.
func set_fire_texture(tex: Texture2D) -> void:
	material.set_shader_parameter("fire_tex", tex)


func _colour_at(v: Vector3, low: float, high: float, def: MapDef) -> Color:
	if absf(v.x - Heightfield.river_x_at(def, v.z)) < 14.0:
		return RIVER_COLOUR
	return FLOOR_COLOUR.lerp(RIDGE_COLOUR, inverse_lerp(low, high, v.y))


func _build_collider(hf: Heightfield) -> CollisionShape3D:
	var shape := HeightMapShape3D.new()
	shape.map_width = hf.samples
	shape.map_depth = hf.samples
	shape.map_data = hf.heights
	var collider := CollisionShape3D.new()
	collider.name = "TerrainCollider"
	collider.shape = shape
	# HeightMapShape3D cells are 1 unit wide, so stretch them to the cell size.
	collider.scale = Vector3(hf.cell_m, 1.0, hf.cell_m)
	return collider
