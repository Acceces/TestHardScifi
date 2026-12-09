class_name PlayerController
extends Node
## Turns keyboard/mouse input into Ship control inputs. See docs/controls.md.
##
## Hold-or-lock controls (2026-12-07): face target (LMB) and match velocity (RMB) are on while
## the button is held; a double-click locks one on (another double-click unlocks it). Shift also
## unlocks match velocity.
##
## Shift lights the main drive, which pushes along the nose. W/A/S/D/E/Q fire the RCS
## thrusters (re-enabled 2026-12-06): forward/back/left/right/up/down relative to the camera
## (in LOCK mode, forward is toward the target), much weaker than the drive. The mouse steers the ship's desired orientation. Middle mouse toggles nose
## tracking: the attitude computer keeps the nose on the target (railgun lead), and mouse
## steering is ignored until it is toggled off. C toggles the camera mode (docs/camera.md):
## LOCK (all of the above) or FREE, where the mouse moves the camera, the ship steers toward
## where it points (mouse-aim), Alt looks around without steering and the wheel zooms the view.
## Attitude hold (hold R): the ship turns against its own velocity and burns it off, overriding
## every other steering, while the camera stays put. Space toggles velocity
## matching (station-keeping): an autopilot turns the nose against the velocity difference to
## the locked target and burns it off, then lets go of the controls while the difference stays
## small, correcting again if it grows (targets jink). Space again or Shift cancels.

const MOUSE_SENS := 0.0022
## Seconds the camera stays on a target after destroying it.
const DEATH_HOLD := 0.5
const MAX_LEAD_ANGLE := 80.0  # how far the desired orientation may run ahead of the ship

## Velocity matching: settle below MATCH_DONE m/s, then hands off until it grows past
## MATCH_REDO m/s (hysteresis, so jinking targets don't keep the nose locked).
const MATCH_DONE := 10.0
const MATCH_REDO := 40.0
## After settling, stay hands-off at least this long (seconds) unless the difference jumps past
## MATCH_URGENT: AI ships burn in bursts (tens of m/s in a fraction of a second), and correcting every
## burst flipped the nose around several times a second. (Matching an averaged velocity was
## tried and lagged hundreds of m/s behind targets burning steadily.)
const MATCH_HOLD_MIN := 1.5
const MATCH_URGENT := 150.0
## Burn only when the nose is within this of the needed direction (cosine, ~3°).
const MATCH_ALIGN := 0.9986

var battle: Battle
var ship: Ship
## Velocity-matching autopilot engaged (Space).
var matching := false
## Within the deadband: matching is on but not steering or burning.
var match_holding := false
var _hold_left := 0.0
## Active attitude hold ("" = none, "RETRO" while R is held).
var attitude_hold := ""
## (X / Z / V holds for relative retrograde / prograde / target were removed 2026-12-06.)
const HOLDS := [["hold_retro", "RETRO"]]
## FREE mode: aim saved when Alt (look only) was pressed, restored on release.
var _saved_aim := Vector3.ZERO
## Hold-or-lock: a second press within this many ms of the first toggles the lock.
const DOUBLE_CLICK_MS := 300
var _track_locked := false
var _match_locked := false
var _track_press := -100000
var _match_press := -100000


func track_locked() -> bool:
	return _track_locked


func match_locked() -> bool:
	return _match_locked


