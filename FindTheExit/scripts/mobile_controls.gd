extends Control

signal action_pressed(action: String)

var joystick_vector := Vector2.ZERO
var joystick_radius := 65.0
var joystick_touch_id := -1
var look_touch_id := -1
var joystick_center := Vector2.ZERO
var run_pressed := false
var interact_button: Button

var action_buttons: Array[Button] = []
var last_size := Vector2.ZERO
var button_width := 78.0
var button_height := 54.0
var button_gap := 8.0
var screen_margin := 18.0
var touch_dead_zone := 0.42

func _ready():
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

    if not OS.has_feature("mobile"):
        return

    interact_button = make_button("USE", "interact")
    make_button("LIGHT", "flashlight")
    make_button("CROUCH", "crouch")
    make_button("RUN", "run")
    make_button("PRONE", "prone")

    update_responsive_layout()

func make_button(caption: String, action: String) -> Button:
    var b := Button.new()
    b.text = caption
    b.custom_minimum_size = Vector2(1, 1)
    b.modulate = Color(1, 1, 1, 0.78)
    b.add_theme_font_size_override("font_size", 14)
    b.pressed.connect(func(): action_pressed.emit(action))
    add_child(b)
    action_buttons.append(b)
    return b

func set_interact_caption(hidden: bool):
    if interact_button:
        interact_button.text = "EXIT" if hidden else "USE"

func _process(_delta):
    if not OS.has_feature("mobile"):
        return

    if size != last_size:
        update_responsive_layout()

    queue_redraw()

func update_responsive_layout():
    last_size = size

    var short_side := minf(size.x, size.y)
    joystick_radius = clampf(short_side * 0.105, 48.0, 78.0)

    screen_margin = clampf(short_side * 0.035, 12.0, 24.0)
    button_width = clampf(size.x * 0.078, 76.0, 104.0)
    button_height = clampf(size.y * 0.092, 54.0, 68.0)
    button_gap = clampf(short_side * 0.018, 7.0, 13.0)

    joystick_center = Vector2(
        maxf(joystick_radius + screen_margin, size.x * 0.14),
        size.y - maxf(joystick_radius + screen_margin, size.y * 0.18)
    )

    for i in range(action_buttons.size()):
        var column := i % 2
        var row := int(i / 2)

        var left := -screen_margin - (column + 1) * button_width - column * button_gap
        var top := -screen_margin - (3 - row) * button_height - (2 - row) * button_gap

        var b := action_buttons[i]
        b.anchor_left = 1.0
        b.anchor_right = 1.0
        b.anchor_top = 1.0
        b.anchor_bottom = 1.0

        b.offset_left = left
        b.offset_right = left + button_width
        b.offset_top = top
        b.offset_bottom = top + button_height

func _input(event):
    if not OS.has_feature("mobile"):
        return

    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x < size.x * touch_dead_zone and event.position.y > size.y * 0.48:
                joystick_touch_id = event.index
                update_joystick(event.position)
            elif event.position.x >= size.x * touch_dead_zone and not is_action_button_area(event.position):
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
            var player := get_parent().get_parent()
            if player and player.has_method("look_around"):
                player.look_around(event.relative)

func is_action_button_area(position: Vector2) -> bool:
    var button_area_width := button_width * 2.0 + button_gap + screen_margin * 2.0
    var button_area_height := button_height * 3.0 + button_gap * 2.0 + screen_margin * 2.0

    return (
        position.x >= size.x - button_area_width
        and position.y >= size.y - button_area_height
    )

func update_joystick(position: Vector2):
    joystick_vector = ((position - joystick_center) / joystick_radius).limit_length(1.0)

func _draw():
    if not OS.has_feature("mobile"):
        return

    draw_circle(joystick_center, joystick_radius, Color(0.04, 0.06, 0.08, 0.62))
    draw_arc(joystick_center, joystick_radius, 0, TAU, 64, Color(0.55, 0.9, 1.0, 0.85), 3.5)
    draw_circle(
        joystick_center + joystick_vector * joystick_radius,
        joystick_radius * 0.38,
        Color(0.8, 0.92, 1.0, 0.9)
    )
