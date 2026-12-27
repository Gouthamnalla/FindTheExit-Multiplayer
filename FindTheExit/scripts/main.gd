extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const House = preload("res://scripts/house.gd")
const GhostScript = preload("res://scripts/ghost.gd")
const COLORS := {"RED": Color(0.6, 0.03, 0.03), "BLUE": Color(0.04, 0.12, 0.65), "GREEN": Color(0.03, 0.4, 0.08)}
const PORT := 24680
# Loudness of ghost_glitch.mp3, 20 values per second: keeps the lights in sync.
const GLITCH := "475631355553243628834943798975455755555553364564236474589555411523430558724654455585136553440003554200369285464834349557984037872965555544794543792048985104441585013743634573457759567564664005434929669944544781434651223575335634533573777707763484210247533584567401378208664251212444577445777715322300321105555651467206887454654495334429767954388005863495225755345338478381244134764584874218532593123431013438665"

const MAGIC: PackedByteArray = [70, 84, 69, 49]  # marks game data inside voice packets

var network_client: Node
var pending_room_action := ""
var pending_room_code := ""
var room_code := ""
var is_host := true
var friend_targets := {}
var friend_info := {}
var door_state := {}      # door -> [version, open, swing]
var won := false
var sync_timer := 0.0
var voice_capture: AudioEffectCapture
var voice_mic_player: AudioStreamPlayer
var voice_playbacks := {}
var voice_mic_enabled := true
var voice_speaker_enabled := true
var voice_mic_button: TextureButton
var voice_speaker_button: TextureButton
var heartbeat: AudioStreamPlayer

const TELUGU := preload("res://fonts/NotoSansTelugu.ttf")
const PROPS := "res://models/props/"
const KEY_TINT := {"RED": Color(1.0, 0.15, 0.1), "BLUE": Color(0.15, 0.45, 1.0), "GREEN": Color(0.15, 1.0, 0.3), "EXIT": Color(1.0, 0.75, 0.15)}

var clown: Node3D
var taken := {}          # spot -> true once its key has been picked up
var stair_roots := []
var knock_count := 0
var knock_pos := Vector3.ZERO
var knock_by_clown := false
var scenes := {}
var horror: Node
var furnishings: Node
const KEY_ORDER := ["RED", "BLUE", "GREEN", "EXIT"]
const READ_RANGE := 2.6      # walk farther than this from a drawer and its text goes away
var key_slots := {}
var drawer_label: Label
var drawer_spot := -1
var paper_sheet: Control
var paper_spot := -1
var last_floor := 0

var house := House.new()
var audio_manager: Node
var player: CharacterBody3D
var ghost: Node3D
var hud: CanvasLayer
var keys: Array = []
var doors: Array = []
var spots: Array = []
var lamps := {}          # cell -> [light, bulb material]
var floor_nodes: Array = []
var used := {}
var friends := {}
var send_timer := 0.0
var game_finished := false
var blessed := false
var protection_left := 0.0
var protection_given := false
var protection_displayed_seconds := -1
var hanuman_spot := -1
var doll: Node3D
var phone_ring: AudioStreamPlayer3D
var glitch: AudioStreamPlayer
var chant: AudioStreamPlayer
var warning_left := 0.0
var blink_cell = null
var parent_node: Node3D   # floor that new geometry is added to
var keys_label: Label
var status_label: Label
var warn_label: Label
var prompt_label: Label
var status_time := 0.0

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
	blessed = false
	protection_left = 0.0
	protection_given = false
	protection_displayed_seconds = -1
	if is_instance_valid(paper_sheet):
		paper_sheet.queue_free()
	paper_sheet = null
	paper_spot = -1
	drawer_spot = -1
	for child in get_children():
		if child is CanvasLayer:
			child.queue_free()
	house.generate()
	create_environment()
	create_level()
	create_player()
	create_audio()
	create_hud()
	ghost = Node3D.new()
	ghost.set_script(GhostScript)
	ghost.main = self
	ghost.house = house
	add_child(ghost)
	clown = Node3D.new()
	clown.set_script(GhostScript)
	clown.main = self
	clown.house = house
	clown.harmless = true
	clown.timer = 25.0
	add_child(clown)
	horror = Node.new()
	horror.set_script(load("res://scripts/horror_audio.gd"))
	horror.main = self
	add_child(horror)
	var effects := Node.new()
	effects.set_script(load("res://scripts/atmosphere_fx.gd"))
	add_child(effects)
	effects.setup(player.camera)
	furnishings = Node.new()
	furnishings.set_script(load("res://scripts/furnishings.gd"))
	furnishings.main = self
	add_child(furnishings)
	furnishings.setup()
	var quality := Node.new()
	quality.set_script(load("res://scripts/adaptive_quality.gd"))
	add_child(quality)

func create_environment():
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.009, 0.018)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.40, 0.46)
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.015, 0.018, 0.025)
	env.fog_density = 0.035
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 0.92
	env.glow_enabled = true
	env.glow_intensity = 0.3
	world.environment = env
	add_child(world)

var mats := {}

# Puts a model so that the middle of its base is at `pos`. `target` is the wanted
# width, height and depth after turning; a zero keeps the model's proportions.
func place(model_name: String, pos: Vector3, target: Vector3, yaw := 0.0, parent: Node3D = null) -> Node3D:
	if not scenes.has(model_name):
		scenes[model_name] = load(PROPS + model_name + ".glb")
	var model: Node3D = scenes[model_name].instantiate()
	var turn := Node3D.new()
	turn.rotation.y = yaw
	turn.add_child(model)
	var box := AABB()
	var first := true
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = 20.0
		var xf := Transform3D.IDENTITY
		var n: Node = mesh
		while n != turn:
			xf = n.transform * xf
			n = n.get_parent()
		var part: AABB = turn.transform * xf * mesh.get_aabb()  # measured after turning
		box = part if first else box.merge(part)
		first = false
	var factor := Vector3.ONE
	for i in 3:
		if target[i] > 0.0:
			factor = Vector3.ONE * (target[i] / maxf(box.size[i], 0.0001))
			break
	if target.x > 0.0 and target.y > 0.0 and target.z > 0.0:
		factor = target / box.size.max(Vector3.ONE * 0.0001)
	turn.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var scaler := Node3D.new()
	scaler.scale = factor
	scaler.add_child(turn)
	var holder := Node3D.new()
	holder.position = pos
	holder.add_child(scaler)
	holder.set_meta("model", model)
	(parent if parent else parent_node).add_child(holder)
	return holder

# Invisible collision for a model.
func blocker(pos: Vector3, dimensions: Vector3):
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	body.add_child(shape)
	parent_node.add_child(body)

func tint(node: Node, color: Color, strength: float):
	var overlay := StandardMaterial3D.new()
	overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	overlay.albedo_color = Color(color, strength)
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = overlay

func create_level():
	mats = {
		"floor": photo_material("floor", Color(0.7, 0.65, 0.6)),
		"wall": photo_material("wall", Color(0.55, 0.5, 0.45)),
		"door": photo_material("door", Color(0.6, 0.45, 0.35)),
		"trim": material(Color(0.55, 0.38, 0.15), 0.35, 0.7),
		"wood": material(Color(0.16, 0.09, 0.05), 0.7),
		"white": material(Color(0.55, 0.55, 0.52), 0.35),
		"cloth": material(Color(0.3, 0.07, 0.07), 0.95),
		"metal": material(Color(0.25, 0.27, 0.28), 0.3, 0.8),
	}
	doors.resize(house.doors.size())
	for f in House.FLOORS + 1:
		parent_node = Node3D.new()
		add_child(parent_node)
		floor_nodes.append(parent_node)
		for x in House.W:
			for y in House.D:
				build_slab(Vector3i(x, y, f))
				if f < House.FLOORS:
					build_room(Vector3i(x, y, f))
		if f < 3:
			build_stairs(f)
	parent_node = floor_nodes[0]
	create_exit()
	create_phone()
	setup_spots()

