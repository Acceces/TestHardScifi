class_name BattleCamera
extends Camera3D
## Expanse-style "long lens" chase camera. It sits far behind the player on the line
## from the target through the player, with a very narrow field of view, so the ship
## looks filmed from a distant telescope. It lags behind acceleration a little and has
## a slow handheld drift plus shake. See docs/camera.md.

var ship: Ship
## Metres from the player. Mouse wheel zooms between the limits.
var distance := 650.0
var min_distance := 250.0
var max_distance := 2500.0
## Fractions of `distance`: where the camera sits relative to the target line,
## and how far past the player it looks (pushes the player low-left in frame).
var offset_up := 0.045
var offset_right := 0.05
var look_ahead := 1.2

var _fwd := Vector3.FORWARD
var _up := Vector3.UP
var _lag_vel := Vector3.ZERO
var _lag_offset := Vector3.ZERO
var _shake := 0.0
var _t := 0.0
## Tracking: tight while locked, a smooth pan for SWITCH_TIME after the target changes.
## (A fixed slow rate made flybys lose the target for seconds; user report 2026-12-06.)
const TRACK_RATE := 30.0
const SWITCH_RATE := 5.0
const SWITCH_TIME := 0.6
var _last_target: Ship
var _switch_left := 0.0
## Camera modes (C toggles, 2026-12-06; replaced hold-C free look). LOCK: the telephoto
## chase camera on the locked target (above). FREE: the mouse moves the camera freely, the
## ship steers toward where it points (mouse-aim, PlayerController), wide adjustable view.
const LOCK_FOV := 6.5
const FREE_FOV_DEFAULT := 40.0
const FREE_FOV_MIN := 15.0
const FREE_FOV_MAX := 60.0
## FREE mode framing: closer, with the ship below the screen centre (the aim point).
const FREE_DISTANCE := 190.0
const FREE_OFFSET_UP := 0.2
const MODE_RATE := 5.0
const FOV_RATE := 6.0
const FREE_SENS := 0.0030
var free_mode := false
var free_fov := FREE_FOV_DEFAULT
var _free_fwd := Vector3.FORWARD
## 0 = LOCK framing, 1 = FREE framing (blended so switching is smooth).
var _mode_k := 0.0

## Free camera (replays, F): detached from the ship's framing and flown with W/A/S/D/E/Q, mouse
## look, Shift for 8x, wheel for speed. It moves with the CENTRE OF THE FIGHT (the midpoint of the
## living ships; the fight travels at km/s), so the offset from that point is what you fly.
const FREECAM_FOV := 55.0
const FREECAM_SENS := 0.0025
var freecam := false
var freecam_speed := 250.0
## Replay free camera field of view: Alt + wheel zooms it (2026-12-09, user; the wheel alone sets
## the fly speed).
var freecam_fov := FREECAM_FOV
var _fc_offset := Vector3.ZERO
var _fc_yaw := 0.0
var _fc_pitch := 0.0
var _fc_alive := -1


func _ready() -> void:
	fov = LOCK_FOV
	near = 1.0
	far = 200000.0


func zoom(factor: float) -> void:
	distance = clampf(distance * factor, min_distance, max_distance)


## Follow another ship (replay point of view). The view pans over like a target switch; the free
## camera keeps its world position and re-anchors to the new ship.
func set_view_ship(s: Ship) -> void:
	if s == null or s == ship:
		return
	ship = s
	_switch_left = SWITCH_TIME
	_lag_vel = s.velocity
	_lag_offset = Vector3.ZERO


func set_freecam(on: bool) -> void:
	if on == freecam:
		return
	freecam = on
	if on:
		_fc_alive = _alive_count()
		_frame_fight()
	else:
		_switch_left = SWITCH_TIME


