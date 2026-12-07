class_name Projectile
extends Node3D
## A shell, slug, flak round or missile in flight. Ticked by Battle.
## Hit detection is a swept segment test against ship boxes so fast slugs never tunnel.

var battle: Battle
var def: WeaponDef
var source: Ship
var team := 0
var velocity := Vector3.ZERO
## Ship or Projectile this round was fired at (missiles home on it).
var target: Object = null
var age := 0.0
var life := 6.0
## Flak: seconds after launch to detonate (time fuse). -1 = none.
var fuse_time := -1.0
## Fired in PD mode at a missile: flak fuses on missiles instead of ships, and gun rounds
## (autocannon) can strike missiles directly.
var pd_shot := false
## Where this round was at the start of the frame (set by move()).
var prev_position := Vector3.ZERO
## How close a PD gun round must pass to a missile's centre to hit it (missile body ~3 m, plus
## the rounds' own fragmentation: 2026-12-07, autocannon is the reliable single-missile PD).
const PD_HIT_RADIUS := 5.0
## A PD gun round's hit radius against the missile its mount is tracking: grows with the walk-in
## (WeaponMount.PD_WALK_TIME) up to PD_HIT_RADIUS + PD_WALK_RADIUS, the stream covering the
## missile's weave envelope. Other missiles still need PD_HIT_RADIUS.
const PD_WALK_RADIUS := 20.0
var pd_radius := PD_HIT_RADIUS
## Flak against missiles (2026-12-07 rework, docs/weapons.md): a barrage weapon. Each shell is
## aimed at the predicted centre of the densest missile cluster and bursts on a TIME fuse (no
## proximity fuse against missiles); every missile inside the fragment cloud has a modest chance
## to die, so one burst thins a swarm but rarely stops a lone missile.
const FLAK_PD_KILL_CHANCE := 0.3
## Fragment cloud radius against missiles: the chance falls from FLAK_PD_KILL_CHANCE at the
## centre to 40% of it at the edge. (blast_radius applies to ships.)
const FLAK_FRAG_RADIUS := 220.0
var alive := true
var is_missile := false
## Motor thrusting this frame (plume on). Missiles always burn (no fuel limit, 2026-12-07)
## until they miss.
var thrusting := false
## Missile acceleration this step (point-defense lead, WeaponMount._compute_solution).
var accel := Vector3.ZERO
## Missed its target (passed it, or the target is gone): grey, disarmed, coasting, and
## self-destructs at `_destruct_at` (docs/weapons.md). Not a threat to anything any more.
var missed := false
var _destruct_at := 0.0
var _min_range := INF
var _body: MeshInstance3D
## A missile that came this close and is now opening has missed.
const MISS_ARM_RANGE := 800.0
## Seconds a missed missile coasts (grey) before it self-destructs.
const MISS_DESTRUCT_TIME := 3.0
## Proximity fuse: a missile passing this close to an enemy hull's box detonates on it.
const MISSILE_FUSE_RADIUS := 25.0
## Each missile homes on a point offset sideways by up to this fraction of its range (~5
## degrees) until the terminal phase, so a salvo arrives spread out: one PD stream can't cut
## through the whole salvo.
const APPROACH_OFFSET := 0.08
const APPROACH_TERMINAL := 3000.0
var _approach := Vector3.ZERO

## Evasion while something is shooting at or homing on this missile (docs/weapons.md): a
## sideways velocity pattern the guidance flies on top of homing. Style picked at launch.
enum Evade { WEAVE, JOLT, CORKSCREW }
const EVADE_STOP := 600.0  # no evasion this close to its own target: it has to hit
var _evade_style := Evade.WEAVE
var _evade_phase := 0.0
var _evade_rate := 1.0
var _jolt_vel := Vector3.ZERO
var _jolt_left := 0.0
var _threat_until := -1.0
## Evasion velocity this step (sideways, m/s); the guidance holds it instead of cancelling it.
var evade_vel := Vector3.ZERO
## How many interceptors are already assigned to this missile.
var pd_claims := 0
## Multiplier on an interceptor launcher's reaction delay to this missile (pd_launch_delay x it).
var pd_react := 1.0
var _accel_mult := 1.0
## Launched at a missile (an interceptor). Recorded at launch: the target may be freed later, and
## when it is freed differs between live play and a full-speed replay (docs/replay.md).
var _hunts_missiles := false
## Chance an interceptor reaching its missile kills it; otherwise the interceptor is a dud and the
## missile is free to be claimed again (2026-12-07: intercepts are no longer certain).
const INTERCEPT_KILL_CHANCE := 0.65
## Interceptor proximity warhead: passing this close to its missile fires it (was 12 m).
const INTERCEPT_FUSE_RADIUS := 60.0
## Jammed (its target's Jammer is on): steering with only Ability.JAM_LATERAL_MULT of its
## sideways acceleration.
var jammed := false
var _thrust_dir := Vector3.FORWARD
var _plume: MeshInstance3D
var _tracer: MeshInstance3D
var _head: MeshInstance3D


