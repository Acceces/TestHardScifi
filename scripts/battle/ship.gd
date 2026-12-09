class_name Ship
extends Node3D
## A combat spacecraft. Controllers (PlayerController / AIController) write the control
## inputs below every frame; Battle then calls tick(). See docs/ships.md and docs/glass_cannon.md.

signal destroyed(ship: Ship)

var battle: Battle
var hull: HullDef
var team := 0
var display_name := ""
var is_player := false

# --- simulation state
var velocity := Vector3.ZERO
var angular_velocity := Vector3.ZERO
## Fraction of main-drive thrust while `main_drive` is on (1 = full). Set by controllers for
## precise burns; reset to 1 every frame by whoever sets it.
var throttle_cap := 1.0
## Desired RCS translation in world space, length <= 1 (W/A/S/D/Q/E). AI ships leave it zero.
var thrust_input := Vector3.ZERO
var integrity := 0.0
var alive := true
## Battle time of destruction (-1 while alive). The camera lingers on a fresh wreck.
var death_time := -1.0
## Crippled (2026-12-08, user): a killed ship isn't blown apart at once. It hangs crippled
## (systems dead, tumbling, sparking) until the blast in the explosion sound (ship_explosion,
## docs/audio.md), then breaks apart in sync with it; smaller blasts follow the sound's later
## booms. Gameplay is unchanged: the ship is dead (alive = false) from the kill. Visual only
## (Fx.vrng, the model node), so replays are unaffected.
const CRIPPLE_TIME := 0.51
const AFTERSHOCKS := [1.43, 1.68, 2.20, 2.76]
var _crippled := false
var _aftershock_i := 0
var _cripple_spin := Vector3.ZERO
var _spark_t := 0.0
var mounts: Array[WeaponMount] = []

# --- control inputs (written by the controller)
## Main drive firing: full main-drive thrust along the nose.
var main_drive := false
## The player's nose-tracking toggle is on (HUD only; the controller does the steering).
var tracking := false
## Auto-fire (the player, 2026-12-07): every mount fires at will on its own (the railgun too
## since 2026-12-07). docs/abilities.md.
var auto_fire := false
## AI ships simply hold every trigger...
var ai_fire_all := false
## ...but fire only above these hit odds (guns / missiles, and railgun charges), and not at all
var ai_min_odds := 0.1
var ai_railgun_min_odds := 0.1
## Manual fire (the player's LMB held): charges the railgun. Recorded for replays.
var manual_fire := false
## Ability slots (docs/abilities.md) and this step's activation requests (slot indices), written by
## the controller and consumed in tick (recorded for replays).
var abilities: Array[Ability] = []
var ability_requests: Array[int] = []
## Flares spray in progress (seconds left, time to the next handful).
var _flare_spray_left := 0.0
## Missile Swarm launch in progress: missiles left to launch, time to the next pair.
var _swarm_left := 0
var _swarm_t := 0.0
var _flare_spray_t := 0.0
## Orientation the attitude controller steers toward.
var desired_basis := Basis.IDENTITY
var target: Ship
## Aim point on the current target, in the target's local space. The player always aims at the
## centre (the telescope and aim presets were removed 2026-12-07); the AI wanders it by its aim error.
var aim_local := Vector3.ZERO

# --- derived / visual
var drive_throttle := 0.0
## Pulse drive: seconds until the next pulse can fire (simulation state), and the flash of the
## last pulse (1 -> 0, drives the plume burst).
var _pulse_cd := 0.0
var pulse_glow := 0.0
var last_accel := Vector3.ZERO
var _model: Node3D
var _plumes: Array[Node3D] = []
var _drive_light: OmniLight3D
var _radiators: Array = []


## Modules fitted (docs/modules.md); `engine` is the engine module (drives look, sound and AI dodge).
var engine: ModuleDef


