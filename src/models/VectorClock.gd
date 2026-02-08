@tool
class_name VectorClock

var clock: Dictionary = {}

func increment(node_id: int) -> void:
	if not clock.has(node_id):
		clock[node_id] = 0
	clock[node_id] += 1

func merge_with(other: VectorClock) -> void:
	for node_id in other.clock:
		if not clock.has(node_id):
			clock[node_id] = other.clock[node_id]
		else:
			clock[node_id] = max(clock[node_id], other.clock[node_id])

func compare(other: VectorClock) -> int:
	var dominated := false
	var dominates := false
	
	var all_keys := {}
	for k in clock:
		all_keys[k] = true
	for k in other.clock:
		all_keys[k] = true
	
	for key in all_keys:
		var self_val := clock.get(key, 0) as int
		var other_val := other.clock.get(key, 0) as int
		
		if self_val > other_val:
			dominates = true
		elif self_val < other_val:
			dominated = true
	
	if dominates and not dominated:
		return 1
	elif dominated and not dominates:
		return -1
	elif dominated and dominates:
		return 0
	return 0

func happens_before(other: VectorClock) -> bool:
	return compare(other) == -1

func to_dict() -> Dictionary:
	return clock.duplicate()

func from_dict(data: Dictionary) -> void:
	clock = data.duplicate()

func duplicate_clock() -> VectorClock:
	var vc := VectorClock.new()
	vc.clock = clock.duplicate()
	return vc