func setup(p_battle: Battle, p_def: WeaponDef, p_source: Ship, vel: Vector3, p_target: Object) -> void:
	battle = p_battle
	def = p_def
	source = p_source
	team = p_source.team
	velocity = vel
	target = p_target
	_hunts_missiles = p_target is Projectile
	life = def.lifetime
	is_missile = def.kind == WeaponDef.Kind.MISSILE
	if is_missile:
		# Gameplay RNG (replays re-create projectiles in the same order).
		_approach = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * APPROACH_OFFSET
		_evade_style = (randi() % 3) as Evade
		_evade_phase = randf() * TAU
		_evade_rate = randf_range(0.8, 1.25)
		# Variety (2026-12-07): thrust differs per missile, and the defender's interceptors take
		# a random time to react to its launch (Battle.find_pd_target).
		_accel_mult = randf_range(0.8, 1.2)
		pd_react = randf_range(0.6, 3.0)
	_thrust_dir = vel.normalized()
	_build_visual()


## Tracers are hair-thin, low-glow lines (docs/visual_style.md); missiles are a small body
## with a white-hot motor point. Widths are widened with range in orient_now so they stay
## about a pixel wide on screen.
func _build_visual() -> void:
	if is_missile:
		_body = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 0.6, 3.0) * (1.0 if def.damage > 20.0 else 0.6)
		_body.mesh = bm
		_body.material_override = Fx.hull_material(Color(0.75, 0.75, 0.74))
		add_child(_body)
		_plume = MeshInstance3D.new()
		_plume.mesh = Fx.make_sphere_mesh()
		_plume.position = Vector3(0, 0, 1.6)
		_plume.material_override = Fx.glow_material(def.tracer_color, 3.0)
		_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_plume)
	else:
		_tracer = MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(1, 1, def.tracer_length)
		_tracer.mesh = tm
		_tracer.position = Vector3(0, 0, def.tracer_length * 0.5)  # trail behind the round
		# A faint short tail; the round itself is the bright dot (_head) below.
		_tracer.material_override = Fx.glow_material(def.tracer_color, maxf(0.9, def.tracer_glow / 3.0))
		_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if source and source.is_player:
			_tracer.layers = Fx.LAYER_NO_TELESCOPE
		add_child(_tracer)
		_head = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		_head.mesh = q
		_head.material_override = Fx.dot_material(def.tracer_color, def.tracer_glow)
		_head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if source and source.is_player:
			_head.layers = Fx.LAYER_NO_TELESCOPE
		add_child(_head)


func orient_now() -> void:
	# Gun rounds: tail along motion as seen from the (moving) camera, not absolute velocity.
	var d := _thrust_dir if is_missile else velocity - Fx.observer_velocity
	if not is_missile and d.length_squared() < 1.0:
		d = velocity
	if d.length_squared() > 0.0001:
		global_basis = FireControl.look_basis(d, Vector3.UP)
	if _tracer:
		var w := Fx.screen_width(def.tracer_width, global_position)
		# Length capped in screen pixels (fast rounds near the camera stay short dashes).
		var px := Fx.pixel_world(global_position)
		var length := def.tracer_length
		if px > 0.0:
			length = minf(length, px * def.tracer_max_px)
		_tracer.scale = Vector3(w, w, length / def.tracer_length)
		_tracer.position = Vector3(0, 0, length * 0.5)
		# The round: a soft dot ~4 px across at any range (heavier rounds a little bigger).
		var dot := maxf(def.tracer_width * 3.0, px * def.tracer_dot_px) if px > 0.0 else def.tracer_width * 3.0
		_head.scale = Vector3.ONE * dot
	elif _plume:
		var r := maxf(def.tracer_width * 0.6, Fx.pixel_world(global_position) * 1.5)
		_plume.visible = thrusting
		_plume.scale = Vector3.ONE * r


