extends Node

var ambience_player: AudioStreamPlayer
var creak_sound: AudioStream
var close_sound: AudioStream

var rng := RandomNumberGenerator.new()

func _ready():
    rng.randomize()

    ambience_player = AudioStreamPlayer.new()
    ambience_player.name = "MansionAmbience"
    add_child(ambience_player)

    var ambience = load("res://audio/music/horror_ambient.mp3")
    if ambience is AudioStreamMP3:
        ambience.loop = true
        ambience_player.stream = ambience
        ambience_player.volume_db = -12.0
        ambience_player.play()
    else:
        push_warning("Mansion ambience could not be loaded.")

    creak_sound = load("res://audio/doors/creak.mp3")
    close_sound = load("res://audio/doors/close.wav")

func play_door_creak(world_position: Vector3):
    play_3d_sound(creak_sound, world_position, -5.0)

func play_door_close(world_position: Vector3):
    play_3d_sound(close_sound, world_position, -5.0)

func play_footstep(world_position: Vector3, running: bool):
    var sound_path = "res://audio/run_footstep.wav" if running else "res://audio/footstep.wav"
    var sound = load(sound_path)
    play_3d_sound(sound, world_position, -5.0, 0.94, 1.06)

func play_3d_sound(sound: AudioStream, world_position: Vector3,
        volume_db: float = -5.0, pitch_min: float = 1.0,
        pitch_max: float = 1.0):

    if sound == null:
        push_warning("Attempted to play a missing audio file.")
        return

    var audio := AudioStreamPlayer3D.new()
    audio.stream = sound
    audio.position = world_position
    audio.volume_db = volume_db
    audio.pitch_scale = rng.randf_range(pitch_min, pitch_max)
    audio.max_distance = 22.0
    audio.unit_size = 5.0
    add_child(audio)
    audio.finished.connect(audio.queue_free)
    audio.play()
