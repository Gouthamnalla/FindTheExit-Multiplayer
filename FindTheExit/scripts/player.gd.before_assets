extends CharacterBody3D

@export var walk_speed := 3.8
@export var run_speed := 6.2
@export var crouch_speed := 2.0
@export var look_sensitivity := 0.003

var gravity := 9.8
var pitch := 0.0
var camera: Camera3D
var flashlight: SpotLight3D
var mobile_controls: Control
var footstep_timer := 0.0
var is_crouching := false
var flashlight_on := true
var battery := 100.0
var rng := RandomNumberGenerator.new()

func _ready():
    rng.randomize()

    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.35
    capsule.height = 1.8
    collision.shape = capsule
    add_child(collision)

    camera = Camera3D.new()
    camera.position = Vector3(0, 0.62, 0)
    camera.current = true
    camera.fov = 82.0
    add_child(camera)

    flashlight = SpotLight3D.new()
    flashlight.position = Vector3(0, 0, -0.15)
    flashlight.rotation.x = deg_to_rad(-5)
    flashlight.light_energy = 3.0
    flashlight.spot_range = 22.0
    flashlight.spot_angle = 34.0
    flashlight.shadow_enabled = true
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

func _on_mobile_action(action: String):
    if action == "interact":
        try_interact()
    elif action == "flashlight":
        toggle_flashlight()
    elif action == "crouch":
        toggle_crouch()
    elif action == "run":
        mobile_controls.run_pressed = not mobile_controls.run_pressed

func look_around(relative: Vector2):
    rotate_y(-relative.x * look_sensitivity)
    pitch = clamp(pitch - relative.y * look_sensitivity, -1.25, 1.25)
    camera.rotation.x = pitch

func try_interact():
    var from := camera.global_position
    var to := from + (-camera.global_transform.basis.z * 3.2)
    var query := PhysicsRayQueryParameters3D.create(from, to)
    query.collide_with_areas = true
    query.collide_with_bodies = true
    var result := get_world_3d().direct_space_state.intersect_ray(query)
    if result:
        get_parent().interact_with(result.collider)

func toggle_flashlight():
    if battery > 0.0:
        flashlight_on = not flashlight_on
        flashlight.visible = flashlight_on

func toggle_crouch():
    is_crouching = not is_crouching
    camera.position.y = 0.35 if is_crouching else 0.62

func _physics_process(delta):
    var input_vector := Vector2.ZERO
    input_vector.x = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
    input_vector.y = float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
    input_vector = input_vector.normalized()

    if OS.has_feature("mobile") and mobile_controls:
        input_vector = mobile_controls.joystick_vector

    var running := Input.is_key_pressed(KEY_SHIFT)
    if mobile_controls and mobile_controls.run_pressed:
        running = true

    var speed := crouch_speed if is_crouching else (run_speed if running else walk_speed)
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
        if battery <= 0.0:
            flashlight_on = false
            flashlight.visible = false

func update_footsteps(delta: float, moving: bool, running: bool):
    if not moving or not is_on_floor():
        footstep_timer = 0.0
        return

    footstep_timer -= delta
    if footstep_timer <= 0.0:
        var path := "res://audio/run_footstep.wav" if running else "res://audio/footstep.wav"
        var sound := load(path) as AudioStream
        if sound:
            var audio := AudioStreamPlayer3D.new()
            audio.stream = sound
            audio.pitch_scale = rng.randf_range(0.94, 1.06)
            audio.volume_db = rng.randf_range(-7.0, -4.0)
            audio.max_distance = 16.0
            add_child(audio)
            audio.finished.connect(audio.queue_free)
            audio.play()
        footstep_timer = 0.34 if running else 0.52
