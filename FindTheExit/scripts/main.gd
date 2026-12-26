extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const Maze = preload("res://scripts/maze.gd")

var maze = Maze.new()
var audio_manager: Node
var ghost_delay := 0.0
var keys: Array = []
var doors: Array = []
var spots: Array = []
var battery_pickups: Array[Area3D] = []
var battery_used := {}
var used := {}
var friends := {}
var friend_targets: Dictionary = {}
var send_timer := 0.0
var phone_ring: AudioStreamPlayer3D
var network_client: Node
var pending_room_action := ""
var pending_room_code := ""
var voice_capture: AudioEffectCapture
var voice_mic_player: AudioStreamPlayer
var voice_playbacks: Dictionary = {}
var voice_mic_enabled := true
var voice_speaker_enabled := true
var voice_mic_button: Button
var voice_speaker_button: Button

var player: CharacterBody3D
var ghost: Node3D
var ghost_visual: Node3D
var ghost_glow: OmniLight3D
var ghost_float_time := 0.0
var ghost_ai_state := "PATROL"
var ghost_last_known_position := Vector3.ZERO
var ghost_search_timer := 0.0
var ghost_patrol_target := Vector3.ZERO
var ghost_patrol_timer := 0.0
var ghost_patrol_has_target := false
var ghost_search_target := Vector3.ZERO
var ghost_search_target_timer := 0.0
var hud: CanvasLayer
var objective_label: Label
var status_label: Label
var stamina_bar: ProgressBar
var stamina_bar_color_state := -1
var battery_bar: ProgressBar
var battery_label: Label
var battery_color_state := -1
var key_collected := false
var game_finished := false
var ghost_active := true
var flashlight: SpotLight3D

var heartbeat_player: AudioStreamPlayer
var danger_label: Label
var interaction_label: Label
var heartbeat_distance := 12.0
var flashlight_flicker_timer := 0.0
var flashlight_flicker_active := false

