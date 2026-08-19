class_name BoardVisualizer
extends Node3D

# Party-board look: a single ribbon of rounded stone pavers over bright grass, color-coded per tile
# type (blue = normal, green = good event, red = bad event, gold = goal) with little walkway
# connectors bridging each gap — no directional pieces to orient, since every paver looks the same
# from any angle.
const PAVER_RADIUS: float = 1.55
const PAVER_HEIGHT: float = 0.3
const DISC_RADIUS: float = 1.15
const DISC_HEIGHT: float = 0.16
const CONNECTOR_WIDTH: float = 1.8
const CONNECTOR_HEIGHT: float = 0.26
const GROUND_MARGIN: float = 40.0

# Terrain: a heightmapped grid rather than a flat slab. It stays perfectly flat under the path
# (TERRAIN_FLATTEN_RADIUS covers the widest paver/connector) and blends up to full rolling-hill
# noise height over TERRAIN_BLEND_WIDTH beyond that, so the pavers never float or clip.
const TERRAIN_CELL_SIZE: float = 4.0
const TERRAIN_HILL_AMPLITUDE: float = 3.2
const TERRAIN_HILL_FREQUENCY: float = 0.05
const TERRAIN_FLATTEN_RADIUS: float = 3.6
const TERRAIN_BLEND_WIDTH: float = 6.0

const GRASS_TEXTURE_SIZE: int = 256
const GRASS_TEXTURE_WORLD_SIZE: float = 9.0 # world units before the texture repeats

const GRASS_COLOR := Color(0.36, 0.72, 0.32)
const GRASS_BLOTCH_COLORS: Array[Color] = [Color(0.42, 0.78, 0.36), Color(0.30, 0.64, 0.28), Color(0.46, 0.80, 0.40), Color(0.27, 0.58, 0.26)]
const PAVER_COLOR := Color(0.88, 0.86, 0.80)
const START_COLOR := Color(0.96, 0.94, 0.88)
const NORMAL_COLOR := Color(0.25, 0.55, 0.95)
const GOOD_EVENT_COLOR := Color(0.30, 0.80, 0.40)
const BAD_EVENT_COLOR := Color(0.90, 0.25, 0.25)
const GOAL_COLOR := Color(1.0, 0.82, 0.15)

const BUSH_COLORS: Array[Color] = [Color(0.22, 0.60, 0.28), Color(0.28, 0.68, 0.32), Color(0.18, 0.52, 0.24)]
const TREE_CANOPY_COLORS: Array[Color] = [Color(0.20, 0.56, 0.26), Color(0.16, 0.48, 0.24)]
const TRUNK_COLOR := Color(0.45, 0.30, 0.18)
const ROCK_COLOR := Color(0.62, 0.60, 0.58)
const FLOWER_COLORS: Array[Color] = [Color(0.95, 0.35, 0.55), Color(0.98, 0.80, 0.20), Color(0.95, 0.95, 0.98), Color(0.95, 0.55, 0.20)]
const CLOUD_COLOR := Color(1.0, 1.0, 1.0)
const FLAG_POLE_COLOR := Color(0.85, 0.85, 0.85)

const HOUSE_BODY_COLORS: Array[Color] = [Color(0.96, 0.90, 0.78), Color(0.85, 0.92, 0.96), Color(0.95, 0.82, 0.85), Color(0.90, 0.88, 0.72)]
const HOUSE_ROOF_COLORS: Array[Color] = [Color(0.75, 0.25, 0.22), Color(0.45, 0.32, 0.22), Color(0.35, 0.38, 0.42)]
const HOUSE_DOOR_COLOR := Color(0.40, 0.25, 0.15)

var _tiles_container: Node3D
var _paver_material := _make_material(PAVER_COLOR, 0.85)
var _connector_material := _make_material(PAVER_COLOR, 0.85)
var _ground_material := _make_grass_material()
var _rock_material := _make_material(ROCK_COLOR, 0.9)
var _trunk_material := _make_material(TRUNK_COLOR, 0.9)
var _cloud_material := _make_material(CLOUD_COLOR, 1.0)
var _flag_pole_material := _make_material(FLAG_POLE_COLOR, 0.4)

