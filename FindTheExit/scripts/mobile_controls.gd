extends Control

signal action_pressed(action: String)

# action, centre measured from the bottom right corner, diameter
const BUTTONS := [["interact", Vector2(-95, -240), 132.0], ["run", Vector2(-95, -95), 122.0],
		["flashlight", Vector2(-232, -228), 108.0]]
const ICONS := {"interact": preload("res://ui/btn_use.png"), "run": preload("res://ui/btn_run.png"),
		"flashlight": preload("res://ui/btn_light.png")}

var joystick_vector := Vector2.ZERO
var joystick_radius := 78.0
var joystick_touch_id := -1
var look_touch_id := -1
var joystick_center := Vector2.ZERO
var run_pressed := false
var enabled := true
var touch := false
var use_caption := "USE"

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()

func set_enabled(on: bool):
	enabled = on
	visible = on
	joystick_touch_id = -1
	look_touch_id = -1
	joystick_vector = Vector2.ZERO

func set_interact_caption(hidden: bool):
	use_caption = "EXIT" if hidden else "USE"

func _process(_delta):
	joystick_center = Vector2(125, size.y - 130)
	queue_redraw()

func _input(event):
	if not enabled or not touch:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			# Buttons are read here so they work while the other thumb moves.
			for b in BUTTONS:
				if event.position.distance_to(size + b[1]) <= b[2] / 2.0:
					action_pressed.emit(b[0])
					return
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
	if not touch:
		return
	draw_circle(joystick_center, joystick_radius, Color(0.08, 0.08, 0.10, 0.42))
	draw_arc(joystick_center, joystick_radius, 0, TAU, 64, Color(1, 1, 1, 0.7), 3.0)
	draw_circle(joystick_center + joystick_vector * joystick_radius, 30, Color(0.85, 0.85, 0.85, 0.8))
	var player := get_parent().get_parent()
	var active := {"run": run_pressed, "flashlight": player.flashlight_on}
	for b in BUTTONS:
		var centre: Vector2 = size + b[1]
		var d: float = b[2]
		var on: bool = active.get(b[0], false)
		draw_texture_rect(ICONS[b[0]], Rect2(centre - Vector2(d, d) / 2.0, Vector2(d, d)), false, Color(1, 1, 1, 0.95 if on else 0.75))
		if on:
			draw_arc(centre, d / 2.0 + 3.0, 0, TAU, 64, Color(0.3, 1.0, 0.45), 4.0)
		if b[0] == "interact" and use_caption == "EXIT":
			draw_string(ThemeDB.fallback_font, centre + Vector2(-d / 2.0, -d / 2.0 - 8.0), "EXIT", HORIZONTAL_ALIGNMENT_CENTER, d, 20)
