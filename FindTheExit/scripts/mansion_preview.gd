extends Node3D

func _ready():
	var mansion_script = load("res://scripts/mansion_generator.gd")
	var mansion = Node3D.new()
	mansion.set_script(mansion_script)
	mansion.name = "Mansion"
	mansion.generate_floor_count = 4
	mansion.generate_roof = true
	add_child(mansion)

	mansion.get_node("MansionRoof").visible = false

	for floor_index in range(1, 4):
		var front_wall = mansion.get_node_or_null("FrontWall_%d" % floor_index)
		if front_wall:
			front_wall.visible = false

	var camera = Camera3D.new()
	camera.name = "PreviewCamera"
	camera.position = Vector3(24, 18, 32)
	camera.fov = 55.0
	camera.look_at(Vector3(0, 7, 0), Vector3.UP)
	add_child(camera)
	camera.current = true

	# Cold moonlight.
	var moon = DirectionalLight3D.new()
	moon.name = "Moonlight"
	moon.rotation_degrees = Vector3(-48, -32, 0)
	moon.light_color = Color(0.48, 0.62, 0.95)
	moon.light_energy = 0.65
	moon.shadow_enabled = true
	add_child(moon)

	# Night environment.
	var world = WorldEnvironment.new()
	var environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.008, 0.012, 0.025)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.25, 0.32, 0.48)
	environment.ambient_light_energy = 0.42

	# Cinematic fog.
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.12, 0.17, 0.28)
	environment.fog_density = 0.012
	environment.fog_sky_affect = 0.0

	# Subtle glow and filmic colour.
	environment.glow_enabled = true
	environment.glow_intensity = 0.45
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	world.environment = environment
	add_child(world)
