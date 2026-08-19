extends Node

## Builds the entire scene (environment, game systems, 3D visuals, UI) in code, the same way the
## original project built its UI at runtime — so nothing here depends on hand-wired scene files.

var game_manager: GameManager
var camera: Camera3D

var board_visualizer: BoardVisualizer
var token_controller: PlayerTokenController
var camera_follow: CameraFollowController
var dice_visual: DiceVisualController

var setup_menu: SetupMenu
var gameplay_hud: GameplayHUD

func _ready() -> void:
	_build_environment()
	_build_game_systems()
	_build_visuals()
	_build_ui()

func _build_environment() -> void:
	var world_environment := WorldEnvironment.new()
	var env := Environment.new()

	# A cheerful, sunny party-board look: vivid blue sky, bright even light, no fog — the point is
	# for the saturated tile colors and grass to read clearly, not to set a moody atmosphere.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.30, 0.55, 0.95)
	sky_material.sky_horizon_color = Color(0.75, 0.88, 1.0)
	sky_material.ground_bottom_color = Color(0.34, 0.68, 0.30)
	sky_material.ground_horizon_color = Color(0.75, 0.88, 1.0)

	var sky := Sky.new()
	sky.sky_material = sky_material

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	env.fog_enabled = false
	env.glow_enabled = true
	env.glow_intensity = 0.4

	world_environment.environment = env
	add_child(world_environment)

	var light := DirectionalLight3D.new()
	light.name = "SunLight"
	light.rotation_degrees = Vector3(-60.0, -30.0, 0.0)
	light.light_energy = 1.9
	light.light_color = Color(1.0, 0.98, 0.92)
	light.shadow_enabled = true
	add_child(light)

	camera = Camera3D.new()
	camera.name = "MainCamera"
	# A narrower field of view reads more like a true isometric projection (less perspective distortion).
	camera.fov = 25.0
	camera.current = true
	add_child(camera)

func _build_game_systems() -> void:
	game_manager = GameManager.new()
	game_manager.name = "GameManager"
	add_child(game_manager)
	game_manager.initialize()

func _build_visuals() -> void:
	var world := Node3D.new()
	world.name = "World"
	add_child(world)

	board_visualizer = BoardVisualizer.new()
	board_visualizer.name = "BoardVisualizer"
	world.add_child(board_visualizer)

	token_controller = PlayerTokenController.new()
	token_controller.name = "PlayerTokenController"
	world.add_child(token_controller)
	token_controller.setup(game_manager, game_manager.board)

	camera_follow = CameraFollowController.new()
	camera_follow.name = "CameraFollowController"
	add_child(camera_follow)
	camera_follow.setup(camera, game_manager, token_controller)

	dice_visual = DiceVisualController.new()
	dice_visual.name = "DiceVisualController"
	world.add_child(dice_visual)
	dice_visual.setup(game_manager.dice, game_manager, token_controller)

func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "UICanvas"
	add_child(canvas)

	setup_menu = SetupMenu.new()
	setup_menu.name = "SetupMenu"
	canvas.add_child(setup_menu)
	setup_menu.start_requested.connect(_on_start_requested)

	gameplay_hud = GameplayHUD.new()
	gameplay_hud.name = "GameplayHUD"
	canvas.add_child(gameplay_hud)
	gameplay_hud.setup(game_manager, token_controller, game_manager.events, camera_follow)

func _on_start_requested(settings: GameSettings) -> void:
	game_manager.start_game(settings)
	board_visualizer.rebuild(game_manager.board)

	setup_menu.visible = false
	gameplay_hud.visible = true