var _rng := RandomNumberGenerator.new()
var _terrain_noise := FastNoiseLite.new()
var _tile_positions_2d: Array[Vector2] = []

func rebuild(board: BoardManager) -> void:
	if _tiles_container != null:
		_tiles_container.queue_free()

	_tiles_container = Node3D.new()
	_tiles_container.name = "Tiles"
	add_child(_tiles_container)

	var tiles := board.tiles
	var goal_index := board.goal_index()
	var bounds := _compute_bounds(tiles)

	_terrain_noise.seed = 1
	_terrain_noise.frequency = TERRAIN_HILL_FREQUENCY
	_terrain_noise.fractal_octaves = 3

	_tile_positions_2d.clear()
	for tile in tiles:
		_tile_positions_2d.append(Vector2(tile.world_position.x, tile.world_position.z))

	_add_ground(bounds)
	_add_clouds(bounds)

	for i in range(tiles.size()):
		var tile: Tile = tiles[i]
		_add_paver(tile, i, goal_index)

		if i < tiles.size() - 1:
			_add_connector(tile, tiles[i + 1])

		if i == 0:
			_add_start_flag(tile)

		_add_props_near(tile, i)

func _compute_bounds(tiles: Array[Tile]) -> Rect2:
	var min_pos := tiles[0].world_position
	var max_pos := tiles[0].world_position
	for tile in tiles:
		min_pos.x = minf(min_pos.x, tile.world_position.x)
		min_pos.z = minf(min_pos.z, tile.world_position.z)
		max_pos.x = maxf(max_pos.x, tile.world_position.x)
		max_pos.z = maxf(max_pos.z, tile.world_position.z)
	return Rect2(min_pos.x, min_pos.z, max_pos.x - min_pos.x, max_pos.z - min_pos.z)

## How far point is from the nearest tile center — used to keep the ground perfectly flat under
## the path itself while letting it roll into hills everywhere else.
func _distance_to_path(point: Vector2) -> float:
	var min_dist := INF
	for p in _tile_positions_2d:
		min_dist = minf(min_dist, point.distance_to(p))
	return min_dist

## The actual terrain surface height at a world (x, z) — shared by the ground mesh itself and by
## every prop placed near the path, so trees/houses/etc. sit on the real surface instead of
## floating above or sinking into hills that only the mesh knows about.
func _terrain_height_at(x: float, z: float) -> float:
	var dist := _distance_to_path(Vector2(x, z))
	var t := clampf((dist - TERRAIN_FLATTEN_RADIUS) / TERRAIN_BLEND_WIDTH, 0.0, 1.0)
	var smooth_t := t * t * (3.0 - 2.0 * t)
	return _terrain_noise.get_noise_2d(x, z) * TERRAIN_HILL_AMPLITUDE * smooth_t

func _add_ground(bounds: Rect2) -> void:
	var min_x := bounds.position.x - GROUND_MARGIN
	var min_z := bounds.position.y - GROUND_MARGIN
	var max_x := bounds.position.x + bounds.size.x + GROUND_MARGIN
	var max_z := bounds.position.y + bounds.size.y + GROUND_MARGIN

	var cols := int(ceil((max_x - min_x) / TERRAIN_CELL_SIZE)) + 1
	var rows := int(ceil((max_z - min_z) / TERRAIN_CELL_SIZE)) + 1

	var heights: Array = []
	heights.resize(rows)
	for row in range(rows):
		var row_heights: Array[float] = []
		row_heights.resize(cols)
		var z := min_z + row * TERRAIN_CELL_SIZE
		for col in range(cols):
			var x := min_x + col * TERRAIN_CELL_SIZE
			row_heights[col] = _terrain_height_at(x, z)
		heights[row] = row_heights

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var uv_scale := 1.0 / GRASS_TEXTURE_WORLD_SIZE

	for row in range(rows - 1):
		var z0 := min_z + row * TERRAIN_CELL_SIZE
		var z1 := z0 + TERRAIN_CELL_SIZE
		for col in range(cols - 1):
			var x0 := min_x + col * TERRAIN_CELL_SIZE
			var x1 := x0 + TERRAIN_CELL_SIZE

			var p00 := Vector3(x0, heights[row][col], z0)
			var p10 := Vector3(x1, heights[row][col + 1], z0)
			var p01 := Vector3(x0, heights[row + 1][col], z1)
			var p11 := Vector3(x1, heights[row + 1][col + 1], z1)

			_add_ground_triangle(st, p00, p10, p11, uv_scale)
			_add_ground_triangle(st, p00, p11, p01, uv_scale)

	st.generate_normals()
	var mesh := st.commit()

	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = mesh
	ground.material_override = _ground_material
	_tiles_container.add_child(ground)