# The floor of a room, which is also the ceiling of the room below.
func build_slab(c: Vector3i):
	var mid := house.center(c) + Vector3(0, -0.2, 0)
	for f in 3:
		if c.z == f + 1 and c.x == House.STAIR_X[f] and c.y in [1, 2]:
			# Leave a hole above the stairs.
			var side := -1.0 if c.x == 0 else 1.0
			add_box(parent_node, "Floor", mid + Vector3(-side * 1.1, 0, 0), Vector3(3.8, 0.4, 6), mats.floor)
			var z := 2.0 if c.y == 1 else -2.0
			add_box(parent_node, "Floor", mid + Vector3(side * 1.9, 0, z), Vector3(2.2, 0.4, 2), mats.floor)
			var rail_z := 0.0 - z / 2.0
			add_box(parent_node, "Rail", mid + Vector3(side * 0.75, 0.75, rail_z), Vector3(0.1, 1.1, 4), mats.wood)
			if c.y == 1:
				add_box(parent_node, "Rail", mid + Vector3(side * 1.9, 0.75, 1.05), Vector3(2.2, 1.1, 0.1), mats.wood)
			return
	add_box(parent_node, "Floor", mid, Vector3(6, 0.4, 6), mats.floor)

func build_stairs(f: int):
	var x: int = House.STAIR_X[f]
	var side := -1.0 if x == 0 else 1.0
	var base := Vector3((x - 2) * House.CELL + side * 1.9, f * House.FH, -9.0)
	var root := Node3D.new()
	parent_node.add_child(root)
	stair_roots.append(root)
	for i in 16:
		var h := (i + 0.5) * 0.25
		add_box(root, "Step", base + Vector3(0, h - 0.1, 3.75 - i * 0.5), Vector3(2.2, 0.2, 0.52), mats.wood, false)
	for s in [-1.05, 1.05]:
		place("stairs", base + Vector3(s, 0, 0), Vector3(0.14, 5.0, 8.0), PI / 2.0, root)
	var angle := atan(0.5)
	var body := StaticBody3D.new()
	body.rotation.x = angle
	body.position = base + Vector3(0, 2.0, 0) - Vector3(0, cos(angle), sin(angle)) * 0.15
	root.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 0.3, sqrt(80.0))
	shape.shape = box
	body.add_child(shape)
	# Hidden until this floor's locked door has been opened.
	show_stairs(f, false)

func show_stairs(f: int, on: bool):
	var root: Node3D = stair_roots[f]
	root.visible = on
	for shape in root.find_children("*", "CollisionShape3D", true, false):
		shape.set_deferred("disabled", not on)

func build_room(c: Vector3i):
	var mid := house.center(c)
	var bulb := material(Color(1.0, 0.7, 0.4))
	bulb.emission_enabled = true
	bulb.emission = Color(1.0, 0.55, 0.25)
	add_box(parent_node, "Bulb", mid + Vector3(0, 3.55, 0), Vector3(0.5, 0.08, 0.5), bulb, false)
	var lamp := OmniLight3D.new()
	lamp.position = mid + Vector3(0, 3.0, 0)
	lamp.light_color = Color(1.0, 0.58, 0.32)
	lamp.light_energy = 1.15
	lamp.omni_range = 5.6
	match house.rooms[c]:
		"Bathroom": lamp.light_color = Color(0.6, 0.85, 0.75)
		"Stairs": lamp.light_color = Color(0.55, 0.65, 1.0)
		"Bedroom": lamp.light_color = Color(1.0, 0.5, 0.35)
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 16.0
	lamp.distance_fade_length = 6.0
	parent_node.add_child(lamp)
	lamps[c] = [lamp, bulb]
	for z in [-1.5, 1.5]:
		add_box(parent_node, "Beam", mid + Vector3(0, 3.52, z), Vector3(6.0, 0.16, 0.22), mats.wood, false)
	for d in House.DIRS:
		# Each shared wall is built once.
		if house.inside(c + d) and (d.x < 0 or d.y < 0):
			continue
		build_wall(c, d)
	furnish(c)

func build_wall(c: Vector3i, d: Vector3i):
	var along_z := d.x != 0
	var mid := house.center(c) + Vector3(d.x * 3.0, 0, -d.y * 3.0)
	var axis := Vector3(0, 0, 1) if along_z else Vector3(1, 0, 0)
	var box := func(length: float, height: float) -> Vector3:
		return Vector3(0.3, height, length) if along_z else Vector3(length, height, 0.3)
	if not house.links.has([c, c + d]):
		add_box(parent_node, "Wall", mid + Vector3(0, 1.99, 0), box.call(6.3, 3.98), mats.wall)
		var deeper := Vector3(1.2, 1, 1) if along_z else Vector3(1, 1, 1.2)
		add_box(parent_node, "Skirting", mid + Vector3(0, 0.1, 0), box.call(5.7, 0.2) * deeper, mats.wood, false)
		return
	var id: int = house.links[[c, c + d]]
	if id < 0:
		return
	for s in [-1.0, 1.0]:
		add_box(parent_node, "Wall", mid + axis * s * 1.9 + Vector3(0, 1.8, 0), box.call(2.2, 3.6), mats.wall)
	add_box(parent_node, "Lintel", mid + Vector3(0, 3.1, 0), box.call(1.6, 1.0), mats.wall)
	create_door(id, mid, 0.0 if along_z else PI / 2.0)

# Hinged at one edge and slightly wider than the gap, so nothing shows through.
func create_door(id: int, mid: Vector3, turn: float):
	var root := Node3D.new()
	root.rotation.y = turn
	root.position = mid + Basis(Vector3.UP, turn) * Vector3(0, 0, -0.81)
	parent_node.add_child(root)
	var body := StaticBody3D.new()
	body.add_to_group("interactive_door")
	body.set_meta("door", id)
	root.add_child(body)
	var lock: String = house.doors[id].lock
	var panel := place("door", Vector3(0, 0, 0.81), Vector3(0.2, 2.64, 1.66), PI / 2.0, body)
	if lock != "":
		tint(panel, COLORS[lock], 0.35)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.16, 2.64, 1.66)
	shape.shape = box
	shape.position = Vector3(0, 1.31, 0.81)
	body.add_child(shape)
	doors[id] = {"root": root, "body": body, "shape": shape, "open": false, "turn": turn, "mid": mid}

