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
## How close a PD gun round must pass to a missile's centre to hit it (missile body ~3 m).
const PD_HIT_RADIUS := 3.0
var alive := true
var is_missile := false
var fuel := 0.0
## How many interceptors are already assigned to this missile.
var pd_claims := 0
## Ships whose APS already rolled against this projectile (instance id -> true).
var aps_rolled: Dictionary = {}
var _thrust_dir := Vector3.FORWARD
var _plume: MeshInstance3D
var _tracer: MeshInstance3D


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
		_tracer.material_override = Fx.glow_material(def.tracer_color, 1.6)
		_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if source and source.is_player:
			_tracer.layers = Fx.LAYER_NO_TELESCOPE
		add_child(_tracer)


func orient_now() -> void:
	var d := _thrust_dir if is_missile else velocity
	if d.length_squared() > 0.0001:
		global_basis = FireControl.look_basis(d, Vector3.UP)
	if _tracer:
		var w := Fx.screen_width(def.tracer_width, global_position)
		_tracer.scale = Vector3(w, w, 1.0)
	elif _plume:
		var r := maxf(def.tracer_width * 0.6, Fx.pixel_world(global_position) * 1.5)
		_plume.visible = fuel > 0.0
		_plume.scale = Vector3.ONE * r


func tick(dt: float) -> void:
	if not alive:
		return
	age += dt
	if is_missile:
		_guide(dt)
	var a := global_position
	var b := a + velocity * dt
	if _check_hits(a, b):
		return
	global_position = b
	orient_now()
	if def.kind == WeaponDef.Kind.FLAK:
		if _check_fuse() or (fuse_time > 0.0 and age >= fuse_time):
			_detonate()
			return
	if age >= life:
		if def.kind == WeaponDef.Kind.FLAK:
			_detonate()
		else:
			_remove()


func _check_hits(a: Vector3, b: Vector3) -> bool:
	for s in battle.ships:
		if not s.alive or s.team == team:
			continue
		var t := s.segment_hit_t(a, b, 3.0 if is_missile else 0.0)
		if t < 0.0:
			continue
		var p := a.lerp(b, t)
		global_position = p
		if def.kind == WeaponDef.Kind.FLAK:
			_detonate()
			return true
		s.take_damage(def.damage, p)
		battle.spawn_impact(p, def, velocity, s.velocity)
		_remove()
		return true
	# PD gun round vs. missiles: a direct hit within the missile's size kills it.
	if pd_shot and def.kind == WeaponDef.Kind.KINETIC:
		for m in battle.projectiles:
			if m.alive and m.is_missile and m.team != team \
					and FireControl.segment_point_distance(a, b, m.global_position) < PD_HIT_RADIUS:
				m.destroy_by_pd()
				_remove()
				return true
	# Interceptor vs. missile: proximity kill.
	if is_missile and is_instance_valid(target) and target is Projectile:
		var tp := target as Projectile
		if tp.alive and FireControl.segment_point_distance(a, b, tp.global_position) < 12.0:
			tp.destroy_by_pd()
			_remove()
			return true
	return false


func _check_fuse() -> bool:
	if age < 0.15:
		return false
	if pd_shot:
		for p in battle.projectiles:
			if p.alive and p.is_missile and p.team != team and p.global_position.distance_to(global_position) < def.fuse_radius:
				return true
		return false
	for s in battle.ships:
		if s.alive and s.team != team and s.distance_to_hull(global_position) < def.fuse_radius:
			return true
	return false


func _detonate() -> void:
	if not alive:
		return
	var pos := global_position
	# Flak burst: a quick flash and a shell of fragments carried along the shell's path.
	battle.spawn_flash(pos, Color(1.0, 0.85, 0.6), maxf(def.blast_radius * 0.05, Fx.pixel_world(pos) * 1.8), 0.08, 5.0)
	battle.spawn_debris(pos, velocity * 0.6, Vector3.ZERO, 26, Vector2(30, def.blast_radius * 3.0), 180.0, Vector2(0.6, 1.6), Color(1, 1, 1), 2.2, 0.1, true)
	for s in battle.ships:
		if not s.alive or s.team == team:
			continue
		var d := s.distance_to_hull(pos)
		if d < def.blast_radius:
			s.take_damage(def.damage * (1.0 - d / def.blast_radius), pos)
	for p in battle.projectiles:
		if p.alive and p.is_missile and p.team != team and p.global_position.distance_to(pos) < def.blast_radius:
			if randf() < 0.85:
				p.destroy_by_pd()
	_remove()


func _guide(dt: float) -> void:
	if fuel <= 0.0:
		return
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
		var fwd := velocity.normalized() if velocity.length_squared() > 1.0 else _thrust_dir
		velocity += fwd * def.missile_accel * dt
		_thrust_dir = fwd
		return
	# Line-of-sight guidance: cancel sideways drift relative to the target, burn the rest
	# of the motor's thrust straight down the line of sight.
	var r := tpos - global_position
	var los := r.normalized()
	var rel_v := velocity - tvel
	var lateral := rel_v - los * rel_v.dot(los)
	var lat_cmd := (-lateral * 2.5).limit_length(def.missile_max_lateral)
	var along := sqrt(maxf(def.missile_accel * def.missile_accel - lat_cmd.length_squared(), 0.0))
	var acc := lat_cmd + los * along
	velocity += acc * dt
	_thrust_dir = acc.normalized()


func destroy_by_pd() -> void:
	if not alive:
		return
	battle.spawn_flash(global_position, Color(1.0, 0.8, 0.55), maxf(0.5, Fx.pixel_world(global_position) * 1.5), 0.06, 5.0)
	battle.spawn_debris(global_position, velocity, velocity, 14, Vector2(10, 40), 30.0, Vector2(1.0, 2.2), Color(1, 1, 1), 2.5, 0.1, true)
	_remove()


func destroy_intercepted() -> void:
	if not alive:
		return
	# Hard-kill intercept: a pinpoint flash and the round's fragments streaming on.
	battle.spawn_flash(global_position, Color(1.0, 0.95, 0.9), maxf(0.25 if not is_missile else 0.5, Fx.pixel_world(global_position) * 1.5), 0.05, 5.0)
	battle.spawn_debris(global_position, velocity, velocity, 10 if not is_missile else 18, Vector2(10, 50), 25.0, Vector2(0.8, 2.0), Color(1, 1, 1), 2.5, 0.1, true)
	_remove()


func _remove() -> void:
	alive = false
	queue_free()