## The module ids a ship fits: per group of the hull's slots, the configured ids (config /
## enemy kit: group -> [ids]) or the hull's defaults, up to the slot count.
static func module_list(p_hull: HullDef, configured: Dictionary) -> Array:
	var out: Array = []
	for group: String in p_hull.module_slots:
		var ids: Array = configured.get(group, p_hull.default_modules.get(group, []))
		for i in mini(ids.size(), int(p_hull.module_slots[group])):
			if GameDB.get_module(String(ids[i])) != null:
				out.append(String(ids[i]))
	return out


func setup(p_battle: Battle, p_hull: HullDef, loadout: Dictionary, pd_modes: Dictionary, p_team: int, p_name: String, module_ids: Array = []) -> void:
	battle = p_battle
	# Modules override hull fields on this ship's own copy of the hull (docs/modules.md).
	hull = p_hull.duplicate() if not module_ids.is_empty() else p_hull
	for mid: Variant in module_ids:
		var md := GameDB.get_module(String(mid))
		if md == null:
			continue
		for k: Variant in md.hull_overrides:
			hull.set(String(k), md.hull_overrides[k])
		if md.group == "engine":
			engine = md
	team = p_team
	display_name = p_name
	integrity = hull.max_integrity
	for hp: Dictionary in hull.hardpoints:
		var wid: String = String(loadout.get(hp["id"], ""))
		if wid.is_empty():
			continue
		var w := GameDB.get_weapon(wid)
		if w == null:
			push_warning("Unknown weapon '%s' on %s" % [wid, hull.id])
			continue
		if not w.fits(hp):
			push_warning("Weapon '%s' (%s mount) does not fit hardpoint '%s' (%s)" % [wid, w.mount_type(), hp["id"], String(hp.get("type", "turret"))])
			continue
		var pd := w.pd_capable and bool(pd_modes.get(hp["id"], w.pd_default))
		var m := WeaponMount.new(self, hp, w.for_hardpoint(WeaponDef.hp_size(hp)))
		m.pd_mode = pd
		mounts.append(m)
	_model = ShipModelBuilder.build(hull, team)
	add_child(_model)
	_radiators = _model.get_meta("radiators", [])
	_build_drive()
	_build_rcs()


func radius() -> float:
	return hull.half_extents.length()


func forward() -> Vector3:
	return -global_basis.z


# ------------------------------------------------------------------ tick

func tick(dt: float) -> void:
	if not alive:
		# The dead ship keeps coasting so camera/HUD holds follow the wreck (crippled, then
		# invisible once it has broken apart).
		global_position += velocity * dt
		_tick_crippled(dt)
		return
	_update_abilities(dt)
	_update_rotation(dt)
	_update_translation(dt)
	for m in mounts:
		m.update_solution(dt)
	_resolve_fire()
	for m in mounts:
		m.update_fire(dt)
	_update_visuals(dt)


func _update_abilities(dt: float) -> void:
	for a in abilities:
		a.tick(dt)
	if _flare_spray_left > 0.0:
		_flare_spray_left -= dt
		_flare_spray_t -= dt
		if _flare_spray_t <= 0.0:
			_flare_spray_t += Ability.FLARE_SPRAY_STEP
			battle.eject_flares(self, Ability.FLARE_SPRAY_COUNT)
	if _swarm_left > 0:
		_swarm_t -= dt
		if _swarm_t <= 0.0:
			_swarm_t += Ability.SWARM_STEP
			var n := mini(2, _swarm_left)
			_swarm_left -= n
			battle.launch_swarm(self, n)
	for i in ability_requests:
		if i >= 0 and i < abilities.size() and abilities[i].ready():
			var a := abilities[i]
			# Interceptors: only when a missile is inbound (the charge isn't spent otherwise).
			var threat: Projectile = null
			if a.id == "interceptors":
				threat = battle.interceptor_target(self)
				if threat == null:
					continue
			# Swarm: needs a live target (the cooldown isn't spent otherwise).
			if a.id == "swarm" and (target == null or not target.alive):
				continue
			a.start()
			var used: Dictionary = battle._team_stats(team)["abilities"]
			used[a.id] = int(used.get(a.id, 0)) + 1
			match a.id:
				"flares":
					battle.deploy_flares(self)
					_flare_spray_left = Ability.FLARE_SPRAY_TIME
					_flare_spray_t = Ability.FLARE_SPRAY_STEP
				"interceptors":
					# One interceptor per use (2026-12-09, user; was a salvo at every unclaimed
					# missile since 2026-12-08): a press launches one, holding the key launches
					# one every 0.3 s (its cooldown) while missiles are inbound.
					battle.launch_interceptor(self, threat)
				"swarm":
					# A second swarm slot fired mid-ripple adds to it (2026-12-09: two cell slots).
					if _swarm_left <= 0:
						_swarm_t = 0.0
					_swarm_left += Ability.SWARM_COUNT
	ability_requests.clear()


