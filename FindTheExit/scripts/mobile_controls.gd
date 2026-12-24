extends Control

signal action_pressed(action: String)

var joystick_vector := Vector2.ZERO
var joystick_radius := 78.0
var joystick_touch_id := -1
var look_touch_id := -1
var joystick_center := Vector2.ZERO
var run_pressed := false

func _ready():
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    if not OS.has_feature("mobile"): return
    var interact_button := make_button("USE", "interact", Vector2(-205, -180))
    var light_button := make_button("LIGHT", "flashlight", Vector2(-105, -180))
    var crouch_button := make_button("CROUCH", "crouch", Vector2(-205, -95))
    var run_button := make_button("RUN", "run", Vector2(-105, -95))
    for b in [interact_button, light_button, crouch_button, run_button]:
        add_child(b)

func make_button(caption: String, action: String, offset: Vector2) -> Button:
    var b := Button.new()
    b.text = caption
    b.custom_minimum_size = Vector2(88, 64)
    b.anchor_left = 1.0
    b.anchor_right = 1.0
    b.anchor_top = 1.0
    b.anchor_bottom = 1.0
    b.offset_left = offset.x
    b.offset_right = offset.x + 88
    b.offset_top = offset.y
    b.offset_bottom = offset.y + 64
    b.modulate = Color(1, 1, 1, 0.78)
    b.pressed.connect(func(): action_pressed.emit(action))
    return b

func _process(_delta):
    joystick_center = Vector2(125, size.y - 130)
    queue_redraw()

func _input(event):
    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x < size.x * 0.42 and event.position.y > size.y * 0.55:
                joystick_touch_id = event.index
                update_joystick(event.position)
            elif event.position.x >= size.x * 0.42:
                look_touch_id = event.index
        else:
            if event.index == joystick_touch_id:
                joystick_touch_id = -1
                joystick_vector = Vector2.ZERO
            if event.index == look_touch_id:
                look_touch_id = -1

    elif event is InputEventScreenDrag:
        if event.index == joystick_touch_id:
            update_joystick(event.position)
        elif event.index == look_touch_id:
            get_parent().get_parent().look_around(event.relative)

func update_joystick(position: Vector2):
    joystick_vector = ((position - joystick_center) / joystick_radius).limit_length(1.0)

func _draw():
    if not OS.has_feature("mobile"):
        return
    draw_circle(joystick_center, joystick_radius, Color(0.08, 0.08, 0.10, 0.42))
    draw_arc(joystick_center, joystick_radius, 0, TAU, 64, Color(1, 1, 1, 0.7), 3.0)
    draw_circle(joystick_center + joystick_vector * joystick_radius, 30, Color(0.85, 0.85, 0.85, 0.8))
