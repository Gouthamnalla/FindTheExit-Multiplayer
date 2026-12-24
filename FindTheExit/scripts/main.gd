extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const Maze = preload("res://scripts/maze.gd")

var maze = Maze.new()
var audio_manager: Node
var ghost_delay := 0.0
var keys: Array = []
var doors: Array = []
var spots: Array = []
var used := {}
var friends := {}
var send_timer := 0.0
var phone_ring: AudioStreamPlayer3D

var player: CharacterBody3D
var ghost: Node3D
var ghost_visual: Node3D
var ghost_float_time := 0.0
var hud: CanvasLayer
var objective_label: Label
var status_label: Label
var key_collected := false
var game_finished := false
var ghost_active := true
var flashlight: SpotLight3D

func _ready():
    show_main_menu()

func show_main_menu():
    var menu := CanvasLayer.new()
    menu.set_script(load("res://scripts/main_menu.gd"))
    add_child(menu)
    menu.start_requested.connect(start_game)
    menu.host_requested.connect(host_game)
    menu.join_requested.connect(join_game)

func start_game():
    for child in get_children():
        if child is CanvasLayer:
            child.queue_free()

    key_collected = false
    game_finished = false
    ghost_active = true

    create_environment()
    create_level()
    create_player()
    create_audio()
    create_hud()
    setup_hospital()
    update_objective()

    var mood := Node.new()
    mood.set_script(load("res://scripts/atmosphere.gd"))
    add_child(mood)

    var quality := Node.new()
    quality.set_script(load("res://scripts/adaptive_quality.gd"))
    add_child(quality)

func material(color: Color, roughness := 0.85, metallic := 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    m.metallic = metallic
    return m


func textured_material(base_color: Color, roughness: float, frequency: float) -> StandardMaterial3D:
    var m := material(base_color, roughness)

    var noise := FastNoiseLite.new()
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    noise.frequency = frequency
    noise.fractal_octaves = 4
    noise.fractal_gain = 0.55

    var texture := NoiseTexture2D.new()
    texture.width = 256
    texture.height = 256
    texture.seamless = true
    texture.noise = noise
    m.albedo_texture = texture

    var normal_texture := NoiseTexture2D.new()
    normal_texture.width = 256
    normal_texture.height = 256
    normal_texture.seamless = true
    normal_texture.noise = noise
    normal_texture.as_normal_map = true
    normal_texture.bump_strength = 0.12

    m.normal_enabled = true
    m.normal_texture = normal_texture
    m.uv1_triplanar = true
    m.uv1_triplanar_sharpness = 4.0

    return m

func add_box(parent: Node3D, box_name: String, pos: Vector3,
        dimensions: Vector3, mat: Material, collision := true) -> MeshInstance3D:
    var mesh_node := MeshInstance3D.new()
    mesh_node.name = box_name
    var mesh := BoxMesh.new()
    mesh.size = dimensions
    mesh_node.mesh = mesh
    mesh_node.material_override = mat
    mesh_node.position = pos
    parent.add_child(mesh_node)

    if collision:
        var body := StaticBody3D.new()
        body.position = pos
        parent.add_child(body)
        var shape_node := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = dimensions
        shape_node.shape = shape
        body.add_child(shape_node)

    return mesh_node

func create_environment():
    var world := WorldEnvironment.new()
    var env := Environment.new()

    env.background_mode = Environment.BG_SKY
    env.background_color = Color(0.008, 0.009, 0.018)

    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.38, 0.40, 0.46)
    env.ambient_light_energy = 0.78

    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC

    env.fog_enabled = true
    env.fog_light_color = Color(0.16, 0.17, 0.20)
    env.fog_density = 0.004

    env.glow_enabled = true
    env.glow_intensity = 0.22
    env.glow_bloom = 0.08

    world.environment = env
    add_child(world)

    var moon := DirectionalLight3D.new()
    moon.name = "Moonlight"
    moon.rotation_degrees = Vector3(-42, -25, 0)
    moon.light_color = Color(0.52, 0.60, 0.82)
    moon.light_energy = 0.72
    moon.shadow_enabled = true
    moon.directional_shadow_max_distance = 35.0
    moon.shadow_bias = 0.04
    add_child(moon)