func _ready():
    network_client = Node.new()
    network_client.name = "MultiplayerServer"
    network_client.set_script(load("res://scripts/network_client.gd"))
    add_child(network_client)
    network_client.connected.connect(_on_room_server_connected)
    network_client.room_created_received.connect(_on_room_created)
    network_client.room_joined_received.connect(_on_room_joined)
    network_client.join_failed_received.connect(_on_room_join_failed)
    network_client.player_joined_received.connect(_on_room_player_joined)
    network_client.player_left_received.connect(remove_friend)
    network_client.player_state_received.connect(_on_room_player_state)
    network_client.voice_packet_received.connect(_on_voice_packet_received)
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
    create_ghost()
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
            add_box(self, "Floor", c + Vector3(0, -0.15, 0), Vector3(10, 0.3, 10), floor_mat)
            add_box(self, "Ceiling", c + Vector3(0, 3.725, 0), Vector3(10, 0.25, 10), ceiling_mat)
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
    var mid: Vector3 = maze.center(cell) + Vector3(dir.x * 5.0, 0, -dir.y * 5.0)
    var axis := Vector3(0, 0, 1) if along_z else Vector3(1, 0, 0)
    var turn := 0.0 if along_z else PI / 2.0

    if maze.is_open(cell, cell + dir):
        for side in [-1.0, 1.0]:
            var size := Vector3(0.3, 3.6, 4.1) if along_z else Vector3(4.1, 3.6, 0.3)
            add_box(self, "Wall", mid + axis * side * 2.95 + Vector3(0, 1.8, 0), size, mats[0])
        var top := Vector3(0.3, 1.0, 1.8) if along_z else Vector3(1.8, 1.0, 0.3)
        add_box(self, "Lintel", mid + Vector3(0, 3.1, 0), top, mats[0])
        create_door(mid + Vector3(0, 1.3, 0), mats[1], mats[2]).rotation.y = turn
        return

    var full := Vector3(0.3, 3.6, 10.0) if along_z else Vector3(10.0, 3.6, 0.3)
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

    var hinge := Node3D.new()
    hinge.name = "DoorHinge"
    hinge.position = Vector3(0, 0, -0.775)
    root.add_child(hinge)

    var panel := MeshInstance3D.new()
    panel.name = "DoorPanel"
    var box := BoxMesh.new()
    box.size = Vector3(0.14, 2.6, 1.55)
    panel.mesh = box
    panel.material_override = door_mat
    panel.position = Vector3(0, 0, 0.775)
    hinge.add_child(panel)

    var body := StaticBody3D.new()
    body.name = "DoorCollision"
    body.add_to_group("interactive_door")
    body.set_meta("door_root", root)
    hinge.add_child(body)

    var shape_node := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(0.2, 2.6, 1.55)
    shape_node.shape = shape
    shape_node.position = Vector3(0, 0, 0.775)
    body.add_child(shape_node)

    var handle := MeshInstance3D.new()
    handle.name = "DoorHandle"
    var handle_mesh := SphereMesh.new()
    handle_mesh.radius = 0.065
    handle_mesh.height = 0.13
    handle.mesh = handle_mesh
    handle.material_override = trim_mat
    handle.position = Vector3(-0.12, 0, 0.295)
    hinge.add_child(handle)

    root.set_meta("is_open", false)
    root.set_meta("door_body", body)
    root.set_meta("door_panel", panel)
    root.set_meta("door_handle", handle)
    root.set_meta("door_pivot", hinge)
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

    var model: Node3D = load("res://models/imported/ghost-woman-in-white-dress.glb").instantiate()

    # Cold supernatural appearance for the female ghost.
    for mesh in model.find_children("*", "MeshInstance3D", true, false):
        for surface in range(mesh.mesh.get_surface_count()):
            var ghost_material := StandardMaterial3D.new()
            ghost_material.albedo_color = Color(0.78, 0.86, 1.0, 0.88)
            ghost_material.metallic = 0.0
            ghost_material.roughness = 0.72
            ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
            mesh.set_surface_override_material(surface, ghost_material)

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
    glow.shadow_enabled = false
    ghost.add_child(glow)
    ghost_glow = glow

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
    hint.name = "MobileHint"
    hint.text = "E: Interact   F: Flashlight   SHIFT: Run   C: Crouch"
    hint.position = Vector2(24, 84)
    hint.add_theme_font_size_override("font_size", 14)
    hud.add_child(hint)

    stamina_bar = ProgressBar.new()
    stamina_bar.name = "StaminaBar"
    stamina_bar.position = Vector2(24, 112)
    stamina_bar.size = Vector2(220, 14)
    stamina_bar.min_value = 0.0
    stamina_bar.max_value = 100.0
    stamina_bar.value = 100.0
    stamina_bar.show_percentage = false
    hud.add_child(stamina_bar)

    battery_label = Label.new()
    battery_label.name = "BatteryLabel"
    battery_label.text = "FLASHLIGHT BATTERY: 100%"
    battery_label.position = Vector2(24, 132)
    battery_label.add_theme_font_size_override("font_size", 13)
    battery_label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
    hud.add_child(battery_label)

    battery_bar = ProgressBar.new()
    battery_bar.name = "BatteryBar"
    battery_bar.position = Vector2(24, 153)
    battery_bar.size = Vector2(220, 12)
    battery_bar.min_value = 0.0
    battery_bar.max_value = 100.0
    battery_bar.value = 100.0
    battery_bar.show_percentage = false
    hud.add_child(battery_bar)

    danger_label = Label.new()
    danger_label.name = "GhostWarning"
    danger_label.position = Vector2(24, 178)
    danger_label.add_theme_font_size_override("font_size", 19)
    danger_label.add_theme_color_override("font_color", Color(1.0, 0.18, 0.15))
    danger_label.text = ""
    hud.add_child(danger_label)

    interaction_label = Label.new()
    interaction_label.name = "InteractionPrompt"
    interaction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    interaction_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    interaction_label.add_theme_font_size_override("font_size", 20)
    interaction_label.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))
    interaction_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
    interaction_label.offset_left = -220
    interaction_label.offset_top = -110
    interaction_label.offset_right = 220
    interaction_label.offset_bottom = -65
    interaction_label.text = ""
    hud.add_child(interaction_label)

    voice_mic_button = Button.new()
    voice_mic_button.name = "VoiceMicButton"
    voice_mic_button.text = "MIC: ON"
    voice_mic_button.custom_minimum_size = Vector2(112, 48)
    voice_mic_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
    voice_mic_button.offset_left = -244
    voice_mic_button.offset_top = 18
    voice_mic_button.offset_right = -126
    voice_mic_button.offset_bottom = 66
    voice_mic_button.pressed.connect(_toggle_voice_mic)
    hud.add_child(voice_mic_button)

    voice_speaker_button = Button.new()
    voice_speaker_button.name = "VoiceSpeakerButton"
    voice_speaker_button.text = "SPEAKER: ON"
    voice_speaker_button.custom_minimum_size = Vector2(122, 48)
    voice_speaker_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
    voice_speaker_button.offset_left = -126
    voice_speaker_button.offset_top = 18
    voice_speaker_button.offset_right = -4
    voice_speaker_button.offset_bottom = 66
    voice_speaker_button.pressed.connect(_toggle_voice_speaker)
    hud.add_child(voice_speaker_button)

    setup_voice_capture()

    heartbeat_player = AudioStreamPlayer.new()
    heartbeat_player.name = "Heartbeat"
    heartbeat_player.stream = load("res://audio/ambience/loops/amb_heartbeat_loop.wav")
    heartbeat_player.volume_db = -30.0
    add_child(heartbeat_player)

    get_viewport().size_changed.connect(apply_responsive_hud_layout)
    apply_responsive_hud_layout()
    update_objective()

