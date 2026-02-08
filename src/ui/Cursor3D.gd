@tool
extends Node3D
class_name Cursor3D

var user_id: int = 0
var username: String = ""
var user_color: Color = Color.WHITE
var mesh_instance: MeshInstance3D
var label_3d: Label3D
var target_position: Vector3 = Vector3.ZERO
var target_rotation: Vector3 = Vector3.ZERO
var interpolation_speed: float = 10.0

func _ready() -> void:
	_create_camera_mesh()
	_create_label()

func _process(delta: float) -> void:
	position = position.lerp(target_position, delta * interpolation_speed)
	rotation = rotation.lerp(target_rotation, delta * interpolation_speed)

func setup(participant: Participant) -> void:
	user_id = participant.id
	username = participant.name
	user_color = participant.color
	
	if mesh_instance and mesh_instance.material_override:
		var mat := mesh_instance.material_override as StandardMaterial3D
		mat.albedo_color = user_color
	
	if label_3d:
		label_3d.text = username
		label_3d.modulate = user_color

func update_transform(pos: Vector3, rot: Vector3) -> void:
	target_position = pos
	target_rotation = rot

func _create_camera_mesh() -> void:
	mesh_instance = MeshInstance3D.new()
	
	var pyramid := PrismMesh.new()
	pyramid.size = Vector3(0.3, 0.4, 0.3)
	mesh_instance.mesh = pyramid
	
	var material := StandardMaterial3D.new()
	material.albedo_color = user_color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color.a = 0.7
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh_instance.material_override = material
	
	mesh_instance.rotation_degrees.x = 90
	add_child(mesh_instance)

func _create_label() -> void:
	label_3d = Label3D.new()
	label_3d.text = username
	label_3d.position = Vector3(0, 0.5, 0)
	label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_3d.font_size = 24
	label_3d.modulate = user_color
	label_3d.no_depth_test = true
	add_child(label_3d)
