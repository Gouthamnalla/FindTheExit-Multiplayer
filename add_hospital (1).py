import os, sys, math, random, struct, wave, re

here = os.path.dirname(os.path.abspath(__file__))
os.chdir(os.path.join(here, "FindTheExit") if os.path.isdir(os.path.join(here, "FindTheExit")) else here)
if not os.path.exists("project.godot"):
    sys.exit("Put add_hospital.py in the repository folder.")
s = open("scripts/main.gd").read()
if "func setup_hospital" in s:
    sys.exit("Already added.")
open("scripts/main.gd.before_hospital", "w").write(s)

# Simple generated sound effects.
os.makedirs("audio/sfx", exist_ok=True)
def tone(name, seconds, fn):
    with wave.open(f"audio/sfx/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050)
        n = int(seconds * 22050)
        w.writeframes(b"".join(struct.pack("<h", int(12000 * fn(i / 22050) * (1 - i / n))) for i in range(n)))
S = lambda f, t: math.sin(6.2832 * f * t)
tone("key", 0.5, lambda t: S(1568 if t < 0.12 else 2093, t))
tone("locked", 0.35, lambda t: S(110, t) if t % 0.14 < 0.07 else 0)
tone("drawer", 0.45, lambda t: random.uniform(-0.6, 0.6) * S(9, t) + 0.3 * S(80, t))
tone("paper", 0.3, lambda t: random.uniform(-0.5, 0.5) * (t % 0.05 < 0.025))
tone("win", 1.6, lambda t: S([523, 659, 784, 1047][min(int(t / 0.25), 3)], t))

# Remove the ghost and the old key.
s = s.replace("    create_ghost()\n", "").replace("    create_key(maze.center", "    pass # create_key(maze.center")
s = s.replace('    create_hud()\n    update_objective()\n', '    create_hud()\n    setup_hospital()\n    update_objective()\n', 1)

# All actions go through use(), so friends see the same thing.
s = s.replace("func interact_with(target: Object):", "func old_interact(target: Object):")
s = s.replace("A voice whispers: the key is west... three rooms north of where you woke.",
              "A nurse's recording: 'Start with the drawer in the middle room.'")
s = s.replace('load("res://audio/ghost/whisper.mp3")', 'load("res://audio/sfx/paper.wav")')
a = s.index("func win_game():"); b = s.index("func lose_game():")
s = s[:a] + '''func win_game():
    game_finished = true
    sfx("win")
    show_end_screen("GAME COMPLETE", "You escaped the old hospital!")

''' + s[b:]
s = s.replace("get_tree().reload_current_scene()", "leave_game()")
a = s.index("func update_objective():"); b = s.index("func show_status(")
s = s[:a] + '''func update_objective():
    if objective_label == null:
        return
    objective_label.text = "ESCAPE THE OLD HOSPITAL"
    status_label.text = "Keys: " + (", ".join(keys) if keys else "none")

''' + s[b:]
s = s.replace("var ghost_delay := 0.0\n", '''var ghost_delay := 0.0
var keys: Array = []
var doors: Array = []
var spots: Array = []
var used := {}
var friends := {}
var send_timer := 0.0
''', 1)

s += '''
const COLORS := {"RED": Color(0.6, 0.03, 0.03), "BLUE": Color(0.04, 0.12, 0.65), "GREEN": Color(0.03, 0.4, 0.08)}

func sfx(id: String):
    var p := AudioStreamPlayer.new()
    p.stream = load("res://audio/sfx/%s.wav" % id)
    add_child(p)
    p.finished.connect(p.queue_free)
    p.play()

# True if every other room can still be reached with these rooms closed.
func stays_connected(closed: Array) -> bool:
    var seen := {Maze.START: true}
    var queue := [Maze.START]
    while queue:
        var c: Vector2i = queue.pop_back()
        for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
            var n: Vector2i = c + d
            if maze.is_open(c, n) and not seen.has(n) and not closed.has(n):
                seen[n] = true
                queue.append(n)
    return seen.size() == Maze.SIZE * Maze.SIZE - closed.size()

func setup_hospital():
    keys.clear()
    used.clear()
    spots.clear()
    var middle := Vector2i(2, 2)
    var locked: Array = []
    var free: Array = []
    for x in range(Maze.SIZE):
        for y in range(Maze.SIZE):
            var c := Vector2i(x, y)
            if c in [Maze.START, middle, Maze.EXIT, Vector2i(2, 1)]:
                continue
            if locked.size() < 3 and stays_connected(locked + [c]):
                locked.append(c)
            else:
                free.append(c)

    doors = get_tree().get_nodes_in_group("interactive_door").map(func(b): return b.get_meta("door_root"))
    for door in doors:
        var normal := Vector3(0.5, 0, 0) if absf(door.rotation.y) < 0.1 else Vector3(0, 0, 0.5)
        for i in range(locked.size()):
            if locked[i] in [maze.cell_of(door.position + normal), maze.cell_of(door.position - normal)] and not door.has_meta("lock"):
                var color: String = COLORS.keys()[i]
                door.set_meta("lock", color)
                door.get_meta("door_panel").material_override = material(COLORS[color], 0.6)

    add_spot(maze.center(middle), "drawer", "", "GUIDE: Four keys lead outside. Each paper tells you where its key works.\\nThe RED key is in a cupboard in one of the unlocked rooms. Search them all.")
    var rooms := [free[free.size() / 2], locked[0], locked[1], locked[2]]
    var found := ["RED", "BLUE", "GREEN", "EXIT"]
    var notes := ["This key opens the RED doors.", "This key opens the BLUE doors.",
        "This key opens the GREEN doors.", "This key opens the EXIT, the way out of the hospital."]
    for i in range(4):
        add_spot(maze.center(rooms[i]) + Vector3(-2.2, 0, -2.2), "cupboard", found[i], notes[i])
    for i in range(free.size()):
        var at: Vector3 = maze.center(free[i])
        if not free[i] in rooms:
            add_spot(at + Vector3(-2.2, 0, -2.2), "cupboard", "", "Old patient files. No key here.")
        add_shelf(at + Vector3(2.3, 0, -2.3))

func add_spot(pos: Vector3, kind: String, key: String, note: String):
    var wood := material(Color(0.16, 0.09, 0.05), 0.7)
    var metal := material(Color(0.7, 0.6, 0.35), 0.3, 0.8)
    var tall := 1.9 if kind == "cupboard" else 0.9
    add_box(self, kind, pos + Vector3(0, tall / 2, 0), Vector3(0.9, tall, 0.6), wood)
    var front := add_box(self, "front", pos + Vector3(0, tall * 0.6, 0.33), Vector3(0.8, tall * 0.55, 0.05), wood, false)
    add_box(front, "knob", Vector3(0.25, 0, 0.05), Vector3(0.07, 0.07, 0.07), metal, false)
    var area := Area3D.new()
    area.position = pos + Vector3(0, tall / 2, 0)
    area.add_to_group("spot")
    area.set_meta("id", spots.size())
    add_child(area)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(1.1, tall + 0.1, 0.9)
    shape.shape = box
    area.add_child(shape)
    spots.append({"kind": kind, "key": key, "note": note, "front": front})

func add_shelf(pos: Vector3):
    var wood := material(Color(0.12, 0.08, 0.05), 0.8)
    for h in [0.5, 1.1, 1.7]:
        add_box(self, "shelf", pos + Vector3(0, h, 0), Vector3(1.0, 0.06, 0.35), wood, false)
        for i in range(4):
            add_box(self, "bottle", pos + Vector3(-0.33 + i * 0.22, h + 0.14, 0), Vector3(0.1, 0.2, 0.1),
                material(Color.from_hsv(0.12 * i, 0.5, 0.35), 0.2), false)

func show_paper(text: String):
    sfx("paper")
    var sheet := ColorRect.new()
    sheet.color = Color(0.86, 0.8, 0.65)
    sheet.position = Vector2(290, 180)
    sheet.size = Vector2(700, 320)
    hud.add_child(sheet)
    var label := Label.new()
    label.text = text
    label.position = Vector2(30, 30)
    label.size = Vector2(640, 200)
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_font_size_override("font_size", 24)
    label.add_theme_color_override("font_color", Color(0.12, 0.08, 0.05))
    sheet.add_child(label)
    var close := Button.new()
    close.text = "CLOSE"
    close.position = Vector2(270, 240)
    close.size = Vector2(160, 56)
    close.pressed.connect(sheet.queue_free)
    sheet.add_child(close)
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func interact_with(target: Object):
    if game_finished or target == null:
        return
    if target.is_in_group("spot"):
        var id: int = target.get_meta("id")
        use.rpc("spot", id)
        show_paper(spots[id].note)
    elif target.is_in_group("interactive_door"):
        var door: Node3D = target.get_meta("door_root")
        var lock: String = door.get_meta("lock", "")
        if lock != "" and not lock in keys:
            sfx("locked")
            show_status("Locked. You need the " + lock + " key.")
        else:
            use.rpc("door", doors.find(door))
    elif target.is_in_group("game_exit"):
        if "EXIT" in keys:
            use.rpc("exit", 0)
        else:
            sfx("locked")
            show_status("The exit is locked.")
    else:
        old_interact(target)

@rpc("any_peer", "call_local", "reliable")
func use(kind: String, id: int):
    if kind == "door":
        old_interact(doors[id].get_meta("door_body"))
    elif kind == "exit":
        win_game()
    elif not used.has(id):
        used[id] = true
        var spot: Dictionary = spots[id]
        sfx("drawer")
        if spot.kind == "drawer":
            spot.front.position.z += 0.35
        else:
            spot.front.position.x -= 0.6
        if spot.key != "":
            keys.append(spot.key)
            sfx("key")
            update_objective()
            show_status("Found the " + spot.key + " key!")

# ----- Local Wi-Fi play (up to 4 players) -----
const PORT := 24680

func host_game():
    var peer := ENetMultiplayerPeer.new()
    if peer.create_server(PORT, 3) != OK:
        return
    multiplayer.multiplayer_peer = peer
    multiplayer.peer_connected.connect(send_state)
    multiplayer.peer_disconnected.connect(remove_friend)
    start_game()
    var ips := Array(IP.get_local_addresses()).filter(func(a): return a.begins_with("192.") or a.begins_with("10.") or a.begins_with("172."))
    show_status("Friends join with IP: " + ", ".join(ips))

func join_game(ip: String):
    var peer := ENetMultiplayerPeer.new()
    if peer.create_client(ip.strip_edges(), PORT) != OK:
        return
    multiplayer.multiplayer_peer = peer
    multiplayer.connected_to_server.connect(start_game)
    multiplayer.peer_disconnected.connect(remove_friend)

func send_state(id: int):
    var open := []
    for i in range(doors.size()):
        if doors[i].get_meta("is_open"):
            open.append(i)
    await get_tree().create_timer(1.0).timeout
    sync_state.rpc_id(id, used.keys(), open)

@rpc("authority", "reliable")
func sync_state(done: Array, open: Array):
    for id in done:
        use("spot", id)
    for id in open:
        use("door", id)

@rpc("any_peer", "unreliable_ordered")
func move_friend(pos: Vector3, turn: float):
    if not is_instance_valid(player):
        return
    var id := multiplayer.get_remote_sender_id()
    if not friends.has(id):
        var body := MeshInstance3D.new()
        var mesh := CapsuleMesh.new()
        mesh.radius = 0.3
        mesh.height = 1.7
        body.mesh = mesh
        body.material_override = material(Color(0.2, 0.55, 0.5))
        add_child(body)
        friends[id] = body
    friends[id].position = pos
    friends[id].rotation.y = turn

func remove_friend(id: int):
    if friends.has(id):
        friends[id].queue_free()
        friends.erase(id)

func leave_game():
    multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    get_tree().reload_current_scene()

func _physics_process(delta):
    send_timer -= delta
    if send_timer <= 0.0 and is_instance_valid(player) and multiplayer.get_peers().size() > 0:
        send_timer = 0.05
        move_friend.rpc(player.position, player.rotation.y)
'''
s = s.replace("    menu.start_requested.connect(start_game)\n", '''    menu.start_requested.connect(start_game)
    menu.host_requested.connect(host_game)
    menu.join_requested.connect(join_game)
''', 1)
open("scripts/main.gd", "w").write(s)

m = open("scripts/main_menu.gd").read()
m = m.replace("signal multiplayer_requested\n", "signal host_requested\nsignal join_requested(ip: String)\n")
a = m.index('    add_menu_button(layout, "MULTIPLAYER"'); b = m.index('    add_menu_button(layout, "SETTINGS"')
m = m[:a] + '''    add_menu_button(layout, "HOST WI-FI GAME", func(): host_requested.emit())
    var ip := LineEdit.new()
    ip.placeholder_text = "Host IP, for example 192.168.1.5"
    layout.add_child(ip)
    add_menu_button(layout, "JOIN FRIEND", func(): join_requested.emit(ip.text))
''' + m[b:]
m = m.replace("A HAUNTED MANSION HORROR GAME", "ESCAPE THE OLD HOSPITAL").replace('("separation", 14)', '("separation", 8)')
open("scripts/main_menu.gd", "w").write(m)

# Android needs network permission for Wi-Fi play.
e = open("export_presets.cfg").read()
if "permissions/internet" not in e:
    e = e.replace("[preset.0.options]\n", "[preset.0.options]\n\npermissions/internet=true\npermissions/access_network_state=true\npermissions/access_wifi_state=true\n", 1)
    open("export_presets.cfg", "w").write(e)
print("Hospital update added")
