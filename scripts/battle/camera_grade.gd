class_name CameraGrade
extends CanvasLayer
## Film-camera finish over the 3D view (below the HUD): animated grain and a vignette that
## darkens the frame edges. Part of the look in docs/visual_style.md.

const SHADER := """
shader_type canvas_item;
uniform float grain = 0.045;
uniform float vignette = 0.55;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	// Vignette: transparent in the middle, darkening toward the corners.
	vec2 d = (uv - 0.5) * vec2(1.0, 0.75);
	float v = smoothstep(0.25, 0.75, length(d)) * vignette;
	// Grain: per-pixel noise, re-rolled ~24 times a second like film.
	float t = floor(TIME * 24.0);
	float n = hash(floor(FRAGCOORD.xy) + t * 17.0) - 0.5;
	vec3 col = vec3(0.5 + n);
	// Darken by the vignette, then a faint neutral noise layer.
	COLOR = vec4(mix(vec3(0.0), col, grain / max(grain + v, 0.0001)), v + grain);
}
"""

var _rect: ColorRect


func _ready() -> void:
	layer = 0
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_rect.material = mat
	add_child(_rect)
