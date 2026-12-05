class_name ScreenTransition
extends CanvasLayer
## Full-screen view switch: a "signal acquired" reveal. The screen is a grid of large
## square tiles that light up from the edges inward (tiles on the moving front flicker
## as coarse jittering pixel blocks before settling); switching off runs in reverse,
## centre outward. Off takes DRAWER_TIME, on takes VIEW_SWITCH_TIME.

const TILE := 120.0
const SUB := 4  # pixel blocks per tile side on the moving front
const SPREAD := 1.3  # order values run 0..~1.3 (distance-from-edge + noise)

var _phase := ""  # "" | "off" | "on"
var _t := 0.0
var _duration := 1.0
var _midpoint: Callable
var _canvas: Control


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_canvas.draw.connect(_draw_tiles)


## Switch off, call `midpoint` (swap the view), then switch on.
func play(midpoint: Callable) -> void:
	_midpoint = midpoint
	_phase = "off"
	_t = 0.0
	_duration = UiStyle.DRAWER_TIME


## Only the "on" half, for the very first view.
func reveal() -> void:
	_phase = "on"
	_t = 0.0
	_duration = UiStyle.VIEW_SWITCH_TIME


func _process(delta: float) -> void:
	if _phase == "":
		return
	_t += delta
	if _t >= _duration:
		if _phase == "off":
			if _midpoint.is_valid():
				_midpoint.call()
			_phase = "on"
			_t = 0.0
			_duration = UiStyle.VIEW_SWITCH_TIME
		else:
			_phase = ""
	_canvas.queue_redraw()


func _draw_tiles() -> void:
	if _phase == "":
		return
	var vs := _canvas.size
	var cols := int(ceil(vs.x / TILE))
	var rows := int(ceil(vs.y / TILE))
	var half := maxf(minf(cols, rows) * 0.5, 1.0)
	var p := clampf(_t / _duration, 0.0, 1.0)
	# The front's position in "order" space.
	var front := p * SPREAD if _phase == "on" else (1.0 - p) * SPREAD
	for cy in rows:
		for cx in cols:
			var edge := float(mini(mini(cx, cols - 1 - cx), mini(cy, rows - 1 - cy)))
			var order := edge / half + _hash(cx, cy) * 0.3
			var r := Rect2(cx * TILE, cy * TILE, TILE + 1.0, TILE + 1.0)
			var dist := order - front
			if dist > 0.08:
				_canvas.draw_rect(r, UiStyle.BACKGROUND, true)
			elif dist > -0.08:
				_draw_front_tile(r, cx, cy)


## A tile on the moving front: coarse pixel blocks flickering on and off.
func _draw_front_tile(r: Rect2, cx: int, cy: int) -> void:
	var b := TILE / SUB
	var frame := Engine.get_process_frames()
	for sy in SUB:
		for sx in SUB:
			var h := _hash(cx * SUB + sx + frame * 7, cy * SUB + sy + frame * 3)
			if h < 0.55:
				var jitter := Vector2(roundf((_hash(sx + frame, sy) - 0.5) * 6.0), 0.0)
				_canvas.draw_rect(Rect2(r.position + Vector2(sx * b, sy * b) + jitter, Vector2(b + 1.0, b + 1.0)),
					UiStyle.BACKGROUND if h < 0.45 else UiStyle.HEADER, true)


func _hash(x: int, y: int) -> float:
	return fposmod(sin(float(x) * 12.9898 + float(y) * 78.233) * 43758.5453, 1.0)
