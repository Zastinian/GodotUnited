@tool
extends EditorPlugin
class_name Relay

var network: NetworkService
var state: StateService
var sync: SyncService
var presence: PresenceService
var property_sync: PropertySync
var tree_sync: TreeSync
var file_sync: FileSync
var message_handler: MessageHandler
var ui: CollaborationUI

var settings: Dictionary = {}
var settings_path := "res://addons/GodotUnited/settings.json"

var session_active := false
var is_host := false
var pending_participants: Dictionary = {}
var approval_queue: Dictionary = {}

func _enter_tree() -> void:
	if OS.has_feature("standalone"):
		return
	
	name = "Relay"
	
	_load_settings()
	_initialize_services()
	_setup_ui()
	_connect_signals()

func _exit_tree() -> void:
	end_session()
	_cleanup_services()

func _initialize_services() -> void:
	network = NetworkService.new()
	network.name = "NetworkService"
	add_child(network)
	
	state = StateService.new()
	state.name = "StateService"
	add_child(state)
	
	sync = SyncService.new()
	sync.name = "SyncService"
	add_child(sync)
	
	presence = PresenceService.new()
	presence.name = "PresenceService"
	add_child(presence)
	
	property_sync = PropertySync.new()
	property_sync.name = "PropertySync"
	add_child(property_sync)
	
	tree_sync = TreeSync.new()
	tree_sync.name = "TreeSync"
	add_child(tree_sync)
	
	file_sync = FileSync.new()
	file_sync.name = "FileSync"
	add_child(file_sync)
	
	message_handler = MessageHandler.new()
	message_handler.name = "MessageHandler"
	add_child(message_handler)
	
	sync.initialize(network, state)
	presence.initialize(network)
	property_sync.initialize(sync)
	tree_sync.initialize(sync, property_sync)
	file_sync.initialize(state, sync)

func _cleanup_services() -> void:
	if ui:
		ui.queue_free()
	if file_sync:
		file_sync.queue_free()
	if tree_sync:
		tree_sync.queue_free()
	if property_sync:
		property_sync.queue_free()
	if presence:
		presence.queue_free()
	if sync:
		sync.queue_free()
	if state:
		state.queue_free()
	if network:
		network.queue_free()
	if message_handler:
		message_handler.queue_free()

func _setup_ui() -> void:
	ui = CollaborationUI.new()
	ui.relay = self
	ui.name = "CollaborationUI"
	
	var container := EditorInterface.get_editor_main_screen().get_parent()
	container.add_child(ui)
	
	add_control_to_container(EditorPlugin.CONTAINER_TOOLBAR, ui.get_toolbar_button())

func _connect_signals() -> void:
	network.host_started.connect(_on_host_started)
	network.connected_to_host.connect(_on_connected_to_host)
	network.disconnected_from_host.connect(_on_session_ended)
	network.client_connected.connect(_on_client_connected)
	network.client_disconnected.connect(_on_client_disconnected)
	network.message_received.connect(_on_message_received)
	
	sync.operation_applied.connect(_on_operation_applied)
	
	message_handler.connect_request_received.connect(_on_connect_request)
	message_handler.auth_accepted_received.connect(_on_auth_accepted)
	message_handler.state_begin_received.connect(_on_state_begin)
	message_handler.state_file_received.connect(_on_state_file)
	message_handler.state_complete_received.connect(_on_state_complete)
	message_handler.sync_ready_received.connect(_on_sync_ready)
	message_handler.sync_enabled_received.connect(_on_sync_enabled)
	message_handler.kick_received.connect(_on_kick)
	message_handler.approval_response_received.connect(_on_approval_response)
	message_handler.user_update_received.connect(_on_user_update)

