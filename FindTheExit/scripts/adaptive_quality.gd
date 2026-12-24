extends Node
# Lowers 3D resolution, then shadows, to hold close to 60 FPS.

var timer := -3.0

func _ready():
	Engine.max_fps = 60

func _process(delta):
	timer += delta
	if timer < 2.0:
		return
	timer = 0.0
	var view := get_viewport()
	var fps := Engine.get_frames_per_second()
	if fps < 52:
		if view.scaling_3d_scale > 0.65:
			view.scaling_3d_scale -= 0.1
		else:
			set_shadows(false)
	elif fps >= 58 and view.scaling_3d_scale < 1.0:
		view.scaling_3d_scale = minf(1.0, view.scaling_3d_scale + 0.05)

func set_shadows(enabled: bool):
	for light in get_parent().find_children("*", "Light3D", true, false):
		if light is SpotLight3D or light is DirectionalLight3D:
			light.shadow_enabled = enabled
