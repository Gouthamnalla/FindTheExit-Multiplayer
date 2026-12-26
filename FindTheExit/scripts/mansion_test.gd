extends Node3D

var status_label: Label
var flicker_timer := 0.0
var flicker_duration := 0.0
var flicker_light: OmniLight3D
var flicker_base_energy := 0.0
var wind_player: AudioStreamPlayer
var drone_player: AudioStreamPlayer
var whisper_player: AudioStreamPlayer
var whisper_timer := 12.0

func _ready():
    create_environment()
    create_mansion()
    create_player()
    create_hud()
    setup_mansion_audio()

func _process(delta: float):
    whisper_timer -= delta
    if whisper_timer <= 0.0:
        play_random_whisper()
        whisper_timer = randf_range(18.0, 38.0)

    flicker_timer -= delta
    if is_instance_valid(flicker_light) and flicker_duration > 0.0:
        flicker_duration -= delta
        flicker_light.light_energy = flicker_base_energy * randf_range(0.18, 0.95)
        if flicker_duration <= 0.0:
            flicker_light.light_energy = flicker_base_energy
            flicker_light = null
    elif flicker_timer <= 0.0:
        var lights := get_tree().get_nodes_in_group("mansion_flicker_lights")
        if not lights.is_empty():
            flicker_light = lights.pick_random() as OmniLight3D
            if is_instance_valid(flicker_light):
                flicker_base_energy = float(flicker_light.get_meta("base_energy", flicker_light.light_energy))
                flicker_duration = randf_range(0.12, 0.38)
        flicker_timer = randf_range(3.0, 8.0)


func setup_mansion_audio():
    wind_player = AudioStreamPlayer.new()
    wind_player.name = "MansionWind"
    wind_player.stream = load("res://audio/ambience/loops/amb_wind_night_loop.wav")
    wind_player.volume_db = -19.0
    add_child(wind_player)
    configure_audio_loop(wind_player.stream)
    wind_player.play()

    drone_player = AudioStreamPlayer.new()
    drone_player.name = "MansionLowDrone"
    drone_player.stream = load("res://audio/ambience/loops/amb_low_drone_loop.wav")
    drone_player.volume_db = -25.0
    add_child(drone_player)
    configure_audio_loop(drone_player.stream)
    drone_player.play()

    whisper_player = AudioStreamPlayer.new()
    whisper_player.name = "RandomGhostWhispers"
    add_child(whisper_player)

func configure_audio_loop(stream: AudioStream):
    if stream is AudioStreamWAV:
        stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
    elif stream is AudioStreamMP3:
        stream.loop = true

func play_random_whisper():
    if not is_instance_valid(whisper_player):
        return

    var sounds = [
        "res://audio/ghost/whisper.mp3",
        "res://audio/ghost/fadingembersaudio-creepy-female-ghost-whispers-430175.mp3"
    ]

    var sound = load(sounds.pick_random()) as AudioStream
    if sound:
        whisper_player.stream = sound
        whisper_player.volume_db = -12.0
        whisper_player.pitch_scale = randf_range(0.85, 1.08)
        whisper_player.play()

func create_environment():
    var world := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    environment.sky = Sky.new()

    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.008, 0.012, 0.035)
    sky_material.sky_horizon_color = Color(0.025, 0.035, 0.06)
    sky_material.ground_bottom_color = Color(0.008, 0.008, 0.015)
    sky_material.ground_horizon_color = Color(0.025, 0.025, 0.035)

    environment.sky.sky_material = sky_material
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.20, 0.22, 0.30)
    environment.ambient_light_energy = 0.35

    # Dark cinematic horror atmosphere.
    environment.fog_enabled = true
    environment.fog_light_color = Color(0.075, 0.09, 0.15)
    environment.fog_density = 0.012
    environment.fog_sky_affect = 0.35

    # Subtle glow around lamps and bright objects.
    environment.glow_enabled = true
    environment.glow_intensity = 0.35
    environment.glow_strength = 0.8

    # Cinematic contrast and muted colours.
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.adjustment_enabled = true
    environment.adjustment_contrast = 1.12
    environment.adjustment_saturation = 0.82

    world.environment = environment
    add_child(world)

    var moon := DirectionalLight3D.new()
    moon.name = "MoonLight"
    moon.rotation_degrees = Vector3(-35, -25, 0)
    moon.light_color = Color(0.55, 0.62, 0.85)
    moon.light_energy = 0.55
    moon.shadow_enabled = true
    add_child(moon)

