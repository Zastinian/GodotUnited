@tool
extends Node
class_name NetworkService

signal connection_state_changed(new_state: int)
signal host_started(port: int)
signal client_connected(peer_id: int)
signal client_disconnected(peer_id: int)
signal connected_to_host()
signal disconnected_from_host()
signal message_received(sender_id: int, data: Dictionary)

enum ConnectionState {
	DISCONNECTED,
	CONNECTING,
	AUTHENTICATING,
	SYNCING,
	ACTIVE
}

var multiplayer_peer: ENetMultiplayerPeer
var state: ConnectionState = ConnectionState.DISCONNECTED
var is_host: bool = false
var local_id: int = 0
var heartbeat_timer: Timer
var pending_heartbeats: Dictionary = {}

func _ready() -> void:
	multiplayer_peer = ENetMultiplayerPeer.new()
	
	heartbeat_timer = Timer.new()
	heartbeat_timer.wait_time = Protocol.HEARTBEAT_INTERVAL
	heartbeat_timer.timeout.connect(_send_heartbeat)
	add_child(heartbeat_timer)

func _exit_tree() -> void:
	disconnect_all()

func host(port: int, max_clients: int = 32) -> int:
	if is_session_active():
		disconnect_all()
	
	if multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		multiplayer_peer.close()
		multiplayer_peer = ENetMultiplayerPeer.new()
	
	var err := multiplayer_peer.create_server(port, max_clients)
	if err != OK:
		return err
	
	multiplayer.multiplayer_peer = multiplayer_peer
	
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	
	is_host = true
	local_id = 1
	_set_state(ConnectionState.ACTIVE)
	heartbeat_timer.start()
	
	host_started.emit(port)
	return OK

func join(address: String, port: int) -> int:
	if is_session_active():
		disconnect_all()
	
	if multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		multiplayer_peer.close()
		multiplayer_peer = ENetMultiplayerPeer.new()
	
	var err := multiplayer_peer.create_client(address, port)
	if err != OK:
		return err
	
	multiplayer.multiplayer_peer = multiplayer_peer
	
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.server_disconnected.is_connected(_on_disconnected_from_server):
		multiplayer.server_disconnected.connect(_on_disconnected_from_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	
	is_host = false
	_set_state(ConnectionState.CONNECTING)
	
	return OK

func disconnect_all() -> void:
	heartbeat_timer.stop()
	pending_heartbeats.clear()
	
	if multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.disconnect(_on_peer_connected)
	if multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	if multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.disconnect(_on_connected_to_server)
	if multiplayer.server_disconnected.is_connected(_on_disconnected_from_server):
		multiplayer.server_disconnected.disconnect(_on_disconnected_from_server)
	if multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.disconnect(_on_connection_failed)
	
	if multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer = null
	
	if multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		multiplayer_peer.close()
	
	multiplayer_peer = ENetMultiplayerPeer.new()
	
	is_host = false
	local_id = 0
	_set_state(ConnectionState.DISCONNECTED)

func send_to(peer_id: int, data: Dictionary) -> void:
	if not is_session_active():
		return
	_rpc_send.rpc_id(peer_id, data)

func broadcast(data: Dictionary, exclude: Array[int] = []) -> void:
	if not is_session_active():
		return
	
	for peer_id in get_connected_peer_ids():
		if peer_id not in exclude:
			_rpc_send.rpc_id(peer_id, data)

func broadcast_unreliable(data: Dictionary, exclude: Array[int] = []) -> void:
	if not is_session_active():
		return
	
	for peer_id in get_connected_peer_ids():
		if peer_id not in exclude:
			_rpc_send_unreliable.rpc_id(peer_id, data)

func is_session_active() -> bool:
	return state != ConnectionState.DISCONNECTED and multiplayer.has_multiplayer_peer()

func is_fully_synced() -> bool:
	return state == ConnectionState.ACTIVE

func get_connected_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	if not multiplayer.has_multiplayer_peer():
		return ids
	
	for peer_id in multiplayer.get_peers():
		ids.append(peer_id)
	
	return ids

func set_authenticating() -> void:
	_set_state(ConnectionState.AUTHENTICATING)

func set_syncing() -> void:
	_set_state(ConnectionState.SYNCING)

func set_active() -> void:
	_set_state(ConnectionState.ACTIVE)
	heartbeat_timer.start()

func _set_state(new_state: ConnectionState) -> void:
	if state != new_state:
		state = new_state
		connection_state_changed.emit(new_state)

func _on_peer_connected(peer_id: int) -> void:
	client_connected.emit(peer_id)

func _on_peer_disconnected(peer_id: int) -> void:
	pending_heartbeats.erase(peer_id)
	client_disconnected.emit(peer_id)

func _on_connected_to_server() -> void:
	local_id = multiplayer.get_unique_id()
	_set_state(ConnectionState.AUTHENTICATING)
	connected_to_host.emit()

func _on_disconnected_from_server() -> void:
	heartbeat_timer.stop()
	_set_state(ConnectionState.DISCONNECTED)
	disconnected_from_host.emit()

func _on_connection_failed() -> void:
	_set_state(ConnectionState.DISCONNECTED)

func _send_heartbeat() -> void:
	if not is_session_active():
		return
	
	var msg := Protocol.heartbeat()
	broadcast(msg)
	
	var now := Time.get_unix_time_from_system()
	for peer_id in pending_heartbeats.keys():
		if now - pending_heartbeats[peer_id] > Protocol.HEARTBEAT_TIMEOUT:
			if is_host and peer_id in multiplayer.get_peers():
				multiplayer_peer.disconnect_peer(peer_id)

func _on_heartbeat_received(sender_id: int) -> void:
	pending_heartbeats[sender_id] = Time.get_unix_time_from_system()

@rpc("any_peer", "reliable")
func _rpc_send(data: Dictionary) -> void:
	var sender_id := multiplayer.get_remote_sender_id()
	message_received.emit(sender_id, data)

@rpc("any_peer", "unreliable")
func _rpc_send_unreliable(data: Dictionary) -> void:
	var sender_id := multiplayer.get_remote_sender_id()
	message_received.emit(sender_id, data)