## Entering the free camera: look at the centre of the fight from the side of the line between
## the ships (slightly above), far enough back that every living ship fits in the view with margin.
func _frame_fight() -> void:
	var c := _fight_centre()
	var span := 0.0
	var axis := Vector3.ZERO
	for s in ship.battle.ships:
		if s.alive or _alive_count() == 0:
			var d := s.global_position - c
			if d.length() > span:
				span = d.length()
				axis = d
	axis = axis.normalized() if axis.length_squared() > 1.0 else Vector3.RIGHT
	# Side-on: perpendicular to the ships' line, biased toward the current view so it isn't a
	# random flip, then raised a little.
	var side := (global_position - c) - axis * (global_position - c).dot(axis)
	if side.length_squared() < 1.0:
		side = FireControl.perpendicular(axis)
	side = (side.normalized() + Vector3.UP * 0.35).normalized()
	var aspect := get_viewport().get_visible_rect().size.aspect() if get_viewport() else 16.0 / 9.0
	var half_h := atan(tan(deg_to_rad(FREECAM_FOV * 0.5)) * aspect)
	var dist := maxf(span * 1.35 / tan(half_h), 400.0)
	_fc_offset = side * dist
	var look := -side
	_fc_yaw = atan2(-look.x, -look.z)
	_fc_pitch = asin(clampf(look.y, -1.0, 1.0))
	fov = FREECAM_FOV


## Midpoint of the living ships (all ships if none are alive).
func _fight_centre() -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for s in ship.battle.ships:
		if s.alive:
			sum += s.global_position
			n += 1
	if n == 0:
		for s in ship.battle.ships:
			sum += s.global_position
			n += 1
	return sum / maxf(float(n), 1.0)


## Largest distance of a living ship from the fight centre (0 with fewer than two alive).
func _fight_span() -> float:
	if _alive_count() < 2:
		return 0.0
	var c := _fight_centre()
	var span := 0.0
	for s in ship.battle.ships:
		if s.alive:
			span = maxf(span, s.global_position.distance_to(c))
	return span


func _alive_count() -> int:
	var n := 0
	for s in ship.battle.ships:
		if s.alive:
			n += 1
	return n


func freecam_look(rel: Vector2) -> void:
	# Scaled with the field of view (2026-12-09, user): zoomed in, the same mouse movement turns
	# the view less, so it moves the same distance on screen at any zoom.
	var k := tan(deg_to_rad(freecam_fov) * 0.5) / tan(deg_to_rad(FREECAM_FOV) * 0.5)
	_fc_yaw -= rel.x * FREECAM_SENS * k
	_fc_pitch = clampf(_fc_pitch - rel.y * FREECAM_SENS * k, -1.5, 1.5)


func freecam_zoom(factor: float) -> void:
	freecam_speed = clampf(freecam_speed / factor, 20.0, 20000.0)


func _update_freecam(dt: float) -> void:
	var b := Basis(Vector3.UP, _fc_yaw) * Basis(Vector3.RIGHT, _fc_pitch)
	var move := -b.z * Input.get_axis("thrust_back", "thrust_forward") \
		+ b.x * Input.get_axis("thrust_left", "thrust_right") \
		+ Vector3.UP * Input.get_axis("thrust_down", "thrust_up")
	var speed := freecam_speed * (8.0 if Input.is_action_pressed("main_drive") else 1.0)
	# A ship died (or the set changed): re-base so the camera doesn't jump when the centre does.
	var n := _alive_count()
	if n != _fc_alive:
		_fc_offset = global_position - _fight_centre()
		_fc_alive = n
	_fc_offset += move.limit_length(1.0) * speed * dt
	global_position = _fight_centre() + _fc_offset
	global_basis = b
	fov = lerpf(fov, freecam_fov, 1.0 - exp(-FOV_RATE * dt)) if dt > 0.0 else fov
	_fwd = -b.z
	_up = b.y


func set_free_mode(on: bool) -> void:
	if on == free_mode:
		return
	free_mode = on
	if on:
		_free_fwd = _fwd
	else:
		# Swing back to the target with the same smooth pan as a target switch.
		_switch_left = SWITCH_TIME


## Replay free camera, Alt + wheel: zoom its field of view. Uncapped (user, 2026-12-09) apart from
## what a camera can render: 1-170°.
const FREECAM_FOV_MIN := 1.0
const FREECAM_FOV_MAX := 170.0


func freecam_zoom_fov(factor: float) -> void:
	freecam_fov = clampf(freecam_fov * factor, FREECAM_FOV_MIN, FREECAM_FOV_MAX)


## FREE mode wheel: zoom the field of view.
func zoom_fov(factor: float) -> void:
	free_fov = clampf(free_fov * factor, FREE_FOV_MIN, FREE_FOV_MAX)


## World direction through the screen centre in FREE mode: where mouse-aim steers the ship.
func aim_direction() -> Vector3:
	return _free_fwd


## Point FREE mode back along `dir` (Alt released: back to the aim the ship was following).
func set_aim_direction(dir: Vector3) -> void:
	_free_fwd = dir.normalized()


