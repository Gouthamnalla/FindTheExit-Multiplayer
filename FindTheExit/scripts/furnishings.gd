extends Node
# The extra objects on every floor: tables, vases, phone, book, owl, mirrors and more.

const BOOK_TEXT := "BLOODY MARY\n\nHistory: Queen Mary I ruled England from 1553 to 1558. About 280 Protestants were burned during her reign, and later writers called her \"Bloody Mary\".\n\nLegend: people say that if you stand before a mirror in the dark and call her name three times, a pale woman appears behind you. It is folklore, but in this house, the mirrors remember..."
const CABINET_NOTE := "The last page of a diary:\n\n\"She does not walk in unless she knocks first. Do not look too long into the tall mirror. If the pottery moves, run.\""

var main: Node
var house
var vases: Array = []
var owls: Array = []
var magic: Array = []
var things: Array = []       # everything you can press USE on
var held := {}               # things that show something while you stand near
var mirror_wait := 0.0
var rng := RandomNumberGenerator.new()

func setup():
	house = main.house
	rng.seed = 777           # same layout for every player
	for f in house.FLOORS:
		furnish_floor(f)
	add_ghost_skull()

func furnish_floor(f: int):
	var floor_node: Node3D = main.floor_nodes[f]
	var rooms: Array = house.rooms.keys().filter(func(c): return c.z == f and house.rooms[c] != "Stairs")
	shuffle(rooms)
	var phone_room: Vector3i = house.key_rooms[0]
	# Rooms with a free corner get a new table.
	var table_rooms := rooms.filter(func(c): return house.rooms[c] in ["Library", "Study", "Store Room", "Dining Room", "Living Room"] and c != phone_room)
	var quiet := rooms.filter(func(c): return house.rooms[c] in ["Living Room", "Dining Room", "Study", "Store Room", "Library"])
	# One room is full of mirrors. It gets nothing else on its walls.
	var mirror_room: Vector3i = quiet.pop_back()
	var others := rooms.filter(func(c): return c != mirror_room)
	var magic_room: Vector3i = others.filter(func(c): return house.rooms[c] != "Bedroom")[0]
	var wall_rooms := others.filter(func(c): return house.rooms[c] != "Bedroom" and c != magic_room)
	var cabinet_room: Vector3i = wall_rooms.pop_back()
	var chest_room: Vector3i = wall_rooms.pop_back()

	var items := ["vase", "mobile", "book", "owl", "lamp", "tv", "vase"]
	shuffle(items)
	var tables: Array = []
	table_rooms.erase(mirror_room)
	for c in table_rooms:
		var side := 1.0 if house.rooms[c] == "Living Room" else -1.0
		var at: Vector3 = house.center(c) + Vector3(side * 2.12, 0, 2.4)
		main.parent_node = floor_node
		main.place("table", at, Vector3(0, 0.95, 0), PI / 2.0)
		main.blocker(at + Vector3(0, 0.3, 0), Vector3(1.3, 0.6, 0.8))
		tables.append(at)
	for i in items.size():
		var t: Vector3 = tables[i % tables.size()]
		var x := -0.32 if i < tables.size() else 0.32
		add_item(items[i], t + Vector3(x, 0.54, -0.18), floor_node)

	# Two glass wardrobes to hide in.
	var made := 0
	for c in others:
		if made < 2 and house.rooms[c] in ["Living Room", "Dining Room", "Study", "Store Room", "Library"] and c != cabinet_room and c != chest_room and c != magic_room:
			made += 1
			var at: Vector3 = house.center(c) + Vector3(2.48, 0, 1.4)
			main.parent_node = floor_node
			main.place("wardrobe", at, Vector3(0, 2.0, 0), -PI / 2.0)
			main.blocker(at + Vector3(0, 1.0, 0), Vector3(0.65, 2.0, 1.2))
			main.add_hide(at + Vector3(-0.15, 1.1, 0), Vector3(0.9, 2.2, 1.25), at + Vector3(0, 0.95, 0), at + Vector3(-1.2, 0.95, 0), 0.45)

	var west := Vector3(-2.55, 0, -1.45)
	add_cabinet(house.center(cabinet_room) + Vector3(-2.55, 0, -1.45), floor_node, f)
	add_chest(house.center(chest_room) + Vector3(-2.45, 0, -1.4), floor_node, f)
	add_magic_mirror(house.center(magic_room) + Vector3(-2.72, 0, -1.45), magic_room, floor_node)
	add_mirrors(house.center(mirror_room), floor_node)

	# A wall lamp in every room and a clock in a few.
	var clocks := 0
	for c in rooms:
		main.parent_node = floor_node
		var o: Vector3 = house.center(c)
		if c != mirror_room:
			var lamp: Node3D = main.place("walllight", o + Vector3(-1.3, 1.65, 2.62), Vector3(0, 0.65, 0), 0.0)
			main.tint(lamp, Color(1.0, 0.6, 0.25), 0.12)
		if clocks < 3 and c != mirror_room:
			clocks += 1
			main.place("watch", o + Vector3(-1.25, 2.3, -2.8), Vector3(0, 0.6, 0), PI / 2.0)

	# The joker mask hides in an empty drawer.
	var empty := []
	for i in main.spots.size():
		var s: Dictionary = main.spots[i]
		if s.kind == "drawer" and s.item == "" and house.cell_of(s.pos).z == f:
			empty.append(i)
	if empty:
		main.spots[empty[rng.randi() % empty.size()]].item = "mask"

