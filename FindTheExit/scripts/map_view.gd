extends Control
# Small map top left; tap for the full map. Pinch or mouse wheel zooms, drag moves.

const House = preload("res://scripts/house.gd")
const MINI := Rect2(12, 12, 210, 170)
const LOCKS := {"": Color(0.85, 0.65, 0.35), "RED": Color.RED, "BLUE": Color(0.2, 0.5, 1), "GREEN": Color.GREEN}

var main: Node
var open := false
var zoom := 1.0
var pan := Vector2.ZERO
var floor_shown := 0
var fingers := {}

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func toggle():
	open = not open
	mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE
	zoom = 1.0
	pan = Vector2.ZERO
	floor_shown = main.player_floor()
	fingers.clear()
	main.player.mobile_controls.set_enabled(not open)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open or OS.has_feature("mobile") else Input.MOUSE_MODE_CAPTURED

func button_rect(i: int) -> Rect2:
	return Rect2(20 + i * 92, size.y - 70, 84, 54) if i < 4 else Rect2(size.x - 130, 16, 114, 54)

func zoom_at(point: Vector2, factor: float):
	var old := zoom
	zoom = clampf(zoom * factor, 0.8, 5.0)
	var from_mid := point - size / 2.0
	pan = from_mid - (from_mid - pan) * (zoom / old)

