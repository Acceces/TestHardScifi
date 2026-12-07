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
## How close a PD gun round must pass to a missile's centre to hit it (missile body ~3 m).
const PD_HIT_RADIUS := 3.0
## Flak is a part-time point defense: a missile inside the blast survives more often than not.
const FLAK_PD_KILL_CHANCE := 0.4
var alive := true
var is_missile := false
var fuel := 0.0
## Proximity fuse: a missile passing this close to an enemy hull's box detonates on it.
const MISSILE_FUSE_RADIUS := 25.0
## Each missile homes on a point offset sideways by up to this fraction of its range (~5
## degrees) until the terminal phase, so a salvo arrives spread out: one PD stream can't cut
## through the whole salvo.
const APPROACH_OFFSET := 0.08
const APPROACH_TERMINAL := 3000.0
var _approach := Vector3.ZERO
## How many interceptors are already assigned to this missile.
var pd_claims := 0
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
	life = def.lifetime
	is_missile = def.kind == WeaponDef.Kind.MISSILE
	fuel = def.missile_fuel
	if is_missile:
		# Gameplay RNG (replays re-create projectiles in the same order).
		_approach = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * APPROACH_OFFSET
	_thrust_dir = vel.normalized()
	_build_visual()


## Tracers are hair-thin, low-glow lines (docs/visual_style.md); missiles are a small body
## with a white-hot motor point. Widths are widened with range in orient_now so they stay
## about a pixel wide on screen.
func _build_visual() -> void:
	if is_missile:
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 0.6, 3.0) * (1.0 if def.damage > 20.0 else 0.6)
		body.mesh = bm
		body.material_override = Fx.hull_material(Color(0.75, 0.75, 0.74))
		add_child(body)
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
		_plume.visible = fuel > 0.0
		_plume.scale = Vector3.ONE * r


## Phase 1 (Battle runs it for every projectile first): guidance and movement.
func move(dt: float) -> void:
	if not alive:
		return
	age += dt
	if is_missile:
		_guide(dt)
	prev_position = global_position
	global_position = prev_position + velocity * dt
	orient_now()


## Phase 2 (after every projectile has moved): hits, fuses, expiry. All tests use both
## objects' motion over the frame, because rounds and ships now cover 50-250 m per frame.
func collide(dt: float) -> void:
	if not alive:
		return
	if _check_hits(prev_position, global_position, dt):
		return
	if def.kind == WeaponDef.Kind.FLAK:
		if _check_fuse(dt) or (fuse_time > 0.0 and age >= fuse_time):
			_detonate()
			return
	if age >= life:
		if def.kind == WeaponDef.Kind.FLAK:
			_detonate()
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
			if m.alive and m.is_missile and m.team != team and _swept_distance_to(m, a, b) < PD_HIT_RADIUS:
				m.destroy_by_pd(team)
				_remove()
				return true
	# Interceptor vs. missile: proximity kill.
	if is_missile and is_instance_valid(target) and target is Projectile:
		var tp := target as Projectile
		if tp.alive and _swept_distance_to(tp, a, b) < 12.0:
			tp.destroy_by_pd(team)
			_remove()
			return true
	return false


func _check_fuse(dt: float) -> bool:
	if age < 0.15:
		return false
	var a := prev_position
	var b := global_position
	if pd_shot:
		for p in battle.projectiles:
			if p.alive and p.is_missile and p.team != team and _swept_distance_to(p, a, b) < def.fuse_radius:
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
	for p in battle.projectiles:
		if p.alive and p.is_missile and p.team != team and p.global_position.distance_to(pos) < def.blast_radius:
			if randf() < FLAK_PD_KILL_CHANCE:
				p.destroy_by_pd(team)
	_remove()


func _guide(dt: float) -> void:
	# Steering never stops (cold-gas divert thrusters after motor burnout), so a missile does
	# not miss: the counter is point defense, not dodging (docs/weapons.md).
	var burning := fuel > 0.0
	fuel -= dt
	var tpos := Vector3.ZERO
	var tvel := Vector3.ZERO
	var has_target := false
	if is_instance_valid(target):
		if target is Ship and (target as Ship).alive:
			tpos = (target as Ship).global_position
			tvel = (target as Ship).velocity
			has_target = true
		elif target is Projectile and (target as Projectile).alive:
			tpos = (target as Projectile).global_position
			tvel = (target as Projectile).velocity
			has_target = true
	if not has_target:
		if not burning:
			return
		var fwd := velocity.normalized() if velocity.length_squared() > 1.0 else _thrust_dir
		velocity += fwd * def.missile_accel * dt
		_thrust_dir = fwd
		return
	# Line-of-sight guidance: cancel sideways drift relative to the target, burn the rest
	# of the motor's thrust straight down the line of sight.
	var r := tpos - global_position
	if target is Ship:
		# Home on the offset point, and lead its motion: it slides in as the range closes.
		# Beyond APPROACH_TERMINAL the offset point sits on a fixed bearing off the target (a gentle
		# spiral in); inside it, plain homing. The bearing differs per missile, so a salvo's
		# missiles enter the CIWS envelope hundreds of metres apart instead of in one lane.
		var rl := r.length()
		if rl > APPROACH_TERMINAL:
			var los0 := r / rl
			var side := _approach - los0 * _approach.dot(los0)
			r += side * rl
			tvel += side * (tvel - velocity).dot(los0)
	var los := r.normalized()
	var rel_v := velocity - tvel
	var lateral := rel_v - los * rel_v.dot(los)
	# Gain rises as the range shrinks (proportional navigation: N * closing speed / range), so
	# the last sideways error is cancelled before impact.
	var closing := maxf(-rel_v.dot(los), 0.0)
	# Capped per step: above ~1/dt the correction overshoots and oscillates.
	var gain := minf(maxf(2.5, 4.0 * closing / maxf(r.length(), 1.0)), 0.8 / maxf(dt, 0.001))
	var lat_cmd := (-lateral * gain).limit_length(def.missile_max_lateral)
	var along := 0.0
	if burning:
		along = sqrt(maxf(def.missile_accel * def.missile_accel - lat_cmd.length_squared(), 0.0))
	var acc := lat_cmd + los * along
	velocity += acc * dt
	if burning:
		_thrust_dir = acc.normalized()


## Shot down by point defense (`by_team` = the defender, for the fight statistics).
func destroy_by_pd(by_team := -1) -> void:
	if not alive:
		return
	if by_team >= 0:
		battle._team_stats(by_team)["pd_kills"] += 1
	battle.add_kill_flare(global_position, velocity, true, Color(1.0, 0.85, 0.6))
	battle.spawn_flash(global_position, Color(1.0, 0.8, 0.55), maxf(0.5, Fx.pixel_world(global_position) * 1.5), 0.06, 5.0)
	battle.spawn_debris(global_position, velocity, velocity, 14, Vector2(10, 40), 30.0, Vector2(1.0, 2.2), Color(1, 1, 1), 2.5, 0.1, true)
	_remove()


func _remove() -> void:
	alive = false
	queue_free()