func host_session(port: int) -> int:
	EditorInterface.save_all_scenes()
	
	var err := network.host(port)
	if err != OK:
		return err
	
	is_host = true
	session_active = true
	
	var username := settings.get("username", "Host") as String
	var local := presence.create_local_participant(1, username, true)
	_apply_saved_color_to_participant(local)
	
	state.start_watching()
	property_sync.start()
	tree_sync.start()
	file_sync.start()
	sync.enable_sync()
	presence.start_cursor_tracking()
	
	_observe_current_scene()
	
	return OK

func join_session(address: String, port: int, password: String = "") -> int:
	EditorInterface.save_all_scenes()
	
	var err := network.join(address, port)
	if err != OK:
		return err
	
	is_host = false
	session_active = true
	
	return OK

func end_session() -> void:
	session_active = false
	
	sync.disable_sync()
	property_sync.stop()
	tree_sync.stop()
	file_sync.stop()
	state.stop_watching()
	presence.stop_cursor_tracking()
	presence.clear_participants()
	
	network.disconnect_all()
	
	ui.on_session_ended()

func kick_user(user_id: int, reason: int) -> void:
	if not is_host:
		return
	
	var msg := Protocol.kick(reason)
	network.send_to(user_id, msg)
	
	await get_tree().create_timer(0.5).timeout
	
	if user_id in network.get_connected_peer_ids():
		network.multiplayer_peer.disconnect_peer(user_id)

func _on_host_started(_port: int) -> void:
	ui.on_session_started(true)

func _on_connected_to_host() -> void:
	var username := settings.get("username", "Guest") as String
	var password := settings.get("last_password", "") as String
	var saved_color: Array = settings.get("user_color", [0.2, 0.6, 1.0]) as Array
	
	var msg := Protocol.connect_request(username, password, saved_color)
	network.send_to(1, msg)

func _on_session_ended() -> void:
	session_active = false
	ui.on_session_ended()

func _on_client_connected(peer_id: int) -> void:
	pending_participants[peer_id] = Time.get_unix_time_from_system()

func _on_client_disconnected(peer_id: int) -> void:
	pending_participants.erase(peer_id)

func _on_message_received(sender_id: int, data: Dictionary) -> void:
	message_handler.handle(sender_id, data)

func _on_connect_request(sender_id: int, username: String, password: String, color: Array) -> void:
	if not is_host:
		return
	
	var server_settings := settings.get("server", {}) as Dictionary
	var expected_password := server_settings.get("password", "") as String
	if expected_password != "" and password != expected_password:
		var msg := Protocol.auth_rejected(Protocol.RejectReason.INVALID_PASSWORD)
		network.send_to(sender_id, msg)
		await get_tree().create_timer(0.5).timeout
		if sender_id in network.get_connected_peer_ids():
			network.multiplayer_peer.disconnect_peer(sender_id)
		return
	
	var ip_address := ""
	if sender_id in network.get_connected_peer_ids():
		var peer_info := network.multiplayer_peer.get_peer(sender_id)
		if peer_info:
			ip_address = str(peer_info.get_remote_address())
	
	var require_approval := server_settings.get("require_approval", false) as bool
	if require_approval:
		approval_queue[sender_id] = {
			"username": username,
			"ip_address": ip_address,
			"color": color,
			"timestamp": Time.get_unix_time_from_system()
		}
		ui.on_approval_request(sender_id, username, ip_address)
		return
	
	_accept_user(sender_id, username, ip_address, color)

func _on_auth_accepted(user_id: int, participants: Array) -> void:
	network.local_id = user_id
	sync.local_id = user_id
	
	var username := settings.get("username", "Guest") as String
	var local := presence.create_local_participant(user_id, username, false)
	_apply_saved_color_to_participant(local)
	
	for data in participants:
		if data.get("id", 0) != user_id:
			presence.add_participant(data)
	
	network.set_syncing()
	ui.on_session_started(false)