func _unhandled_input(event: InputEvent) -> void:
	if battle.paused or battle.result != "":
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: Vector2 = event.relative
		if battle.camera.free_mode:
			battle.camera.free_rotate(rel)
		elif not ship.tracking and not (matching and not match_holding) and attitude_hold == "":
			_rotate_desired(rel)
		return
	if event.is_action_pressed("camera_mode"):
		battle.camera.set_free_mode(not battle.camera.free_mode)
		_saved_aim = Vector3.ZERO
	elif battle.camera.free_mode and event.is_action_pressed("marker_mode"):
		# Look only: remember the aim the ship is following.
		_saved_aim = battle.camera.aim_direction()
	elif battle.camera.free_mode and event.is_action_released("marker_mode") and _saved_aim != Vector3.ZERO:
		battle.camera.set_aim_direction(_saved_aim)
		_saved_aim = Vector3.ZERO
	elif event.is_action_pressed("cycle_target"):
		_cycle_target()
	elif event.is_action_pressed("match_velocity"):
		var now := Time.get_ticks_msec()
		if now - _match_press < DOUBLE_CLICK_MS:
			_match_locked = not _match_locked
			_match_press = -100000
		else:
			_match_press = now
	elif event.is_action_pressed("main_drive") and _match_locked:
		_match_locked = false
	elif event.is_action_pressed("nose_track"):
		var now := Time.get_ticks_msec()
		if now - _track_press < DOUBLE_CLICK_MS:
			_track_locked = not _track_locked
			_track_press = -100000
		else:
			_track_press = now
	elif event.is_action_pressed("zoom_in"):
		if battle.camera.free_mode:
			battle.camera.zoom_fov(0.88)
		else:
			battle.camera.zoom(0.88)
	elif event.is_action_pressed("zoom_out"):
		if battle.camera.free_mode:
			battle.camera.zoom_fov(1.0 / 0.88)
		else:
			battle.camera.zoom(1.0 / 0.88)
	else:
		# Several slots may share a key (2026-12-09): all of them are requested; "denied" only
		# when none of them is ready.
		var hit := false
		var any_ready := false
		for i in Ability.KEYS:
			if event.is_action_pressed("ability_%d" % (i + 1)):
				hit = true
				if not ship.ability_requests.has(i):
					ship.ability_requests.append(i)
				if i < ship.abilities.size() and ship.abilities[i].ready():
					any_ready = true
		if hit and not any_ready:
			Sfx.play("denied", "Ui", -8.0, 1.0, 0.0)


func tick(dt: float) -> void:
	var t := ship.target
	# A destroyed target stays locked for DEATH_HOLD seconds (the camera watches it break up),
	# then the next nearest enemy is picked.
	var holding := t != null and not t.alive and battle.elapsed - t.death_time < DEATH_HOLD
	if not holding and (t == null or not t.alive):
		t = battle.nearest_enemy(ship)
		if t != ship.target:
			_set_target(t)
	if t != null and not t.alive:
		t = null
	ship.main_drive = Input.is_action_pressed("main_drive")
	ship.throttle_cap = 1.0
	var cb := battle.camera.global_basis
	var rcs := -cb.z * Input.get_axis("thrust_back", "thrust_forward") \
		+ cb.x * Input.get_axis("thrust_left", "thrust_right") \
		+ cb.y * Input.get_axis("thrust_down", "thrust_up")
	ship.thrust_input = rcs.limit_length(1.0)
	# Hold-or-lock: held button or double-click lock.
	ship.tracking = Input.is_action_pressed("nose_track") or _track_locked
	# LMB held also charges the railgun (the nose is on its lead meanwhile).
	ship.manual_fire = Input.is_action_pressed("nose_track")
	# Held ability keys keep asking every step (2026-12-07): a cooldown ability fires the moment
	# it is ready, and a charge ability (interceptors) spends a charge every time it can.
	for i in Ability.KEYS:
		if Input.is_action_pressed("ability_%d" % (i + 1)) and not ship.ability_requests.has(i):
			ship.ability_requests.append(i)
	var want_match := (Input.is_action_pressed("match_velocity") or _match_locked) and t != null
	if want_match != matching:
		matching = want_match
		match_holding = false
	if not want_match:
		_match_locked = _match_locked and t != null
	if matching:
		_match_velocity(t, dt)
	# FREE mode mouse-aim: the nose follows the camera's aim (not while looking with Alt, and
	# not while nose tracking or the velocity-match autopilot is steering).
	var autopilot := ship.tracking or (matching and not match_holding)
	if battle.camera.free_mode and not autopilot and not Input.is_action_pressed("marker_mode"):
		ship.desired_basis = FireControl.look_basis(battle.camera.aim_direction(), battle.camera.global_basis.y)

	if ship.tracking and t and not (matching and not match_holding):
		var aim := (t.global_position - ship.global_position).normalized()
		for m in ship.mounts:
			if m.mount_type() == "spinal" and m.engaged_target == t:
				aim = m.aim_dir
				break
		ship.desired_basis = FireControl.look_basis(aim, ship.desired_basis.y)

	_attitude_hold(dt)