func shuffle(a: Array):
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = a[i]
		a[i] = a[j]
		a[j] = t

# Something you can press USE on.
func usable(at: Vector3, size: Vector3, prompt: String, action: Callable, parent: Node3D) -> Area3D:
	var area := Area3D.new()
	area.position = at
	area.add_to_group("extra")
	area.set_meta("id", things.size())
	area.set_meta("prompt", prompt)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	parent.add_child(area)
	things.append({"area": area, "action": action})
	return area

func use_thing(area: Area3D):
	things[area.get_meta("id")].action.call()

func add_item(item: String, at: Vector3, floor_node: Node3D):
	main.parent_node = floor_node
	match item:
		"vase":
			vases.append(main.place("vase", at, Vector3(0, 0.45, 0)))
		"lamp":
			var lamp: Node3D = main.place("lamp", at, Vector3(0, 0.65, 0))
			var light := OmniLight3D.new()
			light.light_color = Color(1.0, 0.65, 0.3)
			light.omni_range = 2.5
			light.light_energy = 0.8
			light.position.y = 0.75
			light.distance_fade_enabled = true
			light.distance_fade_begin = 12.0
			lamp.add_child(light)
		"tv":
			main.place("tv", at, Vector3(0, 0.45, 0), PI / 2.0)
		"owl":
			var turn := Node3D.new()
			turn.position = at
			floor_node.add_child(turn)
			main.place("owl", Vector3.ZERO, Vector3(0, 0.5, 0), deg_to_rad(135.0), turn)
			owls.append(turn)
		"mobile":
			main.place("mobile", at, Vector3(0, 0.42, 0), PI)
			usable(at + Vector3(0, 0.25, -0.1), Vector3(0.45, 0.6, 0.5), "USE - PICK UP THE MOBILE", incoming_call.bind(at), floor_node)
		"book":
			main.place("book", at, Vector3(0.6, 0, 0), PI)
			usable(at + Vector3(0, 0.15, -0.1), Vector3(0.65, 0.5, 0.55), "USE - READ THE BOOK", read.bind(at, BOOK_TEXT), floor_node)

# ----- the book and notes -----

func read(at: Vector3, text: String):
	main.show_paper(text)
	for label in main.paper_sheet.find_children("*", "Label", true, false):
		label.add_theme_font_size_override("font_size", 19)
	held = {"at": at, "node": main.paper_sheet}

# ----- the old mobile -----

