class_name Ship
extends Node3D
## A combat spacecraft. Controllers (PlayerController / AIController) write the control
## inputs below every frame; Battle then calls tick(). See docs/ships.md and docs/aps.md.

signal destroyed(ship: Ship)

var battle: Battle
var hull: HullDef
var team := 0
var display_name := ""
var is_player := false

# --- simulation state
var velocity := Vector3.ZERO
var angular_velocity := Vector3.ZERO
var integrity := 0.0
var aps := 0.0
var aps_reserve := 0.0
var heat := 0.0
var overheated := false
var propellant := 0.0
var alive := true
var mounts: Array[WeaponMount] = []

# --- control inputs (written by the controller)
## Desired thrust direction in world space, length <= 1.
var thrust_input := Vector3.ZERO
var boost := false
## Non-zero for one frame to request a quick boost in that world direction.
var quick_boost_request := Vector3.ZERO
## Auto-cancels velocity relative to the target when there is no thrust input.
var flight_assist := true
## Player-configured fire groups (FireGroup). The controller sets held/latched.
var groups: Array[FireGroup] = []
## AI ships simply hold every trigger.
var ai_fire_all := false
## Orientation the attitude controller steers toward.
var desired_basis := Basis.IDENTITY
var target: Ship
## Aim point on the current target, in the target's local space (targeting window marker).
var aim_local := Vector3.ZERO

# --- derived / visual
var drive_throttle := 0.0
var last_accel := Vector3.ZERO
var qb_cooldown := 0.0
var _aps_cooldown := 0.0
var _aps_regen_timer := 0.0
var _model: Node3D
var _plumes: Array[Node3D] = []
var _drive_light: OmniLight3D
var _radiators: Array = []


func setup(p_battle: Battle, p_hull: HullDef, loadout: Dictionary, pd_modes: Dictionary, p_team: int, p_name: String) -> void:
	battle = p_battle
	hull = p_hull
	team = p_team
	display_name = p_name
	integrity = hull.max_integrity
	aps = hull.max_aps
	aps_reserve = hull.aps_reserve
	propellant = hull.propellant_dv
	for hp: Dictionary in hull.hardpoints:
		var wid: String = String(loadout.get(hp["id"], ""))
		if wid.is_empty():
			continue
		var w := GameDB.get_weapon(wid)
		if w == null:
			push_warning("Unknown weapon '%s' on %s" % [wid, hull.id])
			continue
		if w.slot_type != String(hp["type"]):
			push_warning("Weapon '%s' does not fit hardpoint '%s'" % [wid, hp["id"]])
			continue
		var m := WeaponMount.new(self, hp, w)
		if w.pd_capable:
			m.pd_mode = bool(pd_modes.get(hp["id"], w.pd_default))
		mounts.append(m)
	_model = ShipModelBuilder.build(hull, team)
	add_child(_model)
	_radiators = _model.get_meta("radiators", [])
	_build_drive()


func radius() -> float:
	return hull.half_extents.length()


func forward() -> Vector3:
	return -global_basis.z


# ------------------------------------------------------------------ tick

func tick(dt: float) -> void:
	if not alive:
		return
	_update_rotation(dt)
	_update_translation(dt)
	_update_systems(dt)
	for m in mounts:
		m.update_solution(dt)
	_resolve_groups(dt)
	for m in mounts:
		m.update_fire(dt)
	_update_visuals(dt)


func mount_by_id(mount_id: String) -> WeaponMount:
	for m in mounts:
		if m.id == mount_id:
			return m
	return null


## Turns group trigger states into each mount's fire_level / free_fire / ripple_token.
## A mount takes the strongest level of any group it is in; it fires freely if any
## engaged salvo group holds it, otherwise ripple groups hand out one token at a time.
func _resolve_groups(dt: float) -> void:
	for m in mounts:
		m.fire_level = 2 if ai_fire_all else 0
		m.free_fire = ai_fire_all
	if ai_fire_all:
		return
	for g in groups:
		var level := g.level()
		if level == 0:
			continue
		for mid in g.members:
			var m := mount_by_id(mid)
			if m == null:
				continue
			m.fire_level = maxi(m.fire_level, level)
			if not g.ripple:
				m.free_fire = true
	for g in groups:
		var level := g.level()
		if level == 0 or not g.ripple:
			continue
		var pick := g.ripple_pick(dt, func(mid: String) -> bool:
			var m := mount_by_id(mid)
			return m != null and not m.ripple_token and m.would_fire(level))
		if pick != "":
			mount_by_id(pick).ripple_token = true
	for m in mounts:
		if m.fire_level == 0:
			m.ripple_token = false