func _send_state_to_client(client_id: int) -> void:
	var client_hashes: Dictionary = {}
	var files_to_send := state.get_files_to_sync(client_hashes)
	
	var begin_msg := Protocol.state_begin(files_to_send.size(), state.get_vector_clock().to_dict())
	network.send_to(client_id, begin_msg)
	
	for path in files_to_send:
		var content := state.read_file(path)
		var file_msg := Protocol.state_file(path, content)
		network.send_to(client_id, file_msg)
	
	var complete_msg := Protocol.state_complete(state.get_vector_clock().to_dict())
	network.send_to(client_id, complete_msg)

var received_files := 0
var expected_files := 0
var modified_files_during_sync: Array[String] = []

func _on_state_begin(file_count: int, state_version: Dictionary) -> void:
	expected_files = file_count
	received_files = 0
	modified_files_during_sync.clear()
	
	state.workspace.vector_clock.from_dict(state_version)
	
	file_sync.suppress(true)

func _on_state_file(path: String, content: PackedByteArray) -> void:
	state.write_file(path, content)
	received_files += 1
	modified_files_during_sync.append(path)
	
	ui.update_sync_progress(received_files, expected_files)

func _on_state_complete(final_clock: Dictionary) -> void:
	state.workspace.vector_clock.from_dict(final_clock)
	
	EditorInterface.get_resource_filesystem().scan()
	
	await get_tree().create_timer(0.5).timeout
	
	file_sync.suppress(false)
	state.refresh_hashes()
	
	for path in modified_files_during_sync:
		if path.get_extension() == "tscn":
			var scene := EditorInterface.get_edited_scene_root()
			if scene and scene.scene_file_path == path:
				EditorInterface.reload_scene_from_path(path)
	
	sync.clear_queue()
	
	var ready_msg := Protocol.sync_ready(state.get_vector_clock().to_dict())
	network.send_to(1, ready_msg)

func _on_sync_ready(sender_id: int, client_clock: Dictionary) -> void:
	if not is_host:
		return
	
	var participant := presence.get_participant(sender_id)
	if participant:
		participant.state = Participant.ConnectionState.ACTIVE
	
	var msg := Protocol.sync_enabled()
	network.send_to(sender_id, msg)

func _on_sync_enabled() -> void:
	network.set_active()
	
	state.start_watching()
	property_sync.start()
	tree_sync.start()
	file_sync.start()
	sync.enable_sync()
	presence.start_cursor_tracking()
	
	_observe_current_scene()

func _on_kick(reason: int) -> void:
	end_session()
	ui.show_error(_get_kick_reason_text(reason))

func _on_operation_applied(op: Operation) -> void:
	match op.type:
		Operation.OpType.PROPERTY_CHANGE:
			property_sync.apply_remote_properties(op.scene_path, op.node_path, op.payload.get("properties", {}))
		Operation.OpType.NODE_ADD:
			tree_sync.apply_node_add(op.scene_path, op.node_path, op.payload.get("node_type", ""), op.payload.get("properties", {}))
		Operation.OpType.NODE_REMOVE:
			tree_sync.apply_node_remove(op.scene_path, op.node_path)
		Operation.OpType.NODE_RENAME:
			tree_sync.apply_node_rename(op.scene_path, op.node_path, op.payload.get("new_name", ""))
		Operation.OpType.NODE_REPARENT:
			tree_sync.apply_node_reparent(op.scene_path, op.node_path, op.payload.get("new_parent", NodePath()), op.payload.get("index", 0))
		Operation.OpType.FILE_ADD:
			file_sync.apply_file_add(op.payload.get("path", ""), op.payload.get("content", PackedByteArray()))
		Operation.OpType.FILE_MODIFY:
			file_sync.apply_file_modify(op.payload.get("path", ""), op.payload.get("content", PackedByteArray()))
		Operation.OpType.FILE_REMOVE:
			file_sync.apply_file_remove(op.payload.get("path", ""))

func _observe_current_scene() -> void:
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null:
		return
	
	if scene.scene_file_path.begins_with("res://addons/GodotUnited/"):
		return
	
	property_sync.observe_recursive(scene)
	tree_sync.observe_recursive(scene)