static func _add_ground_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, uv_scale: float) -> void:
	st.set_uv(Vector2(a.x, a.z) * uv_scale)
	st.add_vertex(a)
	st.set_uv(Vector2(b.x, b.z) * uv_scale)
	st.add_vertex(b)
	st.set_uv(Vector2(c.x, c.z) * uv_scale)
	st.add_vertex(c)

func _add_paver(tile: Tile, i: int, goal_index: int) -> void:
	var base := MeshInstance3D.new()
	base.name = "Paver_%d" % tile.index
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = PAVER_RADIUS
	base_mesh.bottom_radius = PAVER_RADIUS
	base_mesh.height = PAVER_HEIGHT
	base.mesh = base_mesh
	base.material_override = _paver_material
	base.position = tile.world_position
	_tiles_container.add_child(base)

	var disc := MeshInstance3D.new()
	disc.name = "Disc_%d" % tile.index
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = DISC_RADIUS
	disc_mesh.bottom_radius = DISC_RADIUS
	disc_mesh.height = DISC_HEIGHT
	disc.mesh = disc_mesh
	disc.material_override = _material_for(tile.type)
	disc.position = tile.world_position + Vector3(0.0, PAVER_HEIGHT / 2.0 + DISC_HEIGHT / 2.0 - 0.01, 0.0)
	_tiles_container.add_child(disc)

	if tile.type == Enums.TileType.GOOD_EVENT:
		_add_glyph(tile, "?", Color(1.0, 1.0, 1.0))
	elif tile.type == Enums.TileType.BAD_EVENT:
		_add_glyph(tile, "!", Color(1.0, 0.95, 0.95))
	elif tile.type == Enums.TileType.GOAL:
		_add_glyph(tile, "★", Color(1.0, 0.92, 0.55))
		_add_goal_glow(tile)

func _add_connector(from_tile: Tile, to_tile: Tile) -> void:
	var connector := MeshInstance3D.new()
	connector.name = "Connector_%d_%d" % [from_tile.index, to_tile.index]
	var mesh := BoxMesh.new()

	# The path now curves continuously rather than jogging in pure X/Z steps, so the connector's
	# long axis (local Z) has to be rotated to match the actual direction between the two tiles,
	# not just picked from two axis-aligned cases.
	var distance := to_tile.world_position.distance_to(from_tile.world_position)
	mesh.size = Vector3(CONNECTOR_WIDTH, CONNECTOR_HEIGHT, distance)
	connector.mesh = mesh
	connector.material_override = _connector_material
	connector.position = (from_tile.world_position + to_tile.world_position) / 2.0 + Vector3(0.0, -0.02, 0.0)
	connector.basis = Basis.looking_at(to_tile.forward, Vector3.UP)
	_tiles_container.add_child(connector)

