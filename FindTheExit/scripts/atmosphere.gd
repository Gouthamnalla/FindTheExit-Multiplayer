extends Node
# Darkness, fog and flickering lamps.

var lamps := []
var timer := 0.0
var rng := RandomNumberGenerator.new()

func _ready():
    for child in get_parent().get_children():
        if child is WorldEnvironment:
            var env: Environment = child.environment
            env.background_mode = Environment.BG_COLOR
            env.ambient_light_energy = 0.22
            env.fog_light_color = Color(0.015, 0.018, 0.025)
            env.fog_density = 0.035
        elif child is DirectionalLight3D:
            child.visible = false
        elif child is OmniLight3D:
            child.light_energy = 0.7
            lamps.append(child)

func _process(delta):
    timer -= delta
    if timer > 0.0 or lamps.is_empty():
        return
    timer = rng.randf_range(0.05, 0.25)
    for lamp in lamps:
        var roll := rng.randf()
        lamp.light_energy = 0.05 if roll < 0.04 else (0.4 if roll < 0.1 else 0.7)
