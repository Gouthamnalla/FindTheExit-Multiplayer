extends Node
# Every scare sound, each tied to something you can see in the game.

const DIR := "res://audio/horror/"
const CHAIR_EVERY := 90.0
const LAMP := 1.15

var main: Node
var chair_timer := CHAIR_EVERY
var event_timer := 20.0
var mirror_wait := 10.0
var bag: Array = []
var current: Node            # the random sound now playing
var lit_cell = null          # room whose lamp follows that sound
var steps: AudioStreamPlayer
var bus := 0

func _ready():
	bus = AudioServer.get_bus_index("Scare")
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Scare")
	steps = AudioStreamPlayer.new()
	var s: AudioStreamMP3 = load(DIR + "steps.mp3")
	s.loop = true
	steps.stream = s
	add_child(steps)
	# Background music: the church bell.
	var music: AudioStreamPlayer = main.audio_manager.ambience_player
	var church: AudioStreamMP3 = load(DIR + "church_bell.mp3")
	church.loop = true
	music.stream = church
	music.volume_db = -14.0
	music.play()

func play(sound: String, at = null, volume := 0.0, to_bus := "Master") -> Node:
	var p: Node
	if at == null:
		p = AudioStreamPlayer.new()
	else:
		p = AudioStreamPlayer3D.new()
		p.max_distance = 30.0
		p.unit_size = 8.0
	p.stream = load(DIR + sound + ".mp3")
	p.volume_db = volume
	p.bus = to_bus
	add_child(p)
	if at != null:
		p.global_position = at
	p.play()
	p.finished.connect(p.queue_free)
	return p

func _process(delta):
	var player: Node3D = main.player
	if main.game_finished:
		steps.stop()
		end_event()
		return
	footsteps(delta)
	chair_timer -= delta
	if chair_timer <= 0.0:
		chair_timer = CHAIR_EVERY
		move_chair()
	mirror_wait -= delta
	if mirror_wait <= 0.0:
		watch_mirrors(player)
	# One random sound at a time, never over the warning or the chant.
	var busy: bool = main.warning_left > 0.0 or main.chant.playing or steps.playing
	if is_instance_valid(current) and current.playing:
		if busy:
			end_event()
		else:
			flicker()
		return
	if lit_cell != null:
		end_event()
	event_timer -= delta
	if event_timer <= 0.0 and not busy:
		event_timer = randf_range(20.0, 40.0)
		random_event()

# Her footsteps get louder as she comes closer.
func footsteps(delta: float):
	var ghost: Node3D = main.ghost
	var d: float = main.player.position.distance_to(ghost.position)
	var near := ghost.visible and d < 11.0 and absf(main.player.position.y - 0.9 - ghost.position.y) < 2.0
	if near:
		if not steps.playing:
			steps.volume_db = -30.0
			steps.play()
		steps.volume_db = move_toward(steps.volume_db, lerpf(2.0, -18.0, clampf((d - 2.0) / 9.0, 0.0, 1.0)), 40.0 * delta)
	elif steps.playing:
		steps.volume_db -= 30.0 * delta
		if steps.volume_db < -35.0:
			steps.stop()

# A nearby chair scrapes across the floor in time with the sound.
func move_chair():
	var player: Node3D = main.player
	var best: Node3D = null
	for chair in get_tree().get_nodes_in_group("chair"):
		if absf(chair.global_position.y - (player.position.y - 0.9)) < 1.0:
			if best == null or chair.global_position.distance_to(player.position) < best.global_position.distance_to(player.position):
				best = chair
	if best == null or best.global_position.distance_to(player.position) > 9.0:
		play("chair", player.global_position + player.global_transform.basis.z * 2.0, 4.0)
		return
	play("chair", best.global_position, 4.0)
	var home: Vector3 = best.get_meta("home", best.position)
	best.set_meta("home", home)
	var away := home + Vector3(-signf(home.x - main.house.center(main.house.cell_of(home)).x) * 0.45, 0, 0)
	var target := away if best.position.distance_to(home) < 0.1 else home
	var start := best.position
	var t := best.create_tween()
	# Timed to the three scrapes in the recording.
	t.tween_interval(0.7)
	t.tween_property(best, "position", start.lerp(target, 0.35), 0.8)
	t.tween_interval(0.9)
	t.tween_property(best, "position", start.lerp(target, 0.9), 1.6)
	t.tween_interval(1.25)
	t.tween_property(best, "position", target, 0.2)

func watch_mirrors(player: Node3D):
	var camera: Camera3D = player.camera
	for mirror in get_tree().get_nodes_in_group("mirror"):
		var at: Vector3 = mirror.global_position + Vector3(0, 0.8, 0)
		var to := at - camera.global_position
		if to.length() > 3.0 or absf(to.y) > 1.5:
			continue
		if main.house.cell_of(mirror.global_position) != main.house.cell_of(player.position - Vector3(0, 0.9, 0)):
			continue
		if (-camera.global_transform.basis.z).dot(to.normalized()) < 0.75:
			continue
		i_see_you(at)

func i_see_you(at: Vector3):
	mirror_wait = 60.0
	play("i_see_you", at, 4.0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.05, 0.02)
	light.omni_range = 3.0
	add_child(light)
	light.global_position = at + Vector3(0.4, 0, 0.2)
	var t := light.create_tween()
	for i in 8:
		t.tween_property(light, "light_energy", 3.0, 0.3)
		t.tween_property(light, "light_energy", 0.2, 0.5)
	t.tween_callback(light.queue_free)

func random_event():
	if bag.is_empty():
		bag = ["bells", "music_box", "baby_cry", "crying"]
		bag.shuffle()
	var sound: String = bag.pop_back()
	var house = main.house
	var here: Vector3i = house.cell_of(main.player.position - Vector3(0, 0.9, 0))
	var rooms: Array = house.rooms.keys().filter(func(c): return c.z == here.z and c != here and house.rooms[c] != "Stairs")
	rooms.sort_custom(func(a, b): return house.center(a).distance_to(house.center(here)) < house.center(b).distance_to(house.center(here)))
	var cell: Vector3i = rooms[randi() % 4]
	if sound == "crying":
		for c in rooms:
			if house.rooms[c] == "Bathroom":
				cell = c
				break
	elif sound == "music_box":
		# It comes from the scary doll's drawer.
		for spot in main.spots:
			if spot.item == "doll" and house.cell_of(spot.pos).z == here.z:
				cell = house.cell_of(spot.pos)
	if sound == "bells":
		lit_cell = here
		current = play(sound, null, -4.0, "Scare")
	else:
		lit_cell = cell
		current = play(sound, house.center(cell) + Vector3(0, 1.2, 0), 2.0, "Scare")

# The lamp where the sound comes from rises and falls with its loudness.
func flicker():
	if lit_cell == null:
		return
	var level := clampf((AudioServer.get_bus_peak_volume_left_db(bus, 0) + 40.0) / 35.0, 0.0, 1.0)
	main.lamps[lit_cell][0].light_energy = lerpf(0.25, 1.8, level)
	main.lamps[lit_cell][1].emission_energy_multiplier = lerpf(0.1, 1.8, level)

func end_event():
	if is_instance_valid(current):
		current.queue_free()
	current = null
	if lit_cell != null:
		main.lamps[lit_cell][0].light_energy = LAMP
		main.lamps[lit_cell][1].emission_energy_multiplier = 1.0
		lit_cell = null
