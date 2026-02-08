@tool
extends Node
class_name PropertySync

signal property_changed_locally(scene: String, path: NodePath, properties: Dictionary)
signal property_changed_remotely(scene: String, path: NodePath, properties: Dictionary)

const IGNORED_PROPERTIES: Array[String] = [
	"owner",
	"multiplayer",
	"resource_path"
]

const IGNORED_USAGE_FLAGS: Array[int] = [
	PROPERTY_USAGE_NONE,
	PROPERTY_USAGE_GROUP,
	PROPERTY_USAGE_CATEGORY,
	PROPERTY_USAGE_SUBGROUP,
	PROPERTY_USAGE_INTERNAL,
	PROPERTY_USAGE_READ_ONLY
]

const SCAN_RATE := 0.1

var observed_nodes: Dictionary = {}
var property_cache: Dictionary = {}
var suppressed_nodes: Dictionary = {}
var scan_timer: Timer
var sync_service: SyncService
var enabled: bool = false

func _ready() -> void:
	scan_timer = Timer.new()
	scan_timer.wait_time = SCAN_RATE
	scan_timer.timeout.connect(_scan_changes)
	add_child(scan_timer)

func initialize(sync: SyncService) -> void:
	sync_service = sync

func start() -> void:
	enabled = true
	scan_timer.start()

func stop() -> void:
	enabled = false
	scan_timer.stop()
	clear()

func clear() -> void:
	observed_nodes.clear()
	property_cache.clear()
	suppressed_nodes.clear()

func observe(node: Node) -> void:
	if observed_nodes.has(node):
		return
	
	observed_nodes[node] = true
	property_cache[node] = _get_property_hashes(node)
	
	if not node.tree_exiting.is_connected(_on_node_exiting):
		node.tree_exiting.connect(_on_node_exiting.bind(node))

func observe_recursive(root: Node) -> void:
	observe(root)
	for child in _get_all_descendants(root):
		observe(child)

func suppress(node: Node, value: bool) -> void:
	if value:
		suppressed_nodes[node] = true
	else:
		suppressed_nodes.erase(node)

func apply_remote_properties(scene_path: String, node_path: NodePath, properties: Dictionary) -> void:
	var scene := _get_scene_root(scene_path)
	if scene == null:
		return
	
	var node := scene.get_node_or_null(node_path)
	if node == null:
		return
	
	suppress(node, true)
	
	for key in properties:
		var value = properties[key]
		if _is_encoded_resource(value):
			value = _decode_resource(value)
		node.set(key, value)
	
	_update_cache(node, properties)
	
	await get_tree().create_timer(0.1).timeout
	suppress(node, false)
	
	property_changed_remotely.emit(scene_path, node_path, properties)

func _scan_changes() -> void:
	if not enabled:
		return
	
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null:
		return
	
	for node in observed_nodes.keys():
		if not is_instance_valid(node):
			observed_nodes.erase(node)
			property_cache.erase(node)
			continue
		
		if suppressed_nodes.has(node):
			continue
		
		if not node.is_inside_tree():
			continue
		
		var current_hashes := _get_property_hashes(node)
		var cached_hashes: Dictionary = property_cache.get(node, {})
		var changed: Dictionary = {}
		
		for key in current_hashes:
			if not cached_hashes.has(key) or cached_hashes[key] != current_hashes[key]:
				var value = node.get(key)
				if value is Resource:
					value = _encode_resource(value)
				changed[key] = value
		
		if not changed.is_empty():
			property_cache[node] = current_hashes
			var scene_path := scene.scene_file_path
			var node_path := scene.get_path_to(node)
			
			if sync_service != null:
				sync_service.submit_property_change(scene_path, node_path, changed)
			
			property_changed_locally.emit(scene_path, node_path, changed)

func _get_property_hashes(obj: Object) -> Dictionary:
	var result: Dictionary = {}
	
	for prop in obj.get_property_list():
		var key: String = prop.name
		
		if key in IGNORED_PROPERTIES:
			continue
		
		var dominated := false
		for flag in IGNORED_USAGE_FLAGS:
			if prop.usage & flag:
				dominated = true
				break
		
		if dominated:
			continue
		
		var value = obj.get(key)
		result[key] = _hash_value(value)
	
	return result

func _hash_value(value) -> int:
	if value is Object:
		return hash(value) + hash(_get_property_hashes(value))
	return hash(value)

func _update_cache(node: Node, properties: Dictionary) -> void:
	if not property_cache.has(node):
		property_cache[node] = {}
	
	for key in properties:
		property_cache[node][key] = _hash_value(node.get(key))

func _on_node_exiting(node: Node) -> void:
	observed_nodes.erase(node)
	property_cache.erase(node)
	suppressed_nodes.erase(node)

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

func _is_encoded_resource(value) -> bool:
	return value is Dictionary and value.has("_encoded_resource")

func _encode_resource(resource: Resource) -> Dictionary:
	var result: Dictionary = {
		"_encoded_resource": true,
		"type": resource.get_class(),
		"sub": {}
	}
	
	if resource.resource_path and not resource.resource_path.contains("::"):
		result["path"] = resource.resource_path
	else:
		result["data"] = var_to_bytes_with_objects(resource)
	
	return result

func _decode_resource(data: Dictionary) -> Resource:
	if data.has("path"):
		return load(data["path"])
	elif data.has("data"):
		return bytes_to_var_with_objects(data["data"])
	return null