func furnish(c: Vector3i):
	var o := house.center(c)
	var box := func(p: Vector3, s: Vector3, mat: String):
		add_box(parent_node, "Item", o + p, s, mats[mat])
	var chair := func(p: Vector3, yaw: float):
		place("chair", o + p, Vector3(0, 1.0, 0), yaw).add_to_group("chair")
		blocker(o + p + Vector3(0, 0.3, 0), Vector3(0.45, 0.6, 0.45))
	var kind: String = house.rooms[c]
	match kind:
		"Bedroom":
			place("bed", o + Vector3(2.15, 0, -1.75), Vector3(1.3, 1.35, 2.1), PI / 2.0)
			blocker(o + Vector3(2.15, 0.8, -1.75), Vector3(1.3, 0.2, 2.1))
			add_hide(o + Vector3(2.1, 0.45, -1.75), Vector3(1.6, 0.9, 2.15), o + Vector3(2.15, 0.95, -1.75), o + Vector3(0.7, 0.95, -1.75), -0.73)
			place("cupboard", o + Vector3(-2.4, 0, 2.2), Vector3(0, 2.2, 0))
			blocker(o + Vector3(-2.4, 1.1, 2.2), Vector3(0.8, 2.2, 1.4))
			add_hide(o + Vector3(-2.15, 1.15, 2.2), Vector3(1.1, 2.3, 1.5), o + Vector3(-2.4, 0.95, 2.2), o + Vector3(-1.2, 0.95, 1.7), 0.45)
			chair.call(Vector3(2.2, 0, 2.2), PI)
			place("mirror", o + Vector3(-2.82, 0.7, -1.4), Vector3(0, 1.5, 0)).add_to_group("mirror")
		"Kitchen":
			box.call(Vector3(2.45, 0.5, -1.9), Vector3(0.7, 1.0, 1.8), "white")
			box.call(Vector3(2.4, 1.0, 2.3), Vector3(0.8, 2.0, 0.8), "metal")
			box.call(Vector3(-1.9, 0.75, 1.9), Vector3(1.4, 0.1, 1.4), "wood")
			box.call(Vector3(-1.9, 0.35, 1.9), Vector3(0.15, 0.7, 0.15), "wood")
			place("teapot", o + Vector3(2.4, 1.0, -1.8), Vector3(0.45, 0, 0))
			chair.call(Vector3(-1.0, 0, 2.3), -PI / 2.0)
		"Bathroom":
			place("tub", o + Vector3(2.3, 0, -1.8), Vector3(0, 0, 2.0))
			blocker(o + Vector3(2.3, 0.3, -1.8), Vector3(1.0, 0.6, 2.0))
			place("washsink", o + Vector3(-1.85, 0, 2.45), Vector3(0, 0.95, 0), PI / 2.0)
			blocker(o + Vector3(-1.85, 0.45, 2.55), Vector3(1.8, 0.9, 0.55))
			place("washtoilet", o + Vector3(1.8, 0, 2.4), Vector3(0, 0.95, 0), PI)
			blocker(o + Vector3(1.8, 0.4, 2.45), Vector3(0.55, 0.8, 0.7))
			place("debris", o + Vector3(0, 0.005, 0), Vector3(4.4, 0, 0))
		"Living Room":
			box.call(Vector3(2.35, 0.3, -1.9), Vector3(0.8, 0.6, 1.8), "cloth")
			box.call(Vector3(2.7, 0.9, -1.9), Vector3(0.25, 0.8, 1.8), "cloth")
			box.call(Vector3(-1.9, 0.3, 2.0), Vector3(1.2, 0.5, 0.8), "wood")
			place("bell", o + Vector3(-1.6, 0.55, 2.0), Vector3(0, 0.28, 0))
		"Dining Room":
			box.call(Vector3(1.9, 0.75, -1.9), Vector3(1.6, 0.1, 1.6), "wood")
			box.call(Vector3(1.9, 0.35, -1.9), Vector3(0.2, 0.7, 0.2), "wood")
			place("teapot", o + Vector3(1.9, 0.8, -1.9), Vector3(0.45, 0, 0))
			chair.call(Vector3(0.9, 0, -2.2), PI / 2.0)
			chair.call(Vector3(2.2, 0, 2.2), PI)
		"Library", "Study":
			add_shelf(o + Vector3(2.3, 0, -2.6))
			box.call(Vector3(2.2, 0.4, 2.2), Vector3(1.1, 0.8, 1.1), "wood")
			place("book", o + Vector3(2.2, 0.8, 2.2), Vector3(0, 0.4, 0), PI)
			chair.call(Vector3(1.2, 0, 2.3), PI / 2.0)
		"Store Room":
			place("racks", o + Vector3(1.7, 0, 2.3), Vector3(2.2, 0, 0))
			blocker(o + Vector3(1.9, 0.5, 2.4), Vector3(1.6, 1.0, 0.8))
			place("skeleton", o + Vector3(2.4, 0, -2.4), Vector3(0, 1.75, 0), -PI / 4.0)
	# Paintings on the south wall of most rooms.
	if kind != "Bathroom" and (c.x + c.y) % 2 == 0:
		if (c.x + c.z) % 2 == 0:
			place("paint_old", o + Vector3(1.6, 1.45, 2.8), Vector3(0, 1.2, 0), PI)
		else:
			place("paint_clown", o + Vector3(1.6, 1.5, 2.81), Vector3(0, 1.0, 0), PI / 2.0)

func add_hide(at: Vector3, size: Vector3, inside: Vector3, outside: Vector3, eye: float):
	add_area("hide_spot", at, size)
	var area: Area3D = parent_node.get_child(parent_node.get_child_count() - 1)
	area.set_meta("hide_position", inside)
	area.set_meta("exit_position", outside)
	area.set_meta("eye", eye)

# Every room has a drawer or cupboard. Special things are always in drawers.
func setup_spots():
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var contents := {}
	var keys_in := ["RED", "BLUE", "GREEN", "EXIT"]
	for f in House.FLOORS:
		contents[house.key_rooms[f]] = keys_in[f]
		contents[house.note_rooms[f]] = "paper%d" % f
	contents[house.hanuman_room] = "hanuman"
	for f in House.FLOORS:
		var free := house.rooms.keys().filter(func(c): return c.z == f and house.rooms[c] != "Stairs" and not contents.has(c))
		for thing in ["skull", "doll"]:
			contents[free.pop_at(rng.randi() % free.size())] = thing
	for f in range(mini(3, House.FLOORS)):
		var battery_rooms := house.rooms.keys().filter(func(c): return c.z == f and house.rooms[c] in ["Bedroom", "Study", "Bathroom", "Dining Room"] and not contents.has(c))
		if not battery_rooms.is_empty():
			contents[battery_rooms[rng.randi() % battery_rooms.size()]] = "battery"

	for c in house.rooms:
		if house.rooms[c] == "Stairs":
			continue
		parent_node = floor_nodes[c.z]
		var item: String = contents.get(c, "")
		var kind := "drawer" if item != "" or house.rooms[c] in ["Bedroom", "Study", "Bathroom", "Dining Room"] else "cupboard"
		if item == "hanuman":
			hanuman_spot = spots.size()
		add_spot(house.center(c) + Vector3(-2.2, 0, -2.4), kind, item)

func add_spot(pos: Vector3, kind: String, item: String):
	var drawer := kind == "drawer"
	var tall := 0.9 if drawer else 2.0
	var model: Node3D
	if drawer:
		model = place("drawer", pos, Vector3(1.0, 0.9, 0.62), -PI / 2.0)
	else:
		model = place("cupboard", pos, Vector3(1.0, 2.0, 0.6), -PI / 2.0)
	blocker(pos + Vector3(0, tall / 2.0, 0), Vector3(1.0, tall, 0.6))
	var area := Area3D.new()
	area.position = pos + Vector3(0, tall / 2.0, 0.25 if drawer else 0.05)
	area.add_to_group("spot")
	area.set_meta("id", spots.size())
	parent_node.add_child(area)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, tall + 0.4, 1.3 if drawer else 0.85)
	shape.shape = box
	area.add_child(shape)
	spots.append({"kind": kind, "item": item, "model": model, "pos": pos, "parent": parent_node})