## Phase 1 (Battle runs it for every projectile first): guidance and movement.
func move(dt: float) -> void:
	if not alive:
		return
	age += dt
	if is_missile and not missed:
		_guide(dt)
	prev_position = global_position
	global_position = prev_position + velocity * dt
	orient_now()


## Phase 2 (after every projectile has moved): hits, fuses, expiry. All tests use both
## objects' motion over the frame, because rounds and ships now cover 50-250 m per frame.
func collide(dt: float) -> void:
	if not alive:
		return
	if missed:
		# Disarmed: no hits; self-destruct on its timer (a small pop, no damage).
		if age >= _destruct_at:
			battle.spawn_flash(global_position, Color(0.85, 0.85, 0.9), maxf(0.4, Fx.pixel_world(global_position) * 1.2), 0.08, 3.0, velocity)
			_remove()
		return
	if _check_hits(prev_position, global_position, dt):
		return
	if def.kind == WeaponDef.Kind.FLAK:
		# Point-defense shells burst on their time fuse only (barrage fire, fixed fuze).
		if (not pd_shot and _check_fuse(dt)) or (fuse_time > 0.0 and age >= fuse_time):
			_detonate()
			return
	if age >= life:
		if def.kind == WeaponDef.Kind.FLAK:
			_detonate()
		elif is_missile:
			_miss()  # out of time: grey out and self-destruct like any miss
		else:
			_remove()


## Closest distance between this round and projectile `m` during the frame (both moving).
func _swept_distance_to(m: Projectile, a: Vector3, b: Vector3) -> float:
	return FireControl.segment_point_distance(a - m.prev_position, b - m.global_position, Vector3.ZERO)


func _check_hits(a: Vector3, b: Vector3, dt: float) -> bool:
	for s in battle.ships:
		if not s.alive or s.team == team:
			continue
		# Test in the ship's frame: shift the start by how far the ship moved this frame.
		var a_rel := a + s.velocity * dt
		var t := s.segment_hit_t(a_rel, b, MISSILE_FUSE_RADIUS if is_missile else 0.0)
		if t < 0.0:
			continue
		var p := a_rel.lerp(b, t)
		global_position = p
		if def.kind == WeaponDef.Kind.FLAK:
			_detonate()
			return true
		s.take_damage(def.damage, p)
		battle.record_damage(team, def.id, def.damage)
		battle.spawn_impact(p, def, velocity, s.velocity)
		_remove()
		return true
	# PD gun round vs. missiles: a direct hit within the missile's size kills it.
	if pd_shot and def.kind == WeaponDef.Kind.KINETIC:
		for m in battle.projectiles:
			if m.alive and m.is_missile and not m.missed and m.team != team and _swept_distance_to(m, a, b) < (pd_radius if m == target else PD_HIT_RADIUS):
				m.destroy_by_pd(team, def.id)
				_remove()
				return true
	# Interceptor vs. missile: proximity kill.
	if is_missile and is_instance_valid(target) and target is Projectile:
		var tp := target as Projectile
		if tp.alive and not tp.missed and _swept_distance_to(tp, a, b) < INTERCEPT_FUSE_RADIUS:
			if randf() < INTERCEPT_KILL_CHANCE:
				tp.destroy_by_pd(team, def.id)
				_remove()
			else:
				tp.pd_claims = maxi(tp.pd_claims - 1, 0)
				battle.spawn_flash(global_position, Color(1.0, 0.8, 0.5), maxf(0.4, Fx.pixel_world(global_position) * 1.2), 0.06, 3.0, velocity)
				_miss()
			return true
	return false


func _check_fuse(dt: float) -> bool:
	if age < 0.15:
		return false
	var a := prev_position
	var b := global_position
	if pd_shot:
		for p in battle.projectiles:
			if p.alive and p.is_missile and not p.missed and p.team != team and _swept_distance_to(p, a, b) < def.fuse_radius:
				return true
		return false
	for s in battle.ships:
		if not s.alive or s.team == team:
			continue
		var a_rel := a + s.velocity * dt
		for k: float in [0.0, 0.5, 1.0]:
			if s.distance_to_hull(a_rel.lerp(b, k)) < def.fuse_radius:
				return true
	return false