func ability(ability_id: String) -> Ability:
	for a in abilities:
		if a.id == ability_id:
			return a
	return null


func ability_active(ability_id: String) -> bool:
	var a := ability(ability_id)
	return a != null and a.active()




func mount_by_id(mount_id: String) -> WeaponMount:
	for m in mounts:
		if m.id == mount_id:
			return m
	return null


## Each mount's fire_level for this step: AI ships hold every trigger (2, odds gates in
## WeaponMount); the player's weapons all fire at will (1) on auto-fire.
func _resolve_fire() -> void:
	for m in mounts:
		if ai_fire_all:
			m.fire_level = 2
		elif m.def.charge_time > 0.0:
			# The railgun is the player's manual shot again (2026-12-07): it charges only while
			# LMB is held (manual_fire), on any solution.
			m.fire_level = 2 if manual_fire else 0
		else:
			m.fire_level = 1 if auto_fire else 0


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
	var w_before := angular_velocity
	angular_velocity = angular_velocity.move_toward(desired_w, acc * dt)
	# Angular acceleration in ship space: what the attitude thrusters are doing (RCS visuals).
	if dt > 0.0:
		_ang_accel_local = current.inverse() * ((angular_velocity - w_before) / dt)
	var w_len := angular_velocity.length()
	if w_len > 0.00001:
		global_basis = (Basis(angular_velocity / w_len, w_len * dt) * current).orthonormalized()


func _update_translation(dt: float) -> void:
	# Main drive along the nose (Shift / AI) plus RCS translation in any direction
	# (thrust_input, re-enabled 2026-12-06); their accelerations add.
	var accel := Vector3.ZERO
	var kick := Vector3.ZERO
	drive_throttle = 0.0
	# Propellant is unlimited in battle (permanent since 2026-12-07, docs/ships.md).
	accel = thrust_input.limit_length(1.0) * hull.rcs_accel
	if main_drive and pulsed():
		# Pulse drive (Orion): a kick of main_accel x pulse_interval when the next charge is
		# ready, scaled by throttle_cap (fine burns use a smaller charge). No steady burn.
		if _pulse_cd <= 0.0:
			kick = forward() * hull.main_accel * engine.pulse_interval * throttle_cap
			_pulse_cd = engine.pulse_interval
			pulse_glow = 1.0
			battle.on_drive_pulse(self, throttle_cap)
	elif main_drive:
		# throttle_cap < 1 only for fine burns (velocity matching's last frames).
		accel += forward() * hull.main_accel * throttle_cap
		drive_throttle = throttle_cap
	_pulse_cd = maxf(_pulse_cd - dt, 0.0)
	# last_accel leaves the pulse out: it is an instant kick, not an acceleration to extrapolate.
	last_accel = accel
	velocity += accel * dt + kick
	global_position += velocity * dt


