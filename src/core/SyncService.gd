@tool
extends Node
class_name SyncService

signal sync_enabled()
signal sync_disabled()
signal operation_applied(op: Operation)
signal operation_queued(op: Operation)

var network: NetworkService
var state: StateService
var message_handler: MessageHandler

var sync_active: bool = false
var operation_queue: Array[Operation] = []
var processed_operation_ids: Dictionary = {}
var local_id: int = 0

const MAX_PROCESSED_CACHE := 1000

func _ready() -> void:
	message_handler = MessageHandler.new()
	add_child(message_handler)
	
	message_handler.operation_received.connect(_on_operation_received)
	message_handler.operation_batch_received.connect(_on_operation_batch_received)

func initialize(net: NetworkService, st: StateService) -> void:
	network = net
	state = st
	local_id = network.local_id
	
	network.message_received.connect(_on_message_received)

func enable_sync() -> void:
	if sync_active:
		return
	
	sync_active = true
	_process_queued_operations()
	sync_enabled.emit()

func disable_sync() -> void:
	sync_active = false
	sync_disabled.emit()

func queue_operation(op: Operation) -> void:
	operation_queue.append(op)
	operation_queued.emit(op)

func submit_operation(op: Operation) -> void:
	if not sync_active:
		queue_operation(op)
		return
	
	op.origin_id = local_id
	state.increment_clock(local_id)
	op.timestamp = state.get_vector_clock().duplicate_clock()
	
	_mark_processed(op.id)
	_broadcast_operation(op)
	operation_applied.emit(op)

func submit_property_change(scene: String, path: NodePath, properties: Dictionary) -> void:
	var op := Operation.new()
	op.set_property_change(scene, path, properties)
	submit_operation(op)

func submit_node_add(scene: String, path: NodePath, node_type: String, properties: Dictionary) -> void:
	var op := Operation.new()
	op.set_node_add(scene, path, node_type, properties)
	submit_operation(op)

func submit_node_remove(scene: String, path: NodePath) -> void:
	var op := Operation.new()
	op.set_node_remove(scene, path)
	submit_operation(op)

func submit_node_rename(scene: String, old_path: NodePath, new_name: String) -> void:
	var op := Operation.new()
	op.set_node_rename(scene, old_path, new_name)
	submit_operation(op)

func submit_node_reparent(scene: String, path: NodePath, new_parent: NodePath, index: int) -> void:
	var op := Operation.new()
	op.set_node_reparent(scene, path, new_parent, index)
	submit_operation(op)

func submit_file_add(path: String, content: PackedByteArray) -> void:
	var op := Operation.new()
	op.set_file_add(path, content)
	submit_operation(op)

func submit_file_modify(path: String, content: PackedByteArray) -> void:
	var op := Operation.new()
	op.set_file_modify(path, content)
	submit_operation(op)

func submit_file_remove(path: String) -> void:
	var op := Operation.new()
	op.set_file_remove(path)
	submit_operation(op)

func _broadcast_operation(op: Operation) -> void:
	if network == null:
		return
	
	var msg := Protocol.operation(op.to_dict())
	
	if network.is_host:
		network.broadcast(msg, [local_id])
	else:
		network.send_to(1, msg)

func _on_message_received(sender_id: int, data: Dictionary) -> void:
	message_handler.handle(sender_id, data)

func _on_operation_received(sender_id: int, op_data: Dictionary) -> void:
	_apply_remote_operation(sender_id, op_data)

func _on_operation_batch_received(sender_id: int, ops: Array) -> void:
	for op_data in ops:
		_apply_remote_operation(sender_id, op_data)

func _apply_remote_operation(sender_id: int, op_data: Dictionary) -> void:
	var op := Operation.from_dict(op_data)
	
	if _is_processed(op.id):
		return
	
	_mark_processed(op.id)
	state.merge_clock(op.timestamp)
	
	if not sync_active:
		queue_operation(op)
		return
	
	if network.is_host:
		var msg := Protocol.operation(op_data)
		network.broadcast(msg, [sender_id, local_id])
	
	operation_applied.emit(op)

func _process_queued_operations() -> void:
	var sorted_queue := operation_queue.duplicate()
	sorted_queue.sort_custom(_compare_operations)
	
	for op in sorted_queue:
		operation_applied.emit(op)
	
	operation_queue.clear()

func clear_queue() -> void:
	operation_queue.clear()

func _compare_operations(a: Operation, b: Operation) -> bool:
	var comparison := a.timestamp.compare(b.timestamp)
	if comparison != 0:
		return comparison < 0
	return a.origin_id < b.origin_id

func _is_processed(op_id: String) -> bool:
	return processed_operation_ids.has(op_id)

func _mark_processed(op_id: String) -> void:
	processed_operation_ids[op_id] = Time.get_unix_time_from_system()
	
	if processed_operation_ids.size() > MAX_PROCESSED_CACHE:
		_cleanup_processed_cache()

func _cleanup_processed_cache() -> void:
	var sorted_keys := processed_operation_ids.keys()
	sorted_keys.sort_custom(func(a, b): return processed_operation_ids[a] < processed_operation_ids[b])
	
	var to_remove := sorted_keys.size() - MAX_PROCESSED_CACHE / 2
	for i in range(to_remove):
		processed_operation_ids.erase(sorted_keys[i])