## The attitude hold wins over all other steering while its key is held (below 1 m/s it leaves
## the heading alone). Once the nose is aligned the main drive fires by itself and burns the
## speed off, stopping exactly (partial throttle on the last frames).
func _attitude_hold(dt: float) -> void:
	attitude_hold = ""
	for h: Array in HOLDS:
		if Input.is_action_pressed(String(h[0])):
			attitude_hold = String(h[1])
			break
	if attitude_hold == "":
		return
	var dir := Vector3.ZERO
	match attitude_hold:
		"RETRO":
			if ship.velocity.length() > 1.0:
				dir = -ship.velocity
	if dir.length_squared() < 0.0001:
		return
	var d := dir.normalized()
	ship.desired_basis = FireControl.look_basis(d, ship.global_basis.y)
	var along := ship.forward().dot(d)
	if along > MATCH_ALIGN:
		ship.main_drive = true
		if attitude_hold == "RETRO" and dt > 0.0:
			# Burn exactly the remaining speed (dir's length) and no more.
			ship.throttle_cap = clampf(dir.length() * along / maxf(ship.burn_dv(dt), 0.001), 0.0, 1.0)


## Turn against the velocity difference and burn it off; the last frames use a partial
## throttle so it stops exactly (a full-thrust frame is up to ~9 m/s at 540 m/s²).
func _match_velocity(t: Ship, dt: float) -> void:
	if t == null or not t.alive:
		matching = false
		return
	var dv := t.velocity - ship.velocity
	var need := dv.length()
	if match_holding:
		_hold_left -= dt
		if need < MATCH_REDO or (_hold_left > 0.0 and need < MATCH_URGENT):
			return
		match_holding = false
	elif need < MATCH_DONE:
		match_holding = true
		_hold_left = MATCH_HOLD_MIN
		return
	var dir := dv / need
	ship.desired_basis = FireControl.look_basis(dir, ship.global_basis.y)
	var along := ship.forward().dot(dir)
	ship.main_drive = along > MATCH_ALIGN
	if ship.main_drive and dt > 0.0:
		ship.throttle_cap = clampf(need * along / maxf(ship.burn_dv(dt), 0.001), 0.0, 1.0)


func _rotate_desired(rel: Vector2) -> void:
	# Yaw/pitch around the camera's axes so "mouse right" always swings the nose right on screen.
	var cam_basis := battle.camera.global_basis
	var b := Basis(cam_basis.y, -rel.x * MOUSE_SENS) * Basis(cam_basis.x, -rel.y * MOUSE_SENS) * ship.desired_basis
	ship.desired_basis = _clamp_to_current(b.orthonormalized())


func _clamp_to_current(b: Basis) -> Basis:
	var qc := ship.global_basis.orthonormalized().get_rotation_quaternion()
	var qd := b.get_rotation_quaternion()
	var ang := qc.angle_to(qd)
	var lim := deg_to_rad(MAX_LEAD_ANGLE)
	if ang > lim:
		qd = qc.slerp(qd, lim / ang)
	return Basis(qd)


func _cycle_target() -> void:
	var enemies := battle.enemies_of(ship)
	if enemies.is_empty():
		return
	var idx := enemies.find(ship.target)
	_set_target(enemies[(idx + 1) % enemies.size()])


func _set_target(t: Ship) -> void:
	ship.target = t
	ship.aim_local = Vector3.ZERO
