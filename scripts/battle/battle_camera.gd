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
## Free look (hold C): the mouse orbits the camera around the ship instead of steering, and
## the view widens so you can see around you. Releasing swings back to the target.
const LOCK_FOV := 6.5
const FREE_FOV := 30.0
const FOV_RATE := 6.0
const FREE_SENS := 0.0035
var free_look := false
var _free_fwd := Vector3.FORWARD


func _ready() -> void:
	fov = LOCK_FOV
	near = 1.0
	far = 200000.0


func zoom(factor: float) -> void:
	distance = clampf(distance * factor, min_distance, max_distance)


func set_free_look(on: bool) -> void:
	if on == free_look:
		return
	free_look = on
	if on:
		_free_fwd = _fwd
	else:
		# Swing back to the target with the same smooth pan as a target switch.
		_switch_left = SWITCH_TIME


## Mouse motion while free-looking: yaw around the camera's up, pitch around its right.
func free_look_rotate(rel: Vector2) -> void:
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
	if free_look:
		want = _free_fwd
		rate = TRACK_RATE
	elif _has_view_target():
		var rel := ship.target.global_position - ship.global_position
		var rel_v := ship.target.velocity - ship.velocity
		var ahead := rel + rel_v / rate
		if ahead.length_squared() > 1.0 and ahead.dot(rel) > 0.0:
			want = ahead.normalized()
	_fwd = _fwd.slerp(want, 1.0 - exp(-rate * dt)).normalized() if dt > 0.0 else _fwd
	if dt > 0.0:
		fov = lerpf(fov, FREE_FOV if free_look else LOCK_FOV, 1.0 - exp(-FOV_RATE * dt))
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

	var pos := p - _fwd * distance + _up * distance * offset_up + right * distance * offset_right + _lag_offset
	var look := p + _fwd * distance * look_ahead + _lag_offset * 0.5

	# Slow handheld drift + decaying shake, both scaled with distance so they read the same at any zoom.
	_shake = maxf(_shake - dt * 1.5, 0.0)
	var drift := Vector3(sin(_t * 0.37) + sin(_t * 0.91) * 0.5, cos(_t * 0.29) + sin(_t * 0.77) * 0.4, 0.0) * distance * 0.0012
	var shake := FireControl.random_unit() * _shake * _shake * distance * 0.006 if _shake > 0.0 else Vector3.ZERO
	global_position = pos
	look_at(look + right * drift.x + _up * drift.y + shake, _up)