func incoming_call(at: Vector3):
	if held.has("node") and is_instance_valid(held.node):
		return
	var panel := ColorRect.new()
	panel.color = Color(0.02, 0.03, 0.02, 0.95)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -190
	panel.offset_right = 190
	panel.offset_top = -170
	panel.offset_bottom = 170
	main.hud.add_child(panel)
	var label := Label.new()
	label.text = "Incoming call...\n\nBLOODY MARY"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(0, 40)
	label.size = Vector2(380, 160)
	label.add_theme_font_size_override("font_size", 34)
	label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.15))
	panel.add_child(label)
	var ring := AudioStreamPlayer.new()
	ring.stream = main.looped("res://audio/phone/ring.mp3")
	panel.add_child(ring)
	ring.play()
	var blink := label.create_tween().set_loops()
	blink.tween_property(label, "modulate:a", 0.25, 0.4)
	blink.tween_property(label, "modulate:a", 1.0, 0.4)
	for i in 2:
		var b := Button.new()
		b.text = ["ANSWER", "DECLINE"][i]
		b.position = Vector2(30 + i * 180, 250)
		b.size = Vector2(140, 60)
		b.modulate = [Color(0.4, 1.0, 0.4), Color(1.0, 0.4, 0.4)][i]
		b.pressed.connect(func():
			if i == 0:
				main.horror.play("crying")
				main.horror.play("laughter", null, -4.0)
				main.show_status("\"I am right behind you...\"")
			panel.queue_free())
		panel.add_child(b)
	held = {"at": at, "node": panel}

# ----- treasure chest and Moroccan cupboard -----

func animate(holder: Node3D, part: float):
	var model: Node3D = holder.get_meta("model")
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var player: AnimationPlayer = players[0]
	var name: String = player.get_animation_list()[0]
	player.play(name)
	get_tree().create_timer(player.get_animation(name).length * part).timeout.connect(func():
		if is_instance_valid(player):
			player.pause())

func floating(model_name: String, at: Vector3, height: float, parent: Node3D) -> Node3D:
	main.parent_node = parent
	var item: Node3D = main.place(model_name, at, Vector3(0, height, 0))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.4)
	light.omni_range = 1.2
	light.position = Vector3(0, 0.2, 0.3)
	item.add_child(light)
	return item

func add_chest(at: Vector3, floor_node: Node3D, f: int):
	main.parent_node = floor_node
	var chest: Node3D = main.place("chest", at, Vector3(0, 0.55, 0), PI / 2.0)
	main.blocker(at + Vector3(0, 0.25, 0), Vector3(0.6, 0.5, 0.75))
	var state := {"open": false, "item": null}
	var kind: String = ["battery", "skull", "mask", "doll"][f]
	var area := usable(at + Vector3(0.15, 0.5, 0), Vector3(0.8, 1.0, 0.95), "USE - OPEN THE CHEST", func(): pass, floor_node)
	things[area.get_meta("id")].action = func():
		if not state.open:
			state.open = true
			animate(chest, 0.37)
			main.sfx_file("res://audio/doors/creak.mp3")
			if kind == "battery":
				state.item = floating("key", at + Vector3(0, 0.65, 0), 0.3, floor_node)
				main.show_status("A rusty key and a torch battery!")
				area.set_meta("prompt", "USE - TAKE THE BATTERY")
			else:
				var model := "fskull" if kind == "skull" else kind
				state.item = floating(model, at + Vector3(0, 0.6, 0), 0.32, floor_node)
				main.show_status("There is a %s inside the chest!" % kind)
		elif kind == "battery" and is_instance_valid(state.item):
			state.item.queue_free()
			main.player.battery = 100.0
			main.show_status("Flashlight battery recharged!")
			area.set_meta("prompt", "The chest is empty")

