extends Node
# Film grain, dark corners and dust in the torch beam.

const SHADER := """
shader_type canvas_item;
void fragment() {
	vec2 p = UV - 0.5;
	float edge = smoothstep(0.32, 0.78, length(p));
	float grain = fract(sin(dot(FRAGCOORD.xy + floor(TIME * 24.0) * 7.3, vec2(12.9898, 78.233))) * 43758.5453);
	COLOR = vec4(vec3(grain * 0.12) * (1.0 - edge), edge * 0.7 + 0.035);
}
"""

func setup(camera: Camera3D):
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var screen := ColorRect.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	screen.material = mat
	layer.add_child(screen)
	var dust := CPUParticles3D.new()
	var speck := QuadMesh.new()
	speck.size = Vector2(0.006, 0.006)
	var look := StandardMaterial3D.new()
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.9, 0.85, 0.75, 0.35)
	speck.material = look
	dust.mesh = speck
	dust.amount = 60
	dust.lifetime = 6.0
	dust.preprocess = 6.0
	dust.local_coords = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(1.6, 1.0, 1.4)
	dust.position = Vector3(0, 0, -2.0)
	dust.gravity = Vector3(0, -0.015, 0)
	dust.initial_velocity_max = 0.05
	dust.spread = 180.0
	camera.add_child(dust)
