@tool
class_name Protocol

enum MessageType {
	CONNECT_REQUEST,
	AUTH_ACCEPTED,
	AUTH_REJECTED,
	STATE_BEGIN,
	STATE_FILE,
	STATE_COMPLETE,
	SYNC_READY,
	SYNC_ENABLED,
	OPERATION,
	OPERATION_BATCH,
	CURSOR_UPDATE,
	FOCUS_UPDATE,
	USER_JOINED,
	USER_LEFT,
	USER_LIST,
	CHAT_MESSAGE,
	KICK,
	HEARTBEAT,
	APPROVAL_REQUEST,
	APPROVAL_RESPONSE,
	USER_UPDATE,
	SCRIPT_CURSOR_UPDATE
}

enum RejectReason {
	INVALID_PASSWORD,
	BANNED,
	SERVER_FULL,
	REJECTED_BY_HOST,
	RATE_LIMITED
}

const VERSION := 1
const HEARTBEAT_INTERVAL := 5.0
const HEARTBEAT_TIMEOUT := 15.0

static func create_message(msg_type: MessageType, data: Dictionary = {}) -> Dictionary:
	return {
		"v": VERSION,
		"t": msg_type,
		"d": data,
		"ts": Time.get_unix_time_from_system()
	}

static func parse_message(raw: Dictionary) -> Dictionary:
	if not raw.has("v") or not raw.has("t"):
		return {}
	if raw["v"] != VERSION:
		return {}
	return {
		"type": raw["t"],
		"data": raw.get("d", {}),
		"timestamp": raw.get("ts", 0.0)
	}

static func connect_request(username: String, password: String, color: Array = []) -> Dictionary:
	return create_message(MessageType.CONNECT_REQUEST, {
		"username": username,
		"password": password,
		"color": color
	})

static func auth_accepted(user_id: int, participants: Array[Dictionary]) -> Dictionary:
	return create_message(MessageType.AUTH_ACCEPTED, {
		"user_id": user_id,
		"participants": participants
	})

static func auth_rejected(reason: RejectReason) -> Dictionary:
	return create_message(MessageType.AUTH_REJECTED, {
		"reason": reason
	})

static func state_begin(file_count: int, state_version: Dictionary) -> Dictionary:
	return create_message(MessageType.STATE_BEGIN, {
		"file_count": file_count,
		"state_version": state_version
	})

static func state_file(path: String, content: PackedByteArray) -> Dictionary:
	return create_message(MessageType.STATE_FILE, {
		"path": path,
		"content": content
	})

static func state_complete(final_clock: Dictionary) -> Dictionary:
	return create_message(MessageType.STATE_COMPLETE, {
		"final_clock": final_clock
	})

static func sync_ready(client_clock: Dictionary) -> Dictionary:
	return create_message(MessageType.SYNC_READY, {
		"client_clock": client_clock
	})

static func sync_enabled() -> Dictionary:
	return create_message(MessageType.SYNC_ENABLED)

static func operation(op: Dictionary) -> Dictionary:
	return create_message(MessageType.OPERATION, op)

static func operation_batch(ops: Array[Dictionary]) -> Dictionary:
	return create_message(MessageType.OPERATION_BATCH, {
		"operations": ops
	})

static func cursor_update(pos_2d: Vector2, pos_3d: Vector3, rot_3d: Vector3) -> Dictionary:
	return create_message(MessageType.CURSOR_UPDATE, {
		"pos_2d": [pos_2d.x, pos_2d.y],
		"pos_3d": [pos_3d.x, pos_3d.y, pos_3d.z],
		"rot_3d": [rot_3d.x, rot_3d.y, rot_3d.z]
	})

static func focus_update(scene: String, node_path: String) -> Dictionary:
	return create_message(MessageType.FOCUS_UPDATE, {
		"scene": scene,
		"node_path": node_path
	})

static func user_joined(participant: Dictionary) -> Dictionary:
	return create_message(MessageType.USER_JOINED, participant)

static func user_left(user_id: int) -> Dictionary:
	return create_message(MessageType.USER_LEFT, {
		"user_id": user_id
	})

static func user_list(participants: Array[Dictionary]) -> Dictionary:
	return create_message(MessageType.USER_LIST, {
		"participants": participants
	})

static func chat_message(sender_id: int, text: String) -> Dictionary:
	return create_message(MessageType.CHAT_MESSAGE, {
		"sender_id": sender_id,
		"text": text
	})

static func kick(reason: RejectReason) -> Dictionary:
	return create_message(MessageType.KICK, {
		"reason": reason
	})

static func heartbeat() -> Dictionary:
	return create_message(MessageType.HEARTBEAT)

static func approval_request(user_id: int, username: String, ip_address: String) -> Dictionary:
	return create_message(MessageType.APPROVAL_REQUEST, {
		"user_id": user_id,
		"username": username,
		"ip_address": ip_address
	})

static func approval_response(user_id: int, approved: bool) -> Dictionary:
	return create_message(MessageType.APPROVAL_RESPONSE, {
		"user_id": user_id,
		"approved": approved
	})

static func user_update(user_id: int, properties: Dictionary) -> Dictionary:
	return create_message(MessageType.USER_UPDATE, {
		"user_id": user_id,
		"properties": properties
	})

static func script_cursor_update(script_path: String, line: int, column: int) -> Dictionary:
	return create_message(MessageType.SCRIPT_CURSOR_UPDATE, {
		"script_path": script_path,
		"line": line,
		"column": column
	})
