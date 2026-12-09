class_name CameraGrade
extends CanvasLayer
## Screen overlay over the 3D view (below the HUD): optional chromatic aberration (colour fringing
## toward the edges) from the PostFx preset (F2), and the preset's name for a moment when it changes.
## The film grain and vignette were removed 2026-12-09 (user: "remove the on screen CRT effects";
## the grain's hash also drew diagonal hatching across the screen).

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float chroma = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = (uv - 0.5) * vec2(1.0, 0.75);
	// Chromatic aberration: red and blue pulled apart along the radius, stronger at the edges.
	vec2 off = (uv - 0.5) * chroma * (0.5 + 2.0 * dot(d, d));
	vec3 col = vec3(texture(screen_tex, uv + off).r, texture(screen_tex, uv).g, texture(screen_tex, uv - off).b);
	COLOR = vec4(col, 1.0);
}
"""

var _rect: ColorRect
var _mat: ShaderMaterial
var _label: Label
var _label_t := 0.0


func _ready() -> void:
	layer = 0
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_rect.material = _mat
	add_child(_rect)
	_label = UiStyle.caps_label("", 12, UiStyle.ACCENT_TEXT)
	_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_label.offset_top = 90
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.modulate.a = 0.0
	add_child(_label)


func set_params(chroma: float) -> void:
	_mat.set_shader_parameter("chroma", chroma)
	# Nothing to do without fringing: skip the full-screen pass.
	_rect.visible = chroma > 0.0


## The preset's name, top centre, for 2 s.
func show_name(text: String) -> void:
	_label.text = text
	_label_t = 2.0


func _process(delta: float) -> void:
	_label_t = maxf(_label_t - delta, 0.0)
	_label.modulate.a = clampf(_label_t / 0.4, 0.0, 1.0)