func _detonate() -> void:
	if not alive:
		return
	var pos := global_position
	# Flak burst: a quick flash, a small flare, and a shell of fragments along the shell's path.
	battle.add_flare(pos, Color(1.0, 0.85, 0.6), 0.35, 0.2, velocity * 0.6)
	battle.spawn_flash(pos, Color(1.0, 0.85, 0.6), maxf(def.blast_radius * 0.05, Fx.pixel_world(pos) * 1.8), 0.08, 5.0)
	battle.spawn_debris(pos, velocity * 0.6, Vector3.ZERO, 26, Vector2(30, def.blast_radius * 3.0), 180.0, Vector2(0.6, 1.6), Color(1, 1, 1), 2.2, 0.1, true)
	for s in battle.ships:
		if not s.alive or s.team == team:
			continue
		var d := s.distance_to_hull(pos)
		if d < def.blast_radius:
			s.take_damage(def.damage * (1.0 - d / def.blast_radius), pos)
			battle.record_damage(team, def.id, def.damage * (1.0 - d / def.blast_radius))
	# Missiles move hundreds of metres a step: test the closest approach of the shell and each
	# missile over this step (both moving), not their end positions. (Before 2026-12-07 the
	# end-position test let nearly every fused burst miss.)
	for p in battle.projectiles:
		if not p.alive or not p.is_missile or p.missed or p.team == team:
			continue
		var md := _swept_distance_to(p, prev_position, global_position)
		if md < FLAK_FRAG_RADIUS and randf() < FLAK_PD_KILL_CHANCE * (1.0 - 0.6 * md / FLAK_FRAG_RADIUS):
			p.destroy_by_pd(team, def.id)
	_remove()


func _guide(dt: float) -> void:
	# Steering and the motor never stop (no fuel limit), so a missile does not run out: it hits,
	# is shot down, or misses (passes its target) and self-destructs (docs/weapons.md).
	var tpos := Vector3.ZERO
	var tvel := Vector3.ZERO
	var has_target := false
	if is_instance_valid(target):
		if target is Ship and (target as Ship).alive:
			tpos = (target as Ship).global_position
			tvel = (target as Ship).velocity
			has_target = true
		elif target is Decoy and (target as Decoy).alive:
			tpos = (target as Decoy).global_position
			tvel = (target as Decoy).velocity
			has_target = true
		elif target is Projectile and (target as Projectile).alive and not (target as Projectile).missed:
			(target as Projectile).mark_targeted()
			tpos = (target as Projectile).global_position
			tvel = (target as Projectile).velocity
			has_target = true
	if not has_target and _retarget():
		return
	if not has_target:
		_miss()
		return
	# Passed the target: it came within MISS_ARM_RANGE and the range is opening again.
	var true_range := global_position.distance_to(tpos)
	_min_range = minf(_min_range, true_range)
	if _min_range < MISS_ARM_RANGE and true_range > _min_range + 30.0 and (velocity - tvel).dot(tpos - global_position) < 0.0:
		_miss()
		return
	jammed = target is Ship and (target as Ship).ability_active("jammer")
	# Line-of-sight guidance: cancel sideways drift relative to the target, burn the rest
	# of the motor's thrust straight down the line of sight.
	var r := tpos - global_position
	if target is Ship:
		# Home on the offset point, and lead its motion: it slides in as the range closes.
		# Beyond APPROACH_TERMINAL the offset point sits on a fixed bearing off the target (a gentle
		# spiral in); inside it, plain homing. The bearing differs per missile, so a salvo's
		# missiles enter point-defense range hundreds of metres apart instead of in one lane.
		var rl := r.length()
		if rl > APPROACH_TERMINAL:
			var los0 := r / rl
			var side := _approach - los0 * _approach.dot(los0)
			r += side * rl
			tvel += side * (tvel - velocity).dot(los0)
	var los := r.normalized()
	var rel_v := velocity - tvel
	_update_evasion(dt, los, (tpos - global_position).length())
	# Homing cancels sideways drift except the evasion velocity, which it holds.
	var lateral := rel_v - los * rel_v.dot(los) - evade_vel
	# Gain rises as the range shrinks (proportional navigation: N * closing speed / range), so
	# the last sideways error is cancelled before impact.
	var closing := maxf(rel_v.dot(los), 0.0)
	# Capped per step: above ~1/dt the correction overshoots and oscillates.
	var gain := minf(maxf(2.5, 4.0 * closing / maxf(r.length(), 1.0)), 0.8 / maxf(dt, 0.001))
	# Jammer: sluggish steering (docs/abilities.md).
	var lat_max := def.missile_max_lateral * (Ability.JAM_LATERAL_MULT if jammed else 1.0)
	var lat_cmd := (-lateral * gain).limit_length(lat_max)
	# Full burn always: whatever thrust steering leaves goes down the line of sight.
	var acc_mag := def.missile_accel * _accel_mult
	var along := sqrt(maxf(acc_mag * acc_mag - lat_cmd.length_squared(), 0.0))
	thrusting = true
	var acc := lat_cmd + los * along
	accel = acc
	velocity += acc * dt
	_thrust_dir = acc.normalized()