func add_cabinet(at: Vector3, floor_node: Node3D, f: int):
	main.parent_node = floor_node
	var cabinet: Node3D = main.place("cabinet", at, Vector3(0, 1.5, 0), PI / 2.0)
	main.blocker(at + Vector3(0, 0.75, 0), Vector3(0.55, 1.5, 1.15))
	var state := {"open": false}
	var area := usable(at + Vector3(0.15, 0.8, 0), Vector3(0.8, 1.6, 1.2), "USE - OPEN THE CUPBOARD", func(): pass, floor_node)
	things[area.get_meta("id")].action = func():
		if not state.open:
			state.open = true
			animate(cabinet, 0.4)
			main.sfx_file("res://audio/doors/creak.mp3")
			var model: String = ["book", "fskull", "book", "doll"][f]
			floating(model, at + Vector3(0.42, 0.75, 0), 0.22 if model == "book" else 0.34, floor_node).rotation.y = PI / 2.0
			area.set_meta("prompt", "USE - READ" if model == "book" else "USE - LOOK")
		elif f % 2 == 0:
			read(at, CABINET_NOTE)
		else:
			main.show_status("It seems to be watching you...")

# ----- mirrors -----

func add_magic_mirror(at: Vector3, cell: Vector3i, floor_node: Node3D):
	main.parent_node = floor_node
	main.place("magicmirror", at, Vector3(0, 2.1, 0), PI / 2.0)
	var ghost: Node3D = main.GhostScript.make_body(false)
	ghost.position = at + Vector3(0.14, 0.25, 0)
	ghost.rotation.y = -PI / 2.0
	ghost.scale = Vector3(0.85, 0.85, 0.85)
	ghost.visible = false
	floor_node.add_child(ghost)
	main.tint(ghost, Color(0.35, 0.55, 1.0), 0.35)
	magic.append({"cell": cell, "at": at + Vector3(0, 1.2, 0), "ghost": ghost})

# Six mirrors, some of them mirror doors, to confuse the player.
func add_mirrors(o: Vector3, floor_node: Node3D):
	var source: Node3D = load("res://models/props/mirrors.glb").instantiate()
	floor_node.add_child(source)
	var meshes := source.find_children("*", "MeshInstance3D", true, false)
	var places := [[-2.82, -1.5, 0.0], [-2.82, 1.6, 0.0], [2.82, -1.6, PI], [2.82, 1.6, PI], [-1.6, 2.82, PI / 2.0], [1.6, 2.82, PI / 2.0]]
	for i in mini(meshes.size(), places.size()):
		var mesh: MeshInstance3D = meshes[i]
		var basis: Basis = mesh.global_transform.basis.orthonormalized()
		var box: AABB = Transform3D(basis, Vector3.ZERO) * mesh.get_aabb()
		var holder := Node3D.new()
		holder.position = o + Vector3(places[i][0], 1.1, places[i][1])
		holder.rotation.y = places[i][2]
		var copy := MeshInstance3D.new()
		copy.mesh = mesh.mesh
		var scale: float = 2.1 / box.size.y
		copy.transform = Transform3D(basis.scaled(Vector3.ONE * scale), -box.get_center() * scale)
		for s in mesh.mesh.get_surface_count():
			copy.set_surface_override_material(s, mesh.get_active_material(s))
		copy.visibility_range_end = 20.0
		holder.add_child(copy)
		floor_node.add_child(holder)
	source.queue_free()

# ----- the skull in her hand -----

func add_ghost_skull():
	var hand := Node3D.new()
	hand.position = Vector3(0.34, 0.92, -0.14)
	main.ghost.add_child(hand)
	main.place("fskull", Vector3(0, 0, 0), Vector3(0, 0.24, 0), PI, hand)
	var bone: StandardMaterial3D = main.material(Color(0.75, 0.68, 0.55), 0.8)
	# Long claw fingers curled around the skull.
	for i in 5:
		var angle := -1.6 + i * 0.8
		var from := Vector3(cos(angle) * 0.13, -0.02, sin(angle) * 0.13)
		for part in [[from, from * Vector3(1.05, 1, 1.05) + Vector3(0, 0.12, 0), 0.018], [from * Vector3(1.05, 1, 1.05) + Vector3(0, 0.12, 0), from * Vector3(0.6, 1, 0.6) + Vector3(0, 0.23, 0), 0.01]]:
			var finger := MeshInstance3D.new()
			var shape := CylinderMesh.new()
			var a: Vector3 = part[0]
			var b: Vector3 = part[1]
			shape.bottom_radius = part[2]
			shape.top_radius = part[2] * 0.4
			shape.height = a.distance_to(b)
			shape.radial_segments = 6
			finger.mesh = shape
			finger.material_override = bone
			finger.position = (a + b) / 2.0
			finger.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
			hand.add_child(finger)

