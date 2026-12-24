import glob, os, shutil, sys

os.chdir(os.path.dirname(os.path.abspath(__file__)))
if not os.path.exists("project.godot"):
    sys.exit("Put add_assets.py inside the FindTheExit folder.")

files = {"models/ghost.glb": "ghost-woman-in-white-dress.glb",
         "audio/steps.mp3": "*footsteps-walking-boots*.mp3",
         "audio/creak.mp3": "*door-creak*.mp3",
         "audio/music.mp3": "*horror-ambient*.mp3",
         "audio/whisper.mp3": "*ghost-whispers*.mp3",
         "audio/scream.mp3": "*horror-ghost-sound*.mp3"}
for target, pattern in files.items():
    found = glob.glob("../new_assets/" + pattern)
    if not found:
        sys.exit("Missing in new_assets: " + pattern)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    shutil.copy(found[0], target)

def edit(path, start, end, new):
    s = open(path).read()
    i = s.index(start)
    j = s.index(end, i) if end else len(s)
    if not os.path.exists(path + ".before_assets"):
        open(path + ".before_assets", "w").write(s)
    open(path, "w").write(s[:i] + new + s[j:])

def looped(path):
    s = open(path).read()
    if "func looped(" not in s:
        open(path, "a").write('''
func looped(path: String) -> AudioStreamMP3:
    var sound: AudioStreamMP3 = load(path)
    sound.loop = true
    return sound
''')

edit("scripts/main.gd", "func create_ghost():", "func create_audio():", '''func create_ghost():
    ghost = Node3D.new()
    ghost.name = "FemaleSpirit"
    ghost.position = maze.center(Maze.GHOST) + Vector3(0, 0.1, 0)
    add_child(ghost)
    ghost_visual = Node3D.new()
    ghost.add_child(ghost_visual)

    var model: Node3D = load("res://models/ghost.glb").instantiate()
    ghost_visual.add_child(model)

    # Scale the model to adult height and stand it on the floor.
    var box := AABB()
    var first := true
    for mesh in model.find_children("*", "MeshInstance3D", true, false):
        var part: AABB = ghost_visual.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
        box = part if first else box.merge(part)
        first = false
    var factor := 1.9 / maxf(box.size.y, 0.001)
    var middle := box.get_center()
    model.scale *= factor
    model.position = (model.position - Vector3(middle.x, box.position.y, middle.z)) * factor
    ghost_visual.rotation.y = PI

    var glow := OmniLight3D.new()
    glow.position = Vector3(0, 1.6, -0.7)
    glow.light_color = Color(0.55, 0.65, 0.9)
    glow.light_energy = 0.7
    glow.omni_range = 3.0
    ghost.add_child(glow)

    var whisper := AudioStreamPlayer3D.new()
    whisper.stream = looped("res://audio/whisper.mp3")
    whisper.max_distance = 16.0
    whisper.unit_size = 3.0
    ghost.add_child(whisper)
    whisper.play()

''')
looped("scripts/main.gd")

s = open("scripts/main.gd").read()
if "audio/scream.mp3" not in s:
    s = s.replace('    show_end_screen("CAUGHT"', '''    var scream := AudioStreamPlayer.new()
    scream.stream = load("res://audio/scream.mp3")
    hud.add_child(scream)
    scream.play()
    show_end_screen("CAUGHT"''', 1)
    open("scripts/main.gd", "w").write(s)

edit("scripts/player.gd", "func update_footsteps(", None, '''func update_footsteps(_delta: float, moving: bool, running: bool):
    if steps == null:
        steps = AudioStreamPlayer.new()
        steps.stream = looped("res://audio/steps.mp3")
        steps.volume_db = -6.0
        add_child(steps)
        steps.play()
    steps.stream_paused = not (moving and is_on_floor())
    steps.pitch_scale = 1.35 if running else (0.8 if is_crouching else 1.0)
''')
s = open("scripts/player.gd").read()
if "var steps:" not in s:
    open("scripts/player.gd", "w").write(s.replace("var gravity", "var steps: AudioStreamPlayer\nvar gravity", 1))
looped("scripts/player.gd")

s = open("scripts/audio_manager.gd").read()
s = s.replace("res://audio/door_creak.wav", "res://audio/creak.mp3")
s = s.replace('load("res://audio/mansion_ambience.wav")', 'load("res://audio/music.mp3")')
s = s.replace("if ambience is AudioStreamWAV:", "if ambience is AudioStreamMP3:")
s = s.replace("ambience.loop_mode = AudioStreamWAV.LOOP_FORWARD", "ambience.loop = true")
s = s.replace("-20.0", "-12.0")
open("scripts/audio_manager.gd", "w").write(s)
print("Ghost and sounds added")
