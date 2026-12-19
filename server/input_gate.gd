extends RefCounted
## Server-owned input validation. No client-supplied position or inventory.
const MAX_SEQUENCE_JUMP := 256
const MAX_CREDIT := 30.0
const COMMANDS_PER_SECOND := 20.0
var peers: Dictionary = {}

func register_peer(peer_id: int, now_ms: int) -> void:
	if peer_id <= 1 or peers.has(peer_id):
		return
	peers[peer_id] = {"sequence": -1, "credit": MAX_CREDIT, "time": now_ms, "move": Vector2.ZERO}

func remove_peer(peer_id: int) -> void:
	peers.erase(peer_id)

func accept_input(peer_id: int, sequence: int, movement: Vector2, now_ms: int) -> bool:
	if not peers.has(peer_id):
		return false
	var state: Dictionary = peers[peer_id]
	if now_ms < int(state.time):
		return false
	state.credit = minf(MAX_CREDIT, float(state.credit) + float(now_ms - int(state.time)) * COMMANDS_PER_SECOND / 1000.0)
	state.time = now_ms
	if float(state.credit) < 1.0:
		return false
	state.credit = float(state.credit) - 1.0
	if sequence <= int(state.sequence) or sequence > int(state.sequence) + MAX_SEQUENCE_JUMP:
		return false
	if not movement.is_finite() or movement.length_squared() > 1.001:
		return false
	state.sequence = sequence
	state.move = movement.limit_length(1.0)
	return true

func movement_for(peer_id: int) -> Vector2:
	if not peers.has(peer_id):
		return Vector2.ZERO
	return peers[peer_id].move