func _input(event):
	if main.game_finished:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		toggle()
	var touch := DisplayServer.is_touchscreen_available()
	if not open:
		var tap: bool = (event is InputEventScreenTouch and event.pressed) or (not touch and event is InputEventMouseButton and event.pressed)
		if tap and MINI.has_point(event.position):
			toggle()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			for i in 5:
				if button_rect(i).has_point(event.position):
					press(i)
					return
			fingers[event.index] = event.position
		else:
			fingers.erase(event.index)
	elif event is InputEventScreenDrag and fingers.has(event.index):
		if fingers.size() == 1:
			pan += event.relative
		elif fingers.size() == 2:
			var other: Vector2
			for k in fingers:
				if k != event.index:
					other = fingers[k]
			var before: float = fingers[event.index].distance_to(other)
			if before > 1.0:
				zoom_at((event.position + other) / 2.0, event.position.distance_to(other) / before)
			pan += event.relative / 2.0
		fingers[event.index] = event.position
	elif not touch and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_at(event.position, 1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_at(event.position, 1.0 / 1.15)
		else:
			for i in 5:
				if button_rect(i).has_point(event.position):
					press(i)
	elif not touch and event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pan += event.relative
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()

func press(i: int):
	if i < 4:
		floor_shown = i
	else:
		toggle()

func _process(_delta):
	visible = not main.game_finished
	open = open and visible
	queue_redraw()

func _draw():
	var font := ThemeDB.fallback_font
	var area := MINI
	var f: int = main.player_floor()
	if open:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.025, 0.02, 0.97))
		area = Rect2(Vector2.ZERO, size)
		f = floor_shown
	else:
		draw_rect(MINI, Color(0, 0, 0, 0.6))
	var s := minf(area.size.x / 31.0, area.size.y / 25.0) * (zoom * 0.85 if open else 1.0)
	var origin := area.get_center() + (pan if open else Vector2.ZERO) - Vector2(0, -9.0) * s
	var at := func(p: Vector3) -> Vector2: return origin + Vector2(p.x, p.z) * s
	var house = main.house
	var player_cell: Vector3i = house.cell_of(Vector3(main.player.position.x, f * House.FH, main.player.position.z))
	var current_room: String = str(house.rooms.get(player_cell, "Corridor"))
	var floor_room_count := 0
	var total_room_count := 0
	for cell in house.rooms:
		if house.rooms[cell] != "Stairs":
			total_room_count += 1
			if cell.z == f:
				floor_room_count += 1
	for c in house.rooms:
		if c.z != f:
			continue
		var mid: Vector3 = house.center(c)
		var rect := Rect2(at.call(mid + Vector3(-3, 0, -3)), Vector2(6, 6) * s)
		draw_rect(rect, Color(0.25, 0.2, 0.12, 0.7) if house.rooms[c] == "Stairs" else Color(0.16, 0.15, 0.14, 0.7))
		if f == main.player_floor() and c == player_cell:
			draw_rect(rect, Color(0.2, 0.75, 0.35, 0.22))
			draw_rect(rect, Color(0.3, 1.0, 0.5), false, 3.0)
		for d in House.DIRS:
			var m: Vector3 = mid + Vector3(d.x, 0, -d.y) * 3.0
			var along := Vector3(0, 0, 3) if d.x != 0 else Vector3(3, 0, 0)
			var wall := Color(0.85, 0.82, 0.72)
			if not house.links.has([c, c + d]):
				draw_line(at.call(m - along), at.call(m + along), wall, 2.0)
				continue
			var id: int = house.links[[c, c + d]]
			if id < 0:
				continue
			draw_line(at.call(m - along), at.call(m - along * 0.3), wall, 2.0)
			draw_line(at.call(m + along * 0.3), at.call(m + along), wall, 2.0)
			draw_line(at.call(m - along * 0.3), at.call(m + along * 0.3), LOCKS[house.doors[id].lock], 3.0)
		if house.rooms[c] == "Stairs":
			for i in 7:
				var z := -2.4 + i * 0.8
				draw_line(at.call(mid + Vector3(-2.5, 0, z)), at.call(mid + Vector3(-0.8, 0, z)), Color(0.8, 0.7, 0.4), 1.0)
		if open and zoom * s > 6.0:
			var label: String = house.rooms[c]
			draw_string(font, rect.position + Vector2(0, rect.size.y * 0.55), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, int(clampf(s * 0.75, 10, 30)))
	if f == 0:
		var e: Vector2 = at.call(house.center(House.EXIT) + Vector3(0, 0, -3))
		draw_circle(e, 5.0, Color.GREEN)
		draw_string(font, e + Vector2(8, 14), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.GREEN)
	if f == main.player_floor():
		var p: Vector2 = at.call(main.player.position)
		var a: float = -main.player.rotation.y
		var r := 8.0 if not open else 12.0
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r).rotated(a), p + Vector2(r * 0.6, r * 0.7).rotated(a), p + Vector2(-r * 0.6, r * 0.7).rotated(a)]), Color(1, 0.2, 0.15))
	if open:
		for i in 5:
			var b := button_rect(i)
			draw_rect(b, Color(0.5, 0.35, 0.15) if i == floor_shown else Color(0.22, 0.2, 0.18))
			var text := "%dF" % (i + 1) if i < 4 else "CLOSE"
			draw_string(font, b.position + Vector2(0, 35), text, HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 20)
		draw_string(font, Vector2(24, 44), "HAUNTED HOUSE - FLOOR %d" % (f + 1) + ("   ROOM " + main.room_code if main.room_code else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
		var expanded_room_info := "YOU ARE IN: " + current_room if f == main.player_floor() else "PLAYER ON FLOOR %d" % (main.player_floor() + 1)
		draw_string(font, Vector2(24, 70), expanded_room_info + "   ROOMS: %d / %d" % [floor_room_count, total_room_count], HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
	else:
		draw_rect(MINI, Color(0.85, 0.65, 0.38), false, 2.0)
		draw_string(font, MINI.position + Vector2(6, 16), "%dF" % (f + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		var info := Rect2(MINI.position + Vector2(0, MINI.size.y - 37), Vector2(MINI.size.x, 37))
		draw_rect(info, Color(0, 0, 0, 0.88))
		var mini_room_info := current_room if f == main.player_floor() else "OTHER FLOOR"
		draw_string(font, info.position + Vector2(6, 15), mini_room_info, HORIZONTAL_ALIGNMENT_LEFT, 198, 13)
		draw_string(font, info.position + Vector2(6, 31), "ROOMS: %d / %d" % [floor_room_count, total_room_count], HORIZONTAL_ALIGNMENT_LEFT, 198, 12)
