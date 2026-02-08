@tool
class_name Operation

enum OpType {
	PROPERTY_CHANGE,
	NODE_ADD,
	NODE_REMOVE,
	NODE_RENAME,
	NODE_REPARENT,
	FILE_ADD,
	FILE_MODIFY,
	FILE_REMOVE,
	CURSOR_UPDATE,
	FOCUS_CHANGE
}

var id: String
var type: OpType
var timestamp: VectorClock
var origin_id: int
var scene_path: String
var node_path: NodePath
var payload: Dictionary

func _init() -> void:
	id = str(randi()) + "_" + str(Time.get_unix_time_from_system())
	timestamp = VectorClock.new()
	payload = {}

func set_property_change(scene: String, path: NodePath, properties: Dictionary) -> Operation:
	type = OpType.PROPERTY_CHANGE
	scene_path = scene
	node_path = path
	payload = {"properties": properties}
	return self

func set_node_add(scene: String, path: NodePath, node_type: String, properties: Dictionary) -> Operation:
	type = OpType.NODE_ADD
	scene_path = scene
	node_path = path
	payload = {"node_type": node_type, "properties": properties}
	return self

func set_node_remove(scene: String, path: NodePath) -> Operation:
	type = OpType.NODE_REMOVE
	scene_path = scene
	node_path = path
	return self

func set_node_rename(scene: String, old_path: NodePath, new_name: String) -> Operation:
	type = OpType.NODE_RENAME
	scene_path = scene
	node_path = old_path
	payload = {"new_name": new_name}
	return self

func set_node_reparent(scene: String, path: NodePath, new_parent: NodePath, index: int) -> Operation:
	type = OpType.NODE_REPARENT
	scene_path = scene
	node_path = path
	payload = {"new_parent": new_parent, "index": index}
	return self

func set_file_add(path: String, content: PackedByteArray) -> Operation:
	type = OpType.FILE_ADD
	payload = {"path": path, "content": content}
	return self

func set_file_modify(path: String, content: PackedByteArray) -> Operation:
	type = OpType.FILE_MODIFY
	payload = {"path": path, "content": content}
	return self

func set_file_remove(path: String) -> Operation:
	type = OpType.FILE_REMOVE
	payload = {"path": path}
	return self

func set_cursor_update(position_2d: Vector2, position_3d: Vector3, rotation_3d: Vector3) -> Operation:
	type = OpType.CURSOR_UPDATE
	payload = {"pos_2d": position_2d, "pos_3d": position_3d, "rot_3d": rotation_3d}
	return self

func set_focus_change(scene: String, path: NodePath) -> Operation:
	type = OpType.FOCUS_CHANGE
	scene_path = scene
	node_path = path
	return self

func to_dict() -> Dictionary:
	return {
		"id": id,
		"type": type,
		"timestamp": timestamp.to_dict(),
		"origin_id": origin_id,
		"scene_path": scene_path,
		"node_path": str(node_path),
		"payload": payload
	}

static func from_dict(data: Dictionary) -> Operation:
	var op := Operation.new()
	op.id = data.get("id", "")
	op.type = data.get("type", OpType.PROPERTY_CHANGE)
	op.origin_id = data.get("origin_id", 0)
	op.scene_path = data.get("scene_path", "")
	op.node_path = NodePath(data.get("node_path", ""))
	op.payload = data.get("payload", {})
	
	if data.has("timestamp"):
		op.timestamp.from_dict(data["timestamp"])
	
	return op