## Scatters props in up to three rings beside a tile (near left/right, plus a farther-out layer),
## alternating which side gets first pick so decoration doesn't lean consistently to one side —
## dense enough that the board reads as a full little world, not a thin strip of grass either side
## of the path.
func _add_props_near(tile: Tile, i: int) -> void:
	if i == 0:
		return

	var right := Vector3.UP.cross(tile.forward).normalized()
	var first_side := 1.0 if _rng.randf() < 0.5 else -1.0

	if _rng.randf() < 0.85:
		_add_random_prop(tile.world_position + right * first_side * _rng.randf_range(2.6, 3.6))

	if _rng.randf() < 0.55:
		_add_random_prop(tile.world_position + right * -first_side * _rng.randf_range(2.6, 3.6))

	if _rng.randf() < 0.4:
		_add_random_prop(tile.world_position + right * first_side * _rng.randf_range(4.8, 6.8))

	if _rng.randf() < 0.25:
		_add_random_prop(tile.world_position + right * -first_side * _rng.randf_range(4.8, 6.8))

## pos.y comes in as 0 (the path plane) — every prop resolves its own ground height here so it
## actually sits on the terrain surface instead of floating over or sinking into nearby hills.
func _grounded(pos: Vector3) -> Vector3:
	pos.y = _terrain_height_at(pos.x, pos.z)
	return pos

func _add_random_prop(pos: Vector3) -> void:
	pos = _grounded(pos)
	var roll := _rng.randf()
	if roll < 0.28:
		_add_bush(pos)
	elif roll < 0.50:
		_add_tree(pos)
	elif roll < 0.66:
		_add_flowers(pos)
	elif roll < 0.82:
		_add_rock(pos)
	else:
		_add_house(pos)

func _add_bush(pos: Vector3) -> void:
	var bush := Node3D.new()
	bush.name = "Bush"
	bush.position = pos
	var clump_count := _rng.randi_range(2, 3)
	for c in range(clump_count):
		var sphere := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		var radius := _rng.randf_range(0.4, 0.65)
		mesh.radius = radius
		mesh.height = radius * 2.0
		sphere.mesh = mesh
		var material := _make_material(BUSH_COLORS[_rng.randi() % BUSH_COLORS.size()], 0.9)
		sphere.material_override = material
		sphere.position = Vector3(_rng.randf_range(-0.35, 0.35), radius * 0.7, _rng.randf_range(-0.35, 0.35))
		bush.add_child(sphere)
	_tiles_container.add_child(bush)

func _add_tree(pos: Vector3) -> void:
	var tree := Node3D.new()
	tree.name = "Tree"
	tree.position = pos

	var trunk_height := _rng.randf_range(1.4, 2.0)
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = trunk_height
	trunk.mesh = trunk_mesh
	trunk.material_override = _trunk_material
	trunk.position = Vector3(0.0, trunk_height / 2.0, 0.0)
	tree.add_child(trunk)

	var canopy_color := TREE_CANOPY_COLORS[_rng.randi() % TREE_CANOPY_COLORS.size()]
	var clump_count := _rng.randi_range(2, 3)
	for c in range(clump_count):
		var sphere := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		var radius := _rng.randf_range(0.7, 1.0)
		mesh.radius = radius
		mesh.height = radius * 2.0
		sphere.mesh = mesh
		sphere.material_override = _make_material(canopy_color, 0.85)
		sphere.position = Vector3(_rng.randf_range(-0.4, 0.4), trunk_height + radius * 0.6, _rng.randf_range(-0.4, 0.4))
		tree.add_child(sphere)

	_tiles_container.add_child(tree)

func _add_flowers(pos: Vector3) -> void:
	var patch := Node3D.new()
	patch.name = "Flowers"
	patch.position = pos
	var count := _rng.randi_range(3, 5)
	for c in range(count):
		var bloom := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		var radius := _rng.randf_range(0.14, 0.2)
		mesh.radius = radius
		mesh.height = radius * 2.0
		bloom.mesh = mesh
		bloom.material_override = _make_material(FLOWER_COLORS[_rng.randi() % FLOWER_COLORS.size()], 0.6)
		bloom.position = Vector3(_rng.randf_range(-0.5, 0.5), radius, _rng.randf_range(-0.5, 0.5))
		patch.add_child(bloom)
	_tiles_container.add_child(patch)