func apply_responsive_hud_layout():
    if not is_instance_valid(hud):
        return

    var screen := get_viewport().get_visible_rect().size
    var scale_factor := clampf(minf(screen.x / 1280.0, screen.y / 720.0), 0.72, 1.15)
    var margin := clampf(screen.x * 0.02, 12.0, 28.0)
    var bar_width := clampf(screen.x * 0.22, 150.0, 260.0)

    objective_label.position = Vector2(margin, 14.0 * scale_factor)
    objective_label.add_theme_font_size_override("font_size", roundi(21.0 * scale_factor))

    status_label.position = Vector2(margin, 48.0 * scale_factor)
    status_label.add_theme_font_size_override("font_size", roundi(17.0 * scale_factor))

    var hint: Label = hud.get_node_or_null("MobileHint")
    if hint:
        hint.position = Vector2(margin, 82.0 * scale_factor)
        hint.add_theme_font_size_override("font_size", roundi(14.0 * scale_factor))
        if OS.has_feature("mobile"):
            hint.text = "JOYSTICK: MOVE | DRAG RIGHT: LOOK | USE: INTERACT"

    stamina_bar.position = Vector2(margin, 110.0 * scale_factor)
    stamina_bar.size = Vector2(bar_width, 14.0 * scale_factor)

    battery_label.position = Vector2(margin, 132.0 * scale_factor)
    battery_label.add_theme_font_size_override("font_size", roundi(13.0 * scale_factor))

    battery_bar.position = Vector2(margin, 153.0 * scale_factor)
    battery_bar.size = Vector2(bar_width, 12.0 * scale_factor)

    danger_label.position = Vector2(margin, 178.0 * scale_factor)
    danger_label.add_theme_font_size_override("font_size", roundi(19.0 * scale_factor))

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
        var opened: bool = not root.get_meta("is_open")
        var hinge: Node3D = root.get_meta("door_pivot")
        root.set_meta("is_open", opened)
        hinge.rotation.y = -PI / 2.0 if opened else 0.0

        if opened:
            audio_manager.play_door_creak(root.position)
            show_status("Door opened")
        else:
            audio_manager.play_door_close(root.position)
            show_status("Door closed")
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

func update_interaction_prompt():
    if not is_instance_valid(interaction_label):
        return

    interaction_label.text = ""

    if not is_instance_valid(player) or game_finished:
        return

    if player.is_hidden:
        interaction_label.text = "TAP USE  -  EXIT HIDING PLACE"
        return

    var camera: Camera3D = player.camera
    if not is_instance_valid(camera):
        return

    var ray_from := camera.global_position
    var ray_to := ray_from + (-camera.global_transform.basis.z * 3.2)
    var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to)
    query.collide_with_areas = true
    query.collide_with_bodies = true

    var result := get_world_3d().direct_space_state.intersect_ray(query)
    if result.is_empty():
        return

    var target = result.collider
    if not target is Node:
        return

    if target.is_in_group("battery_pickup"):
        interaction_label.text = "TAP USE  -  COLLECT BATTERY"
    elif target.is_in_group("hide_spot"):
        interaction_label.text = "TAP USE  -  HIDE"
    elif target.is_in_group("spot"):
        interaction_label.text = "TAP USE  -  SEARCH"
    elif target.is_in_group("interactive_door"):
        interaction_label.text = "TAP USE  -  OPEN / CLOSE DOOR"
    elif target.is_in_group("game_exit"):
        if "EXIT" in keys:
            interaction_label.text = "TAP USE  -  ESCAPE!"
        else:
            interaction_label.text = "LOCKED  -  FIND EXIT KEY"

