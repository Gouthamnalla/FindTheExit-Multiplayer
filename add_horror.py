import os, sys

os.chdir(os.path.dirname(os.path.abspath(__file__)))
if os.path.isdir("FindTheExit"):
    os.chdir("FindTheExit")
if not os.path.exists("project.godot"):
    sys.exit("Put add_horror.py in the project or repository folder.")

open("scripts/atmosphere.gd", "w").write('''extends Node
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
''')

s = open("scripts/main.gd").read()
if "atmosphere.gd" not in s:
    open("scripts/main.gd.before_horror", "w").write(s)
    s = s.replace('''    var quality := Node.new()''', '''    var mood := Node.new()
    mood.set_script(load("res://scripts/atmosphere.gd"))
    add_child(mood)

    var quality := Node.new()''', 1)

    i = s.index("func lose_game():")
    j = s.index("func show_end_screen(", i)
    s = s[:i] + '''func lose_game():
    if game_finished:
        return
    game_finished = true
    player.set_physics_process(false)
    player.set_process_input(false)
    player.mobile_controls.set_process_input(false)

    # Jump scare: she appears right in front of your face.
    var camera: Camera3D = player.camera
    var forward := -camera.global_transform.basis.z
    forward.y = 0.0
    forward = forward.normalized()
    ghost.global_position = player.global_position + forward * 0.8
    ghost.global_position.y = 0.1
    ghost.look_at(Vector3(player.global_position.x, 0.1, player.global_position.z))
    camera.look_at(ghost.global_position + Vector3(0, 1.6, 0))

    var light := OmniLight3D.new()
    light.light_color = Color(1.0, 0.25, 0.2)
    light.light_energy = 2.0
    light.omni_range = 2.5
    camera.add_child(light)

    var scream := AudioStreamPlayer.new()
    scream.stream = load("res://audio/scream.mp3")
    scream.volume_db = 3.0
    hud.add_child(scream)
    scream.play()

    var shake := create_tween()
    for n in range(18):
        shake.tween_property(camera, "h_offset", 0.05 if n % 2 == 0 else -0.05, 0.05)
    shake.tween_property(camera, "h_offset", 0.0, 0.05)
    await get_tree().create_timer(1.3).timeout
    show_end_screen("CAUGHT", "The spirit caught you.")

''' + s[j:]

    i = s.index("func show_end_screen(")
    j = s.index("\nfunc ", i + 10)
    part = s[i:j].rstrip().replace('\\n\\nRestart the game to try again.', '')
    part += '''

    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    var again := Button.new()
    again.text = "PLAY AGAIN"
    again.add_theme_font_size_override("font_size", 24)
    again.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    again.position += Vector2(-110, 110)
    again.size = Vector2(220, 60)
    again.pressed.connect(func(): get_tree().reload_current_scene())
    panel.add_child(again)
'''
    s = s[:i] + part + s[j:]
    open("scripts/main.gd", "w").write(s)
print("Horror update added")
