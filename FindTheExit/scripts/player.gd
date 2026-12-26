extends CharacterBody3D

@export var walk_speed := 3.8
@export var run_speed := 6.2
@export var crouch_speed := 2.0
@export var look_sensitivity := 0.003

var steps: AudioStreamPlayer
var gravity := 9.8
var pitch := 0.0
var camera: Camera3D
var player_collision: CollisionShape3D
var is_hidden := false
var hidden_exit_position := Vector3.ZERO
var flashlight: SpotLight3D
var mobile_controls: Control
var footstep_timer := 0.0
var is_crouching := false
var is_prone := false
var noise_radius := 0.0
var flashlight_on := true
var battery := 100.0

@export var max_stamina := 100.0
@export var stamina_drain_rate := 22.0
@export var stamina_regen_rate := 16.0
@export var stamina_recovery_delay := 1.5
var stamina_recovery_timer := 0.0
var stamina := 100.0
var rng := RandomNumberGenerator.new()

func _ready():
    rng.randomize()

    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.35
    capsule.height = 1.8
    collision.shape = capsule
    add_child(collision)
    player_collision = collision

    camera = Camera3D.new()
    camera.position = Vector3(0, 0.62, 0)
    camera.current = true
    camera.fov = 82.0
    add_child(camera)

    flashlight = SpotLight3D.new()
    flashlight.position = Vector3(0, 0, -0.15)
    flashlight.rotation.x = deg_to_rad(-5)
    flashlight.light_energy = 3.4
    flashlight.spot_range = 26.0
    flashlight.spot_angle = 42.0
    flashlight.shadow_enabled = true
    flashlight.light_specular = 0.35
    camera.add_child(flashlight)

    var canvas := CanvasLayer.new()
    add_child(canvas)
    mobile_controls = Control.new()
    mobile_controls.set_script(load("res://scripts/mobile_controls.gd"))
    canvas.add_child(mobile_controls)
    mobile_controls.action_pressed.connect(_on_mobile_action)

    if not OS.has_feature("mobile"):
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event):
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        look_around(event.relative)
    elif event is InputEventMouseButton and event.pressed:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    elif event is InputEventKey and event.pressed:
        if event.keycode == KEY_ESCAPE:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        elif event.keycode == KEY_F:
            toggle_flashlight()
        elif event.keycode == KEY_E:
            try_interact()
        elif event.keycode == KEY_C:
            toggle_crouch()
        elif event.keycode == KEY_X:
            toggle_prone()

func _on_mobile_action(action: String):
    if action == "interact":
        try_interact()
    elif action == "flashlight":
        toggle_flashlight()
    elif action == "crouch":
        toggle_crouch()
    elif action == "prone":
        toggle_prone()
    elif action == "run":
        mobile_controls.run_pressed = not mobile_controls.run_pressed

func look_around(relative: Vector2):
    rotate_y(-relative.x * look_sensitivity)
    pitch = clamp(pitch - relative.y * look_sensitivity, -1.25, 1.25)
    camera.rotation.x = pitch

func try_interact():
    if is_hidden:
        exit_hide()
        return

    var from := camera.global_position
    var to := from + (-camera.global_transform.basis.z * 3.2)
    var query := PhysicsRayQueryParameters3D.create(from, to)
    query.collide_with_areas = true
    query.collide_with_bodies = true
    var result := get_world_3d().direct_space_state.intersect_ray(query)
    if result:
        get_parent().interact_with(result.collider)

func enter_hide(hide_area: Area3D):
    if is_hidden or not is_instance_valid(hide_area):
        return

    hidden_exit_position = hide_area.get_meta("exit_position", global_position)
    var hide_position: Vector3 = hide_area.get_meta("hide_position", global_position)

    is_hidden = true
    velocity = Vector3.ZERO
    noise_radius = 0.0
    global_position = hide_position
    player_collision.set_deferred("disabled", true)

    if steps:
        steps.stream_paused = true

    flashlight.visible = false
    camera.position = Vector3(0, 0.45, 0)

    if mobile_controls:
        mobile_controls.set_interact_caption(true)

    get_parent().show_status("Hidden in wardrobe. Press E / USE to exit.")