## An interceptor whose missile was destroyed by something else takes the nearest unclaimed
## missile still homing on its own ship instead of giving up (2026-12-07). True if it found one
## (guidance resumes next step).
func _retarget() -> bool:
	if not _hunts_missiles or not source.alive:
		return false
	var next := battle.interceptor_target(source)
	if next == null:
		return false
	target = next
	next.pd_claims += 1
	_min_range = INF
	return true


## Missed (passed its target, or the target is gone): motor off, greyed out, disarmed; coasts and
## self-destructs a few seconds later.
func _miss() -> void:
	if missed:
		return
	missed = true
	jammed = false
	thrusting = false
	accel = Vector3.ZERO
	var mst: Dictionary = battle._team_stats(team)["missed"]
	mst[def.id] = int(mst.get(def.id, 0)) + 1
	evade_vel = Vector3.ZERO
	_destruct_at = age + MISS_DESTRUCT_TIME
	if _body:
		_body.material_override = Fx.hull_material(Color(0.32, 0.32, 0.33))


## Called every step by whatever is shooting at or homing on this missile (PD mounts,
## interceptors): it evades for a moment after the last call.
func mark_targeted() -> void:
	_threat_until = battle.elapsed + 0.3


## Sideways evasion velocity, perpendicular to the line of sight `los`:
## - WEAVE: side to side in one plane (sine);
## - JOLT: a new random sideways velocity every 0.3-0.6 s (sharp kinks);
## - CORKSCREW: a rotating sideways velocity (a spiral around the flight path).
## Amplitude: missile_evade_accel; position swing ~ accel / omega^2 (tens of metres), enough to
## spoil a gun's constant-velocity lead. Fades out near its own target so it still hits.
func _update_evasion(dt: float, los: Vector3, range_to_target: float) -> void:
	var a := def.missile_evade_accel
	var k := clampf((range_to_target - EVADE_STOP) / 1000.0, 0.0, 1.0)
	if a <= 0.0 or battle.elapsed > _threat_until or k <= 0.0:
		evade_vel = Vector3.ZERO
		_jolt_left = 0.0
		return
	var u := los.cross(Vector3.UP)
	if u.length_squared() < 0.01:
		u = los.cross(Vector3.RIGHT)
	u = u.normalized()
	var v := los.cross(u)
	var w := 5.5 * _evade_rate  # rad/s
	_evade_phase += w * dt
	match _evade_style:
		Evade.WEAVE:
			evade_vel = u * (a / w) * sin(_evade_phase)
		Evade.CORKSCREW:
			evade_vel = (u * sin(_evade_phase) - v * cos(_evade_phase)) * (a / w)
		Evade.JOLT:
			_jolt_left -= dt
			if _jolt_left <= 0.0:
				_jolt_left = randf_range(0.3, 0.6)
				var ang := randf() * TAU
				_jolt_vel = (u * cos(ang) + v * sin(ang)) * (a / w)
			evade_vel = _jolt_vel - los * _jolt_vel.dot(los)
	evade_vel *= k


## Shot down by point defense (`by_team` = the defender, for the fight statistics).
func destroy_by_pd(by_team := -1, by := "") -> void:
	if not alive:
		return
	if by_team >= 0:
		battle.record_pd_kill(by_team, global_position, by)
	battle.add_kill_flare(global_position, velocity, true, Color(1.0, 0.85, 0.6))
	battle.spawn_flash(global_position, Color(1.0, 0.8, 0.55), maxf(0.5, Fx.pixel_world(global_position) * 1.5), 0.06, 5.0)
	battle.spawn_debris(global_position, velocity, velocity, 14, Vector2(10, 40), 30.0, Vector2(1.0, 2.2), Color(1, 1, 1), 2.5, 0.1, true)
	_remove()


func _remove() -> void:
	alive = false
	queue_free()
