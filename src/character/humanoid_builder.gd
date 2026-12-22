class_name HumanoidBuilder
extends RefCounted
# Сборка стилизованного низкополигонального гуманоида из простых примитивов.
# Возвращает части скелета-заглушки (руки/ноги/голова) для анимации походки.
# Используется героем и жителями поселений, чтобы не дублировать геометрию.

static func add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3,
		mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node


static func add_sphere(parent: Node3D, node_name: String, radius: float, height: float,
		pos: Vector3, mat: Material, segments: int = 8) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 4
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node


static func add_cylinder(parent: Node3D, node_name: String, top_r: float, bottom_r: float,
		height: float, pos: Vector3, mat: Material, segments: int = 6) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node


static func build(parent: Node3D, skin: Material, cloth: Material, accent: Material,
		hair: Material, dark: Material, scale_f: float = 1.0,
		with_hat: bool = false) -> Dictionary:
	var root := Node3D.new()
	root.name = "Humanoid"
	root.scale = Vector3.ONE * scale_f
	parent.add_child(root)

	add_box(root, "Hips", Vector3(0.34, 0.18, 0.22), Vector3(0.0, 0.84, 0.0), cloth)
	var torso := add_box(root, "Torso", Vector3(0.46, 0.52, 0.28), Vector3(0.0, 1.16, 0.0), cloth)
	add_box(root, "Belt", Vector3(0.40, 0.08, 0.25), Vector3(0.0, 0.90, 0.0), accent)
	add_box(root, "Collar", Vector3(0.30, 0.07, 0.22), Vector3(0.0, 1.44, 0.0), accent)
	add_box(root, "Neck", Vector3(0.12, 0.10, 0.12), Vector3(0.0, 1.50, 0.0), skin)
	var head := add_box(root, "Head", Vector3(0.34, 0.34, 0.34), Vector3(0.0, 1.67, 0.0), skin)
	add_box(root, "Hair", Vector3(0.38, 0.12, 0.38), Vector3(0.0, 1.85, -0.01), hair)
	add_box(root, "HairBack", Vector3(0.38, 0.26, 0.10), Vector3(0.0, 1.70, -0.17), hair)
	add_box(root, "EyeL", Vector3(0.05, 0.045, 0.02), Vector3(-0.075, 1.69, 0.175), dark)
	add_box(root, "EyeR", Vector3(0.05, 0.045, 0.02), Vector3(0.075, 1.69, 0.175), dark)
	add_box(root, "Nose", Vector3(0.045, 0.06, 0.05), Vector3(0.0, 1.63, 0.19), skin)
	if with_hat:
		add_box(root, "HatBrim", Vector3(0.46, 0.07, 0.46), Vector3(0.0, 1.94, 0.0), accent)
		add_box(root, "HatTop", Vector3(0.30, 0.24, 0.30), Vector3(0.0, 2.08, 0.0), accent)

	var arm_l := Node3D.new()
	arm_l.name = "ArmL"
	arm_l.position = Vector3(-0.30, 1.38, 0.0)
	root.add_child(arm_l)
	add_box(arm_l, "ArmMeshL", Vector3(0.13, 0.48, 0.13), Vector3(0.0, -0.24, 0.0), cloth)
	add_box(arm_l, "HandL", Vector3(0.13, 0.13, 0.13), Vector3(0.0, -0.50, 0.0), skin)

	var arm_r := Node3D.new()
	arm_r.name = "ArmR"
	arm_r.position = Vector3(0.30, 1.38, 0.0)
	root.add_child(arm_r)
	add_box(arm_r, "ArmMeshR", Vector3(0.13, 0.48, 0.13), Vector3(0.0, -0.24, 0.0), cloth)
	add_box(arm_r, "HandR", Vector3(0.13, 0.13, 0.13), Vector3(0.0, -0.50, 0.0), skin)

	var leg_l := Node3D.new()
	leg_l.name = "LegL"
	leg_l.position = Vector3(-0.12, 0.82, 0.0)
	root.add_child(leg_l)
	add_box(leg_l, "LegMeshL", Vector3(0.15, 0.68, 0.16), Vector3(0.0, -0.34, 0.0), accent)
	add_box(leg_l, "FootL", Vector3(0.14, 0.10, 0.24), Vector3(0.0, -0.72, 0.04), dark)

	var leg_r := Node3D.new()
	leg_r.name = "LegR"
	leg_r.position = Vector3(0.12, 0.82, 0.0)
	root.add_child(leg_r)
	add_box(leg_r, "LegMeshR", Vector3(0.15, 0.68, 0.16), Vector3(0.0, -0.34, 0.0), accent)
	add_box(leg_r, "FootR", Vector3(0.14, 0.10, 0.24), Vector3(0.0, -0.72, 0.04), dark)

	return {
		"root": root, "head": head, "torso": torso,
		"arm_l": arm_l, "arm_r": arm_r, "leg_l": leg_l, "leg_r": leg_r,
	}