# ----- every frame -----

func _process(delta):
	if main == null or not is_instance_valid(main.player) or main.game_finished:
		return
	var player: Node3D = main.player
	var eyes: Vector3 = player.camera.global_position
	if held.has("node"):
		if not is_instance_valid(held.node):
			held = {}
		elif player.position.distance_to(held.at + Vector3(0, 0.5, 0)) > 4.2:
			held.node.queue_free()
			held = {}
	# The owl always looks you in the eyes.
	for owl in owls:
		var to: Vector3 = eyes - (owl.global_position + Vector3(0, 0.4, 0))
		if to.length() < 9.0:
			owl.rotation.y = atan2(to.x, to.z)
			owl.rotation.x = clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -0.6, 0.4)
	mirror_wait -= delta
	var here: Vector3i = house.cell_of(player.position - Vector3(0, 0.9, 0))
	if mirror_wait <= 0.0:
		for m in magic:
			if m.cell == here and eyes.distance_to(m.at) < 3.2 and (-player.camera.global_transform.basis.z).dot((m.at - eyes).normalized()) > 0.6:
				show_in_mirror(m)
	throw_vase()

func show_in_mirror(m: Dictionary):
	mirror_wait = 30.0
	var ghost: Node3D = m.ghost
	ghost.visible = true
	main.horror.play("laughter", m.at, 6.0)
	get_tree().create_timer(3.5).timeout.connect(func():
		if is_instance_valid(ghost):
			ghost.visible = false)

# When she is close to you, she grabs the pottery near her and smashes it.
func throw_vase():
	var ghost: Node3D = main.ghost
	var feet: Vector3 = main.player.position - Vector3(0, 0.9, 0)
	if not ghost.visible or ghost.position.distance_to(feet) > 9.0:
		return
	for vase in vases:
		if not is_instance_valid(vase) or vase.has_meta("thrown") or vase.global_position.distance_to(ghost.position + Vector3(0, 0.6, 0)) > 4.5:
			continue
		if house.cell_of(vase.global_position - Vector3(0, 0.54, 0)) != house.cell_of(ghost.position):
			continue
		vase.set_meta("thrown", true)
		var hand: Vector3 = ghost.global_position + Vector3(0, 1.5, 0)
		var ground: Vector3 = ghost.global_position.lerp(feet, 0.35)
		ground.y = ghost.global_position.y + 0.05
		var t := create_tween()
		t.tween_property(vase, "global_position", hand, 0.6)
		t.tween_interval(0.4)
		t.tween_property(vase, "global_position", ground, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_callback(smash.bind(vase, ground))
		return

func smash(vase: Node3D, at: Vector3):
	var parent: Node = vase.get_parent()
	vase.visible = false
	main.play_at("res://audio/new/smash.wav", at - Vector3(0, 1.3, 0), 8.0)
	var clay: StandardMaterial3D = main.material(Color(0.55, 0.42, 0.28), 0.9)
	for i in 26:
		var piece := MeshInstance3D.new()
		var shape := PrismMesh.new()
		shape.size = Vector3(randf_range(0.04, 0.12), randf_range(0.04, 0.12), 0.015)
		piece.mesh = shape
		piece.material_override = clay
		parent.add_child(piece)
		piece.global_position = at + Vector3(0, 0.1, 0)
		var end := at + Vector3(randf_range(-0.9, 0.9), -0.03, randf_range(-0.9, 0.9))
		var t := piece.create_tween().set_parallel()
		t.tween_property(piece, "global_position:x", end.x, 0.45)
		t.tween_property(piece, "global_position:z", end.z, 0.45)
		t.tween_property(piece, "global_position:y", at.y + randf_range(0.15, 0.55), 0.2)
		t.tween_property(piece, "global_position:y", end.y, 0.25).set_delay(0.2)
		t.tween_property(piece, "rotation", Vector3(PI / 2.0, randf() * TAU, 0), 0.45)