func _add_house(pos: Vector3) -> void:
	var house := Node3D.new()
	house.name = "House"
	house.position = pos
	house.rotation_degrees.y = _rng.randf_range(0.0, 360.0)

	var body_size := Vector3(_rng.randf_range(1.3, 1.7), _rng.randf_range(1.1, 1.4), _rng.randf_range(1.3, 1.7))
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = body_size
	body.mesh = body_mesh
	body.material_override = _make_material(HOUSE_BODY_COLORS[_rng.randi() % HOUSE_BODY_COLORS.size()], 0.8)
	body.position = Vector3(0.0, body_size.y / 2.0, 0.0)
	house.add_child(body)

	var roof_height := body_size.y * 0.65
	var roof := MeshInstance3D.new()
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(body_size.x * 1.15, roof_height, body_size.z * 1.15)
	roof.mesh = roof_mesh
	roof.material_override = _make_material(HOUSE_ROOF_COLORS[_rng.randi() % HOUSE_ROOF_COLORS.size()], 0.55)
	roof.position = Vector3(0.0, body_size.y + roof_height / 2.0, 0.0)
	house.add_child(roof)

	var door := MeshInstance3D.new()
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(0.32, 0.5, 0.04)
	door.mesh = door_mesh
	door.material_override = _make_material(HOUSE_DOOR_COLOR, 0.7)
	door.position = Vector3(0.0, 0.28, body_size.z / 2.0 + 0.02)
	house.add_child(door)

	_tiles_container.add_child(house)

func _add_rock(pos: Vector3) -> void:
	var rock := MeshInstance3D.new()
	rock.name = "Rock"
	var mesh := BoxMesh.new()
	var s := _rng.randf_range(0.35, 0.6)
	mesh.size = Vector3(s, s * 0.7, s)
	rock.mesh = mesh
	rock.material_override = _rock_material
	rock.position = pos + Vector3(0.0, s * 0.35, 0.0)
	rock.rotation_degrees.y = _rng.randf_range(0.0, 360.0)
	_tiles_container.add_child(rock)

## A handful of flattened cloud clusters drifting high above the board — purely atmospheric.
func _add_clouds(bounds: Rect2) -> void:
	var center := bounds.get_center()
	var span := maxf(bounds.size.x, bounds.size.y) + GROUND_MARGIN
	var cloud_count := 10

	for c in range(cloud_count):
		var pos := Vector3(
			center.x + _rng.randf_range(-span, span) / 2.0,
			_rng.randf_range(22.0, 34.0),
			center.y + _rng.randf_range(-span, span) / 2.0
		)
		var cloud := Node3D.new()
		cloud.name = "Cloud"
		cloud.position = pos
		var puff_count := _rng.randi_range(3, 5)
		for p in range(puff_count):
			var puff := MeshInstance3D.new()
			var mesh := SphereMesh.new()
			var radius := _rng.randf_range(1.6, 2.6)
			mesh.radius = radius
			mesh.height = radius * 1.1
			puff.mesh = mesh
			puff.material_override = _cloud_material
			puff.position = Vector3(_rng.randf_range(-2.5, 2.5), _rng.randf_range(-0.3, 0.3), _rng.randf_range(-1.5, 1.5))
			cloud.add_child(puff)
		_tiles_container.add_child(cloud)

func _add_start_flag(tile: Tile) -> void:
	var flag := Node3D.new()
	flag.name = "StartFlag"
	var right := Vector3.UP.cross(tile.forward).normalized()
	flag.position = _grounded(tile.world_position + right * 2.4)

	var pole_height := 2.4
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.06
	pole_mesh.bottom_radius = 0.08
	pole_mesh.height = pole_height
	pole.mesh = pole_mesh
	pole.material_override = _flag_pole_material
	pole.position = Vector3(0.0, pole_height / 2.0, 0.0)
	flag.add_child(pole)

	var banner := MeshInstance3D.new()
	var banner_mesh := BoxMesh.new()
	banner_mesh.size = Vector3(0.9, 0.55, 0.03)
	banner.mesh = banner_mesh
	banner.material_override = _make_material(Color(0.95, 0.30, 0.25), 0.5)
	banner.position = Vector3(0.48, pole_height - 0.35, 0.0)
	flag.add_child(banner)

	_tiles_container.add_child(flag)

