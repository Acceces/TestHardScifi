class_name CameraGrade
extends CanvasLayer
## Shows the post-processing preset's name for a moment when F2 changes it (docs/visual_style.md).
## (Film grain and vignette were removed 2026-12-09, user: "remove the on screen CRT effects"; the
## colour-fringing pass went with the experimental presets the same day.)

var _label: Label
var _label_t := 0.0


func _ready() -> void:
	layer = 0
	_label = UiStyle.caps_label("", 12, UiStyle.ACCENT_TEXT)
	_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_label.offset_top = 90
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.modulate.a = 0.0
	add_child(_label)


## The preset's name, top centre, for 2 s.
func show_name(text: String) -> void:
	_label.text = text
	_label_t = 2.0


func _process(delta: float) -> void:
	_label_t = maxf(_label_t - delta, 0.0)
	_label.modulate.a = clampf(_label_t / 0.4, 0.0, 1.0)
