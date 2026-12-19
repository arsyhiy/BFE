extends Node3D

@export_group("World")
@export var tree_scene: PackedScene
@export var forest_size: float = 5000.0
@export var chunk_size: float = 100.0
@export var load_radius: int = 2
@export var tree_count: int = 800 # Деревьев на чанк, не на всю карту
@export var world_seed: int = 731

@export_group("Forest")
@export var min_scale: float = 0.7
@export var max_scale: float = 1.3
@export var min_tree_distance: float = 3.0
@export var generation_budget_usec: int = 2500

@export_group("Terrain")
@export var terrain_subdivisions: int = 16
@export var height_amplitude: float = 4.0
@export var noise_frequency: float = 0.04
@export var show_terrain: bool = true
@export var terrain_height_offset: float = 5.0

@export_group("Player Spawning")
@export var auto_spawn_player: bool = true
@export var player_spawn_height: float = 3.0
@export var player_spawn_position: Vector2 = Vector2.ZERO
@export var player_spawn_radius: float = 7.0

var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var detail_noise := FastNoiseLite.new()
var player_node: CharacterBody3D
var player_positioned := false

var path_points := [
	Vector2(-30, -20),
	Vector2(-15, -5),
	Vector2(0, 0),
	Vector2(15, 5),
	Vector2(30, 20)
]

var loaded_chunks: Dictionary = {}
var loading_chunks: Dictionary = {}
var pending_loads: Array[Vector2i] = []
var desired_chunks: Dictionary = {}
var active_generation: Dictionary = {}
var current_player_chunk := Vector2i(999999, 999999)
var update_timer := 0.0

var tree_mesh: Mesh
var tree_source_basis := Basis()
var tree_source_origin := Vector3.ZERO

func _ready() -> void:
	rng.seed = world_seed
	setup_noise()
	prepare_tree_source()
	player_node = find_player_recursive(get_tree().current_scene)
	if is_instance_valid(player_node):
		player_node.process_mode = Node.PROCESS_MODE_DISABLED
	call_deferred("initialize_streaming")

func initialize_streaming() -> void:
	player_node = find_player_recursive(get_tree().current_scene)
	if is_instance_valid(player_node):
		player_node.set_physics_process(false)
	update_streaming(true)
	call_deferred("position_player_when_chunk_ready")
	print("Мир: ", forest_size, "x", forest_size, " м; чанки: ", get_chunk_count_per_side(), "x", get_chunk_count_per_side())

func position_player_when_chunk_ready() -> void:
	var spawn_chunk := get_chunk_coord(Vector3(player_spawn_position.x, 0.0, player_spawn_position.y))
	while not loaded_chunks.has(spawn_chunk):
		process_generation_queue()
		await get_tree().process_frame
	await get_tree().physics_frame
	if is_instance_valid(player_node):
		position_player_on_terrain()
		player_node.process_mode = Node.PROCESS_MODE_INHERIT
		player_node.velocity = Vector3.ZERO
		print("Collision terrain готова, игрок активирован")

func _process(delta: float) -> void:
	if not is_instance_valid(player_node):
		player_node = find_player_recursive(get_tree().current_scene)
		if not player_node:
			return

	update_timer -= delta
	var player_chunk := get_chunk_coord(player_node.global_position)
	if player_chunk != current_player_chunk or update_timer <= 0.0:
		update_streaming(false)
		update_timer = 0.2

	process_generation_queue()

func setup_noise() -> void:
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = noise_frequency
	noise.seed = world_seed
	detail_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	detail_noise.frequency = 0.08
	detail_noise.seed = world_seed + 1

func get_height(x: float, z: float) -> float:
	var main_h := noise.get_noise_2d(x, z) * height_amplitude
	var detail_h := detail_noise.get_noise_2d(x, z) * 0.5
	var ravine := noise.get_noise_2d(x * 1.8, z * 1.8)
	if ravine < -0.3:
		main_h -= (absf(ravine) - 0.3) * 3.0

	for i in range(path_points.size() - 1):
		if distance_to_segment(Vector2(x, z), path_points[i], path_points[i + 1]) < 2.5:
			main_h -= 0.4
			break

	return main_h + detail_h + terrain_height_offset