# Slides a drawer out, or swings the cupboard doors, and shows what is inside.
func open_spot(id: int):
	var spot: Dictionary = spots[id]
	if spot.kind == "cupboard":
		sfx_file("res://audio/doors/creak.mp3")
		var model: Node3D = spot.model.get_meta("model")
		for door in [["Cube_098", "Cube_100", 3.28, 100.0], ["Cube_104", "Cube_103", 7.33, -100.0]]:
			var hinge := Node3D.new()
			model.add_child(hinge)
			hinge.position = Vector3(7.1, 0, door[2])
			for mesh in model.find_children("*", "MeshInstance3D", true, false):
				if String(mesh.name).contains(door[0]) or String(mesh.name).contains(door[1]):
					mesh.reparent(hinge)
			create_tween().tween_property(hinge, "rotation:y", deg_to_rad(door[3]), 0.7)
		return
	sfx_file("res://audio/new/drawer_slide.wav")
	var tray := Node3D.new()
	tray.position = spot.pos + Vector3(0, 0.62, 0.05)
	spot.parent.add_child(tray)
	add_box(tray, "Base", Vector3.ZERO, Vector3(0.78, 0.04, 0.5), mats.wood, false)
	for s in [-1.0, 1.0]:
		add_box(tray, "Side", Vector3(s * 0.38, 0.08, 0), Vector3(0.03, 0.14, 0.5), mats.wood, false)
	add_box(tray, "End", Vector3(0, 0.08, 0.25), Vector3(0.8, 0.14, 0.04), mats.door, false)
	spot["tray"] = tray
	var t := tray.create_tween()
	t.tween_property(tray, "position:z", spot.pos.z + 0.55, 0.45)
	if spot.item != "":
		show_item(spot, tray)

