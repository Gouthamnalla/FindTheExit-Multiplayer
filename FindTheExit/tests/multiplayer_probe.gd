extends SceneTree

var net: Node
var mode := ""

func _initialize() -> void:
    mode = OS.get_environment("FTE_TEST_MODE")

    var main := Node3D.new()
    main.name = "Main"
    root.add_child(main)

    net = Node.new()
    net.name = "MultiplayerServer"
    net.set_script(load("res://scripts/network_client.gd"))
    main.add_child(net)

    net.connected.connect(_on_connected)
    net.room_created_received.connect(_on_room_created)
    net.room_joined_received.connect(_on_room_joined)
    net.player_state_received.connect(_on_player_state)

    create_timer(20.0).timeout.connect(_on_timeout)
    call_deferred("_start")

func _start() -> void:
    var err = net.connect_to_server("127.0.0.1")
    if err != OK:
        print("FAIL: Connection setup ", err)
        quit(2)

func _on_connected() -> void:
    print("PASS: Connected - ", mode)
    if mode == "host":
        net.create_room()
    else:
        net.join_room(OS.get_environment("FTE_TEST_CODE"))

func _on_room_created(code: String) -> void:
    print("PASS: Created room ", code)
    var f = FileAccess.open("/tmp/fte_move_code", FileAccess.WRITE)
    f.store_string(code)
    f.close()

func _on_room_joined(code: String, count: int) -> void:
    print("PASS: Joined room ", code, " count=", count)
    if mode == "join":
        var test_position := Vector3(12.5, 1.0, -7.25)
        var test_rotation := 1.2
        net.submit_player_state.rpc_id(1, test_position, test_rotation)
        print("SENT: Test position and rotation")
        create_timer(2.0).timeout.connect(_on_send_finished)

func _on_send_finished() -> void:
    print("PASS: State packet sent")
    quit(0)

func _on_player_state(peer_id: int, position: Vector3, rotation_y: float) -> void:
    print("RECEIVED: Peer ", peer_id, " position=", position,
          " rotation=", rotation_y)

    var expected_position := Vector3(12.5, 1.0, -7.25)
    if position.distance_to(expected_position) < 0.01 \
            and absf(rotation_y - 1.2) < 0.01:
        print("PASS: Player state relayed correctly")
        var f = FileAccess.open("/tmp/fte_move_pass", FileAccess.WRITE)
        f.store_string("PASS")
        f.close()
        quit(0)
    else:
        print("FAIL: Received state does not match")
        quit(4)

func _on_timeout() -> void:
    print("FAIL: Movement synchronization timed out")
    quit(3)