## The engine fires pulses (Orion) instead of burning.
func pulsed() -> bool:
	return engine != null and engine.pulse_interval > 0.0


## Speed change a full-throttle main-drive step would give right now: main_accel x dt for a
## burning drive, a whole pulse when one is ready, 0 while the next charge is loading.
## Controllers scale throttle_cap by it for exact burns (velocity matching, retro).
func burn_dv(dt: float) -> float:
	if pulsed():
		return hull.main_accel * engine.pulse_interval if _pulse_cd <= 0.0 else 0.0
	return hull.main_accel * dt


# ------------------------------------------------------------------ damage
# (No APS since 2026-12-09: missile defence is the PD autocannons plus interceptors and flares.)

func take_damage(amount: float, at: Vector3) -> void:
	if not alive or amount <= 0.0:
		return
	integrity -= amount
	# Once a side has won, nobody else dies (2026-12-09, user): hits still land and show, but
	# Integrity stops at 1 (missiles and slugs still in flight used to kill the winner too).
	if battle.result != "":
		integrity = maxf(integrity, 1.0)
	battle.on_ship_hit(self, amount, at)
	if integrity <= 0.0:
		integrity = 0.0
		_die()


func _die() -> void:
	alive = false
	death_time = battle.elapsed
	if battle.audio:
		battle.audio.ship_destroyed(self)
	for m in mounts:
		m.shutdown()
	# Crippled until the sound's blast (_tick_crippled): drive and thrusters die, it tumbles.
	_crippled = true
	_aftershock_i = 0
	for p in _plumes:
		p.visible = false
	if _drive_light:
		_drive_light.visible = false
	for j: Array in _rcs_jets:
		(j[0] as MeshInstance3D).visible = false
	_cripple_spin = Vector3(Fx.vrand_range(-1, 1), Fx.vrand_range(-1, 1), Fx.vrand_range(-1, 1)).normalized() * deg_to_rad(Fx.vrand_range(25.0, 60.0))
	_spark(3)
	destroyed.emit(self)


## Crippled phase, then the blast in sync with the explosion sound, then its aftershocks.
func _tick_crippled(dt: float) -> void:
	var t := battle.elapsed - death_time
	if _crippled:
		_model.rotate(_cripple_spin.normalized(), _cripple_spin.length() * dt)
		_spark_t -= dt
		if _spark_t <= 0.0:
			_spark_t = Fx.vrand_range(0.05, 0.12)
			_spark(1)
		if t >= CRIPPLE_TIME:
			_crippled = false
			battle.spawn_explosion(global_position, radius() * 1.6, velocity)
			_break_apart()
			visible = false
	while _aftershock_i < AFTERSHOCKS.size() and t >= float(AFTERSHOCKS[_aftershock_i]):
		_aftershock_i += 1
		var off := Vector3(Fx.vrand_range(-1, 1), Fx.vrand_range(-1, 1), Fx.vrand_range(-1, 1)) * radius() * 0.8
		battle.spawn_explosion(global_position + off, radius() * Fx.vrand_range(0.35, 0.6), velocity)


## A burst of sparks and a small fire flash at `n` random points on the hull.
func _spark(n: int) -> void:
	var he := hull.half_extents
	for i in n:
		var local := Vector3(Fx.vrand_range(-1, 1) * he.x, Fx.vrand_range(-1, 1) * he.y, Fx.vrand_range(-1, 1) * he.z)
		var p := _model.global_transform * local
		var out := (p - global_position).normalized()
		battle.spawn_flash(p, Color(1.0, 0.6, 0.25), radius() * Fx.vrand_range(0.08, 0.18), 0.15, 8.0, velocity)
		battle.spawn_debris(p, velocity, out, 10, Vector2(20, 120), 50.0, Vector2(0.3, 0.9), Color(1.0, 0.75, 0.4), 4.0, 0.25, false)