func create_mansion():
    var mansion_script = load("res://scripts/mansion_generator.gd")
    var mansion = Node3D.new()
    mansion.set_script(mansion_script)
    mansion.name = "Mansion"

    mansion.generate_floor_count = 4
    mansion.generate_roof = true

    add_child(mansion)

    # Register chandelier lights for occasional horror flickers.
    for light in mansion.find_children("*", "OmniLight3D", true, false):
        if light is OmniLight3D:
            light.add_to_group("mansion_flicker_lights")
            light.set_meta("base_energy", light.light_energy)

func create_player():
    var player := CharacterBody3D.new()
    player.name = "Player"
    player.set_script(load("res://scripts/player.gd"))
    player.position = Vector3(0, 1.0, 11.0)
    player.rotation.y = 0.0
    add_child(player)

func create_hud():
    var hud := CanvasLayer.new()
    hud.name = "MansionTestHUD"
    add_child(hud)

    var title := Label.new()
    title.text = "THE OLD MANSION  |  GROUND FLOOR"
    title.position = Vector2(24, 18)
    title.add_theme_font_size_override("font_size", 21)
    title.add_theme_color_override("font_color", Color(0.95, 0.82, 0.62))
    hud.add_child(title)

    status_label = Label.new()
    status_label.text = "Explore the mansion."
    status_label.position = Vector2(24, 52)
    status_label.add_theme_font_size_override("font_size", 17)
    status_label.add_theme_color_override("font_color", Color.WHITE)
    hud.add_child(status_label)

    var controls := Label.new()
    if OS.has_feature("mobile"):
        controls.text = "LEFT JOYSTICK: MOVE  |  DRAG RIGHT: LOOK  |  USE: INTERACT"
    else:
        controls.text = "WASD Move  |  Mouse Look  |  F Flashlight  |  SHIFT Run  |  C Crouch  |  X Prone  |  E Interact"
    controls.position = Vector2(24, 86)
    controls.add_theme_font_size_override("font_size", 14)
    controls.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
    hud.add_child(controls)

func show_status(message: String):
    if status_label:
        status_label.text = message

func interact_with(target: Object):
    if target == null:
        show_status("Nothing to interact with.")
        return

    if target is Node:
        var is_balcony: bool = target.is_in_group("mansion_balcony_door")
        var is_interior: bool = target.is_in_group("mansion_interior_door")

        if is_balcony or is_interior:
            if not target.has_meta("door_root"):
                return

            var hinge: Node3D = target.get_meta("door_root")
            if not is_instance_valid(hinge):
                return

            var opening: bool = not hinge.get_meta("is_open", false)
            hinge.set_meta("is_open", opening)

            var angle: float
            if hinge.has_meta("open_angle"):
                angle = hinge.get_meta("open_angle") if opening else 0.0
            else:
                var side := signf(hinge.position.x)
                angle = -side * PI / 2.0 if opening else 0.0

            var tween := create_tween()
            tween.set_trans(Tween.TRANS_SINE)
            tween.set_ease(Tween.EASE_OUT)
            tween.tween_property(hinge, "rotation",
                Vector3(0, angle, 0), 0.4)

            var door_name := "Interior door" if is_interior else "Balcony door"
            play_mansion_door_sound(target.global_position, opening)
            show_status(door_name + (" opened." if opening else " closed."))
            return

    show_status("Nothing to interact with.")


func play_mansion_door_sound(world_position: Vector3, opening: bool):
    var sound_path = "res://audio/doors/creak.mp3" if opening else "res://audio/doors/close.wav"
    var sound := load(sound_path) as AudioStream
    if sound == null:
        return

    var player := AudioStreamPlayer3D.new()
    player.stream = sound
    player.volume_db = -5.0
    player.max_distance = 22.0
    player.unit_size = 5.0
    add_child(player)
    player.global_position = world_position
    player.finished.connect(player.queue_free)
    player.play()
