@tool
extends Node
class_name MessageHandler

signal message_received(sender_id: int, msg_type: int, data: Dictionary)
signal connect_request_received(sender_id: int, username: String, password: String, color: Array)
signal auth_accepted_received(user_id: int, participants: Array)
signal auth_rejected_received(reason: int)
signal state_begin_received(file_count: int, state_version: Dictionary)
signal state_file_received(path: String, content: PackedByteArray)
signal state_complete_received(final_clock: Dictionary)
signal sync_ready_received(sender_id: int, client_clock: Dictionary)
signal sync_enabled_received()
signal operation_received(sender_id: int, op: Dictionary)
signal operation_batch_received(sender_id: int, ops: Array)
signal cursor_update_received(sender_id: int, pos_2d: Vector2, pos_3d: Vector3, rot_3d: Vector3)
signal focus_update_received(sender_id: int, scene: String, node_path: String)
signal user_joined_received(participant: Dictionary)
signal user_left_received(user_id: int)
signal user_list_received(participants: Array)
signal chat_message_received(sender_id: int, text: String)
signal kick_received(reason: int)
signal heartbeat_received(sender_id: int)
signal approval_request_received(user_id: int, username: String, ip_address: String)
signal approval_response_received(user_id: int, approved: bool)
signal user_update_received(user_id: int, properties: Dictionary)
signal script_cursor_update_received(sender_id: int, script_path: String, line: int, column: int)

func handle(sender_id: int, raw: Dictionary) -> void:
	var parsed := Protocol.parse_message(raw)
	if parsed.is_empty():
		return
	
	var msg_type: int = parsed["type"]
	var data: Dictionary = parsed["data"]
	
	message_received.emit(sender_id, msg_type, data)
	
	match msg_type:
		Protocol.MessageType.CONNECT_REQUEST:
			connect_request_received.emit(sender_id, data.get("username", ""), data.get("password", ""), data.get("color", []))
		
		Protocol.MessageType.AUTH_ACCEPTED:
			auth_accepted_received.emit(data.get("user_id", 0), data.get("participants", []))
		
		Protocol.MessageType.AUTH_REJECTED:
			auth_rejected_received.emit(data.get("reason", 0))
		
		Protocol.MessageType.STATE_BEGIN:
			state_begin_received.emit(data.get("file_count", 0), data.get("state_version", {}))
		
		Protocol.MessageType.STATE_FILE:
			state_file_received.emit(data.get("path", ""), data.get("content", PackedByteArray()))
		
		Protocol.MessageType.STATE_COMPLETE:
			state_complete_received.emit(data.get("final_clock", {}))
		
		Protocol.MessageType.SYNC_READY:
			sync_ready_received.emit(sender_id, data.get("client_clock", {}))
		
		Protocol.MessageType.SYNC_ENABLED:
			sync_enabled_received.emit()
		
		Protocol.MessageType.OPERATION:
			operation_received.emit(sender_id, data)
		
		Protocol.MessageType.OPERATION_BATCH:
			operation_batch_received.emit(sender_id, data.get("operations", []))
		
		Protocol.MessageType.CURSOR_UPDATE:
			var p2 := data.get("pos_2d", [0, 0])
			var p3 := data.get("pos_3d", [0, 0, 0])
			var r3 := data.get("rot_3d", [0, 0, 0])
			cursor_update_received.emit(
				sender_id,
				Vector2(p2[0], p2[1]),
				Vector3(p3[0], p3[1], p3[2]),
				Vector3(r3[0], r3[1], r3[2])
			)
		
		Protocol.MessageType.FOCUS_UPDATE:
			focus_update_received.emit(sender_id, data.get("scene", ""), data.get("node_path", ""))
		
		Protocol.MessageType.USER_JOINED:
			user_joined_received.emit(data)
		
		Protocol.MessageType.USER_LEFT:
			user_left_received.emit(data.get("user_id", 0))
		
		Protocol.MessageType.USER_LIST:
			user_list_received.emit(data.get("participants", []))
		
		Protocol.MessageType.CHAT_MESSAGE:
			chat_message_received.emit(data.get("sender_id", 0), data.get("text", ""))
		
		Protocol.MessageType.KICK:
			kick_received.emit(data.get("reason", 0))
		
		Protocol.MessageType.HEARTBEAT:
			heartbeat_received.emit(sender_id)
		
		Protocol.MessageType.APPROVAL_REQUEST:
			approval_request_received.emit(data.get("user_id", 0), data.get("username", ""), data.get("ip_address", ""))
		
		Protocol.MessageType.APPROVAL_RESPONSE:
			approval_response_received.emit(data.get("user_id", 0), data.get("approved", false))
		
		Protocol.MessageType.USER_UPDATE:
			user_update_received.emit(data.get("user_id", 0), data.get("properties", {}))
		
		Protocol.MessageType.SCRIPT_CURSOR_UPDATE:
			script_cursor_update_received.emit(
				sender_id,
				data.get("script_path", ""),
				data.get("line", 0),
				data.get("column", 0)
			)