func exit_hide():
    if not is_hidden:
        return

    is_hidden = false
    global_position = hidden_exit_position
    velocity = Vector3.ZERO
    player_collision.set_deferred("disabled", false)
    camera.position = Vector3(0, 0.35 if is_crouching else 0.62, 0)
    flashlight.visible = flashlight_on and battery > 0.0

    if mobile_controls:
        mobile_controls.set_interact_caption(false)

    get_parent().show_status("You left the hiding place.")


func toggle_flashlight():
    if battery > 0.0:
        flashlight_on = not flashlight_on
        flashlight.visible = flashlight_on
        if flashlight_on:
            flashlight.light_energy = lerpf(0.8, 3.4, battery / 100.0)

func toggle_crouch():
    if is_hidden:
        return
    if is_prone:
        toggle_prone()
    is_crouching = not is_crouching
    camera.position.y = 0.35 if is_crouching else 0.62


func toggle_prone():
    if is_hidden:
        return

    is_prone = not is_prone
    var capsule := player_collision.shape as CapsuleShape3D

    if is_prone:
        is_crouching = false
        capsule.height = 0.8
        player_collision.position.y = -0.5
        camera.position.y = 0.18
    else:
        capsule.height = 1.8
        player_collision.position.y = 0.0
        camera.position.y = 0.62

func _physics_process(delta):
    if is_hidden:
        velocity = Vector3.ZERO
        return

    var input_vector := Vector2.ZERO
    input_vector.x = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
    input_vector.y = float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
    input_vector = input_vector.normalized()

    if OS.has_feature("mobile") and mobile_controls:
        input_vector = mobile_controls.joystick_vector

    var wants_to_run := Input.is_key_pressed(KEY_SHIFT)
    if mobile_controls and mobile_controls.run_pressed:
        wants_to_run = true

    var moving := input_vector.length() > 0.1
    var can_sprint := not is_crouching and not is_prone

    var running := wants_to_run and moving and can_sprint and stamina > 0.0

    if running:
        stamina = maxf(0.0, stamina - stamina_drain_rate * delta)
        stamina_recovery_timer = stamina_recovery_delay
    elif stamina_recovery_timer > 0.0:
        stamina_recovery_timer = maxf(0.0, stamina_recovery_timer - delta)
    else:
        stamina = minf(max_stamina, stamina + stamina_regen_rate * delta)

    if stamina <= 0.0:
        running = false

    var speed := 1.2 if is_prone else (crouch_speed if is_crouching else (run_speed if running else walk_speed))

    # Noise radius used by the ghost hearing system.
    if input_vector.length() <= 0.1:
        noise_radius = 0.0
    elif is_prone:
        noise_radius = 2.0
    elif is_crouching:
        noise_radius = 4.0
    elif running:
        noise_radius = 18.0
    else:
        noise_radius = 10.0

    var direction := (transform.basis * Vector3(input_vector.x, 0, input_vector.y)).normalized()

    velocity.x = direction.x * speed
    velocity.z = direction.z * speed

    if not is_on_floor():
        velocity.y -= gravity * delta
    else:
        velocity.y = 0.0

    move_and_slide()
    update_footsteps(delta, input_vector.length() > 0.1, running)

    if flashlight_on and battery > 0.0:
        battery = maxf(0.0, battery - delta * 0.10)

        var battery_factor := clampf(battery / 100.0, 0.0, 1.0)
        flashlight.light_energy = lerpf(0.8, 3.4, battery_factor)

        if battery <= 0.0:
            flashlight_on = false
            flashlight.visible = false

func update_footsteps(_delta: float, moving: bool, running: bool):
    if steps == null:
        steps = AudioStreamPlayer.new()
        steps.stream = looped("res://audio/footsteps/boots.mp3")
        steps.volume_db = -6.0
        add_child(steps)
        steps.play()
    steps.stream_paused = not (moving and is_on_floor())
    steps.pitch_scale = 0.65 if is_prone else (1.35 if running else (0.8 if is_crouching else 1.0))

func looped(path: String) -> AudioStreamMP3:
    var sound: AudioStreamMP3 = load(path)
    sound.loop = true
    return sound
