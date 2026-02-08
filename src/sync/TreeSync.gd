@tool
extends Node
class_name TreeSync

signal node_added_locally(scene: String, path: NodePath, node_type: String, properties: Dictionary)
signal node_removed_locally(scene: String, path: NodePath)
signal node_renamed_locally(scene: String, old_path: NodePath, new_name: String)
signal node_reparented_locally(scene: String, path: NodePath, new_parent: NodePath, index: int)

var observed_nodes: Dictionary = {}
var suppressed_adds: Dictionary = {}
var sync_service: SyncService
var property_sync: PropertySync
var enabled: bool = false
var parent_tracker: Dictionary = {}
var name_tracker: Dictionary = {}

func _ready() -> void:
	pass

func initialize(sync: SyncService, prop_sync: PropertySync) -> void:
	sync_service = sync
	property_sync = prop_sync

func start() -> void:
	enabled = true
	observe_current_scene()

func stop() -> void:
	enabled = false
	clear()

func clear() -> void:
	for node in observed_nodes.keys():
		if is_instance_valid(node):
			_disconnect_signals(node)
	
	observed_nodes.clear()
	suppressed_adds.clear()
	parent_tracker.clear()
	name_tracker.clear()

func observe_current_scene() -> void:
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null:
		return
	
	if scene.scene_file_path.begins_with("res://addons/GodotUnited/"):
		return
	
	observe_recursive(scene)

func observe(node: Node) -> void:
	if observed_nodes.has(node):
		return
	
	observed_nodes[node] = true
	parent_tracker[node] = node.get_parent()
	name_tracker[node] = node.name
	
	if not node.child_entered_tree.is_connected(_on_child_added):
		node.child_entered_tree.connect(_on_child_added)
	
	if not node.tree_exiting.is_connected(_on_node_exiting):
		node.tree_exiting.connect(_on_node_exiting.bind(node))

func observe_recursive(root: Node) -> void:
	observe(root)
	for child in _get_all_descendants(root):
		observe(child)

func suppress_add(scene_path: String, node_path: NodePath) -> void:
	var key := scene_path + "|" + str(node_path)
	suppressed_adds[key] = true

func apply_node_add(scene_path: String, node_path: NodePath, node_type: String, properties: Dictionary) -> void:
	var scene := _get_scene_root(scene_path)
	if scene == null:
		return
	
	if scene.get_node_or_null(node_path) != null:
		return
	
	var path_count := node_path.get_name_count()
	var parent_path := node_path.slice(0, path_count - 1)
	var node_name := node_path.get_name(path_count - 1)
	
	var parent: Node
	if parent_path.is_empty():
		parent = scene
	else:
		parent = scene.get_node_or_null(parent_path)
	
	if parent == null:
		return
	
	if not ClassDB.class_exists(node_type):
		return
	
	suppress_add(scene_path, node_path)
	
	var node: Node = ClassDB.instantiate(node_type)
	node.name = node_name
	
	parent.add_child(node)
	node.owner = scene
	
	for key in properties:
		if key == "name":
			continue
		var value = properties[key]
		if property_sync._is_encoded_resource(value):
			value = property_sync._decode_resource(value)
		node.set(key, value)
	
	observe(node)
	property_sync.observe(node)

func apply_node_remove(scene_path: String, node_path: NodePath) -> void:
	var scene := _get_scene_root(scene_path)
	if scene == null:
		return
	
	var node := scene.get_node_or_null(node_path)
	if node == null:
		return
	
	node.queue_free()

func apply_node_rename(scene_path: String, old_path: NodePath, new_name: String) -> void:
	var scene := _get_scene_root(scene_path)
	if scene == null:
		return
	
	var node := scene.get_node_or_null(old_path)
	if node == null:
		return
	
	name_tracker[node] = new_name
	node.name = new_name