func _process(delta):
    if is_instance_valid(player) and is_instance_valid(stamina_bar):
        stamina_bar.max_value = player.max_stamina
        stamina_bar.value = player.stamina
        var color_state := 0
        if player.stamina <= 25.0:
            color_state = 2
        elif player.stamina <= 50.0:
            color_state = 1

        if color_state != stamina_bar_color_state:
            var fill := StyleBoxFlat.new()
            fill.bg_color = Color(0.18, 0.82, 0.34) if color_state == 0 else (Color(1.0, 0.72, 0.12) if color_state == 1 else Color(0.9, 0.16, 0.14))
            stamina_bar.add_theme_stylebox_override("fill", fill)
            stamina_bar_color_state = color_state

    if is_instance_valid(player) and is_instance_valid(battery_bar):
        battery_bar.value = player.battery
        if is_instance_valid(battery_label):
            battery_label.text = "FLASHLIGHT BATTERY: %d%%" % roundi(player.battery)

            if player.battery <= 0.0:
                battery_label.text += "  -  FLASHLIGHT DEPLETED"
                battery_label.add_theme_color_override("font_color", Color(1.0, 0.12, 0.12))
            elif player.battery <= 10.0:
                battery_label.text += "  -  CRITICAL BATTERY!"
                battery_label.add_theme_color_override("font_color", Color(1.0, 0.12, 0.12))
            elif player.battery <= 25.0:
                battery_label.text += "  -  LOW BATTERY!"
                battery_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.12))
            else:
                battery_label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))

        var new_battery_state := 0
        if player.battery <= 20.0:
            new_battery_state = 2
        elif player.battery <= 50.0:
            new_battery_state = 1

        if new_battery_state != battery_color_state:
            var battery_fill := StyleBoxFlat.new()
            battery_fill.bg_color = (
                Color(0.15, 0.85, 0.35) if new_battery_state == 0
                else (Color(1.0, 0.68, 0.12) if new_battery_state == 1
                else Color(0.95, 0.12, 0.10))
            )
            battery_bar.add_theme_stylebox_override("fill", battery_fill)
            battery_color_state = new_battery_state

    update_interaction_prompt()

    if not is_instance_valid(player) or not is_instance_valid(ghost):
        return
    if game_finished or not ghost_active:
        return

    if is_instance_valid(ghost_visual):
        ghost_float_time += delta

        # Gentle supernatural floating and body sway.
        ghost_visual.position.y = sin(ghost_float_time * 1.8) * 0.10
        ghost_visual.rotation.z = sin(ghost_float_time * 0.9) * 0.035
        ghost_visual.rotation.x = cos(ghost_float_time * 0.7) * 0.018

        # Slowly pulsing blue spirit glow.
        if is_instance_valid(ghost_glow):
            ghost_glow.light_energy = 0.55 + sin(ghost_float_time * 2.2) * 0.18

    var distance := ghost.global_position.distance_to(player.global_position)
    update_proximity_horror(delta, distance)

    # Detect player footsteps using their movement noise radius.
    var sees_player: bool = can_see_player()

    var heard_player: bool = (
        player.noise_radius > 0.0
        and distance <= player.noise_radius
        and can_hear_player()
    )

    var detected_player: bool = heard_player or sees_player

    if detected_player:
        ghost_last_known_position = player.global_position
        ghost_search_timer = 6.0

        if distance <= 8.0:
            ghost_ai_state = "CHASE"
        else:
            ghost_ai_state = "INVESTIGATE"

    elif ghost_ai_state == "CHASE":
        ghost_search_timer -= delta
        if ghost_search_timer <= 0.0:
            ghost_ai_state = "SEARCH"
            ghost_search_timer = 9.0

    elif ghost_ai_state == "INVESTIGATE":
        ghost_search_timer -= delta
        if ghost_search_timer <= 0.0:
            ghost_ai_state = "SEARCH"
            ghost_search_timer = 9.0

    elif ghost_ai_state == "SEARCH":
        ghost_search_timer -= delta
        if ghost_search_timer <= 0.0:
            ghost_ai_state = "PATROL"
            ghost_patrol_has_target = false

    # Patrol between random rooms when the player is not heard.
    if ghost_ai_state == "PATROL":
        ghost_patrol_timer -= delta

        if not ghost_patrol_has_target or ghost_patrol_timer <= 0.0:
            var patrol_cell := Vector2i(
                randi_range(0, Maze.SIZE - 1),
                randi_range(0, Maze.SIZE - 1)
            )
            ghost_patrol_target = maze.center(patrol_cell)
            ghost_patrol_has_target = true
            ghost_patrol_timer = 8.0

    if ghost_ai_state == "SEARCH":
        ghost_search_target_timer -= delta

        if ghost_search_target_timer <= 0.0:
            var last_cell: Vector2i = maze.cell_of(ghost_last_known_position)
            var search_cell := Vector2i(
                clampi(last_cell.x + randi_range(-1, 1), 0, Maze.SIZE - 1),
                clampi(last_cell.y + randi_range(-1, 1), 0, Maze.SIZE - 1)
            )
            ghost_search_target = maze.center(search_cell)
            ghost_search_target_timer = randf_range(1.8, 3.0)

    ghost_delay -= delta
    if ghost_delay > 0.0:
        return

    var destination := ghost_last_known_position

    # Chase the player's current position.
    if ghost_ai_state == "CHASE":
        destination = player.global_position

    # Patrol the mansion's connected room grid.
    elif ghost_ai_state == "PATROL":
        destination = ghost_patrol_target
    elif ghost_ai_state == "SEARCH":
        destination = ghost_search_target

    var target: Vector3 = maze.next_point(
        ghost.global_position,
        destination
    )
    target.y = ghost.global_position.y

    # The spirit accelerates when investigating or pursuing the player.
    var speed := 1.45

    if ghost_ai_state == "INVESTIGATE":
        speed = 2.35
    elif ghost_ai_state == "SEARCH":
        speed = 1.8
    elif ghost_ai_state == "CHASE":
        speed = 4.0 if sees_player else 3.2

    if ghost_ai_state == "SEARCH":
        if ghost.global_position.distance_to(target) <= 0.5:
            ghost.rotation.y += delta * 1.2
        else:
            var search_direction := target - ghost.global_position
            search_direction.y = 0.0

            if search_direction.length_squared() > 0.001:
                var search_angle := atan2(search_direction.x, search_direction.z)
                ghost.rotation.y = lerp_angle(
                    ghost.rotation.y,
                    search_angle,
                    minf(delta * 3.5, 1.0)
                )

    elif ghost.global_position.distance_to(target) > 0.05:
        var direction := target - ghost.global_position
        direction.y = 0.0

        if direction.length_squared() > 0.001:
            var desired_angle := atan2(direction.x, direction.z)
            ghost.rotation.y = lerp_angle(
                ghost.rotation.y,
                desired_angle,
                minf(delta * 3.5, 1.0)
            )

    if ghost.global_position.distance_to(target) > 0.05:
        ghost.global_position = ghost.global_position.move_toward(
            target,
            speed * delta
        )

    # Check the distance again after the ghost moves.
    var final_distance := ghost.global_position.distance_to(player.global_position)
    if (
        not player.is_hidden
        and final_distance < 1.55
        and maze.cell_of(ghost.global_position) == maze.cell_of(player.global_position)
    ):
        lose_game()