func create_level():
    maze.generate()
    ghost_delay = 8.0

    var floor_mat := photo_material("floor", Color(0.7, 0.65, 0.6))
    var wall_mat := photo_material("wall", Color(0.55, 0.5, 0.45))
    var ceiling_mat := textured_material(Color(0.06, 0.055, 0.06), 0.98, 0.025)
    var wood_mat := photo_material("door", Color(0.6, 0.45, 0.35))
    var trim_mat := material(Color(0.55, 0.38, 0.15), 0.35, 0.7)
    var lamp_mat := material(Color(1.0, 0.7, 0.4))
    lamp_mat.emission_enabled = true
    lamp_mat.emission = Color(1.0, 0.55, 0.25)
    var mats := [wall_mat, wood_mat, trim_mat]

    for x in range(Maze.SIZE):
        for y in range(Maze.SIZE):
            var cell := Vector2i(x, y)
            var c: Vector3 = maze.center(cell)
            add_box(self, "Floor", c + Vector3(0, -0.15, 0), Vector3(6, 0.3, 6), floor_mat)
            add_box(self, "Ceiling", c + Vector3(0, 3.725, 0), Vector3(6, 0.25, 6), ceiling_mat)
            add_box(self, "CeilingLamp", c + Vector3(0, 3.56, 0), Vector3(0.6, 0.08, 0.6), lamp_mat, false)

            var lamp := OmniLight3D.new()
            lamp.position = c + Vector3(0, 3.1, 0)
            lamp.light_color = Color(1.0, 0.58, 0.32)
            lamp.light_energy = 0.9
            lamp.omni_range = 4.8
            # Far lamps fade out to save performance.
            lamp.distance_fade_enabled = true
            lamp.distance_fade_begin = 18.0
            lamp.distance_fade_length = 6.0
            add_child(lamp)

            # East and north walls of each room, plus the outer west and south.
            create_wall(cell, Vector2i(1, 0), mats)
            create_wall(cell, Vector2i(0, -1) if y == 0 else Vector2i(0, 1), mats)
            if y == 0:
                create_wall(cell, Vector2i(0, 1), mats)
            if x == 0:
                create_wall(cell, Vector2i(-1, 0), mats)

    pass # create_key(maze.center(Maze.KEY) + Vector3(0, 0.9, 0))
    create_phone(maze.center(Vector2i(2, 1)) + Vector3(1.9, 0, 1.9))
    create_exit(maze.center(Maze.EXIT) + Vector3(0, 1.4, -2.75))

func create_wall(cell: Vector2i, dir: Vector2i, mats: Array):
    var along_z := dir.x != 0
    var mid: Vector3 = maze.center(cell) + Vector3(dir.x * 3.0, 0, -dir.y * 3.0)
    var axis := Vector3(0, 0, 1) if along_z else Vector3(1, 0, 0)
    var turn := 0.0 if along_z else PI / 2.0

    if maze.is_open(cell, cell + dir):
        for side in [-1.0, 1.0]:
            var size := Vector3(0.3, 3.6, 2.2) if along_z else Vector3(2.2, 3.6, 0.3)
            add_box(self, "Wall", mid + axis * side * 1.9 + Vector3(0, 1.8, 0), size, mats[0])
        var top := Vector3(0.3, 1.0, 1.6) if along_z else Vector3(1.6, 1.0, 0.3)
        add_box(self, "Lintel", mid + Vector3(0, 3.1, 0), top, mats[0])
        create_door(mid + Vector3(0, 1.3, 0), mats[1], mats[2]).rotation.y = turn
        return

    var full := Vector3(0.3, 3.6, 6.0) if along_z else Vector3(6.0, 3.6, 0.3)
    add_box(self, "Wall", mid + Vector3(0, 1.8, 0), full, mats[0])

    if cell == Maze.EXIT and dir == Vector2i(0, 1):
        return

    # A locked door that looks the same as a real one.
    var inward := Vector3(-dir.x, 0, dir.y)
    var sides := [1.0, -1.0] if maze.inside(cell + dir) else [1.0]
    for side in sides:
        var fake := add_box(self, "LockedDoor", mid + inward * side * 0.17 + Vector3(0, 1.3, 0),
            Vector3(0.04, 2.6, 1.55), mats[1], false)
        fake.rotation.y = turn
        add_box(self, "Handle", mid + inward * side * 0.22 + axis * 0.48 + Vector3(0, 1.3, 0),
            Vector3(0.09, 0.09, 0.09), mats[2], false)