## Rewind (SimSnapshot.restore): if the model broke apart into wrecks, build it again.
func rebuild_model_if_broken() -> void:
	for c in _model.get_children():
		if c is MeshInstance3D:
			return
	remove_child(_model)
	_model.queue_free()
	_model = ShipModelBuilder.build(hull, team)
	add_child(_model)
	_radiators = _model.get_meta("radiators", [])


## Splits the model into 4-6 chunks along the hull (plus the odd loose part) that tumble
## away as Wreck nodes. Cut points are random, so every kill breaks differently.
func _break_apart() -> void:
	var parts: Array = []
	for c in _model.get_children():
		if c is MeshInstance3D:
			parts.append(c)
	if parts.is_empty():
		return
	var zmin := INF
	var zmax := -INF
	for mi: MeshInstance3D in parts:
		zmin = minf(zmin, mi.position.z)
		zmax = maxf(zmax, mi.position.z)
	var n := Fx.vrng.randi_range(4, 6)
	var cuts: Array[float] = []
	for i in n - 1:
		cuts.append(lerpf(zmin, zmax, (float(i) + Fx.vrand_range(0.6, 1.4)) / float(n)))
	cuts.sort()
	var chunks: Array = []
	for i in n:
		chunks.append([])
	for mi: MeshInstance3D in parts:
		var k := 0
		while k < cuts.size() and mi.position.z > cuts[k]:
			k += 1
		# Small bits sometimes tear loose on their own.
		if Fx.vrandf() < 0.3 and parts.size() > 4:
			chunks.append([mi])
		else:
			chunks[k].append(mi)
	var centre := global_position
	for chunk: Array in chunks:
		if chunk.is_empty():
			continue
		var local := Vector3.ZERO
		for mi: MeshInstance3D in chunk:
			local += mi.position
		local /= float(chunk.size())
		var w := Wreck.new()
		w.ship = self
		battle.add_wreck(w)
		w.global_transform = Transform3D(global_basis, global_transform * local)
		var out := (w.global_position - centre)
		out = out.normalized() if out.length_squared() > 1.0 else Fx.vrand_unit()
		var small := chunk.size() <= 2
		# Violent (2026-12-06): chunks are blown out hard and tumble fast; small bits fastest.
		var kick := out * Fx.vrand_range(50.0, 130.0) * (2.0 if small else 1.0) + Fx.vrand_unit() * 25.0
		var spin := Fx.vrand_unit() * Fx.vrand_range(0.8, 2.2) * (2.5 if small else 1.0)
		w.setup(battle, chunk, velocity + kick, spin, Fx.vrand_range(0.7, 1.0))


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

## Drive look (docs/visual_style.md, "Drive plumes"): a bright core glow in the nozzle and a
## long, soft, widening plume (shaders/drive_plume.gdshader) in the hull's drive colours.
## Each pivot's +Y points out the back.
# ------------------------------------------------------------------ RCS visuals

## One nozzle: [MeshInstance3D jet, local position, exhaust direction, torque direction].
var _rcs_jets: Array = []
## How hard the RCS is firing right now, 0..1 (strongest jet; BattleAudio's hiss loop follows it).
var rcs_level := 0.0
var _ang_accel_local := Vector3.ZERO
static var _rcs_mesh: CylinderMesh
static var _rcs_mat: ShaderMaterial
static var _rcs_core_mat: ShaderMaterial