func _load_settings() -> void:
	if FileAccess.file_exists(settings_path):
		var file := FileAccess.open(settings_path, FileAccess.READ)
		if file:
			var json := JSON.new()
			json.parse(file.get_as_text())
			settings = json.data if json.data else {}
			file.close()

func _save_settings() -> void:
	var file := FileAccess.open(settings_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(settings, "  "))
		file.close()

func get_setting(key: String, default = null):
	return settings.get(key, default)

func set_setting(key: String, value) -> void:
	settings[key] = value
	_save_settings()

func _get_kick_reason_text(reason: int) -> String:
	match reason:
		Protocol.RejectReason.INVALID_PASSWORD:
			return "Invalid password"
		Protocol.RejectReason.BANNED:
			return "You are banned"
		Protocol.RejectReason.SERVER_FULL:
			return "Server is full"
		Protocol.RejectReason.REJECTED_BY_HOST:
			return "Connection rejected by host"
		Protocol.RejectReason.RATE_LIMITED:
			return "Connecting too quickly"
	return "Disconnected"

func _accept_user(user_id: int, username: String, ip_address: String, color: Array = []) -> void:
	var c := [1.0, 1.0, 1.0]
	if color.size() >= 3:
		c = color
	
	EditorInterface.save_all_scenes()
	
	var participant := presence.add_participant({
		"id": user_id,
		"name": username,
		"color": c,
		"role": Participant.Role.GUEST,
		"state": Participant.ConnectionState.SYNCING,
		"ip_address": ip_address,
		"approved_at": Time.get_unix_time_from_system()
	})
	
	pending_participants.erase(user_id)
	
	var participant_dicts: Array[Dictionary] = []
	for p in presence.get_all_participants():
		participant_dicts.append(p.to_dict())
	
	var auth_msg := Protocol.auth_accepted(user_id, participant_dicts)
	network.send_to(user_id, auth_msg)
	
	presence.broadcast_participant(participant)
	_send_state_to_client(user_id)

func approve_user(user_id: int) -> void:
	if not is_host:
		return
	
	if not approval_queue.has(user_id):
		return
	
	var data: Dictionary = approval_queue[user_id]
	approval_queue.erase(user_id)
	
	_accept_user(user_id, data.username, data.ip_address, data.get("color", []))

func reject_user(user_id: int) -> void:
	if not is_host:
		return
	
	approval_queue.erase(user_id)
	
	var msg := Protocol.auth_rejected(Protocol.RejectReason.REJECTED_BY_HOST)
	network.send_to(user_id, msg)
	
	await get_tree().create_timer(0.5).timeout
	if user_id in network.get_connected_peer_ids():
		network.multiplayer_peer.disconnect_peer(user_id)

func update_user_color(color: Color) -> void:
	var local_participant := presence.get_local_participant()
	if local_participant:
		local_participant.color = color
	
	set_setting("user_color", [color.r, color.g, color.b])
	
	if session_active:
		var msg := Protocol.user_update(network.local_id, {"color": [color.r, color.g, color.b]})
		network.broadcast(msg)

func _on_approval_response(user_id: int, approved: bool) -> void:
	pass

func _on_user_update(user_id: int, properties: Dictionary) -> void:
	var participant := presence.get_participant(user_id)
	if not participant:
		return
	
	if properties.has("color"):
		var c: Array = properties.color
		participant.color = Color(c[0], c[1], c[2])
		ui.update_user_entry(participant)
	
	if is_host:
		network.broadcast(Protocol.user_update(user_id, properties), [user_id])

func get_approval_queue() -> Dictionary:
	return approval_queue

func _apply_saved_color_to_participant(participant: Participant) -> void:
	var saved_color: Array = settings.get("user_color", [0.2, 0.6, 1.0]) as Array
	if saved_color.size() >= 3:
		participant.color = Color(saved_color[0], saved_color[1], saved_color[2])
