extends Node

signal connected
signal room_created_received(code: String)
signal room_joined_received(code: String, player_count: int)
signal join_failed_received(reason: String)
signal player_joined_received(peer_id: int)
signal player_left_received(peer_id: int)
signal player_state_received(peer_id: int, position: Vector3, rotation_y: float)
signal voice_packet_received(peer_id: int, packet: PackedByteArray)

const DEFAULT_PORT := 24680
var in_room := false

func connect_to_server(address: String) -> Error:
    var endpoint := address.strip_edges()
    var server_host := endpoint
    var server_port := DEFAULT_PORT

    # Accept hostname:port or IP:port.
    var colon_index := endpoint.rfind(":")
    if colon_index > 0:
        var port_text := endpoint.substr(colon_index + 1)
        if port_text.is_valid_int():
            server_host = endpoint.substr(0, colon_index)
            server_port = int(port_text)

    if server_host.is_empty() or server_port < 1 or server_port > 65535:
        return ERR_INVALID_PARAMETER

    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_client(server_host, server_port)
    if err != OK:
        return err

    multiplayer.multiplayer_peer = peer

    if not multiplayer.connected_to_server.is_connected(_on_connected):
        multiplayer.connected_to_server.connect(_on_connected)
    if not multiplayer.connection_failed.is_connected(_on_connection_failed):
        multiplayer.connection_failed.connect(_on_connection_failed)
    if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
        multiplayer.server_disconnected.connect(_on_server_disconnected)
    return OK

func _on_connected() -> void:
    connected.emit()

func _on_connection_failed() -> void:
    in_room = false
    push_error("Could not connect to the multiplayer server.")

func _on_server_disconnected() -> void:
    in_room = false
    push_warning("Multiplayer server disconnected.")

func create_room() -> void:
    request_create_room.rpc_id(1)

func join_room(code: String) -> void:
    request_join_room.rpc_id(1, code.strip_edges().to_upper())

func leave_room() -> void:
    if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
        request_leave_room.rpc_id(1)
    in_room = false

@rpc("any_peer", "call_remote", "reliable")
func request_create_room() -> void:
    pass

@rpc("any_peer", "call_remote", "reliable")
func request_join_room(code: String) -> void:
    pass

@rpc("any_peer", "call_remote", "reliable")
func request_leave_room() -> void:
    pass

@rpc("authority", "call_remote", "reliable")
func room_created(code: String) -> void:
    in_room = true
    room_created_received.emit(code)

@rpc("authority", "call_remote", "reliable")
func room_joined(code: String, player_count: int) -> void:
    in_room = true
    room_joined_received.emit(code, player_count)

@rpc("authority", "call_remote", "reliable")
func join_failed(reason: String) -> void:
    join_failed_received.emit(reason)

@rpc("authority", "call_remote", "reliable")
func player_joined(peer_id: int) -> void:
    player_joined_received.emit(peer_id)

@rpc("authority", "call_remote", "reliable")
func player_left(peer_id: int) -> void:
    player_left_received.emit(peer_id)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func submit_player_state(position: Vector3, rotation_y: float) -> void:
    pass

@rpc("authority", "call_remote", "unreliable_ordered")
func player_state(peer_id: int, position: Vector3, rotation_y: float) -> void:
    player_state_received.emit(peer_id, position, rotation_y)

@rpc("any_peer", "call_remote", "unreliable")
func submit_voice_packet(packet: PackedByteArray) -> void:
    pass

@rpc("authority", "call_remote", "unreliable")
func voice_packet(peer_id: int, packet: PackedByteArray) -> void:
    voice_packet_received.emit(peer_id, packet)