func _add_glyph(tile: Tile, text: String, color: Color) -> void:
	var label := Label3D.new()
	label.name = "Glyph_%d" % tile.index
	label.text = text
	label.font_size = 120
	label.outline_size = 18
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = tile.world_position + Vector3(0.0, 1.7, 0.0)
	_tiles_container.add_child(label)

func _add_goal_glow(tile: Tile) -> void:
	var glow := OmniLight3D.new()
	glow.name = "GoalGlow"
	glow.light_color = Color(1.0, 0.88, 0.5)
	glow.light_energy = 2.0
	glow.omni_range = 7.0
	glow.position = tile.world_position + Vector3(0.0, 2.0, 0.0)
	_tiles_container.add_child(glow)

func _material_for(type: Enums.TileType) -> StandardMaterial3D:
	match type:
		Enums.TileType.START:
			return _make_material(START_COLOR, 0.6)
		Enums.TileType.NORMAL:
			return _make_material(NORMAL_COLOR, 0.5)
		Enums.TileType.GOOD_EVENT:
			return _make_material(GOOD_EVENT_COLOR, 0.5)
		Enums.TileType.BAD_EVENT:
			return _make_material(BAD_EVENT_COLOR, 0.5)
		Enums.TileType.GOAL:
			return _make_material(GOAL_COLOR, 0.35)
		_:
			return _make_material(NORMAL_COLOR, 0.5)

static func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

static func _make_grass_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = _make_grass_texture()
	material.roughness = 0.95
	return material

## Paints a soft mottled blotch pattern onto a base green so the grass reads as textured rather
## than a flat fill — tiled seamlessly (blobs near an edge are also stamped wrapped around to the
## opposite edge) since this gets repeated many times across the ground mesh.
static func _make_grass_texture() -> ImageTexture:
	var image := Image.create(GRASS_TEXTURE_SIZE, GRASS_TEXTURE_SIZE, false, Image.FORMAT_RGB8)
	image.fill(GRASS_COLOR)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7

	for i in range(70):
		var color: Color = GRASS_BLOTCH_COLORS[rng.randi() % GRASS_BLOTCH_COLORS.size()]
		var cx := rng.randi_range(0, GRASS_TEXTURE_SIZE - 1)
		var cy := rng.randi_range(0, GRASS_TEXTURE_SIZE - 1)
		var radius := rng.randf_range(GRASS_TEXTURE_SIZE * 0.025, GRASS_TEXTURE_SIZE * 0.07)
		_stamp_blob_wrapped(image, cx, cy, radius, color)

	return ImageTexture.create_from_image(image)

static func _stamp_blob_wrapped(image: Image, cx: int, cy: int, radius: float, color: Color) -> void:
	var size := GRASS_TEXTURE_SIZE
	var offsets_x := [0]
	var offsets_y := [0]
	if cx - radius < 0:
		offsets_x.append(size)
	if cx + radius >= size:
		offsets_x.append(-size)
	if cy - radius < 0:
		offsets_y.append(size)
	if cy + radius >= size:
		offsets_y.append(-size)

	for ox in offsets_x:
		for oy in offsets_y:
			_stamp_blob(image, cx + ox, cy + oy, radius, color)

static func _stamp_blob(image: Image, cx: int, cy: int, radius: float, color: Color) -> void:
	var size := GRASS_TEXTURE_SIZE
	var min_x := maxi(0, int(cx - radius))
	var max_x := mini(size - 1, int(cx + radius))
	var min_y := maxi(0, int(cy - radius))
	var max_y := mini(size - 1, int(cy + radius))

	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var dx := x - cx
			var dy := y - cy
			var dist := sqrt(float(dx * dx + dy * dy))
			if dist > radius:
				continue
			var blend := clampf((1.0 - dist / radius) * 1.4, 0.0, 1.0) * 0.55
			var existing := image.get_pixel(x, y)
			image.set_pixel(x, y, existing.lerp(color, blend))