func _update_rotation(dt: float) -> void:
	var current := global_basis.orthonormalized()
	var q_cur := current.get_rotation_quaternion()
	var q_des := desired_basis.orthonormalized().get_rotation_quaternion()
	var q_err := q_des * q_cur.inverse()
	if q_err.w < 0.0:
		q_err = -q_err
	var angle := q_err.get_angle()
	var max_rate := deg_to_rad(hull.max_turn_rate)
	var acc := deg_to_rad(hull.turn_accel)
	var desired_w := Vector3.ZERO
	if angle > 0.0005:
		# Bang-bang attitude control: fastest turn that can still stop on the target.
		desired_w = q_err.get_axis().normalized() * minf(max_rate, sqrt(2.0 * acc * angle))
	angular_velocity = angular_velocity.move_toward(desired_w, acc * dt)
	var w_len := angular_velocity.length()
	if w_len > 0.00001:
		global_basis = (Basis(angular_velocity / w_len, w_len * dt) * current).orthonormalized()


func _update_translation(dt: float) -> void:
	var fwd := forward()
	var input := thrust_input.limit_length(1.0)
	var assisting := false
	var rel := Vector3.ZERO
	if flight_assist and input.length() < 0.05:
		var ref_vel := target.velocity if (target and target.alive) else Vector3.ZERO
		rel = velocity - ref_vel
		if rel.length() > 0.05:
			input = -rel.normalized()
			assisting = true
	var accel := Vector3.ZERO
	drive_throttle = 0.0
	if propellant > 0.0 and input.length() > 0.001:
		# The main drive only pushes along the nose; everything else is RCS.
		var main_part := maxf(input.dot(fwd), 0.0)
		var rcs_vec := input - fwd * main_part
		var boosting := boost and main_part > 0.0 and not assisting
		var main_a := hull.main_accel * (hull.boost_mult if boosting else 1.0)
		accel = fwd * main_part * main_a + rcs_vec * hull.rcs_accel
		var scale := 1.0
		if assisting:
			# Never overshoot: only cancel the relative velocity that is actually left.
			var full := accel.length()
			accel = accel.limit_length(rel.length() / dt)
			scale = accel.length() / maxf(full, 0.001)
		drive_throttle = main_part * (hull.boost_mult if boosting else 1.0) * scale
		if boosting:
			heat += hull.boost_heat_per_second * dt
		var dv := accel.length() * dt
		propellant = maxf(propellant - dv, 0.0)
	last_accel = accel
	velocity += accel * dt

	qb_cooldown -= dt
	if quick_boost_request != Vector3.ZERO:
		if qb_cooldown <= 0.0 and propellant >= hull.quick_boost_dv and not overheated:
			velocity += quick_boost_request.normalized() * hull.quick_boost_dv
			propellant -= hull.quick_boost_dv
			heat += hull.quick_boost_heat
			qb_cooldown = hull.quick_boost_cooldown
			battle.on_quick_boost(self, quick_boost_request.normalized())
		quick_boost_request = Vector3.ZERO

	global_position += velocity * dt


func _update_systems(dt: float) -> void:
	heat = maxf(heat - hull.heat_dissipation * dt, 0.0)
	if heat >= hull.heat_capacity:
		heat = hull.heat_capacity
		overheated = true
	elif overheated and heat <= hull.heat_capacity * 0.4:
		overheated = false
	_aps_cooldown -= dt
	_aps_regen_timer -= dt
	if _aps_regen_timer <= 0.0 and aps < hull.max_aps and aps_reserve > 0.0:
		var amount := minf(minf(hull.aps_regen_rate * dt, hull.max_aps - aps), aps_reserve)
		aps += amount
		aps_reserve -= amount