func create_door(pos: Vector3, door_mat: Material, trim_mat: Material) -> Node3D:
    var root := Node3D.new()
    root.name = "InteractiveDoor"
    root.position = pos
    add_child(root)

    var panel := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(0.14, 2.6, 1.55)
    panel.mesh = box
    panel.material_override = door_mat
    panel.position = Vector3(0, 0, 0)
    root.add_child(panel)

    var body := StaticBody3D.new()
    body.position = Vector3.ZERO
    body.add_to_group("interactive_door")
    body.set_meta("door_root", root)
    root.add_child(body)

    var shape_node := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(0.2, 2.6, 1.6)
    shape_node.shape = shape
    body.add_child(shape_node)

    var handle := MeshInstance3D.new()
    var handle_mesh := SphereMesh.new()
    handle_mesh.radius = 0.07
    handle_mesh.height = 0.14
    handle.mesh = handle_mesh
    handle.material_override = trim_mat
    handle.position = Vector3(-0.11, 0.0, -0.48)
    root.add_child(handle)

    root.set_meta("is_open", false)
    root.set_meta("door_body", body)
    root.set_meta("door_panel", panel)
    root.set_meta("door_handle", handle)
    return root

func create_key(pos: Vector3):
    var key_area := Area3D.new()
    key_area.name = "MansionKey"
    key_area.position = pos
    key_area.add_to_group("pickup_key")
    add_child(key_area)

    var key_mesh := MeshInstance3D.new()
    var key_shape := BoxMesh.new()
    key_shape.size = Vector3(0.16, 0.07, 0.55)
    key_mesh.mesh = key_shape

    var gold := material(Color(1.0, 0.62, 0.06), 0.25, 0.7)
    gold.emission_enabled = true
    gold.emission = Color(1.0, 0.35, 0.01)
    gold.emission_energy_multiplier = 1.5
    key_mesh.material_override = gold
    key_area.add_child(key_mesh)

    var collision := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 1.0
    collision.shape = sphere
    key_area.add_child(collision)

func create_exit(pos: Vector3):
    var exit_area := Area3D.new()
    exit_area.name = "ExitDoor"
    exit_area.position = pos
    exit_area.add_to_group("game_exit")
    add_child(exit_area)

    var door := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = Vector3(2.5, 2.8, 0.25)
    door.mesh = mesh
    door.material_override = material(Color(0.12, 0.045, 0.035))
    exit_area.add_child(door)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(3.0, 3.0, 2.0)
    collision.shape = shape
    exit_area.add_child(collision)

func create_player():
    player = CharacterBody3D.new()
    player.name = "Player"
    player.set_script(PLAYER_SCRIPT)
    player.position = maze.center(Maze.START) + Vector3(0, 1.0, 1.5)
    add_child(player)

func create_ghost():
    ghost = Node3D.new()
    ghost.name = "FemaleSpirit"
    ghost.position = maze.center(Maze.GHOST) + Vector3(0, 0.1, 0)
    add_child(ghost)
    ghost_visual = Node3D.new()
    ghost.add_child(ghost_visual)

    var model: Node3D = load("res://models/ghost.glb").instantiate()
    ghost_visual.add_child(model)

    # Scale the model to adult height and stand it on the floor.
    var box := AABB()
    var first := true
    for mesh in model.find_children("*", "MeshInstance3D", true, false):
        var part: AABB = ghost_visual.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
        box = part if first else box.merge(part)
        first = false
    var factor := 1.9 / maxf(box.size.y, 0.001)
    var middle := box.get_center()
    model.scale *= factor
    model.position = (model.position - Vector3(middle.x, box.position.y, middle.z)) * factor
    ghost_visual.rotation.y = PI

    var glow := OmniLight3D.new()
    glow.position = Vector3(0, 1.6, -0.7)
    glow.light_color = Color(0.55, 0.65, 0.9)
    glow.light_energy = 0.7
    glow.omni_range = 3.0
    ghost.add_child(glow)

    var whisper := AudioStreamPlayer3D.new()
    whisper.stream = looped("res://audio/ghost/whisper.mp3")
    whisper.max_distance = 16.0
    whisper.unit_size = 3.0
    ghost.add_child(whisper)
    whisper.play()