## Mouse motion in FREE mode: yaw around the camera's up, pitch around its right.
func free_rotate(rel: Vector2) -> void:
	var right := _free_fwd.cross(_up).normalized()
	var f := Basis(_up, -rel.x * FREE_SENS) * Basis(right, -rel.y * FREE_SENS) * _free_fwd
	# Keep away from straight up/down so the up vector stays well defined.
	if absf(f.normalized().dot(_up)) < 0.97:
		_free_fwd = f.normalized()


func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.0)


func snap() -> void:
	_last_target = ship.target
	_fwd = _wanted_forward()
	_lag_vel = ship.velocity
	_lag_offset = Vector3.ZERO
	update_camera(0.0)


## True while the camera should look at the current target: alive, or a fresh wreck
## (PlayerController holds a destroyed target for DEATH_HOLD seconds).
func _has_view_target() -> bool:
	return ship.target != null and (ship.target.alive or ship.target.death_time >= 0.0)


func _wanted_forward() -> Vector3:
	if _has_view_target():
		var to := ship.target.global_position - ship.global_position
		if to.length_squared() > 1.0:
			return to.normalized()
	return ship.forward()


func update_camera(dt: float) -> void:
	if ship == null:
		return
	if freecam:
		_update_freecam(dt)
		return
	_t += dt
	var p := ship.global_position
	if ship.target != _last_target:
		_last_target = ship.target
		_switch_left = SWITCH_TIME
	_switch_left = maxf(_switch_left - dt, 0.0)
	var rate := lerpf(TRACK_RATE, SWITCH_RATE, _switch_left / SWITCH_TIME)
	# Aim at where the line of sight will be ~1/rate s from now: exactly cancels the steady
	# lag of exponential smoothing while the target sweeps across the sky (flybys).
	var want := _wanted_forward()
	if free_mode:
		want = _free_fwd
		rate = TRACK_RATE if _switch_left <= 0.0 else rate
	elif _has_view_target():
		var rel := ship.target.global_position - ship.global_position
		var rel_v := ship.target.velocity - ship.velocity
		var ahead := rel + rel_v / rate
		if ahead.length_squared() > 1.0 and ahead.dot(rel) > 0.0:
			want = ahead.normalized()
	_fwd = _fwd.slerp(want, 1.0 - exp(-rate * dt)).normalized() if dt > 0.0 else _fwd
	if dt > 0.0:
		fov = lerpf(fov, free_fov if free_mode else LOCK_FOV, 1.0 - exp(-FOV_RATE * dt))
		_mode_k = move_toward(_mode_k, 1.0 if free_mode else 0.0, dt * MODE_RATE * 0.5)
	var up := _up - _fwd * _up.dot(_fwd)
	if up.length_squared() < 0.01:
		up = ship.global_basis.y - _fwd * ship.global_basis.y.dot(_fwd)
	_up = up.normalized()
	var right := _fwd.cross(_up).normalized()

	# The "camera operator" tracks the ship's velocity with a delay, so hard burns make
	# the ship surge ahead / fall back in frame before the camera catches up.
	if dt > 0.0:
		_lag_vel = _lag_vel.lerp(ship.velocity, 1.0 - exp(-2.5 * dt))
		_lag_offset += (_lag_vel - ship.velocity) * dt
		_lag_offset *= exp(-1.2 * dt)
		_lag_offset = _lag_offset.limit_length(distance * 0.05)

	var k := UiStyle.ease_out(_mode_k)
	var dist := lerpf(distance, FREE_DISTANCE, k)
	var pos := p - _fwd * dist + _up * dist * lerpf(offset_up, FREE_OFFSET_UP, k) + right * dist * offset_right * (1.0 - k) + _lag_offset
	var look := p + _fwd * dist * look_ahead + _lag_offset * 0.5

	# Slow handheld drift + decaying shake, both scaled with distance so they read the same at any zoom.
	_shake = maxf(_shake - dt * 1.5, 0.0)
	var drift := Vector3(sin(_t * 0.37) + sin(_t * 0.91) * 0.5, cos(_t * 0.29) + sin(_t * 0.77) * 0.4, 0.0) * dist * 0.0012
	var shake := Fx.vrand_unit() * _shake * _shake * dist * 0.006 if _shake > 0.0 else Vector3.ZERO
	global_position = pos
	look_at(look + right * drift.x + _up * drift.y + shake, _up)