# ------------------------------------------------------------------ APS & damage

func aps_ready() -> bool:
	return alive and aps > 0.0 and _aps_cooldown <= 0.0


## One interception attempt against projectile `p`. Returns true if it was shot down.
func aps_try_intercept(p: Projectile) -> bool:
	_aps_cooldown = hull.aps_intercept_interval
	_aps_regen_timer = hull.aps_regen_delay
	if randf() < p.def.aps_intercept_chance:
		aps = maxf(aps - p.def.aps_cost, 0.0)
		return true
	aps = maxf(aps - p.def.aps_cost * 0.25, 0.0)
	return false


func take_damage(amount: float, at: Vector3) -> void:
	if not alive or amount <= 0.0:
		return
	integrity -= amount
	_aps_regen_timer = hull.aps_regen_delay
	battle.on_ship_hit(self, amount, at)
	if integrity <= 0.0:
		integrity = 0.0
		_die()


func _die() -> void:
	alive = false
	for m in mounts:
		m.shutdown()
	battle.spawn_explosion(global_position, radius() * 1.6)
	visible = false
	destroyed.emit(self)


# ------------------------------------------------------------------ geometry

## Swept hit test of segment a->b against this ship's oriented box.
## Returns the fraction along the segment of the first contact, or -1.
func segment_hit_t(a: Vector3, b: Vector3, margin := 0.0) -> float:
	var inv := global_transform.affine_inverse()
	var la := inv * a
	var lb := inv * b
	var e := hull.half_extents + Vector3.ONE * margin
	var d := lb - la
	var tmin := 0.0
	var tmax := 1.0
	for i in 3:
		if absf(d[i]) < 0.000001:
			if la[i] < -e[i] or la[i] > e[i]:
				return -1.0
		else:
			var t1 := (-e[i] - la[i]) / d[i]
			var t2 := (e[i] - la[i]) / d[i]
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return -1.0
	return tmin


## Distance from a world point to the surface of this ship's box (0 if inside).
func distance_to_hull(p: Vector3) -> float:
	var l := global_transform.affine_inverse() * p
	return (l.abs() - hull.half_extents).max(Vector3.ZERO).length()


# ------------------------------------------------------------------ visuals

func _build_drive() -> void:
	var sum := Vector3.ZERO
	for n: Vector3 in hull.drive_nozzles:
		var pivot := Node3D.new()
		pivot.position = n
		pivot.rotation_degrees = Vector3(90, 0, 0)  # pivot +Y now points out the back (+Z)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.bottom_radius = 2.2 * hull.drive_scale
		cm.top_radius = 0.3 * hull.drive_scale
		cm.height = 1.0
		cm.radial_segments = 12
		cm.rings = 1
		mi.mesh = cm
		mi.position = Vector3(0, 0.5, 0)
		mi.material_override = Fx.glow_material(Color(0.55, 0.75, 1.0), 3.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)
		pivot.visible = false
		add_child(pivot)
		_plumes.append(pivot)
		sum += n
	if not hull.drive_nozzles.is_empty():
		_drive_light = OmniLight3D.new()
		_drive_light.light_color = Color(0.6, 0.8, 1.0)
		_drive_light.omni_range = 90.0 * hull.drive_scale
		_drive_light.position = sum / hull.drive_nozzles.size() + Vector3(0, 0, 8)
		_drive_light.light_energy = 0.0
		add_child(_drive_light)


func _update_visuals(_dt: float) -> void:
	var flicker := 1.0 + randf_range(-0.06, 0.06)
	var length := 28.0 * hull.drive_scale * drive_throttle * flicker
	for p in _plumes:
		p.visible = drive_throttle > 0.02
		p.scale = Vector3(1, maxf(length, 0.01), 1)
	if _drive_light:
		_drive_light.light_energy = 6.0 * drive_throttle * flicker
	var glow := pow(heat / hull.heat_capacity, 3.0) * 3.0
	for r: MeshInstance3D in _radiators:
		(r.material_override as StandardMaterial3D).emission_energy_multiplier = glow