func _build_rcs() -> void:
	if _rcs_mesh == null:
		# A short cone that widens away from the nozzle (cold-gas puff).
		_rcs_mesh = CylinderMesh.new()
		_rcs_mesh.bottom_radius = 0.08
		_rcs_mesh.top_radius = 0.55
		_rcs_mesh.height = 1.0
		_rcs_mesh.radial_segments = 8
		_rcs_mesh.rings = 1
		# Soft outer plume + a short brighter core: cold gas, not flame.
		var sh := preload("res://shaders/rcs_jet.gdshader")
		_rcs_mat = ShaderMaterial.new()
		_rcs_mat.shader = sh
		_rcs_mat.set_shader_parameter("energy", 0.85)
		_rcs_mat.set_shader_parameter("opacity", 0.65)
		_rcs_core_mat = ShaderMaterial.new()
		_rcs_core_mat.shader = sh
		_rcs_core_mat.set_shader_parameter("energy", 1.0)
		_rcs_core_mat.set_shader_parameter("opacity", 0.95)
	var ports: Array[Vector3] = hull.rcs_ports.duplicate()
	if ports.is_empty():
		var e := hull.half_extents
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-0.75, 0.75]:
					ports.append(Vector3(sx * e.x * 0.8, sy * e.y * 0.7, sz * e.z))
	for p: Vector3 in ports:
		var outward := Vector3(signf(p.x) if absf(p.x) > 0.01 else 1.0, 0, 0)
		# Fore / aft nozzles are canted out (and up or down with their side), like real RCS
		# quads: straight along the keel they were seen end-on from the chase camera and never
		# showed when translating forward or back (user, 2026-12-09). Still mostly fore / aft.
		var cant := outward * 0.6 + Vector3(0, signf(p.y) * 0.35, 0)
		for d: Vector3 in [Vector3.UP, Vector3.DOWN, outward, (Vector3.FORWARD + cant).normalized(), (Vector3.BACK + cant).normalized()]:
			# Exhaust leaves along d, so the ship is pushed along -d: torque = r x (-d).
			var torque := p.cross(-d)
			if torque.length_squared() < 0.01:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = _rcs_mesh
			mi.material_override = _rcs_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			var core := MeshInstance3D.new()
			core.mesh = _rcs_mesh
			core.material_override = _rcs_core_mat
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			core.transform = Transform3D(Basis.from_scale(Vector3(0.45, 0.4, 0.45)), Vector3(0, -0.3, 0))
			mi.add_child(core)
			_rcs_jets.append([mi, p + d * 0.45, d, torque.normalized(), 0.0])


## Nozzles whose torque helps the current angular acceleration puff, harder the harder the
## ship is turning. Constant-rate turns need no thrust, so jets fire as turns start and stop.
func _update_rcs(dt: float) -> void:
	var a := _ang_accel_local.length()
	var acc_max := deg_to_rad(hull.turn_accel)
	var strength := clampf(a / maxf(acc_max, 0.001), 0.0, 1.0)
	var adir := _ang_accel_local / a if a > 0.0001 else Vector3.ZERO
	# Translation (RCS keys): nozzles whose exhaust points away from the thrust fire too.
	var tl := global_basis.inverse() * thrust_input if alive else Vector3.ZERO
	var tstr := clampf(tl.length(), 0.0, 1.0)
	var tdir := tl / tl.length() if tl.length() > 0.001 else Vector3.ZERO
	var level := 0.0
	for j: Array in _rcs_jets:
		var mi: MeshInstance3D = j[0]
		var want := 0.0
		if strength > 0.05:
			var align: float = (j[3] as Vector3).dot(adir)
			if align > 0.35:
				want = strength * align
		if tstr > 0.05:
			var push: float = -(j[2] as Vector3).dot(tdir)
			if push > 0.6:
				want = maxf(want, tstr * push)
		# Fast attack, quick fade: puffs rather than steady flames.
		var k: float = move_toward(float(j[4]), want, dt * (25.0 if want > float(j[4]) else 8.0))
		j[4] = k
		level = maxf(level, k)
		mi.visible = k > 0.03
		if mi.visible:
			var d: Vector3 = j[2]
			var length := hull.rcs_jet_length * k * Fx.vrand_range(0.85, 1.15)
			var w := 0.6 + 0.6 * k
			mi.transform = Transform3D(FireControl.look_basis(d, Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT) * Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(w, length, w)), (j[1] as Vector3) + d * length * 0.5)
	rcs_level = level


