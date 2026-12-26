extends Node

const DEFAULT_PORT := 24680
const ROOM_CAPACITY := 4
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

var rooms: Dictionary = {}
var peer_rooms: Dictionary = {}
var server_peer: ENetMultiplayerPeer


func _ready() -> void:
    randomize()
    var port := DEFAULT_PORT
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--port="):
            port = int(arg.trim_prefix("--port="))

    server_peer = ENetMultiplayerPeer.new()
    var err := server_peer.create_server(port, 1000)
    if err != OK:
        push_error("Server failed to bind UDP port %d: %s" % [port, error_string(err)])
        get_tree().quit(1)
        return

    multiplayer.multiplayer_peer = server_peer
    multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    print("FIND THE EXIT SERVER READY - UDP port ", port)


func _make_code() -> String:
    var code := ""
    for i in range(6):
        code += CODE_CHARS[randi() % CODE_CHARS.length()]
    return code


func _create_unique_code() -> String:
    var code := _make_code()
    while rooms.has(code):
        code = _make_code()
    return code


@rpc("any_peer", "call_remote", "reliable")
func request_create_room() -> void:
    var sender := multiplayer.get_remote_sender_id()

    if peer_rooms.has(sender):
        _leave_room(sender)

    var code := _create_unique_code()
    rooms[code] = [sender]
    peer_rooms[sender] = code

    room_created.rpc_id(sender, code)
    print("Room created: ", code, " by peer ", sender)


@rpc("any_peer", "call_remote", "reliable")
func request_join_room(code: String) -> void:
    var sender := multiplayer.get_remote_sender_id()
    var normalized := code.strip_edges().to_upper()

    if peer_rooms.has(sender):
        _leave_room(sender)

    if not rooms.has(normalized):
        join_failed.rpc_id(sender, "Room not found.")
        return

    var members: Array = rooms[normalized]
    if members.size() >= ROOM_CAPACITY:
        join_failed.rpc_id(sender, "Room is full.")
        return

    members.append(sender)
    rooms[normalized] = members
    peer_rooms[sender] = normalized

    room_joined.rpc_id(sender, normalized, members.size())
    for member in members:
        if member != sender:
            player_joined.rpc_id(member, sender)
            player_joined.rpc_id(sender, member)

    print("Peer ", sender, " joined room ", normalized)


@rpc("any_peer", "call_remote", "reliable")
func request_leave_room() -> void:
    _leave_room(multiplayer.get_remote_sender_id())


func _leave_room(peer_id: int) -> void:
    if not peer_rooms.has(peer_id):
        return

    var code: String = peer_rooms[peer_id]
    peer_rooms.erase(peer_id)

    if not rooms.has(code):
        return

    var members: Array = rooms[code]
    members.erase(peer_id)

    for member in members:
        player_left.rpc_id(member, peer_id)

    if members.is_empty():
        rooms.erase(code)
    else:
        rooms[code] = members

    print("Peer ", peer_id, " left room ", code)


func _on_peer_disconnected(peer_id: int) -> void:
    _leave_room(peer_id)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func submit_player_state(position: Vector3, rotation_y: float) -> void:
    var sender := multiplayer.get_remote_sender_id()
    if not peer_rooms.has(sender):
        return

    var code: String = peer_rooms[sender]
    for member in rooms[code]:
        if member != sender:
            player_state.rpc_id(member, sender, position, rotation_y)


@rpc("authority", "call_remote", "unreliable_ordered")
func player_state(peer_id: int, position: Vector3, rotation_y: float) -> void:
    pass


@rpc("authority", "call_remote", "reliable")
func room_created(code: String) -> void:
    pass


@rpc("authority", "call_remote", "reliable")
func room_joined(code: String, player_count: int) -> void:
    pass


@rpc("authority", "call_remote", "reliable")
func join_failed(reason: String) -> void:
    pass


@rpc("authority", "call_remote", "reliable")
func player_joined(peer_id: int) -> void:
    pass


@rpc("authority", "call_remote", "reliable")
func player_left(peer_id: int) -> void:
    pass


# Voice relay hook. Client-side capture, compression and playback
# must be implemented separately. Limit packet size before relaying.
@rpc("any_peer", "call_remote", "unreliable")
func submit_voice_packet(packet: PackedByteArray) -> void:
    var sender := multiplayer.get_remote_sender_id()
    if not peer_rooms.has(sender) or packet.is_empty() or packet.size() > 8192:
        return

    var code: String = peer_rooms[sender]
    for member in rooms[code]:
        if member != sender:
            voice_packet.rpc_id(member, sender, packet)


@rpc("authority", "call_remote", "unreliable")
func voice_packet(peer_id: int, packet: PackedByteArray) -> void:
    pass
