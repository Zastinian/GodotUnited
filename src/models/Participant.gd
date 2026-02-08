@tool
class_name Participant

enum Role {
	HOST,
	GUEST
}

enum ConnectionState {
	AUTHENTICATING,
	SYNCING,
	ACTIVE,
	DISCONNECTING
}

var id: int
var name: String
var color: Color
var role: Role
var state: ConnectionState
var peer: ENetPacketPeer
var joined_at: float
var current_scene: String
var current_node: NodePath
var cursor_2d: Vector2
var cursor_3d: Vector3
var rotation_3d: Vector3
var current_script: String
var script_line: int
var script_column: int
var permissions: Array[int]
var ip_address: String
var pending_approval: bool
var approved_at: float

static var DEFAULT_PERMISSIONS: Array[int] = [0, 1, 2, 3, 4, 5]

func _init(peer_id: int = 0, peer_ref: ENetPacketPeer = null) -> void:
	id = peer_id
	peer = peer_ref
	name = "User_%d" % peer_id
	color = Color(randf(), randf(), randf())
	role = Role.GUEST
	state = ConnectionState.AUTHENTICATING
	joined_at = Time.get_unix_time_from_system()
	current_scene = ""
	current_node = NodePath()
	cursor_2d = Vector2.ZERO
	cursor_3d = Vector3.ZERO
	rotation_3d = Vector3.ZERO
	current_script = ""
	script_line = 0
	script_column = 0
	permissions = DEFAULT_PERMISSIONS.duplicate()
	ip_address = ""
	pending_approval = false
	approved_at = 0.0

func has_permission(permission_id: int) -> bool:
	return permission_id in permissions

func is_connected_peer() -> bool:
	if peer == null:
		return role == Role.HOST
	return peer.get_state() == ENetPacketPeer.STATE_CONNECTED

func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"color": [color.r, color.g, color.b],
		"role": role,
		"state": state,
		"joined_at": joined_at,
		"current_scene": current_scene,
		"current_node": str(current_node),
		"current_script": current_script,
		"script_line": script_line,
		"script_column": script_column,
		"permissions": permissions,
		"ip_address": ip_address,
		"pending_approval": pending_approval,
		"approved_at": approved_at
	}

static func from_dict(data: Dictionary) -> Participant:
	var p := Participant.new(data.get("id", 0))
	p.name = data.get("name", "Unknown")
	
	var c := data.get("color", [1.0, 1.0, 1.0])
	p.color = Color(c[0], c[1], c[2])
	
	p.role = data.get("role", Role.GUEST)
	p.state = data.get("state", ConnectionState.AUTHENTICATING)
	p.joined_at = data.get("joined_at", 0.0)
	p.current_scene = data.get("current_scene", "")
	p.current_node = NodePath(data.get("current_node", ""))
	p.current_script = data.get("current_script", "")
	p.script_line = data.get("script_line", 0)
	p.script_column = data.get("script_column", 0)
	p.permissions = data.get("permissions", DEFAULT_PERMISSIONS.duplicate())
	p.ip_address = data.get("ip_address", "")
	p.pending_approval = data.get("pending_approval", false)
	p.approved_at = data.get("approved_at", 0.0)
	
	return p
