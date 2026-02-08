@tool
extends Node
class_name PresenceService

signal participant_joined(participant: Participant)
signal participant_left(participant: Participant)
signal participant_updated(participant: Participant)
signal cursor_updated(participant: Participant)
signal focus_updated(participant: Participant)
signal script_cursor_updated(participant: Participant)

var network: NetworkService
var message_handler: MessageHandler
var participants: Dictionary = {}
var local_participant: Participant
var cursor_update_timer: Timer

var last_cursor_2d: Vector2 = Vector2.ZERO
var last_cursor_3d: Vector3 = Vector3.ZERO
var last_rotation_3d: Vector3 = Vector3.ZERO
var last_script_path: String = ""
var last_script_line: int = 0
var last_script_column: int = 0

const CURSOR_UPDATE_RATE := 0.05

func _ready() -> void:
	message_handler = MessageHandler.new()
	add_child(message_handler)
	
	message_handler.user_joined_received.connect(_on_user_joined)
	message_handler.user_left_received.connect(_on_user_left)
	message_handler.user_list_received.connect(_on_user_list)
	message_handler.cursor_update_received.connect(_on_cursor_update)
	message_handler.focus_update_received.connect(_on_focus_update)
	message_handler.script_cursor_update_received.connect(_on_script_cursor_update)
	
	cursor_update_timer = Timer.new()
	cursor_update_timer.wait_time = CURSOR_UPDATE_RATE
	cursor_update_timer.timeout.connect(_send_cursor_update)
	add_child(cursor_update_timer)

func initialize(net: NetworkService) -> void:
	network = net
	network.message_received.connect(_on_message_received)
	network.client_disconnected.connect(_on_client_disconnected)

func create_local_participant(user_id: int, username: String, is_host: bool) -> Participant:
	local_participant = Participant.new(user_id)
	local_participant.name = username
	local_participant.role = Participant.Role.HOST if is_host else Participant.Role.GUEST
	local_participant.state = Participant.ConnectionState.ACTIVE
	
	participants[user_id] = local_participant
	return local_participant

func add_participant(data: Dictionary) -> Participant:
	var participant := Participant.from_dict(data)
	participants[participant.id] = participant
	participant_joined.emit(participant)
	return participant

func remove_participant(user_id: int) -> void:
	if participants.has(user_id):
		var participant: Participant = participants[user_id]
		participants.erase(user_id)
		participant_left.emit(participant)

func get_participant(user_id: int) -> Participant:
	return participants.get(user_id)

func get_all_participants() -> Array[Participant]:
	var result: Array[Participant] = []
	for p in participants.values():
		result.append(p)
	return result

func get_remote_participants() -> Array[Participant]:
	var result: Array[Participant] = []
	for p in participants.values():
		if local_participant == null or p.id != local_participant.id:
			result.append(p)
	return result

func get_local_participant() -> Participant:
	return local_participant

func clear_participants() -> void:
	participants.clear()
	local_participant = null

func start_cursor_tracking() -> void:
	cursor_update_timer.start()

func stop_cursor_tracking() -> void:
	cursor_update_timer.stop()

func update_local_cursor(pos_2d: Vector2, pos_3d: Vector3, rot_3d: Vector3) -> void:
	last_cursor_2d = pos_2d
	last_cursor_3d = pos_3d
	last_rotation_3d = rot_3d

func update_local_focus(scene: String, node_path: NodePath) -> void:
	if local_participant == null:
		return
	
	local_participant.current_scene = scene
	local_participant.current_node = node_path
	
	var msg := Protocol.focus_update(scene, str(node_path))
	network.broadcast(msg)

func update_local_script_cursor(path: String, line: int, column: int) -> void:
	last_script_path = path
	last_script_line = line
	last_script_column = column

func broadcast_participant(participant: Participant) -> void:
	var msg := Protocol.user_joined(participant.to_dict())
	network.broadcast(msg, [participant.id])

func send_user_list(target_id: int) -> void:
	var participant_dicts: Array[Dictionary] = []
	for p in participants.values():
		participant_dicts.append(p.to_dict())
	
	var msg := Protocol.user_list(participant_dicts)
	network.send_to(target_id, msg)

func _send_cursor_update() -> void:
	if network == null or not network.is_session_active():
		return
	
	if local_participant == null:
		return
	
	local_participant.cursor_2d = last_cursor_2d
	local_participant.cursor_3d = last_cursor_3d
	local_participant.rotation_3d = last_rotation_3d
	local_participant.current_script = last_script_path
	local_participant.script_line = last_script_line
	local_participant.script_column = last_script_column
	
	var msg := Protocol.cursor_update(last_cursor_2d, last_cursor_3d, last_rotation_3d)
	network.broadcast_unreliable(msg)
	
	if last_script_path != "":
		var script_msg := Protocol.script_cursor_update(last_script_path, last_script_line, last_script_column)
		network.broadcast_unreliable(script_msg)

func _on_message_received(sender_id: int, data: Dictionary) -> void:
	message_handler.handle(sender_id, data)

func _on_client_disconnected(peer_id: int) -> void:
	remove_participant(peer_id)

func _on_user_joined(data: Dictionary) -> void:
	add_participant(data)

func _on_user_left(user_id: int) -> void:
	remove_participant(user_id)

func _on_user_list(participant_list: Array) -> void:
	for data in participant_list:
		if not participants.has(data.get("id", 0)):
			add_participant(data)

func _on_cursor_update(sender_id: int, pos_2d: Vector2, pos_3d: Vector3, rot_3d: Vector3) -> void:
	var participant := get_participant(sender_id)
	if participant == null:
		return
	
	participant.cursor_2d = pos_2d
	participant.cursor_3d = pos_3d
	participant.rotation_3d = rot_3d
	cursor_updated.emit(participant)

func _on_focus_update(sender_id: int, scene: String, node_path: String) -> void:
	var participant := get_participant(sender_id)
	if participant == null:
		return
	
	participant.current_scene = scene
	participant.current_node = NodePath(node_path)
	focus_updated.emit(participant)

func _on_script_cursor_update(sender_id: int, script_path: String, line: int, column: int) -> void:
	var participant := get_participant(sender_id)
	if participant == null:
		return
	
	participant.current_script = script_path
	participant.script_line = line
	participant.script_column = column
	script_cursor_updated.emit(participant)