const PLUME_LENGTH := 70.0
var _plume_mat: ShaderMaterial
## Smoothed plume strength: the drive lights fast and dies away more slowly.
var _plume_k := 0.0


func _build_drive() -> void:
	var sum := Vector3.ZERO
	_plume_mat = ShaderMaterial.new()
	_plume_mat.shader = load("res://shaders/drive_plume.gdshader")
	_plume_mat.set_shader_parameter("core_color", hull.drive_color)
	_plume_mat.set_shader_parameter("haze_color", hull.drive_haze_color)
	for n: Vector3 in hull.drive_nozzles:
		var pivot := Node3D.new()
		pivot.position = n
		pivot.rotation_degrees = Vector3(90, 0, 0)
		var throat := MeshInstance3D.new()
		throat.name = "Throat"
		throat.mesh = Fx.make_sphere_mesh()
		throat.material_override = Fx.glow_material(hull.drive_color.lerp(Color.WHITE, 0.35), 4.0)
		throat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(throat)
		var plume := MeshInstance3D.new()
		plume.name = "Plume"
		var cm := CylinderMesh.new()
		cm.bottom_radius = 2.0 * hull.drive_scale
		cm.top_radius = 7.5 * hull.drive_scale
		cm.height = 1.0
		cm.radial_segments = 24
		cm.rings = 8
		cm.cap_top = false
		cm.cap_bottom = false
		plume.mesh = cm
		plume.material_override = _plume_mat
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(plume)
		pivot.visible = false
		add_child(pivot)
		_plumes.append(pivot)
		sum += n
	if not hull.drive_nozzles.is_empty():
		_drive_light = OmniLight3D.new()
		_drive_light.light_color = hull.drive_color
		_drive_light.omni_range = 90.0 * hull.drive_scale
		_drive_light.position = sum / hull.drive_nozzles.size() + Vector3(0, 0, 8)
		_drive_light.light_energy = 0.0
		add_child(_drive_light)


func _update_visuals(dt: float) -> void:
	var target_k := clampf(maxf(drive_throttle, pulse_glow), 0.0, 1.0)
	if pulse_glow > 0.0:
		# A pulse: the plume flashes to full at once and dies in ~0.25 s.
		_plume_k = maxf(_plume_k, pulse_glow)
		pulse_glow = maxf(pulse_glow - dt / 0.25, 0.0)
	_plume_k = move_toward(_plume_k, target_k, dt / (0.12 if target_k > _plume_k else 0.45))
	var flicker := 1.0 + Fx.vrand_range(-0.05, 0.05)
	var pw := engine.plume_width if engine else 1.0
	var pl := engine.plume_length if engine else 1.0
	var tr := 1.9 * hull.drive_scale * pw * (0.6 + 0.4 * _plume_k) * flicker
	var plen := PLUME_LENGTH * hull.drive_scale * pl * (0.35 + 0.65 * _plume_k) * flicker
	if _plume_mat:
		_plume_mat.set_shader_parameter("intensity", _plume_k * flicker)
	for p in _plumes:
		p.visible = _plume_k > 0.01
		var throat := p.get_node("Throat") as MeshInstance3D
		throat.scale = Vector3(tr, tr * 0.35, tr)
		throat.position = Vector3(0, 0.3, 0)
		var plume := p.get_node("Plume") as MeshInstance3D
		plume.scale = Vector3(1, plen, 1)
		plume.position = Vector3(0, plen * 0.5, 0)
	if _drive_light:
		_drive_light.light_energy = 6.0 * _plume_k * flicker
	_update_rcs(dt)
	# Radiators: a faint deep-red glow (purely visual; heat was removed 2026-12-08).
	var glow := 0.25
	for r: MeshInstance3D in _radiators:
		(r.material_override as StandardMaterial3D).emission_energy_multiplier = glow