func update_proximity_horror(delta: float, distance: float):
    var danger := clampf(1.0 - distance / heartbeat_distance, 0.0, 1.0)

    if player.is_hidden:
        danger *= 0.2

    if danger_label:
        if danger > 0.72:
            danger_label.text = "SHE IS RIGHT BEHIND YOU!"
        elif danger > 0.35:
            danger_label.text = "DANGER: SOMETHING IS NEAR..."
        elif danger > 0.05:
            danger_label.text = "You hear something nearby..."
        else:
            danger_label.text = ""

    if heartbeat_player:
        if danger > 0.05:
            if not heartbeat_player.playing:
                heartbeat_player.play()
            heartbeat_player.volume_db = lerpf(-30.0, -5.0, danger)
            heartbeat_player.pitch_scale = lerpf(0.85, 1.35, danger)
        elif heartbeat_player.playing:
            heartbeat_player.stop()

    if not is_instance_valid(player.flashlight):
        return

    var low_battery: bool = player.battery <= 10.0
    var should_flicker: bool = (
        not player.is_hidden
        and player.flashlight_on
        and player.battery > 0.0
        and (danger > 0.55 or low_battery)
    )

    if should_flicker:
        flashlight_flicker_timer -= delta
        if flashlight_flicker_timer <= 0.0:
            flashlight_flicker_active = not flashlight_flicker_active
            player.flashlight.visible = not flashlight_flicker_active
            flashlight_flicker_timer = randf_range(
                0.08 if low_battery and danger <= 0.55 else 0.035,
                0.32 if low_battery and danger <= 0.55 else 0.14
            )
    else:
        flashlight_flicker_active = false
        flashlight_flicker_timer = 0.0
        player.flashlight.visible = (
            not player.is_hidden
            and player.flashlight_on
            and player.battery > 0.0
        )


func can_hear_player() -> bool:
    if player.is_hidden:
        return false

    # Sound travels through walls; distance and noise radius
    # are checked by the AI detection system.
    return true


func can_see_player() -> bool:
    if player.is_hidden:
        return false

    var eye_position: Vector3 = ghost.global_position + Vector3(0, 1.4, 0)
    var target_position: Vector3 = player.global_position + Vector3(0, 0.8, 0)

    var to_player: Vector3 = target_position - eye_position
    var distance_to_player: float = to_player.length()

    if distance_to_player > 14.0 or distance_to_player < 0.1:
        return false

    var forward: Vector3 = -ghost_visual.global_transform.basis.z
    var direction: Vector3 = to_player.normalized()

    if forward.dot(direction) < cos(deg_to_rad(55.0)):
        return false

    var query := PhysicsRayQueryParameters3D.create(
        eye_position,
        target_position
    )
    query.collide_with_areas = false
    query.collide_with_bodies = true

    var result := get_world_3d().direct_space_state.intersect_ray(query)

    return not result.is_empty() and result.get("collider") == player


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
    battery_pickups.clear()
    battery_used.clear()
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
        if i % 2 == 0 and not free[i] in rooms:
            add_bedroom_set(at)

    # Place three batteries in unlocked rooms without key cupboards.
    var battery_count := 0
    for cell in free:
        if cell in rooms:
            continue
        add_battery_pickup(maze.center(cell) + Vector3(0, 0.8, 0))
        battery_count += 1
        if battery_count >= 3:
            break