func apply_node_reparent(scene_path: String, node_path: NodePath, new_parent_path: NodePath, index: int) -> void:
	var scene := _get_scene_root(scene_path)
	if scene == null:
		return
	
	var node := scene.get_node_or_null(node_path)
	if node == null:
		return
	
	var new_parent: Node
	if new_parent_path.is_empty():
		new_parent = scene
	else:
		new_parent = scene.get_node_or_null(new_parent_path)
	
	if new_parent == null:
		return
	
	var old_parent := node.get_parent()
	old_parent.remove_child(node)
	new_parent.add_child(node)
	new_parent.move_child(node, index)
	
	parent_tracker[node] = new_parent

func _on_child_added(node: Node) -> void:
	if not enabled:
		return
	
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null:
		return
	
	var scene_path := scene.scene_file_path
	var node_path := scene.get_path_to(node)
	var key := scene_path + "|" + str(node_path)
	
	if suppressed_adds.has(key):
		suppressed_adds.erase(key)
		return
	
	observe(node)
	property_sync.observe(node)
	
	var properties: Dictionary = {}
	for prop in node.get_property_list():
		var prop_name: String = prop.name
		if prop_name in PropertySync.IGNORED_PROPERTIES:
			continue
		var dominated := false
		for flag in PropertySync.IGNORED_USAGE_FLAGS:
			if prop.usage & flag:
				dominated = true
				break
		if dominated:
			continue
		
		var value = node.get(prop_name)
		if value is Resource:
			value = property_sync._encode_resource(value)
		properties[prop_name] = value
	
	if sync_service != null:
		sync_service.submit_node_add(scene_path, node_path, node.get_class(), properties)
	
	node_added_locally.emit(scene_path, node_path, node.get_class(), properties)

func _on_node_exiting(node: Node) -> void:
	if not enabled:
		return
	
	if not is_instance_valid(node):
		return
	
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null or not is_instance_valid(scene):
		return
	
	if not scene.is_ancestor_of(node):
		return
	
	var scene_path := scene.scene_file_path
	var node_path := scene.get_path_to(node)
	
	await get_tree().process_frame
	
	if is_instance_valid(node) and node.is_inside_tree():
		_check_reparent_or_rename(node)
		return
	
	if sync_service != null:
		sync_service.submit_node_remove(scene_path, node_path)
	
	node_removed_locally.emit(scene_path, node_path)
	
	observed_nodes.erase(node)
	parent_tracker.erase(node)
	name_tracker.erase(node)

func _check_reparent_or_rename(node: Node) -> void:
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null:
		return
	
	var scene_path := scene.scene_file_path
	var current_parent := node.get_parent()
	var old_parent = parent_tracker.get(node)
	var old_name = name_tracker.get(node, "")
	
	if old_parent != null and is_instance_valid(old_parent) and current_parent != old_parent:
		var old_path_str := scene.get_path_to(old_parent).get_concatenated_names()
		if old_path_str != "":
			old_path_str += "/"
		old_path_str += str(old_name)
		var node_path := NodePath(old_path_str)
		
		var new_parent_path := scene.get_path_to(current_parent)
		var index := node.get_index()
		
		if sync_service != null:
			sync_service.submit_node_reparent(scene_path, node_path, new_parent_path, index)
		
		node_reparented_locally.emit(scene_path, node_path, new_parent_path, index)
		parent_tracker[node] = current_parent
	
	if old_name != "" and node.name != old_name:
		var parent_path := scene.get_path_to(current_parent).get_concatenated_names()
		if parent_path != "":
			parent_path += "/"
		parent_path += old_name
		var old_path := NodePath(parent_path)
		
		if sync_service != null:
			sync_service.submit_node_rename(scene_path, old_path, node.name)
		
		node_renamed_locally.emit(scene_path, old_path, node.name)
		name_tracker[node] = node.name

func _disconnect_signals(node: Node) -> void:
	if node.child_entered_tree.is_connected(_on_child_added):
		node.child_entered_tree.disconnect(_on_child_added)
	if node.tree_exiting.is_connected(_on_node_exiting):
		node.tree_exiting.disconnect(_on_node_exiting.bind(node))

func _get_all_descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	for child in node.get_children():
		result.append(child)
		result.append_array(_get_all_descendants(child))
	return result

func _get_scene_root(path: String) -> Node:
	for root in EditorInterface.get_open_scene_roots():
		if root.scene_file_path == path:
			return root
	return null
