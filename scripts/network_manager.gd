extends Node
class_name TrainNetwork

signal connection_message(message: String)
signal peer_list_changed(peer_ids: Array[int])
signal peer_joined_server(peer_id: int)
signal remote_interact_triggered(peer_id: int)

const DEFAULT_PORT := 2456
const MAX_CLIENTS := 3
const CONNECT_TIMEOUT := 10.0

var peer: ENetMultiplayerPeer
var remote_states: Dictionary = {}
var _connecting := false
var _connect_elapsed := 0.0

func _process(delta: float) -> void:
	if _connecting:
		_connect_elapsed += delta
		if _connect_elapsed >= CONNECT_TIMEOUT:
			_connecting = false
			leave_game(false)
			connection_message.emit("Connection timed out after %ds. Check host IP, UDP port %d, firewall and NAT forwarding." % [int(CONNECT_TIMEOUT), DEFAULT_PORT])

func host_game(port: int = DEFAULT_PORT) -> Error:
	leave_game(false)
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		connection_message.emit("Host failed: %s" % error_string(err))
		return err
	multiplayer.multiplayer_peer = peer
	_connect_multiplayer_signals()
	connection_message.emit("Room hosted on UDP port %d. Share your LAN or forwarded public IP." % port)
	_emit_peer_list()
	return OK

func join_game(address: String, port: int = DEFAULT_PORT) -> Error:
	leave_game(false)
	var clean := address.strip_edges()
	var target_host := clean
	var target_port := port
	if clean.contains(":"):
		var parts := clean.split(":")
		if parts.size() == 2 and parts[1].is_valid_int():
			target_host = parts[0].strip_edges()
			target_port = clampi(int(parts[1]), 1, 65535)
	if target_host.is_empty():
		connection_message.emit("Enter a valid host IP or hostname.")
		return ERR_INVALID_PARAMETER
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(target_host, target_port)
	if err != OK:
		connection_message.emit("Could not start connection: %s" % error_string(err))
		return err
	multiplayer.multiplayer_peer = peer
	_connect_multiplayer_signals()
	_connecting = true
	_connect_elapsed = 0.0
	connection_message.emit("Connecting to %s:%d (UDP)..." % [target_host, target_port])
	return OK

func _connect_multiplayer_signals() -> void:
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)

func leave_game(notify: bool = true) -> void:
	_connecting = false
	_connect_elapsed = 0.0
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	remote_states.clear()
	peer_list_changed.emit([])
	if notify:
		connection_message.emit("Offline mode")

func is_online() -> bool:
	return multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)

func is_host() -> bool:
	return is_online() and multiplayer.is_server()

func send_state(position: Vector3, yaw: float, is_running: bool = false) -> void:
	if not is_online() or _connecting:
		return
	if multiplayer.is_server():
		if multiplayer.get_peers().is_empty():
			return
		rpc("_relay_state", 1, position, yaw, is_running)
	else:
		rpc_id(1, "_receive_state", multiplayer.get_unique_id(), position, yaw, is_running)

func send_interact_pulse() -> void:
	if not is_online() or _connecting:
		return
	if multiplayer.is_server():
		if multiplayer.get_peers().is_empty():
			return
		rpc("_relay_interact_pulse", 1)
	else:
		rpc_id(1, "_receive_interact_pulse", multiplayer.get_unique_id())

@rpc("any_peer", "call_remote", "unreliable", 1)
func _receive_state(peer_id: int, position: Vector3, yaw: float, is_running: bool) -> void:
	if not multiplayer.is_server():
		return
	if not position.is_finite() or not is_finite(yaw):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != peer_id:
		return
	var clamped := Vector3(clampf(position.x, -25.0, 25.0), clampf(position.y, -5.0, 20.0), clampf(position.z, -200.0, 45.0))
	remote_states[peer_id] = {"position": clamped, "yaw": yaw, "running": is_running}
	rpc("_relay_state", peer_id, clamped, yaw, is_running)

@rpc("authority", "call_remote", "unreliable", 1)
func _relay_state(peer_id: int, position: Vector3, yaw: float, is_running: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	if not position.is_finite() or not is_finite(yaw):
		return
	if peer_id == multiplayer.get_unique_id():
		return
	remote_states[peer_id] = {"position": position, "yaw": yaw, "running": is_running}

@rpc("any_peer", "call_remote", "reliable", 2)
func _receive_interact_pulse(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != peer_id:
		return
	remote_interact_triggered.emit(peer_id)
	rpc("_relay_interact_pulse", peer_id)

@rpc("authority", "call_remote", "reliable", 2)
func _relay_interact_pulse(peer_id: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	if peer_id == multiplayer.get_unique_id():
		return
	remote_interact_triggered.emit(peer_id)

func _on_peer_connected(id: int) -> void:
	connection_message.emit("Player %d connected" % id)
	_emit_peer_list()
	if multiplayer.is_server():
		peer_joined_server.emit(id)

func _on_peer_disconnected(id: int) -> void:
	remote_states.erase(id)
	connection_message.emit("Player %d disconnected" % id)
	_emit_peer_list()

func _on_connected() -> void:
	_connecting = false
	_connect_elapsed = 0.0
	connection_message.emit("Connected to host")
	_emit_peer_list()

func _on_connection_failed() -> void:
	_connecting = false
	_connect_elapsed = 0.0
	leave_game(false)
	connection_message.emit("Connection failed. Check host IP, UDP port %d, firewall and router/NAT forwarding." % DEFAULT_PORT)

func _on_server_disconnected() -> void:
	_connecting = false
	_connect_elapsed = 0.0
	leave_game(false)
	connection_message.emit("Host disconnected")

func _emit_peer_list() -> void:
	var ids: Array[int] = []
	if is_online():
		for connected_id in multiplayer.get_peers():
			ids.append(connected_id)
		if multiplayer.is_server():
			ids.push_front(1)
	peer_list_changed.emit(ids)