func show_hologram_key(holder: Node3D, color: Color):
	var spin := Node3D.new()
	spin.position = Vector3(0, 0.45, 0.02)
	holder.add_child(spin)
	var model := place("key", Vector3(0, -0.3, 0), Vector3(0, 0.6, 0), 0.0, spin)
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec3 tint : source_color;
void fragment() {
	float line = step(0.5, fract((VIEW.y * 40.0 + VERTEX.y * 90.0) - TIME * 4.0));
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = tint * (0.55 + 0.25 * line + rim * 1.5);
	ALPHA = 0.8 + 0.2 * sin(TIME * 9.0);
}"""
	var hologram := ShaderMaterial.new()
	hologram.shader = shader
	hologram.set_shader_parameter("tint", color)
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = hologram
	# The beam that projects it.
	var beam := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.22
	cone.bottom_radius = 0.05
	cone.height = 0.55
	cone.cap_top = false
	cone.cap_bottom = false
	beam.mesh = cone
	var light_beam := material(color)
	light_beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light_beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light_beam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	light_beam.albedo_color = Color(color, 0.12)
	light_beam.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = light_beam
	beam.position = Vector3(0, 0.3, 0.02)
	holder.add_child(beam)
	glow(holder, color, 1.4)
	spin.create_tween().set_loops().tween_property(spin, "rotation:y", TAU, 3.0).from(0.0)

func glow(node: Node3D, color: Color, energy: float):
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 1.6
	light.position = Vector3(0, 0.35, 0.2)
	node.add_child(light)

func show_item(spot: Dictionary, tray: Node3D):
	var item: String = spot.item
	if item == "hanuman":
		show_hanuman(spot)
		return
	var holder := Node3D.new()
	holder.position = Vector3(0, 0.08, 0.03)
	tray.add_child(holder)
	spot["shown"] = holder
	if item == "doll":
		horror.i_see_you(tray.global_position + Vector3(0, 0.4, 0.5))
	if item == "battery":
		var cell := MeshInstance3D.new()
		var body := CylinderMesh.new()
		body.top_radius = 0.075
		body.bottom_radius = 0.075
		body.height = 0.28
		body.radial_segments = 12
		cell.mesh = body
		cell.position = Vector3(0, 0.23, 0.12)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.08, 0.32, 0.25)
		mat.metallic = 0.55
		mat.roughness = 0.35
		mat.emission_enabled = true
		mat.emission = Color(0.1, 0.8, 0.45)
		mat.emission_energy_multiplier = 0.45
		cell.material_override = mat
		holder.add_child(cell)
		glow(holder, Color(0.25, 1.0, 0.65), 0.8)
	elif KEY_TINT.has(item):
		show_hologram_key(holder, KEY_TINT[item])
	elif item.begins_with("paper"):
		var sheet := place("paper", Vector3(0, 0.02, 0), Vector3(0.36, 0, 0), PI, holder)
		sheet.rotation.x = 0.45
		sheet.position.y = 0.1
		glow(holder, Color(1.0, 0.9, 0.6), 0.9)
	elif item == "mask":
		place("mask", Vector3.ZERO, Vector3(0, 0.34, 0), 0.0, holder)
		glow(holder, Color(0.6, 1.0, 0.4), 0.7)
	elif item == "skull":
		place("skull", Vector3.ZERO, Vector3(0, 0.24, 0), 0.0, holder)
		glow(holder, Color(0.5, 0.9, 0.5), 0.6)
	elif item == "doll":
		place("doll", Vector3.ZERO, Vector3(0, 0.45, 0), PI / 2.0, holder)
		glow(holder, Color(0.9, 0.3, 0.3), 0.6)

# The note: English and Telugu, with a hint.
func note_text(_f: int) -> String:
	var key_order := ["RED", "BLUE", "GREEN", "EXIT"]
	var floor_names := ["1st", "2nd", "3rd", "4th"]
	var telugu_floors := ["మొదటి", "రెండవ", "మూడవ", "నాల్గవ"]
	var telugu_rooms := {"Living Room": "హాల్", "Kitchen": "వంటగది", "Library": "గ్రంథాలయం", "Bedroom": "పడకగది"}

	var next_index := -1
	for i in key_order.size():
		if not keys.has(key_order[i]):
			next_index = i
			break

	if next_index == -1:
		return "All keys collected! Return to the ground floor and escape through the EXIT.\n\nఅన్ని తాళంచెవులు దొరికాయి! కింద అంతస్తుకు తిరిగి వెళ్లి బయటకు వెళ్లండి."

	var key_name: String = key_order[next_index]
	var room: String = house.rooms[house.key_rooms[next_index]]
	var telugu_room: String = telugu_rooms.get(room, room)
	var floor_name: String = floor_names[next_index]
	var telugu_floor: String = telugu_floors[next_index]

	if next_index == 3:
		return "NEXT OBJECTIVE: Find the EXIT key on the 4th floor.\nHint: search a drawer in the %s. Then return to the ground floor and unlock the exit.\n\nతదుపరి లక్ష్యం: నాల్గవ అంతస్తులో EXIT తాళంచెవిని కనుగొనండి.\nసూచన: %s లోని సొరుగులో చూడండి. తర్వాత కింద అంతస్తుకు తిరిగి వెళ్లి బయటకు వెళ్లండి." % [room, telugu_room]

	var next_floor: String = floor_names[next_index + 1]
	var telugu_next_floor: String = telugu_floors[next_index + 1]

	return "NEXT OBJECTIVE: Find the %s key on the %s floor.\nHint: search a drawer in the %s. This key unlocks the stairs to floor %s.\n\nతదుపరి లక్ష్యం: %s అంతస్తులో %s తాళంచెవిని కనుగొనండి.\nసూచన: %s లోని సొరుగులో చూడండి. ఈ తాళంచెవి %s అంతస్తుకు వెళ్లే మెట్లను తెరుస్తుంది." % [key_name, floor_name, room, next_floor, telugu_floor, key_name, telugu_room, telugu_next_floor]

@warning_ignore("shadowed_variable")
func take_key(id: int):
	if taken.has(id):
		return
	taken[id] = true
	var item: String = spots[id].item
	if spots[id].has("shown"):
		spots[id].shown.queue_free()
	if drawer_spot == id:
		drawer_label.visible = false
		drawer_spot = -1
	if paper_spot == id:
		if is_instance_valid(paper_sheet):
			paper_sheet.queue_free()
		paper_sheet = null
		paper_spot = -1
	if not item in keys:
		keys.append(item)
		sfx_file("res://audio/new/key_found.wav")
		update_keys()
		show_status("You took the " + item + " key!", 5.0)

func sfx_file(path: String):
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func knock(pos: Vector3, by_clown := false):
	knock_count += 1
	knock_pos = pos
	knock_by_clown = by_clown
	play_knock(pos, by_clown)

func play_knock(pos: Vector3, by_clown: bool):
	play_at("res://audio/new/knock.wav" if by_clown else "res://audio/horror/knock.mp3", pos, 6.0)

func play_at(path: String, pos: Vector3, volume := 0.0):
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.volume_db = volume
	p.max_distance = 22.0
	add_child(p)
	p.global_position = pos + Vector3(0, 1.3, 0)
	p.play()
	p.finished.connect(p.queue_free)

func add_area(group: String, pos: Vector3, dimensions: Vector3):
	var area := Area3D.new()
	area.position = pos
	area.add_to_group(group)
	parent_node.add_child(area)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	area.add_child(shape)

func create_exit():
	var pos := house.center(House.EXIT) + Vector3(0, 1.4, -2.75)
	add_box(parent_node, "ExitDoor", pos, Vector3(2.2, 2.8, 0.2), material(Color(0.05, 0.25, 0.08)), false)
	add_area("game_exit", pos + Vector3(0, 0, 0.15), Vector3(2.4, 2.8, 0.3))

func create_phone():
	var c: Vector3i = house.key_rooms[0]
	var pos := house.center(c) + Vector3(2.2, 0, 2.2)
	parent_node = floor_nodes[c.z]
	place("table", pos, Vector3(0, 0.95, 0), PI / 2.0)
	blocker(pos + Vector3(0, 0.3, 0), Vector3(1.3, 0.6, 0.8))
	place("phone", pos + Vector3(0, 0.54, -0.15), Vector3(0, 0.34, 0), PI)
	add_area("phone", pos + Vector3(0, 0.75, -0.15), Vector3(0.8, 0.5, 0.8))
	phone_ring = AudioStreamPlayer3D.new()
	phone_ring.stream = looped("res://audio/phone/ring.mp3")
	phone_ring.position = pos + Vector3(0, 1, 0)
	phone_ring.max_distance = 20.0
	add_child(phone_ring)
	var ring := phone_ring
	get_tree().create_timer(15.0).timeout.connect(func(): if is_instance_valid(ring): ring.play())

func create_player():
	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(PLAYER_SCRIPT)
	player.position = house.center(House.START) + Vector3(0, 0.95, 1.2)
	add_child(player)

func player_floor() -> int:
	return clampi(int((player.position.y - 0.9 + 1.0) / House.FH), 0, House.FLOORS - 1)

# ----- Screen -----

func new_label(pos: Vector2, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	hud.add_child(l)
	return l

func centered_label(y: float, font_size: int, color: Color) -> Label:
	var l := new_label(Vector2.ZERO, font_size, color)
	l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if y >= 0 else Control.PRESET_BOTTOM_WIDE)
	l.offset_top = y
	l.offset_bottom = y + 40
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

# A highlighted box in the middle of the screen, only as wide as its text.
func hint_box(y: float, font_size: int) -> Label:
	var row := CenterContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_top = y
	row.offset_bottom = y + 56
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(row)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.05, 0.0, 0.85)
	style.border_color = Color(1.0, 0.8, 0.15)
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	var label := Label.new()
	label.add_theme_stylebox_override("normal", style)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.35))
	label.visible = false
	row.add_child(label)
	return label

func create_key_slots():
	for i in KEY_ORDER.size():
		var slot := Label.new()
		slot.position = Vector2(14 + i * 53, 214)
		slot.size = Vector2(49, 26)
		slot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_theme_font_size_override("font_size", 12)
		hud.add_child(slot)
		key_slots[KEY_ORDER[i]] = slot

func create_hud():
	hud = CanvasLayer.new()
	add_child(hud)
	keys_label = new_label(Vector2(14, 188), 17, Color(0.95, 0.85, 0.68))
	warn_label = centered_label(30, 26, Color(1, 0.2, 0.15))
	status_label = hint_box(64, 21)
	drawer_label = hint_box(126, 19)
	create_key_slots()
	prompt_label = centered_label(-130, 20, Color(0.75, 0.92, 1))
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var map := Control.new()
	map.set_script(load("res://scripts/map_view.gd"))
	map.main = self
	layer.add_child(map)
	glitch = AudioStreamPlayer.new()
	glitch.stream = load("res://audio/ghost_glitch.mp3")
	add_child(glitch)
	chant = AudioStreamPlayer.new()
	chant.stream = load("res://audio/hanuman_chant.mp3")
	add_child(chant)
	voice_mic_button = voice_button("mic", -204, _toggle_voice_mic)
	voice_speaker_button = voice_button("speaker", -102, _toggle_voice_speaker)
	setup_voice_capture()
	heartbeat = AudioStreamPlayer.new()
	heartbeat.stream = load("res://audio/ambience/loops/amb_heartbeat_loop.wav")
	add_child(heartbeat)
	update_keys()
	show_status("Open the drawer in this room and read the note.")

func voice_button(icon: String, left: float, action: Callable) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = load("res://ui/btn_%s.png" % icon)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.focus_mode = Control.FOCUS_NONE
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b.offset_left = left
	b.offset_right = left + 90
	b.offset_top = 14
	b.offset_bottom = 104
	b.set_meta("off", false)
	# A red line through the icon means it is switched off.
	b.draw.connect(func():
		if b.get_meta("off"):
			b.draw_line(Vector2(18, 18), Vector2(72, 72), Color(1, 0.15, 0.1), 8.0))
	b.pressed.connect(action)
	hud.add_child(b)
	return b

func show_switch(button: TextureButton, on: bool):
	if is_instance_valid(button):
		button.set_meta("off", not on)
		button.self_modulate = Color.WHITE if on else Color(0.5, 0.5, 0.5)
		button.queue_redraw()

# How many keys you have, and which ones.
func update_keys():
	var count := 0
	for key in KEY_ORDER:
		var have: bool = key in keys
		count += int(have)
		var slot: Label = key_slots[key]
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(5)
		style.set_border_width_all(2)
		style.border_color = KEY_TINT[key]
		style.bg_color = Color(KEY_TINT[key], 0.85) if have else Color(0, 0, 0, 0.6)
		slot.add_theme_stylebox_override("normal", style)
		slot.add_theme_color_override("font_color", Color.BLACK if have else Color(0.6, 0.6, 0.6))
		slot.text = key if have else "?"
	keys_label.text = "Keys: %d / %d" % [count, KEY_ORDER.size()] + ("   PROTECTED %ds" % ceili(protection_left) if blessed else "")

func show_status(message: String, seconds := 5.0):
	if status_label:
		status_label.text = message
		status_label.visible = true
		status_time = seconds

func show_paper(text: String):
	sfx("paper")

	if is_instance_valid(paper_sheet):
		paper_sheet.queue_free()

	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var sheet_width := minf(740.0, maxf(280.0, viewport_size.x - 32.0))
	var sheet_height := minf(400.0, maxf(220.0, viewport_size.y - 32.0))
	var scale_factor := minf(sheet_width / 740.0, sheet_height / 400.0)

	var sheet := ColorRect.new()
	sheet.color = Color(0.86, 0.8, 0.65)
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	sheet.offset_left = -sheet_width / 2.0
	sheet.offset_right = sheet_width / 2.0
	sheet.offset_top = -sheet_height / 2.0
	sheet.offset_bottom = sheet_height / 2.0

	paper_sheet = sheet
	hud.add_child(sheet)

	var label := Label.new()
	label.text = text
	label.position = Vector2(24, 20)
	label.size = Vector2(sheet_width - 48.0, sheet_height - 100.0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", clampi(roundi(22.0 * scale_factor), 14, 22))

	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.fallbacks = [TELUGU]
	label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_color", Color(0.12, 0.08, 0.05))
	sheet.add_child(label)

	var close := Button.new()
	close.text = "CLOSE"
	close.size = Vector2(minf(160.0, sheet_width - 40.0), 48.0)
	close.position = Vector2((sheet_width - close.size.x) / 2.0, sheet_height - 64.0)
	close.pressed.connect(func():
		if is_instance_valid(sheet):
			sheet.queue_free()
		if paper_sheet == sheet:
			paper_sheet = null
		paper_spot = -1
		drawer_spot = -1
	)
	sheet.add_child(close)

# ----- Doors and interaction -----

func is_open(id: int) -> bool:
	return id < 0 or doors[id].open

func can_open(id: int) -> bool:
	var lock: String = house.doors[id].lock
	return lock == "" or lock in keys or doors[id].open

func set_door(id: int, open: bool, from: Vector3):
	if doors[id].open == open:
		return
	# Swing away from whoever is opening it.
	var normal := Basis(Vector3.UP, doors[id].turn) * Vector3.RIGHT
	var swing: int = -1 if normal.dot(from - doors[id].mid) > 0.0 else 1
	var version: int = door_state.get(id, [0])[0] + 1
	door_state[id] = [version, open, swing]
	move_door(id, open, swing)

func move_door(id: int, open: bool, swing: int):
	var door: Dictionary = doors[id]
	if door.open == open:
		return
	door.open = open
	if open and house.stair_doors.has(id) and not stair_roots[house.stair_doors[id]].visible:
		show_stairs(house.stair_doors[id], true)
		sfx_file("res://audio/new/stairs.wav")
		show_status("The stairs have appeared!", 5.0)
	door.shape.set_deferred("disabled", true)
	var t := create_tween()
	t.tween_property(door.body, "rotation:y", swing * PI / 2.0 if open else 0.0, 0.6)
	t.tween_callback(func(): door.shape.disabled = false)
	if open:
		audio_manager.play_door_creak(door.mid)
	else:
		audio_manager.play_door_close(door.mid)

# What is inside the drawer you just opened.
func show_drawer_text(id: int):
	if is_instance_valid(paper_sheet):
		paper_sheet.queue_free()
	paper_sheet = null
	paper_spot = -1
	drawer_spot = id
	var item: String = spots[id].item
	if item.begins_with("paper"):
		paper_spot = id
		drawer_label.visible = false
		show_paper(note_text(int(item.right(1))))
		return
	var text := "Empty. Nothing here."
	if has_battery(id):
		text = "A torch battery! Press USE to take it."
	if KEY_TINT.has(item):
		text = "You found the %s key! Press USE to take it." % item
	elif item == "hanuman":
		text = "Hanuman! Press USE to take him."
	elif item == "mask":
		text = "A joker mask is grinning at you..."
	elif item == "skull":
		text = "A human skull..."
	elif item == "doll":
		text = "The doll is watching you..."
	drawer_label.text = text
	drawer_label.visible = true

func far_from(id: int) -> bool:
	var d: Vector3 = player.position - Vector3(0, 0.9, 0) - spots[id].pos
	return Vector2(d.x, d.z).length() > READ_RANGE or absf(d.y) > 1.5

# Walking away clears the drawer text and the note.
func close_far_text():
	if drawer_spot >= 0 and (far_from(drawer_spot) or taken.has(drawer_spot)):
		drawer_label.visible = false
		drawer_spot = -1
	if paper_spot >= 0 and far_from(paper_spot):
		if is_instance_valid(paper_sheet):
			paper_sheet.queue_free()
		paper_sheet = null
		paper_spot = -1
		drawer_spot = -1

func has_battery(id: int) -> bool:
	return spots[id].item == "battery" and spots[id].has("shown") and is_instance_valid(spots[id].shown) and not spots[id].has("emptied")

func take_battery(id: int):
	spots[id]["emptied"] = true
	spots[id].shown.queue_free()
	player.battery = 100.0
	drawer_label.visible = false
	drawer_spot = -1
	sfx_file("res://audio/new/key_found.wav")
	show_status("Flashlight battery recharged!")

func interact_with(target: Object):
	if game_finished or target == null:
		return
	if target.is_in_group("extra"):
		furnishings.use_thing(target)
		return
	if target.is_in_group("hide_spot"):
		player.enter_hide(target)
	elif target.is_in_group("spot"):
		var id: int = target.get_meta("id")
		var item: String = spots[id].item
		if not used.has(id):
			use("spot", id)
			show_drawer_text(id)
		elif item == "hanuman":
			take_hanuman()
		elif has_battery(id):
			take_battery(id)
		elif KEY_TINT.has(item):
			take_key(id)
		elif item.begins_with("paper"):
			show_drawer_text(id)
		elif item == "skull":
			show_status("A human skull...")
		elif item == "doll":
			sfx_file("res://audio/new/giggle.wav")
			show_status("The doll is watching you...")
	elif target.is_in_group("interactive_door"):
		var id: int = target.get_meta("door")
		var door: Dictionary = doors[id]
		if not can_open(id):
			sfx("locked")
			show_status("Locked. You need the " + house.doors[id].lock + " key.")
		elif door.open and Vector2(player.position.x - door.mid.x, player.position.z - door.mid.z).length() < 1.2:
			show_status("Step out of the doorway to close it.")
		else:
			set_door(id, not door.open, player.position)
	elif target.is_in_group("game_exit"):
		if "EXIT" in keys:
			use("exit", 0)
		else:
			sfx("locked")
			show_status("The exit is locked.")
	elif target.is_in_group("phone"):
		if phone_ring.playing:
			phone_ring.stop()
			show_status("A voice whispers: 'The red key is in the drawer... in this room.'", 6.0)
		else:
			show_status("The line is dead.")

func use(kind: String, id: int):
	if kind == "exit":
		if won:
			return
		won = true
		game_finished = true
		sfx("win")
		show_end_screen("GAME COMPLETE", "You escaped the haunted house!")
	elif not used.has(id):
		used[id] = true
		open_spot(id)

func show_hanuman(spot: Dictionary):
	doll = Node3D.new()
	doll.position = spot.pos + Vector3(0, 0.66, 0.55)
	spot.parent.add_child(doll)
	var model: Node3D = load("res://models/hanuman.glb").instantiate()
	model.scale *= 0.25
	doll.add_child(model)
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine.albedo_color = Color(1.0, 0.65, 0.15, 0.25)
	for m in model.find_children("*", "MeshInstance3D", true, false):
		m.material_overlay = shine
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.25)
	light.light_energy = 2.5
	light.omni_range = 3.0
	light.position = Vector3(0, 0.3, 0.4)
	doll.add_child(light)
	doll.create_tween().set_loops().tween_property(light, "light_energy", 1.0, 0.8).from(2.5)
	show_status("Hanuman! Press USE again to take him.", 6.0)

func _hanuman_protection_duration() -> float:
	if is_instance_valid(chant) and chant.stream != null:
		var length := chant.stream.get_length()
		if length > 0.0:
			return length
	return 15.0

func take_hanuman():
	start_hanuman_protection(_hanuman_protection_duration())

func start_hanuman_protection(seconds: float):
	if blessed or seconds <= 0.0:
		return
	blessed = true
	protection_left = seconds
	protection_given = true
	protection_displayed_seconds = ceili(protection_left)
	drawer_label.visible = false
	drawer_spot = -1
	if is_instance_valid(doll):
		doll.queue_free()
		doll = null
	update_keys()
	if is_instance_valid(audio_manager) and is_instance_valid(audio_manager.ambience_player):
		audio_manager.ambience_player.stream_paused = true
	if is_instance_valid(chant):
		chant.stop()
		chant.play()
	show_status("You are under Hanuman’s protection. The spirit cannot harm or kill you while this protection lasts.", 8.0)

func end_hanuman_protection():
	if not blessed:
		return
	blessed = false
	protection_left = 0.0
	protection_displayed_seconds = -1
	if is_instance_valid(chant):
		chant.stop()
	if is_instance_valid(audio_manager) and is_instance_valid(audio_manager.ambience_player):
		audio_manager.ambience_player.stream_paused = false
	update_keys()
	show_status("Hanuman’s protection has ended. The spirit can hunt you again.", 6.0)

# ----- Ghost warning and catching -----

func warn(seconds := GhostScript.WARNING):
	warning_left = seconds
	glitch.play()

func stop_warning():
	warning_left = 0.0
	glitch.stop()
	warn_label.text = ""
	restore_lamp()

func restore_lamp():
	if blink_cell != null:
		lamps[blink_cell][0].light_energy = 1.15
		lamps[blink_cell][1].emission_energy_multiplier = 1.0
		blink_cell = null
	player.flashlight.light_energy = 3.4

func blink(delta: float):
	warning_left -= delta
	if warning_left <= 0.0:
		stop_warning()
		return
	warn_label.text = "SHE IS COMING... %d" % ceili(warning_left)
	var cell := house.cell_of(Vector3(player.position.x, player_floor() * House.FH, player.position.z))
	if cell != blink_cell:
		restore_lamp()
		blink_cell = cell
	var level := int(GLITCH.substr(int(glitch.get_playback_position() * 20.0) % GLITCH.length(), 1))
	var on := level >= 3 and Time.get_ticks_msec() % 110 < 60
	lamps[cell][0].light_energy = 0.8 + level * 0.2 if on else 0.02
	lamps[cell][1].emission_energy_multiplier = 1.5 if on else 0.0
	player.flashlight.light_energy = 3.4 if on else 0.3

# Everyone she can hunt. Only the room creator needs this.
func targets() -> Array:
	var out := []
	if not game_finished:
		out.append({"pos": player.position - Vector3(0, 0.9, 0), "stance": player.stance(), "noise": player.noise_radius})
	for id in friends:
		var info: Array = friend_info.get(id, ["stand", 0.0])
		if info[0] != "dead":
			out.append({"pos": friends[id].position - Vector3(0, 0.9, 0), "stance": info[0], "noise": info[1]})
	return out

func _process(delta):
	if not is_instance_valid(player) or not is_instance_valid(ghost) or game_finished:
		return
	if blessed:
		protection_left = maxf(protection_left - delta, 0.0)
		var seconds_left := ceili(protection_left)
		if seconds_left != protection_displayed_seconds:
			protection_displayed_seconds = seconds_left
			update_keys()
		if protection_left <= 0.0:
			end_hanuman_protection()
	var f := player_floor()
	for i in floor_nodes.size():
		floor_nodes[i].visible = i - f <= 2 and f - i <= 1
	update_heartbeat()
	status_time -= delta
	status_label.visible = status_time > 0.0
	status_label.modulate.a = clampf(status_time / 0.6, 0.0, 1.0)
	close_far_text()
	if f > last_floor:
		show_status("Floor %d - find the note in a drawer near the stairs." % (f + 1))
	last_floor = f
	update_prompt()
	if ghost.visible:
		if warning_left > 0.0:
			stop_warning()
		check_caught()
	elif warning_left > 0.0:
		blink(delta)

func update_heartbeat():
	var danger := 0.0
	if ghost.visible and not blessed:
		danger = clampf(1.0 - player.position.distance_to(ghost.position) / 12.0, 0.0, 1.0)
	if danger <= 0.05:
		heartbeat.stop()
		return
	if not heartbeat.playing:
		heartbeat.play()
	heartbeat.volume_db = lerpf(-30.0, -5.0, danger)
	heartbeat.pitch_scale = lerpf(0.85, 1.35, danger)

func update_prompt():
	var from: Vector3 = player.camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - player.camera.global_transform.basis.z * 3.2)
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var text := ""
	if player.is_hidden:
		text = "USE - LEAVE HIDING PLACE"
	elif hit:
		if hit.collider.is_in_group("hide_spot"):
			text = "USE - HIDE"
		elif hit.collider.is_in_group("interactive_door"):
			text = "USE - OPEN / CLOSE DOOR"
		elif hit.collider.is_in_group("spot"):
			var id: int = hit.collider.get_meta("id")
			var item: String = spots[id].item
			text = "USE - SEARCH"
			if used.has(id):
				if has_battery(id):
					text = "USE - TAKE BATTERY"
				elif item == "hanuman" and not blessed:
					text = "USE - TAKE HANUMAN"
				elif KEY_TINT.has(item) and not taken.has(id):
					text = "USE - TAKE KEY"
				elif item.begins_with("paper"):
					text = "USE - READ NOTE"
		elif hit.collider.is_in_group("game_exit"):
			text = "USE - EXIT"
		elif hit.collider.is_in_group("phone"):
			text = "USE - PHONE"
	if hit and hit.collider.is_in_group("extra"):
		text = hit.collider.get_meta("prompt")
	prompt_label.text = text

func check_caught():
	if blessed or player.is_hidden:
		return
	var me := player.position - Vector3(0, 0.9, 0)
	if absf(me.y - ghost.position.y) > 1.2 or Vector2(me.x - ghost.position.x, me.z - ghost.position.z).length() > 1.2:
		return
	# Never through a wall or a closed door.
	var a := house.cell_of(ghost.position)
	var b := house.cell_of(Vector3(me.x, ghost.position.y, me.z))
	if a == b or (house.links.has([a, b]) and is_open(house.links[[a, b]])):
		lose_game()

func lose_game():
	game_finished = true
	stop_warning()
	player.set_physics_process(false)
	player.set_process_input(false)
	player.mobile_controls.set_enabled(false)
	var camera: Camera3D = player.camera
	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var floor_y := player.position.y - 0.9
	var scare := GhostScript.make_body(false)
	add_child(scare)
	scare.global_position = player.global_position + forward * 0.8
	scare.global_position.y = floor_y
	scare.look_at(Vector3(player.position.x, floor_y, player.position.z))
	camera.look_at(scare.global_position + Vector3(0, 1.6, 0))
	if is_host:
		ghost.leave()
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.25, 0.2)
	light.light_energy = 2.0
	light.omni_range = 2.5
	camera.add_child(light)
	var scream := AudioStreamPlayer.new()
	scream.stream = load("res://audio/ghost/scream.mp3")
	hud.add_child(scream)
	scream.play()
	horror.play("laughter")
	var shake := create_tween()
	for n in 18:
		shake.tween_property(camera, "h_offset", 0.05 if n % 2 == 0 else -0.05, 0.05)
	shake.tween_property(camera, "h_offset", 0.0, 0.05)
	await get_tree().create_timer(1.3).timeout
	show_end_screen("CAUGHT", "The spirit caught you.")

func show_end_screen(heading: String, message: String):
	var panel := ColorRect.new()
	panel.color = Color(0, 0, 0, 0.85)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(panel)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 30)
	panel.add_child(box)
	var title := Label.new()
	title.text = heading + "\n\n" + message
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	box.add_child(title)
	var again := Button.new()
	again.text = "PLAY AGAIN"
	again.custom_minimum_size = Vector2(220, 60)
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(leave_game)
	box.add_child(again)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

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
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.normal_scale = 1.4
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

func looped(path: String) -> AudioStreamMP3:
	var sound: AudioStreamMP3 = load(path)
	sound.loop = true
	return sound

func sfx(id: String):
	var p := AudioStreamPlayer.new()
	p.stream = load("res://audio/sfx/%s.wav" % id)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func create_audio():
	var audio := Node.new()
	audio.name = "AudioManager"
	audio.set_script(load("res://scripts/audio_manager.gd"))
	add_child(audio)
	audio_manager = audio

func add_shelf(pos: Vector3):
	var wood := material(Color(0.12, 0.08, 0.05), 0.8)
	for h in [0.5, 1.1, 1.7]:
		add_box(self, "shelf", pos + Vector3(0, h, 0), Vector3(1.0, 0.06, 0.35), wood, false)
		for i in range(4):
			add_box(self, "bottle", pos + Vector3(-0.33 + i * 0.22, h + 0.14, 0), Vector3(0.1, 0.2, 0.1),
				material(Color.from_hsv(0.12 * i, 0.5, 0.35), 0.2), false)

# ----- Room code multiplayer -----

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
	for child in get_children():
		if child is CanvasLayer and child.get("status_label") is Label:
			child.status_label.text = message

func _on_room_server_connected():
	if pending_room_action == "create":
		network_client.create_room()
	elif pending_room_action == "join":
		network_client.join_room(pending_room_code)

func _on_room_created(code: String):
	is_host = true
	room_code = code
	start_game()
	show_status("ROOM CREATED: " + code + "  -  share this code with friends.", 30.0)

func _on_room_joined(code: String, player_count: int):
	is_host = false
	room_code = code
	start_game()
	show_status("JOINED ROOM " + code + "  -  players: " + str(player_count) + "/4", 8.0)

func _on_room_join_failed(reason: String):
	show_menu_network_error("JOIN FAILED: " + reason)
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

# Every player repeats what they know; newer information wins.
func send_snapshot():
	var data := {"u": used.keys(), "t": taken.keys(), "k": [knock_count, knock_pos, knock_by_clown], "d": door_state, "b": blessed, "p": protection_left, "w": won,
		"s": ["dead" if game_finished else player.stance(), player.noise_radius]}
	if is_host:
		data["g"] = [ghost.visible, ghost.position, ghost.rotation.y, warning_left]
		data["c"] = [clown.visible, clown.position, clown.rotation.y]
	var packet := MAGIC.duplicate()
	packet.append_array(var_to_bytes(data))
	network_client.submit_voice_packet.rpc_id(1, packet)

func apply_snapshot(peer_id: int, data):
	if not data is Dictionary or not is_instance_valid(player):
		return
	friend_info[peer_id] = data.s
	for id in data.u:
		use("spot", id)
	for id in data.t:
		take_key(id)
	if data.has("c") and not is_host:
		clown.position = data.c[1]
		clown.rotation.y = data.c[2]
		clown.set_shown(data.c[0])
		if data.k[0] > knock_count:
			knock_count = data.k[0]
			play_knock(data.k[1], data.k[2])
	for id in data.d:
		var theirs: Array = data.d[id]
		var mine: Array = door_state.get(id, [0, false, 1])
		if theirs[0] > mine[0] or (theirs[0] == mine[0] and theirs[1] and not mine[1]):
			door_state[id] = theirs
			move_door(id, theirs[1], theirs[2])
	if data.has("p") and float(data["p"]) > 0.0 and not protection_given:
		start_hanuman_protection(float(data["p"]))
	elif data.b and not protection_given:
		start_hanuman_protection(_hanuman_protection_duration())
	if data.w:
		use("exit", 0)
	if data.has("g") and not is_host:
		var g: Array = data.g
		ghost.position = g[1]
		ghost.rotation.y = g[2]
		ghost.set_shown(g[0])
		if g[3] > 0.0 and warning_left <= 0.0 and not game_finished:
			warn(g[3])

# ----- Voice chat -----

func setup_voice_capture() -> void:
	if OS.has_feature("android"):
		OS.request_permission("RECORD_AUDIO")

	var bus_index := AudioServer.get_bus_index("VoiceCapture")
	if bus_index == -1:
		AudioServer.add_bus()
		bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_index, "VoiceCapture")
	# Muted, so you don't hear your own microphone.
	AudioServer.set_bus_mute(bus_index, true)

	while AudioServer.get_bus_effect_count(bus_index) > 0:
		AudioServer.remove_bus_effect(bus_index, 0)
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

	show_switch(voice_mic_button, voice_mic_enabled)


func _toggle_voice_speaker() -> void:
	voice_speaker_enabled = not voice_speaker_enabled
	show_switch(voice_speaker_button, voice_speaker_enabled)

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
	if packet.size() > 4 and packet.slice(0, 4) == MAGIC:
		apply_snapshot(peer_id, bytes_to_var(packet.slice(4)))
		return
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
	sync_timer -= delta
	if is_instance_valid(player) and network_client.in_room:
		if send_timer <= 0.0:
			send_timer = 0.05
			network_client.submit_player_state.rpc_id(1, player.global_position, player.rotation.y)
		if sync_timer <= 0.0:
			sync_timer = 0.15
			send_snapshot()
	for id in friend_targets:
		if friends.has(id):
			var target: Dictionary = friend_targets[id]
			friends[id].position = friends[id].position.lerp(target.position, minf(delta * 12.0, 1.0))
			friends[id].rotation.y = lerp_angle(friends[id].rotation.y, target.rotation, minf(delta * 12.0, 1.0))