func create_audio():
    var audio := Node.new()
    audio.name = "AudioManager"
    audio.set_script(load("res://scripts/audio_manager.gd"))
    add_child(audio)
    audio_manager = audio

func create_hud():
    hud = CanvasLayer.new()
    hud.name = "GameHUD"
    add_child(hud)

    objective_label = Label.new()
    objective_label.position = Vector2(24, 18)
    objective_label.add_theme_font_size_override("font_size", 21)
    objective_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.68))
    hud.add_child(objective_label)

    status_label = Label.new()
    status_label.position = Vector2(24, 52)
    status_label.add_theme_font_size_override("font_size", 17)
    status_label.add_theme_color_override("font_color", Color.WHITE)
    hud.add_child(status_label)

    var hint := Label.new()
    hint.text = "E: Interact   F: Flashlight   SHIFT: Run   C: Crouch"
    hint.position = Vector2(24, 84)
    hint.add_theme_font_size_override("font_size", 14)
    hud.add_child(hint)

    update_objective()

func update_objective():
    if objective_label == null:
        return
    objective_label.text = "ESCAPE THE OLD HOSPITAL"
    status_label.text = "Keys: " + (", ".join(keys) if keys else "none")

func show_status(message: String):
    if status_label:
        status_label.text = message

func old_interact(target: Object):
    if game_finished or target == null:
        return

    if target is Node and target.is_in_group("interactive_door"):
        var root: Node3D = target.get_meta("door_root")
        var opened: bool = root.get_meta("is_open")
        root.set_meta("is_open", not opened)
        var panel: MeshInstance3D = root.get_meta("door_panel")
        var body: StaticBody3D = root.get_meta("door_body")
        var handle: MeshInstance3D = root.get_meta("door_handle")
        root.set_meta("is_open", not opened)
        panel.rotation.y = 0.0 if opened else -PI / 2.0
        panel.position = Vector3.ZERO if opened else Vector3(0.775, 0, 0.775)
        handle.visible = opened
        body.get_child(0).set_deferred("disabled", not opened)
        if opened:
            audio_manager.play_door_close(root.position)
            show_status("Door closed")
        else:
            audio_manager.play_door_creak(root.position)
            show_status("Door opened")
        return

    if target is Node and target.is_in_group("phone"):
        if phone_ring.playing:
            phone_ring.stop()
            var voice := AudioStreamPlayer.new()
            voice.stream = load("res://audio/sfx/paper.wav")
            hud.add_child(voice)
            voice.play()
            show_status("A nurse's recording: 'Start with the drawer in the middle room.'")
        else:
            show_status("The line is dead.")
        return

    if target is Node and target.is_in_group("pickup_key"):
        key_collected = true
        target.queue_free()
        update_objective()
        show_status("You found the key. Escape!")
        return

    if target is Node and target.is_in_group("game_exit"):
        if key_collected:
            win_game()
        else:
            show_status("The exit is locked. Find the key!")
        return

func win_game():
    game_finished = true
    sfx("win")
    show_end_screen("GAME COMPLETE", "You escaped the old hospital!")

func lose_game():
    if game_finished:
        return
    game_finished = true
    player.set_physics_process(false)
    player.set_process_input(false)
    player.mobile_controls.set_process_input(false)

    # Jump scare: she appears right in front of your face.
    var camera: Camera3D = player.camera
    var forward := -camera.global_transform.basis.z
    forward.y = 0.0
    forward = forward.normalized()
    ghost.global_position = player.global_position + forward * 0.8
    ghost.global_position.y = 0.1
    ghost.look_at(Vector3(player.global_position.x, 0.1, player.global_position.z))
    camera.look_at(ghost.global_position + Vector3(0, 1.6, 0))

    var light := OmniLight3D.new()
    light.light_color = Color(1.0, 0.25, 0.2)
    light.light_energy = 2.0
    light.omni_range = 2.5
    camera.add_child(light)

    var scream := AudioStreamPlayer.new()
    scream.stream = load("res://audio/ghost/scream.mp3")
    scream.volume_db = 3.0
    hud.add_child(scream)
    scream.play()

    var shake := create_tween()
    for n in range(18):
        shake.tween_property(camera, "h_offset", 0.05 if n % 2 == 0 else -0.05, 0.05)
    shake.tween_property(camera, "h_offset", 0.0, 0.05)
    await get_tree().create_timer(1.3).timeout
    show_end_screen("CAUGHT", "The spirit caught you.")

