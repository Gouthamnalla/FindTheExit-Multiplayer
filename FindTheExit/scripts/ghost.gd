extends Node3D
# Cycle: quiet -> 15 second warning -> she walks the house -> gone.
# Only the host (or single player) runs this logic.

const WARNING := 15.0
const HUNT := 75.0

var main: Node
var house
var state := "quiet"
var timer := 45.0
var goal: Vector3i
var door_wait := 0.0
var chasing := false
var harmless := false
var visited := {}
var knocked := -1

static func make_body(is_clown: bool) -> Node3D:
	var root := Node3D.new()
	var model: Node3D = load("res://models/clown.glb" if is_clown else "res://models/spirit.glb").instantiate()
	var turn := Node3D.new()
	turn.rotation.y = PI if is_clown else PI / 2.0  # the face must point to -Z, the walking direction
	root.add_child(turn)
	turn.add_child(model)
	var box := AABB()
	var first := true
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = m
		while n != turn:
			xf = n.transform * xf
			n = n.get_parent()
		var part: AABB = xf * m.get_aabb()
		box = part if first else box.merge(part)
		first = false
	var factor := 1.85 / box.size.y
	model.scale *= factor
	model.position = (model.position - Vector3(box.get_center().x, box.position.y, box.get_center().z)) * factor
	return root

func _ready():
	add_child(make_body(harmless))
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, 1.6, -0.8)
	glow.light_color = Color(0.55, 0.65, 0.9)
	glow.light_energy = 0.6
	glow.omni_range = 2.5
	add_child(glow)
	var whisper := AudioStreamPlayer3D.new()
	whisper.name = "Whisper"
	if harmless:
		var laugh: AudioStreamWAV = load("res://audio/new/giggle.wav")
		laugh.loop_mode = AudioStreamWAV.LOOP_FORWARD
		laugh.loop_end = int(laugh.get_length() * laugh.mix_rate)
		whisper.stream = laugh
		whisper.volume_db = -8.0
	else:
		var s: AudioStreamMP3 = load("res://audio/ghost/whisper.mp3")
		s.loop = true
		whisper.stream = s
	whisper.max_distance = 16.0
	add_child(whisper)
	set_shown(false)

func set_shown(on: bool):
	if on == visible:
		return
	visible = on
	if on:
		$Whisper.play()
	else:
		$Whisper.stop()

func leave():
	set_shown(false)
	state = "quiet"
	timer = randf_range(35.0, 60.0)

func _process(delta):
	if main == null or not main.is_host or main.won or (main.game_finished and not main.network_client.in_room):
		return
	timer -= delta
	if state == "quiet" and timer <= 0.0 and harmless:
		appear()
	elif state == "quiet" and timer <= 0.0:
		state = "warning"
		timer = WARNING
		main.warn()
	elif state == "warning" and timer <= 0.0:
		appear()
	elif state == "hunt":
		hunt(delta)

func usable(door: int) -> bool:
	return door < 0 or main.can_open(door)

func appear():
	var everyone: Array = main.targets()
	if everyone.is_empty():
		leave()
		return
	var target: Dictionary = everyone.pick_random()
	var here: Vector3i = house.cell_of(target.pos)
	var spots := []
	for c in house.rooms:
		if c.z == here.z and house.path(c, here, usable).size() >= 2:
			spots.append(c)
	if spots.is_empty():
		leave()
		return
	spots.sort_custom(func(a, b): return house.path(a, here, usable).size() < house.path(b, here, usable).size())
	var start: Vector3i = spots[spots.size() - 1] if harmless else spots[0]
	global_position = house.center(start)
	visited.clear()
	knocked = -1
	goal = next_room(house.cell_of(global_position))
	if not harmless:
		goal = here
	state = "hunt"
	timer = HUNT
	chasing = false
	set_shown(true)

# Patrols every room on the floor in turn. The ghost takes the nearest room not yet
# visited, the clown the farthest, so they go different ways.
func next_room(here: Vector3i) -> Vector3i:
	visited[here] = true
	var other: Node3D = main.clown if not harmless else main.ghost
	var avoid = house.cell_of(other.global_position) if other and other.visible else null
	var reachable := []
	for c in house.rooms:
		if c.z == here.z and c != here and c != avoid and not house.path(here, c, usable).is_empty():
			reachable.append(c)
	var fresh := reachable.filter(func(c): return not visited.has(c))
	if fresh.is_empty():
		visited.clear()
		fresh = reachable
	if fresh.is_empty():
		return here
	fresh.sort_custom(func(a, b): return house.path(here, a, usable).size() < house.path(here, b, usable).size())
	return fresh[fresh.size() - 1] if harmless else fresh[0]

func hunt(delta):
	var here: Vector3i = house.cell_of(global_position)
	# Look for someone she can actually see.
	var seen = null
	for t in ([] if harmless else main.targets()):
		var c: Vector3i = house.cell_of(t.pos)
		if c.z != here.z or t.stance == "hidden":
			continue
		var d: float = global_position.distance_to(t.pos)
		var open_next: bool = house.links.has([here, c]) and main.is_open(house.links[[here, c]])
		if (c == here and (t.stance != "prone" or d < 2.0)) or (open_next and t.stance == "stand"):
			seen = t
			break
	chasing = seen != null
	if not seen and not harmless:
		# Running can be heard nearby.
		for t in main.targets():
			var c: Vector3i = house.cell_of(t.pos)
			if c.z == here.z and t.noise >= 18.0 and global_position.distance_to(t.pos) < 9.0:
				goal = c
	if seen:
		goal = house.cell_of(seen.pos)
		timer = maxf(timer, 6.0)
	elif timer <= 0.0:
		leave()
		return
	if main.blessed and not harmless:
		for t in main.targets():
			if global_position.distance_to(t.pos) < 3.5:
				leave()
				return
	var speed := 2.7 if chasing else 1.6
	var to: Vector3
	if here == goal:
		if seen:
			to = seen.pos
		else:
			to = house.center(here)
			if global_position.distance_to(to) < 0.3:
				goal = next_room(here)
	else:
		var route: Array = house.path(here, goal, usable)
		if route.is_empty():
			goal = here
			return
		var step: Vector3i = route[0]
		var a: Vector3 = house.center(here)
		var b: Vector3 = house.center(step)
		var doorway := (a + b) * 0.5
		var off := absf(global_position.z - doorway.z) if here.y == step.y else absf(global_position.x - doorway.x)
		to = a if off > 0.4 else b
		var door: int = house.links[[here, step]]
		# Knock first, wait, then open. Nobody walks through a closed door.
		if door >= 0 and off <= 0.4 and global_position.distance_to(doorway) < 1.3:
			if knocked != door:
				knocked = door
				door_wait = 1.8
				main.knock(doorway, harmless)
			elif door_wait <= 0.0 and not main.is_open(door):
				main.set_door(door, true, global_position)
				door_wait = 0.8
	to.y = house.center(here).y
	if door_wait > 0.0:
		door_wait -= delta
		return
	if global_position.distance_to(to) > 0.05:
		look_at(to)
		global_position = global_position.move_toward(to, speed * delta)