func distance_to_segment(point: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((point - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return point.distance_to(a + ab * t)

func get_chunk_count_per_side() -> int:
	return maxi(1, ceili(forest_size / chunk_size))

func get_chunk_coord(world_position: Vector3) -> Vector2i:
	var half_size := forest_size * 0.5
	var x := floori((world_position.x + half_size) / chunk_size)
	var z := floori((world_position.z + half_size) / chunk_size)
	var last := get_chunk_count_per_side() - 1
	return Vector2i(clampi(x, 0, last), clampi(z, 0, last))

func chunk_origin(coord: Vector2i) -> Vector2:
	var half_size := forest_size * 0.5
	return Vector2(-half_size + coord.x * chunk_size, -half_size + coord.y * chunk_size)

func update_streaming(force: bool) -> void:
	if not is_instance_valid(player_node):
		return

	var player_chunk := get_chunk_coord(player_node.global_position)
	if not force and player_chunk == current_player_chunk:
		return
	current_player_chunk = player_chunk
	desired_chunks.clear()

	var side := get_chunk_count_per_side()
	for z in range(player_chunk.y - load_radius, player_chunk.y + load_radius + 1):
		for x in range(player_chunk.x - load_radius, player_chunk.x + load_radius + 1):
			if x >= 0 and z >= 0 and x < side and z < side:
				desired_chunks[Vector2i(x, z)] = true

	for coord in loaded_chunks.keys():
		if not desired_chunks.has(coord):
			unload_chunk(coord)

	for coord in pending_loads.duplicate():
		if not desired_chunks.has(coord):
			pending_loads.erase(coord)

	for coord in desired_chunks.keys():
		if not loaded_chunks.has(coord) and not loading_chunks.has(coord) and not pending_loads.has(coord):
			pending_loads.append(coord)

func process_generation_queue() -> void:
	if active_generation.is_empty():
		while not pending_loads.is_empty():
			var coord: Vector2i = pending_loads.pop_front()
			if desired_chunks.has(coord):
				start_chunk_generation(coord)
				break
	if active_generation.is_empty():
		return

	var started_at := Time.get_ticks_usec()
	var points: Array = active_generation["points"]
	var grid: Dictionary = active_generation["grid"]
	var local_rng: RandomNumberGenerator = active_generation["rng"]
	var origin: Vector2 = active_generation["origin"]
	var attempts: int = active_generation["attempts"]
	var max_attempts: int = active_generation["max_attempts"]
	var target: int = active_generation["target"]
	var cell_size := min_tree_distance / sqrt(2.0)

	while points.size() < target and attempts < max_attempts:
		attempts += 1
		var candidate := Vector2(
			local_rng.randf_range(origin.x, origin.x + chunk_size),
			local_rng.randf_range(origin.y, origin.y + chunk_size)
		)
		var cell := grid_cell(candidate, cell_size)
		var valid := true
		for offset_x in range(-2, 3):
			for offset_z in range(-2, 3):
				var neighbor_cell := cell + Vector2i(offset_x, offset_z)
				if not grid.has(neighbor_cell):
					continue
				for existing in grid[neighbor_cell]:
					if candidate.distance_to(existing) < min_tree_distance:
						valid = false
						break
				if not valid:
					break
			if not valid:
				break

		if valid and not is_tree_excluded(candidate):
			points.append(candidate)
			if not grid.has(cell):
				grid[cell] = []
			grid[cell].append(candidate)

		if Time.get_ticks_usec() - started_at >= generation_budget_usec:
			break

	active_generation["points"] = points
	active_generation["grid"] = grid
	active_generation["attempts"] = attempts
	if points.size() >= target or attempts >= max_attempts:
		finish_chunk_generation()

func start_chunk_generation(coord: Vector2i) -> void:
	var chunk := create_terrain_chunk(coord)
	add_child(chunk)
	loaded_chunks[coord] = chunk
	loading_chunks[coord] = true
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = chunk_seed(coord)
	active_generation = {
		"coord": coord,
		"chunk": chunk,
		"origin": chunk_origin(coord),
		"points": [],
		"grid": {},
		"rng": local_rng,
		"attempts": 0,
		"max_attempts": maxi(tree_count * 30, 1000),
		"target": tree_count
	}

func finish_chunk_generation() -> void:
	var coord: Vector2i = active_generation["coord"]
	var chunk: Node3D = active_generation["chunk"]
	var points: Array = active_generation["points"]
	if is_instance_valid(chunk) and desired_chunks.has(coord):
		create_forest_multimesh(chunk, points, active_generation["rng"])
	loading_chunks.erase(coord)
	active_generation.clear()
	print("Чанк ", coord, " готов. Деревьев: ", points.size())

func unload_chunk(coord: Vector2i) -> void:
	if active_generation.get("coord", Vector2i(-1, -1)) == coord:
		active_generation.clear()
	loading_chunks.erase(coord)
	var chunk: Node3D = loaded_chunks.get(coord)
	if is_instance_valid(chunk):
		chunk.queue_free()
	loaded_chunks.erase(coord)

func chunk_seed(coord: Vector2i) -> int:
	return world_seed + coord.x * 92837111 + coord.y * 689287499

func grid_cell(point: Vector2, cell_size: float) -> Vector2i:
	return Vector2i(floori(point.x / cell_size), floori(point.y / cell_size))

func is_tree_excluded(point: Vector2) -> bool:
	if point.distance_to(player_spawn_position) < player_spawn_radius:
		return true
	for i in range(path_points.size() - 1):
		if distance_to_segment(point, path_points[i], path_points[i + 1]) < 3.0:
			return true
	return false

func prepare_tree_source() -> void:
	if not tree_scene:
		push_error("ForestGeneration: не назначена сцена дерева")
		return
	var template := tree_scene.instantiate()
	var mesh_instance := find_mesh_instance(template)
	if mesh_instance:
		tree_mesh = mesh_instance.mesh
		tree_source_basis = mesh_instance.transform.basis
		tree_source_origin = mesh_instance.transform.origin
	template.free()
	if tree_mesh == null:
		push_error("ForestGeneration: в сцене дерева нет MeshInstance3D")

func find_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for child in node.get_children():
		var found := find_mesh_instance(child)
		if found:
			return found
	return null

func create_terrain_chunk(coord: Vector2i) -> Node3D:
	var chunk := Node3D.new()
	chunk.name = "Chunk_%d_%d" % [coord.x, coord.y]
	chunk.position = Vector3.ZERO
	if not show_terrain:
		return chunk

	var origin := chunk_origin(coord)
	var subdivisions := maxi(terrain_subdivisions, 2)
	var step := chunk_size / float(subdivisions)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(subdivisions):
		for x in range(subdivisions):
			var x0 := origin.x + x * step
			var x1 := x0 + step
			var z0 := origin.y + z * step
			var z1 := z0 + step
			st.add_vertex(Vector3(x0, get_height(x0, z0), z0))
			st.add_vertex(Vector3(x0, get_height(x0, z1), z1))
			st.add_vertex(Vector3(x1, get_height(x1, z0), z0))
			st.add_vertex(Vector3(x1, get_height(x1, z0), z0))
			st.add_vertex(Vector3(x0, get_height(x0, z1), z1))
			st.add_vertex(Vector3(x1, get_height(x1, z1), z1))
	st.index()
	st.generate_normals()
	var mesh := st.commit()
	if mesh == null:
		return chunk

	var terrain_material := StandardMaterial3D.new()
	terrain_material.albedo_color = Color(0.3, 0.5, 0.15)
	terrain_material.roughness = 0.9
	terrain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	mesh_instance.mesh = mesh
	mesh_instance.material_override = terrain_material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	chunk.add_child(mesh_instance)

	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	body.collision_layer = 1
	body.collision_mask = 2
	var collision := CollisionShape3D.new()
	collision.name = "TerrainCollisionShape"
	collision.shape = mesh.create_trimesh_shape()
	if collision.shape == null:
		push_error("Не удалось создать collision для чанка " + str(coord))
	else:
		body.add_child(collision)
		chunk.add_child(body)
	return chunk

func create_forest_multimesh(chunk: Node3D, points: Array, local_rng: RandomNumberGenerator) -> void:
	if tree_mesh == null:
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = tree_mesh
	multimesh.instance_count = points.size()
	var forest := MultiMeshInstance3D.new()
	forest.name = "ForestTrees"
	forest.multimesh = multimesh
	for i in range(points.size()):
		var point: Vector2 = points[i]
		var scale_factor := local_rng.randf_range(min_scale, max_scale)
		var rotation := local_rng.randf_range(0.0, TAU)
		var tree_basis := Basis(Vector3.UP, rotation).scaled(Vector3.ONE * scale_factor)
		var instance_basis := tree_basis * tree_source_basis
		var instance_origin := Vector3(point.x, get_height(point.x, point.y), point.y) + tree_basis * tree_source_origin
		multimesh.set_instance_transform(i, Transform3D(instance_basis, instance_origin))
	chunk.add_child(forest)

func find_and_position_player() -> void:
	if not auto_spawn_player or player_positioned:
		return
	player_node = find_player_recursive(get_tree().current_scene)
	if not player_node:
		return
	position_player_on_terrain()

func find_player_recursive(node: Node) -> CharacterBody3D:
	if node is CharacterBody3D and node.name == "player":
		return node
	for child in node.get_children():
		var result := find_player_recursive(child)
		if result:
			return result
	return null

func position_player_on_terrain() -> void:
	var spawn_x := player_spawn_position.x
	var spawn_z := player_spawn_position.y
	var local_position := Vector3(spawn_x, get_height(spawn_x, spawn_z) + player_spawn_height, spawn_z)
	player_node.global_position = to_global(local_position)
	player_node.velocity = Vector3.ZERO
	player_positioned = true
	print("Игрок установлен на высоте: ", local_position.y)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F5:
		player_positioned = false
		find_and_position_player()