func show_end_screen(heading: String, message: String):
    var panel := ColorRect.new()
    panel.color = Color(0.0, 0.0, 0.0, 0.88)
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    hud.add_child(panel)

    var title := Label.new()
    title.text = heading + "\n\n" + message + ""
    title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    title.position = Vector2(-230, -90)
    title.size = Vector2(460, 180)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 26)
    panel.add_child(title)

    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    var again := Button.new()
    again.text = "PLAY AGAIN"
    again.add_theme_font_size_override("font_size", 24)
    again.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    again.position += Vector2(-110, 110)
    again.size = Vector2(220, 60)
    again.pressed.connect(func(): leave_game())
    panel.add_child(again)

func _process(delta):
    if not is_instance_valid(player) or not is_instance_valid(ghost):
        return
    if game_finished or not ghost_active:
        return

    if is_instance_valid(ghost_visual):
        ghost_float_time += delta
        ghost_visual.position.y = sin(ghost_float_time * 1.8) * 0.07

    var distance := ghost.global_position.distance_to(player.global_position)
    ghost_delay -= delta
    if ghost_delay > 0.0:
        return
    var target: Vector3 = maze.next_point(ghost.global_position, player.global_position)
    target.y = ghost.global_position.y
    var speed := 1.7 if distance > 7.0 else 2.4
    if ghost.global_position.distance_to(target) > 0.05:
        ghost.look_at(target)
        ghost.global_position = ghost.global_position.move_toward(target, speed * delta)

    if distance < 1.35 and maze.cell_of(ghost.global_position) == maze.cell_of(player.global_position):
        lose_game()

func looped(path: String) -> AudioStreamMP3:
    var sound: AudioStreamMP3 = load(path)
    sound.loop = true
    return sound

func photo_material(id: String, tint: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = tint
    m.albedo_texture = load("res://textures/%s_diff.jpg" % id)
    m.normal_enabled = true
    m.normal_texture = load("res://textures/%s_nor.jpg" % id)
    m.roughness_texture = load("res://textures/%s_rough.jpg" % id)
    m.uv1_triplanar = true
    m.uv1_world_triplanar = true
    m.uv1_scale = Vector3(0.5, 0.5, 0.5)
    return m

func create_phone(pos: Vector3):
    var black := material(Color(0.02, 0.02, 0.022), 0.25, 0.3)
    add_box(self, "PhoneTable", pos + Vector3(0, 0.4, 0), Vector3(0.7, 0.8, 0.7), material(Color(0.09, 0.04, 0.025)))
    add_box(self, "PhoneBase", pos + Vector3(0, 0.87, 0), Vector3(0.34, 0.12, 0.28), black, false)
    add_box(self, "Handset", pos + Vector3(0, 0.99, 0), Vector3(0.46, 0.08, 0.09), black, false)

    var area := Area3D.new()
    area.position = pos + Vector3(0, 1.0, 0)
    area.add_to_group("phone")
    add_child(area)
    var shape := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 0.6
    shape.shape = sphere
    area.add_child(shape)

    phone_ring = AudioStreamPlayer3D.new()
    phone_ring.stream = looped("res://audio/phone/ring.mp3")
    phone_ring.position = area.position
    phone_ring.max_distance = 30.0
    add_child(phone_ring)
    var ring := phone_ring
    get_tree().create_timer(15.0).timeout.connect(func(): if is_instance_valid(ring): ring.play())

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

    add_spot(maze.center(middle), "drawer", "", "GUIDE: Four keys lead outside. Each paper tells you where its key works.\nThe RED key is in a cupboard in one of the unlocked rooms. Search them all.")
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
