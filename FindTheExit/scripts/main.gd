extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const Maze = preload("res://scripts/maze.gd")

var maze = Maze.new()
var audio_manager: Node
var ghost_delay := 0.0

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
    create_ghost()
    create_audio()
    create_hud()
    update_objective()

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

    var floor_mat := textured_material(Color(0.16, 0.11, 0.08), 0.75, 0.035)
    var wall_mat := textured_material(Color(0.20, 0.17, 0.15), 0.95, 0.025)
    var ceiling_mat := textured_material(Color(0.06, 0.055, 0.06), 0.98, 0.025)
    var wood_mat := textured_material(Color(0.22, 0.07, 0.04), 0.7, 0.045)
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

    create_key(maze.center(Maze.KEY) + Vector3(0, 0.9, 0))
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

    # Visuals are separate from the root so chase movement stays unchanged.
    ghost_visual = Node3D.new()
    ghost_visual.name = "GhostVisual"
    ghost.add_child(ghost_visual)

    # Pale, translucent body.
    var ghost_mat := material(Color(0.78, 0.82, 0.90, 0.78), 0.35)
    ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
    ghost_mat.emission_enabled = true
    ghost_mat.emission = Color(0.22, 0.28, 0.42)
    ghost_mat.emission_energy_multiplier = 0.8

    var body := MeshInstance3D.new()
    var capsule := CapsuleMesh.new()
    capsule.radius = 0.38
    capsule.height = 2.15
    body.mesh = capsule
    body.material_override = ghost_mat
    body.position.y = 1.05
    ghost_visual.add_child(body)

    # Flowing lower robe.
    var robe := MeshInstance3D.new()
    var robe_mesh := CylinderMesh.new()
    robe_mesh.top_radius = 0.27
    robe_mesh.bottom_radius = 0.58
    robe_mesh.height = 0.95
    robe.mesh = robe_mesh
    robe.material_override = ghost_mat
    robe.position.y = 0.53
    ghost_visual.add_child(robe)

    # Female spirit's head.
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.34
    head_mesh.height = 0.68
    head.mesh = head_mesh
    head.material_override = ghost_mat
    head.position = Vector3(0, 2.12, 0)
    ghost_visual.add_child(head)

    # Long black hair behind the head.
    var hair_mat := material(Color(0.012, 0.009, 0.018), 0.9)

    for i in range(9):
        var strand := MeshInstance3D.new()
        var strand_mesh := CapsuleMesh.new()
        strand_mesh.radius = 0.065
        strand_mesh.height = 1.35
        strand.mesh = strand_mesh
        strand.material_override = hair_mat
        strand.position = Vector3(
            -0.32 + float(i) * 0.08,
            1.53,
            0.22
        )
        ghost_visual.add_child(strand)

    # Two longer locks framing the face.
    for side in [-1.0, 1.0]:
        var lock := MeshInstance3D.new()
        var lock_mesh := CapsuleMesh.new()
        lock_mesh.radius = 0.075
        lock_mesh.height = 1.25
        lock.mesh = lock_mesh
        lock.material_override = hair_mat
        lock.position = Vector3(side * 0.29, 1.68, -0.12)
        ghost_visual.add_child(lock)

    # Glowing red eyes facing the player.
    var eye_mat := material(Color(1.0, 0.015, 0.025), 0.2)
    eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    eye_mat.emission_enabled = true
    eye_mat.emission = Color(1.0, 0.0, 0.015)
    eye_mat.emission_energy_multiplier = 3.0

    for side in [-1.0, 1.0]:
        var eye := MeshInstance3D.new()
        var eye_mesh := SphereMesh.new()
        eye_mesh.radius = 0.075
        eye_mesh.height = 0.15
        eye.mesh = eye_mesh
        eye.material_override = eye_mat
        eye.position = Vector3(side * 0.13, 2.14, -0.29)
        ghost_visual.add_child(eye)

    # Hanging arms.
    var arm_mat := ghost_mat

    for side in [-1.0, 1.0]:
        var arm := MeshInstance3D.new()
        var arm_mesh := CapsuleMesh.new()
        arm_mesh.radius = 0.12
        arm_mesh.height = 0.95
        arm.mesh = arm_mesh
        arm.material_override = arm_mat
        arm.position = Vector3(side * 0.48, 1.12, 0)
        arm.rotation_degrees.z = side * -18.0
        ghost_visual.add_child(arm)

        var hand := MeshInstance3D.new()
        var hand_mesh := SphereMesh.new()
        hand_mesh.radius = 0.13
        hand_mesh.height = 0.26
        hand.mesh = hand_mesh
        hand.material_override = ghost_mat
        hand.position = Vector3(side * 0.63, 0.65, 0)
        ghost_visual.add_child(hand)

    # Cold supernatural glow.
    var glow := OmniLight3D.new()
    glow.name = "SpiritGlow"
    glow.position.y = 1.25
    glow.light_color = Color(0.48, 0.58, 1.0)
    glow.light_energy = 1.0
    glow.omni_range = 4.5
    ghost_visual.add_child(glow)

    # Small red light around the eyes.
    var eye_glow := OmniLight3D.new()
    eye_glow.position = Vector3(0, 2.1, -0.35)
    eye_glow.light_color = Color(1.0, 0.015, 0.025)
    eye_glow.light_energy = 0.35
    eye_glow.omni_range = 2.0
    ghost_visual.add_child(eye_glow)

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
    objective_label.text = "FIND THE EXIT  |  " + ("KEY FOUND — REACH THE EXIT" if key_collected else "FIND THE MANSION KEY")
    status_label.text = "Key: " + ("Collected" if key_collected else "Missing")

func show_status(message: String):
    if status_label:
        status_label.text = message

func interact_with(target: Object):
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
    ghost_active = false
    show_end_screen("YOU ESCAPED", "You found the key and escaped the mansion.")

func lose_game():
    if game_finished:
        return
    game_finished = true
    show_end_screen("CAUGHT", "The spirit caught you. Try again.")

func show_end_screen(heading: String, message: String):
    var panel := ColorRect.new()
    panel.color = Color(0.0, 0.0, 0.0, 0.88)
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    hud.add_child(panel)

    var title := Label.new()
    title.text = heading + "\n\n" + message + "\n\nRestart the game to try again."
    title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    title.position = Vector2(-230, -90)
    title.size = Vector2(460, 180)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 26)
    panel.add_child(title)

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