func add_battery_pickup(pos: Vector3):
    var pickup := Area3D.new()
    pickup.name = "FlashlightBattery"
    pickup.position = pos
    pickup.add_to_group("battery_pickup")
    pickup.set_meta("id", battery_pickups.size())
    pickup.collision_layer = 1
    pickup.collision_mask = 1

    var orb := MeshInstance3D.new()
    var sphere := SphereMesh.new()
    sphere.radius = 0.32
    sphere.height = 0.64
    orb.mesh = sphere

    var glow_mat := StandardMaterial3D.new()
    glow_mat.albedo_color = Color(0.25, 0.9, 0.45)
    glow_mat.emission_enabled = true
    glow_mat.emission = Color(0.1, 1.0, 0.3)
    glow_mat.emission_energy_multiplier = 2.0
    orb.material_override = glow_mat
    pickup.add_child(orb)

    var light := OmniLight3D.new()
    light.light_color = Color(0.15, 1.0, 0.35)
    light.light_energy = 0.8
    light.omni_range = 3.0
    pickup.add_child(light)

    var collision := CollisionShape3D.new()
    var shape := SphereShape3D.new()
    shape.radius = 1.1
    collision.shape = shape
    pickup.add_child(collision)

    add_child(pickup)
    battery_pickups.append(pickup)

func add_bedroom_set(at: Vector3):
    var dark_wood := material(Color(0.12, 0.065, 0.035), 0.72)
    var old_wood := material(Color(0.24, 0.13, 0.075), 0.82)
    var fabric := material(Color(0.48, 0.46, 0.42), 0.96)
    var pillow_mat := material(Color(0.72, 0.69, 0.62), 0.98)
    var metal := material(Color(0.24, 0.23, 0.20), 0.35, 0.7)
    var frame_mat := material(Color(0.075, 0.045, 0.028), 0.7)

    # Bed frame and mattress.
    var bed := at + Vector3(0, 0, 1.0)
    add_box(self, "BedFrame", bed + Vector3(0, 0.28, 0),
        Vector3(2.25, 0.5, 3.35), dark_wood)
    add_box(self, "OldMattress", bed + Vector3(0, 0.57, 0),
        Vector3(2.08, 0.22, 3.15), fabric, false)
    add_box(self, "BedHeadboard", bed + Vector3(0, 0.95, -1.58),
        Vector3(2.25, 1.0, 0.14), old_wood, false)
    add_box(self, "PillowLeft", bed + Vector3(-0.48, 0.73, -1.12),
        Vector3(0.75, 0.16, 0.48), pillow_mat, false)
    add_box(self, "PillowRight", bed + Vector3(0.48, 0.73, -1.12),
        Vector3(0.75, 0.16, 0.48), pillow_mat, false)
    add_box(self, "OldBlanket", bed + Vector3(0, 0.72, 0.45),
        Vector3(2.0, 0.12, 1.65), material(Color(0.22, 0.19, 0.17), 1.0), false)

    # Four short wooden bed legs.
    for x in [-0.96, 0.96]:
        for z in [-1.45, 1.45]:
            add_box(self, "BedLeg", bed + Vector3(x, 0.12, z),
                Vector3(0.18, 0.28, 0.18), frame_mat, false)

    # Wardrobe against the right-hand side of the room.
    var wardrobe := at + Vector3(3.65, 0, 1.0)
    add_box(self, "OldWardrobe", wardrobe + Vector3(0, 1.05, 0),
        Vector3(1.1, 2.1, 0.78), dark_wood)
    add_box(self, "WardrobeLeftDoor", wardrobe + Vector3(-0.27, 1.05, 0.405),
        Vector3(0.52, 1.98, 0.045), old_wood, false)
    add_box(self, "WardrobeRightDoor", wardrobe + Vector3(0.27, 1.05, 0.405),
        Vector3(0.52, 1.98, 0.045), old_wood, false)
    for x in [-0.12, 0.12]:
        add_box(self, "WardrobeHandle", wardrobe + Vector3(x, 1.05, 0.45),
            Vector3(0.045, 0.16, 0.07), metal, false)

    # Dedicated interaction area in front of the wardrobe.
    var hide_area := Area3D.new()
    hide_area.name = "WardrobeHideSpot"
    hide_area.position = wardrobe + Vector3(0, 1.0, 1.25)
    hide_area.add_to_group("hide_spot")
    hide_area.set_meta("hide_position", to_global(wardrobe + Vector3(0, 0.9, 0)))
    hide_area.set_meta("exit_position", to_global(wardrobe + Vector3(0, 0.9, 2.3)))

    var hide_shape_node := CollisionShape3D.new()
    var hide_shape := BoxShape3D.new()
    hide_shape.size = Vector3(1.2, 1.8, 1.4)
    hide_shape_node.shape = hide_shape
    hide_area.add_child(hide_shape_node)
    add_child(hide_area)

    # Bedside cabinet.
    var table := at + Vector3(-2.0, 0, 1.0)
    add_box(self, "BedsideCabinet", table + Vector3(0, 0.4, 0),
        Vector3(0.72, 0.8, 0.68), old_wood)
    add_box(self, "BedsideDrawer", table + Vector3(0, 0.55, 0.35),
        Vector3(0.58, 0.22, 0.045), dark_wood, false)
    add_box(self, "DrawerHandle", table + Vector3(0, 0.55, 0.4),
        Vector3(0.12, 0.045, 0.045), metal, false)

    # A faded picture on the far wall.
    add_box(self, "OldWallPicture", at + Vector3(0, 2.15, -4.78),
        Vector3(1.35, 0.9, 0.06),
        material(Color(0.20, 0.16, 0.12), 0.95), false)
    add_box(self, "PictureCanvas", at + Vector3(0, 2.15, -4.735),
        Vector3(1.18, 0.73, 0.025),
        material(Color(0.30, 0.27, 0.22), 1.0), false)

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
    if target.is_in_group("battery_pickup"):
        use.rpc("battery", int(target.get_meta("id")))
        return
    if target.is_in_group("hide_spot"):
        if is_instance_valid(player) and not player.is_hidden:
            player.enter_hide(target)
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
    elif kind == "battery":
        if id >= 0 and id < battery_pickups.size() and not battery_used.has(id):
            battery_used[id] = true
            if is_instance_valid(player):
                player.battery = minf(100.0, player.battery + 35.0)
            if is_instance_valid(battery_pickups[id]):
                battery_pickups[id].queue_free()
            sfx("key")
            show_status("Flashlight battery recharged!")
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

