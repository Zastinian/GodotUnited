@tool
class_name ConflictResolver

enum Resolution {
	ACCEPT_LOCAL,
	ACCEPT_REMOTE,
	MERGE,
	REJECT
}

static func resolve_property_conflict(local_op: Operation, remote_op: Operation) -> Resolution:
	var comparison := local_op.timestamp.compare(remote_op.timestamp)
	
	if comparison > 0:
		return Resolution.ACCEPT_LOCAL
	elif comparison < 0:
		return Resolution.ACCEPT_REMOTE
	else:
		if local_op.origin_id < remote_op.origin_id:
			return Resolution.ACCEPT_LOCAL
		else:
			return Resolution.ACCEPT_REMOTE

static func resolve_tree_conflict(local_op: Operation, remote_op: Operation) -> Resolution:
	if local_op.type == Operation.OpType.NODE_REMOVE or remote_op.type == Operation.OpType.NODE_REMOVE:
		if local_op.type == Operation.OpType.NODE_REMOVE and remote_op.type != Operation.OpType.NODE_REMOVE:
			return Resolution.ACCEPT_LOCAL
		elif remote_op.type == Operation.OpType.NODE_REMOVE and local_op.type != Operation.OpType.NODE_REMOVE:
			return Resolution.ACCEPT_REMOTE
	
	return resolve_property_conflict(local_op, remote_op)

static func merge_property_dicts(base: Dictionary, local_changes: Dictionary, remote_changes: Dictionary, local_clock: VectorClock, remote_clock: VectorClock) -> Dictionary:
	var result := base.duplicate()
	var comparison := local_clock.compare(remote_clock)
	
	for key in local_changes:
		if not remote_changes.has(key):
			result[key] = local_changes[key]
		else:
			if comparison >= 0:
				result[key] = local_changes[key]
			else:
				result[key] = remote_changes[key]
	
	for key in remote_changes:
		if not local_changes.has(key):
			result[key] = remote_changes[key]
	
	return result

static func should_apply_operation(pending_ops: Array[Operation], incoming: Operation) -> bool:
	for pending in pending_ops:
		if pending.scene_path == incoming.scene_path and pending.node_path == incoming.node_path:
			if pending.type == incoming.type:
				var resolution := resolve_property_conflict(pending, incoming)
				if resolution == Resolution.ACCEPT_LOCAL:
					return false
	
	return true

static func order_operations(ops: Array[Operation]) -> Array[Operation]:
	var sorted := ops.duplicate()
	sorted.sort_custom(_compare_by_timestamp)
	return sorted

static func _compare_by_timestamp(a: Operation, b: Operation) -> bool:
	var comparison := a.timestamp.compare(b.timestamp)
	if comparison != 0:
		return comparison < 0
	return a.origin_id < b.origin_id
