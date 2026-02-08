@tool
extends Node
class_name StateService

signal state_snapshot_ready(snapshot: Dictionary)
signal file_hash_updated(path: String, hash: String)

const IGNORED_DIRS: Array[String] = [
	"res://.godot",
	"res://.import",
	"res://.vscode",
	"res://.idea",
	"res://.github",
	"res://addons"
]

var workspace: Workspace
var file_watcher_timer: Timer
var last_scan_hashes: Dictionary = {}
var suppress_file_events: bool = false

func _ready() -> void:
	workspace = Workspace.new()
	
	file_watcher_timer = Timer.new()
	file_watcher_timer.wait_time = 1.0
	file_watcher_timer.timeout.connect(_scan_file_changes)
	add_child(file_watcher_timer)

func start_watching() -> void:
	last_scan_hashes = generate_file_hashes()
	workspace.file_hashes = last_scan_hashes.duplicate()
	file_watcher_timer.start()

func stop_watching() -> void:
	file_watcher_timer.stop()

func suppress_events(suppress: bool) -> void:
	suppress_file_events = suppress

func generate_snapshot() -> Dictionary:
	workspace.file_hashes = generate_file_hashes()
	return workspace.generate_snapshot()

func get_files_to_sync(client_hashes: Dictionary) -> Array[String]:
	var files_to_send: Array[String] = []
	var current_hashes := generate_file_hashes()
	
	for path in current_hashes:
		if not client_hashes.has(path) or client_hashes[path] != current_hashes[path]:
			files_to_send.append(path)
	
	return files_to_send

func generate_file_hashes(root: String = "res://") -> Dictionary:
	var hashes: Dictionary = {}
	_scan_directory(root, hashes)
	return hashes

func increment_clock(node_id: int) -> void:
	workspace.vector_clock.increment(node_id)

func get_vector_clock() -> VectorClock:
	return workspace.vector_clock

func merge_clock(other: VectorClock) -> void:
	workspace.vector_clock.merge_with(other)

func add_pending_operation(op: Operation) -> void:
	workspace.add_pending(op)

func pop_pending_operations() -> Array[Operation]:
	return workspace.pop_pending()

func is_path_safe(path: String) -> bool:
	if not path.begins_with("res://"):
		return false
	
	if path.contains(".."):
		return false
	
	var localized := ProjectSettings.localize_path(path)
	if localized.begins_with("res://addons/"):
		return false
	
	return true

func ensure_directory_exists(path: String) -> void:
	var dir := path.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)

func write_file(path: String, content: PackedByteArray) -> bool:
	if not is_path_safe(path):
		return false
	
	ensure_directory_exists(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	
	file.store_buffer(content)
	file.close()
	
	var new_hash := content.get_string_from_utf8().sha256_text()
	last_scan_hashes[path] = new_hash
	workspace.file_hashes[path] = new_hash
	
	return true

func read_file(path: String) -> PackedByteArray:
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(path)

func delete_file(path: String) -> bool:
	if not is_path_safe(path):
		return false
	
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
		last_scan_hashes.erase(path)
		workspace.file_hashes.erase(path)
		return true
	
	return false

func refresh_hashes() -> void:
	last_scan_hashes = generate_file_hashes()
	workspace.file_hashes = last_scan_hashes.duplicate()

func _scan_file_changes() -> void:
	if suppress_file_events:
		return
	
	var current_hashes := generate_file_hashes()
	
	for path in current_hashes:
		if not last_scan_hashes.has(path):
			file_hash_updated.emit(path, current_hashes[path])
		elif last_scan_hashes[path] != current_hashes[path]:
			file_hash_updated.emit(path, current_hashes[path])
	
	for path in last_scan_hashes:
		if not current_hashes.has(path):
			file_hash_updated.emit(path, "")
	
	last_scan_hashes = current_hashes
	workspace.file_hashes = current_hashes.duplicate()

func _scan_directory(path: String, hashes: Dictionary) -> void:
	if path in IGNORED_DIRS:
		return
	
	var dir := DirAccess.open(path)
	if dir == null:
		return
	
	dir.list_dir_begin()
	var item := dir.get_next()
	
	while item != "":
		var full_path := path.path_join(item)
		
		if dir.current_is_dir():
			if not full_path in IGNORED_DIRS:
				_scan_directory(full_path, hashes)
		else:
			if is_path_safe(full_path):
				var file := FileAccess.open(full_path, FileAccess.READ)
				if file:
					hashes[full_path] = file.get_as_text().sha256_text()
					file.close()
		
		item = dir.get_next()
	
	dir.list_dir_end()