# ----- Room-code multiplayer client (up to four players) -----
const PORT := 24680

func host_game(server_address: String):
    pending_room_action = "create"
    var err: Error = network_client.connect_to_server(server_address)
    if err != OK:
        show_menu_network_error("Could not connect to server: " + error_string(err))

func join_game(server_address: String, room_code: String):
    if room_code.strip_edges().length() != 6:
        show_menu_network_error("Enter the six-character room code.")
        return
    pending_room_action = "join"
    pending_room_code = room_code.strip_edges().to_upper()
    var err: Error = network_client.connect_to_server(server_address)
    if err != OK:
        show_menu_network_error("Could not connect to server: " + error_string(err))

func show_menu_network_error(message: String):
    push_warning(message)
    var menu := get_node_or_null("CanvasLayer")
    if menu and menu.has_node(""):
        pass
    print(message)

func _on_room_server_connected():
    if pending_room_action == "create":
        network_client.create_room()
    elif pending_room_action == "join":
        network_client.join_room(pending_room_code)

func _on_room_created(code: String):
    start_game()
    show_status("ROOM CREATED: " + code + " | Share this code with friends.")

func _on_room_joined(code: String, player_count: int):
    start_game()
    show_status("JOINED ROOM " + code + " | Players: " + str(player_count) + "/4")

func _on_room_join_failed(reason: String):
    show_status("JOIN FAILED: " + reason)
    push_warning(reason)

func _on_room_player_joined(peer_id: int):
    _create_remote_player(peer_id)

func _on_room_player_state(peer_id: int, pos: Vector3, turn: float):
    _create_remote_player(peer_id)
    friend_targets[peer_id] = {"position": pos, "rotation": turn}

func _create_remote_player(peer_id: int):
    if friends.has(peer_id):
        return
    var body := MeshInstance3D.new()
    body.name = "RemotePlayer_%d" % peer_id
    var mesh := CapsuleMesh.new()
    mesh.radius = 0.3
    mesh.height = 1.7
    body.mesh = mesh
    body.material_override = material(Color(0.2, 0.55, 0.5))
    add_child(body)
    friends[peer_id] = body
    friend_targets[peer_id] = {"position": Vector3.ZERO, "rotation": 0.0}

func remove_friend(id: int):
    if friends.has(id):
        if is_instance_valid(friends[id]):
            friends[id].queue_free()
        friends.erase(id)
    friend_targets.erase(id)
    _remove_voice_peer(id)
    print("Multiplayer peer disconnected: ", id)

func leave_game():
    network_client.leave_room()
    multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    _clear_remote_players()
    get_tree().reload_current_scene()

func _clear_remote_players():
    for id in friends.keys():
        if is_instance_valid(friends[id]):
            friends[id].queue_free()
    friends.clear()
    friend_targets.clear()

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

