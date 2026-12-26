extends Node

var timer := 0.0
var shadow_lights: Array[Light3D] = []
var shadows_disabled := false

func _ready():
    Engine.max_fps = 60

    var view := get_viewport()
    view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
    view.msaa_3d = Viewport.MSAA_2X
    view.scaling_3d_scale = 1.0

    for light in get_parent().find_children("*", "Light3D", true, false):
        if light is Light3D and light.shadow_enabled:
            shadow_lights.append(light)

func _process(delta):
    timer += delta
    if timer < 2.0:
        return
    timer = 0.0

    var view := get_viewport()
    var fps := Engine.get_frames_per_second()

    if fps < 48:
        view.scaling_3d_scale = maxf(0.7, view.scaling_3d_scale - 0.1)
        if view.scaling_3d_scale <= 0.7:
            set_shadows(false)
            view.msaa_3d = Viewport.MSAA_DISABLED

    elif fps >= 58:
        if shadows_disabled:
            set_shadows(true)
            view.msaa_3d = Viewport.MSAA_2X
        view.scaling_3d_scale = minf(1.0, view.scaling_3d_scale + 0.05)

func set_shadows(enabled: bool):
    for light in shadow_lights:
        if is_instance_valid(light):
            light.shadow_enabled = enabled
    shadows_disabled = not enabled
