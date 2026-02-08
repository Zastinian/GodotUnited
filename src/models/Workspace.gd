@tool
class_name Workspace

var file_hashes: Dictionary = {}
var vector_clock: VectorClock
var pending_operations: Array[Operation] = []

func _init() -> void:
	vector_clock = VectorClock.new()

func generate_snapshot() -> Dictionary:
	return {
		"file_hashes": file_hashes.duplicate(),
		"vector_clock": vector_clock.to_dict(),
		"timestamp": Time.get_unix_time_from_system()
	}

func load_snapshot(data: Dictionary) -> void:
	file_hashes = data.get("file_hashes", {}).duplicate()
	if data.has("vector_clock"):
		vector_clock.from_dict(data["vector_clock"])

func add_pending(op: Operation) -> void:
	pending_operations.append(op)

func get_pending_count() -> int:
	return pending_operations.size()

func clear_pending() -> void:
	pending_operations.clear()

func pop_pending() -> Array[Operation]:
	var ops := pending_operations.duplicate()
	pending_operations.clear()
	return ops
