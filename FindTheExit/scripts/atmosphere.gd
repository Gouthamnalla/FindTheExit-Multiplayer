extends Node

var lamps: Array[OmniLight3D] = []
var active_lamp: OmniLight3D = null
var timer := 2.0
var rng := RandomNumberGenerator.new()

func _ready():
    rng.randomize()

    for child in get_parent().get_children():
        if child is WorldEnvironment:
            var env: Environment = child.environment
            env.ambient_light_energy = 0.32
            env.fog_enabled = true
            env.fog_light_color = Color(0.035, 0.04, 0.055)
            env.fog_density = 0.012

        elif child is OmniLight3D:
            lamps.append(child)

func _process(delta):
    timer -= delta
    if timer > 0.0 or lamps.is_empty():
        return

    if is_instance_valid(active_lamp):
        active_lamp.light_energy = 0.9
        active_lamp = null
        timer = rng.randf_range(2.0, 5.0)
    else:
        active_lamp = lamps[rng.randi_range(0, lamps.size() - 1)]
        active_lamp.light_energy = rng.randf_range(0.2, 0.45)
        timer = rng.randf_range(0.12, 0.25)
