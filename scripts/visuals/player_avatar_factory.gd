class_name PlayerAvatarFactory
extends RefCounted

const PLAYER_COLORS: Array[Color] = [
	Color(0.85, 0.20, 0.20), Color(0.20, 0.40, 0.90), Color(0.20, 0.75, 0.30), Color(0.95, 0.80, 0.15),
	Color(0.70, 0.25, 0.85), Color(0.15, 0.80, 0.80), Color(0.95, 0.55, 0.15), Color(0.95, 0.95, 0.95),
	Color(0.40, 0.15, 0.50), Color(0.50, 0.30, 0.15), Color(0.55, 0.55, 0.55), Color(0.10, 0.40, 0.40),
	Color(0.95, 0.70, 0.75), Color(0.10, 0.10, 0.10), Color(0.60, 0.90, 0.20),
]

## A simple capsule-and-sphere pawn, tinted per player, with a floating name tag — a self-contained
## placeholder that doesn't depend on any external art asset.
static func create(token_name: String, display_name: String, color_index: int, position: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = token_name
	root.position = position

	var color: Color = PLAYER_COLORS[color_index % PLAYER_COLORS.size()]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.1
	material.roughness = 0.6

	var body := MeshInstance3D.new()
	body.name = "Body"
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.42
	capsule.height = 1.1
	body.mesh = capsule
	body.material_override = material
	body.position = Vector3(0.0, 0.65, 0.0)
	root.add_child(body)

	var head := MeshInstance3D.new()
	head.name = "Head"
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.64
	head.mesh = sphere
	head.material_override = material
	head.position = Vector3(0.0, 1.4, 0.0)
	root.add_child(head)

	var label := Label3D.new()
	label.name = "NameTag"
	label.text = display_name
	label.font_size = 48
	label.outline_size = 8
	label.position = Vector3(0.0, 1.95, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	root.add_child(label)

	return root