# ----- Voice chat -----
func setup_voice_capture() -> void:
    if OS.has_feature("android"):
        OS.request_permission("RECORD_AUDIO")

    var bus_index := AudioServer.get_bus_index("VoiceCapture")
    if bus_index == -1:
        AudioServer.add_bus()
        bus_index = AudioServer.bus_count - 1
        AudioServer.set_bus_name(bus_index, "VoiceCapture")

    voice_capture = AudioEffectCapture.new()
    voice_capture.buffer_length = 0.25
    AudioServer.add_bus_effect(bus_index, voice_capture)

    voice_mic_player = AudioStreamPlayer.new()
    voice_mic_player.name = "VoiceMicrophone"
    voice_mic_player.stream = AudioStreamMicrophone.new()
    voice_mic_player.bus = "VoiceCapture"
    add_child(voice_mic_player)

    if voice_mic_enabled:
        voice_mic_player.play()


func _toggle_voice_mic() -> void:
    voice_mic_enabled = not voice_mic_enabled
    if is_instance_valid(voice_mic_player):
        if voice_mic_enabled:
            voice_mic_player.play()
        else:
            voice_mic_player.stop()

    if is_instance_valid(voice_mic_button):
        voice_mic_button.text = "MIC: ON" if voice_mic_enabled else "MIC: OFF"


func _toggle_voice_speaker() -> void:
    voice_speaker_enabled = not voice_speaker_enabled
    if is_instance_valid(voice_speaker_button):
        voice_speaker_button.text = "SPEAKER: ON" if voice_speaker_enabled else "SPEAKER: OFF"

    if not voice_speaker_enabled:
        for data in voice_playbacks.values():
            if is_instance_valid(data["player"]):
                data["player"].stop()
    else:
        for data in voice_playbacks.values():
            if is_instance_valid(data["player"]):
                data["player"].play()


func _process_voice_capture() -> void:
    if not voice_mic_enabled or not is_instance_valid(voice_capture):
        return
    if not is_instance_valid(network_client) or not network_client.in_room:
        return
    if voice_capture.get_frames_available() < 960:
        return

    var captured := voice_capture.get_buffer(960)
    var mono := PackedFloat32Array()
    mono.resize(captured.size())

    for i in range(captured.size()):
        mono[i] = (captured[i].x + captured[i].y) * 0.5

    var packet := mono.to_byte_array()
    if packet.size() > 0:
        network_client.submit_voice_packet.rpc_id(1, packet)


func _on_voice_packet_received(peer_id: int, packet: PackedByteArray) -> void:
    if not voice_speaker_enabled or packet.is_empty():
        return
    if packet.size() > 8192 or packet.size() % 4 != 0:
        return

    if not voice_playbacks.has(peer_id):
        var stream := AudioStreamGenerator.new()
        stream.mix_rate = 48000.0
        stream.buffer_length = 0.25

        var audio_player := AudioStreamPlayer.new()
        audio_player.name = "VoicePeer_%d" % peer_id
        audio_player.stream = stream
        add_child(audio_player)
        audio_player.play()

        voice_playbacks[peer_id] = {
            "player": audio_player,
            "playback": audio_player.get_stream_playback()
        }

    var data: Dictionary = voice_playbacks[peer_id]
    var playback := data["playback"] as AudioStreamGeneratorPlayback
    if not is_instance_valid(playback):
        return

    var samples := packet.to_float32_array()
    var frames := PackedVector2Array()
    frames.resize(samples.size())

    for i in range(samples.size()):
        var sample := clampf(samples[i], -1.0, 1.0)
        frames[i] = Vector2(sample, sample)

    playback.push_buffer(frames)


func _remove_voice_peer(peer_id: int) -> void:
    if not voice_playbacks.has(peer_id):
        return
    var data: Dictionary = voice_playbacks[peer_id]
    if is_instance_valid(data["player"]):
        data["player"].queue_free()
    voice_playbacks.erase(peer_id)


func _physics_process(delta):
    _process_voice_capture()
    send_timer -= delta
    if send_timer <= 0.0 and is_instance_valid(player) and is_instance_valid(network_client):
        if network_client.in_room:
            send_timer = 0.05
            network_client.submit_player_state.rpc_id(1, player.global_position, player.rotation.y)

    for id in friend_targets.keys():
        if not friends.has(id) or not is_instance_valid(friends[id]):
            continue
        var target: Dictionary = friend_targets[id]
        friends[id].global_position = friends[id].global_position.lerp(
            target["position"], minf(delta * 12.0, 1.0)
        )
        friends[id].rotation.y = lerp_angle(
            friends[id].rotation.y, target["rotation"], minf(delta * 12.0, 1.0)
        )
