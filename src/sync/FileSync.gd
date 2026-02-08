@tool
extends Node
class_name FileSync

signal file_changed_locally(path: String, content: PackedByteArray)
signal file_removed_locally(path: String)
signal file_changed_remotely(path: String)
signal file_removed_remotely(path: String)

var state_service: StateService
var sync_service: SyncService
var enabled: bool = false
var suppress_events: bool = false

func _ready() -> void:
	pass

func initialize(state: StateService, sync: SyncService) -> void:
	state_service = state
	sync_service = sync
	state_service.file_hash_updated.connect(_on_file_hash_updated)

func start() -> void:
	enabled = true
	state_service.start_watching()

func stop() -> void:
	enabled = false
	state_service.stop_watching()

func suppress(value: bool) -> void:
	suppress_events = value
	state_service.suppress_events(value)

func apply_file_add(path: String, content: PackedByteArray) -> void:
	if not state_service.is_path_safe(path):
		return
	
	suppress(true)
	state_service.write_file(path, content)
	
	EditorInterface.get_resource_filesystem().scan()
	
	await get_tree().create_timer(0.5).timeout
	state_service.refresh_hashes()
	suppress(false)
	
	file_changed_remotely.emit(path)

func apply_file_modify(path: String, content: PackedByteArray) -> void:
	if not state_service.is_path_safe(path):
		return
	
	suppress(true)
	state_service.write_file(path, content)
	
	if path.get_extension() == "tscn":
		_reload_scene_if_open(path)
	
	EditorInterface.get_resource_filesystem().scan()
	
	await get_tree().create_timer(0.5).timeout
	state_service.refresh_hashes()
	suppress(false)
	
	file_changed_remotely.emit(path)

func apply_file_remove(path: String) -> void:
	if not state_service.is_path_safe(path):
		return
	
	suppress(true)
	state_service.delete_file(path)
	
	EditorInterface.get_resource_filesystem().scan()
	
	await get_tree().create_timer(1.0).timeout
	state_service.refresh_hashes()
	suppress(false)
	
	file_removed_remotely.emit(path)

func _on_file_hash_updated(path: String, new_hash: String) -> void:
	if not enabled or suppress_events:
		return
	
	if sync_service == null:
		return
	
	if new_hash == "":
		sync_service.submit_file_remove(path)
		file_removed_locally.emit(path)
	else:
		var content := state_service.read_file(path)
		if content.size() > 0:
			if state_service.workspace.file_hashes.has(path):
				sync_service.submit_file_modify(path, content)
			else:
				sync_service.submit_file_add(path, content)
			file_changed_locally.emit(path, content)

func _reload_scene_if_open(path: String) -> void:
	var current_scene := EditorInterface.get_edited_scene_root()
	if current_scene and current_scene.scene_file_path == path:
		EditorInterface.mark_scene_as_unsaved()
	
	EditorInterface.reload_scene_from_path(path)
