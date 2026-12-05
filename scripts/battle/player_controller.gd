class_name PlayerController
extends Node
## Turns keyboard/mouse input into Ship control inputs. See docs/controls.md.
##
## Movement is relative to the line toward the locked target (W = toward it), with
## camera right/up for strafing. The mouse steers the ship's desired orientation; with
## Alt held it moves the aim marker in the targeting window instead.

const MOUSE_SENS := 0.0022
const ROLL_RATE := 1.6  # rad/s of desired-orientation roll
const MAX_LEAD_ANGLE := 80.0  # how far the desired orientation may run ahead of the ship

var battle: Battle
var ship: Ship


func _unhandled_input(event: InputEvent) -> void:
	if battle.paused or battle.result != "":
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: Vector2 = event.relative
		if Input.is_action_pressed("marker_mode"):
			battle.hud.targeting.move_marker(rel)
		else:
			_rotate_desired(rel)
		return
	if event.is_action_pressed("cycle_target"):
		_cycle_target()
	elif event.is_action_pressed("flight_assist"):
		ship.flight_assist = not ship.flight_assist
	elif event.is_action_pressed("pd_toggle"):
		_toggle_pd()
	elif event.is_action_pressed("zoom_in"):
		battle.camera.zoom(0.88)
	elif event.is_action_pressed("zoom_out"):
		battle.camera.zoom(1.0 / 0.88)
	else:
		for i in mini(Controls.GROUP_COUNT, ship.groups.size()):
			var g := ship.groups[i]
			if event.is_action_pressed(Controls.faw_action(i)):
				g.fire_at_will = not g.fire_at_will
			elif event.is_action_pressed(Controls.fire_action(i)) and g.trigger_toggle:
				g.latched = not g.latched
		for i in 5:
			if event.is_action_pressed("aim_preset_%d" % (i + 1)):
				battle.hud.targeting.set_preset(i)


func tick(dt: float) -> void:
	var cam := battle.camera
	var t := ship.target
	if t == null or not t.alive:
		t = battle.nearest_enemy(ship)
		if t != ship.target:
			_set_target(t)
	var fwd := -cam.global_basis.z
	if t:
		fwd = (t.global_position - ship.global_position).normalized()
	var right := (cam.global_basis.x - fwd * cam.global_basis.x.dot(fwd)).normalized()
	var up := right.cross(fwd).normalized()

	var input := fwd * Input.get_axis("thrust_back", "thrust_forward") \
		+ right * Input.get_axis("thrust_left", "thrust_right") \
		+ up * Input.get_axis("thrust_down", "thrust_up")
	ship.thrust_input = input.limit_length(1.0)
	ship.boost = Input.is_action_pressed("boost")
	if Input.is_action_just_pressed("quick_boost"):
		ship.quick_boost_request = input.normalized() if input.length() > 0.1 else ship.forward()

	var roll := Input.get_axis("roll_left", "roll_right")
	if absf(roll) > 0.0:
		ship.desired_basis = (Basis(ship.forward(), -roll * ROLL_RATE * dt) * ship.desired_basis).orthonormalized()

	if Input.is_action_pressed("nose_to_target") and t:
		var aim := (t.global_position - ship.global_position).normalized()
		for m in ship.mounts:
			if m.mount_type() == "spinal" and m.engaged_target == t:
				aim = m.aim_dir
				break
		ship.desired_basis = FireControl.look_basis(aim, ship.desired_basis.y)

	for i in mini(Controls.GROUP_COUNT, ship.groups.size()):
		ship.groups[i].held = Input.is_action_pressed(Controls.fire_action(i))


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
	battle.hud.targeting.aim_label = "CENTER"


func _toggle_pd() -> void:
	var any_off := false
	for m in ship.mounts:
		if m.def.pd_capable and not m.pd_mode:
			any_off = true
	for m in ship.mounts:
		if m.def.pd_capable:
			m.pd_mode = any_off
