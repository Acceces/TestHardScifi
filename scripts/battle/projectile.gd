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
## Flak fired in PD mode: fuses on missiles instead of ships.
var pd_shot := false
var alive := true
var is_missile := false
var fuel := 0.0
## How many interceptors are already assigned to this missile.
var pd_claims := 0
## Ships whose APS already rolled against this projectile (instance id -> true).
var aps_rolled: Dictionary = {}
var _thrust_dir := Vector3.FORWARD
var _plume: MeshInstance3D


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


func _build_visual() -> void:
	if is_missile:
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 0.6, 3.0) * (1.0 if def.damage > 20.0 else 0.6)
		body.mesh = bm
		body.material_override = Fx.hull_material(Color(0.7, 0.7, 0.72))
		add_child(body)
		_plume = MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(def.tracer_width, def.tracer_width, def.tracer_length)
		_plume.mesh = pm
		_plume.position = Vector3(0, 0, 1.5 + def.tracer_length * 0.5)
		_plume.material_override = Fx.glow_material(def.tracer_color, 4.0)
		_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_plume)
	else:
		var tracer := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(def.tracer_width, def.tracer_width, def.tracer_length)
		tracer.mesh = tm
		tracer.position = Vector3(0, 0, def.tracer_length * 0.5)  # trail behind the round
		tracer.material_override = Fx.glow_material(def.tracer_color, 4.0)
		tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tracer)


func orient_now() -> void:
	var d := _thrust_dir if is_missile else velocity
	if d.length_squared() > 0.0001:
		global_basis = FireControl.look_basis(d, Vector3.UP)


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
		battle.spawn_impact(p, def)
		_remove()
		return true
	# Interceptor vs. missile: proximity kill.
	if is_missile and is_instance_valid(target) and target is Projectile:
		var tp := target as Projectile
		if tp.alive and FireControl.segment_point_distance(a, b, tp.global_position) < 12.0:
			tp.destroy_by_pd()
			battle.spawn_flash(tp.global_position, def.tracer_color, 4.0, 0.25, 5.0)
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
	battle.spawn_flash(pos, def.tracer_color, def.blast_radius * 0.2, 0.25, 3.0)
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
	battle.spawn_flash(global_position, Color(1.0, 0.7, 0.3), 2.5, 0.25, 3.0)
	_remove()


func destroy_intercepted() -> void:
	if not alive:
		return
	battle.spawn_flash(global_position, Color(0.4, 0.9, 1.0), 1.2 if not is_missile else 2.5, 0.2, 3.0)
	_remove()


func _remove() -> void:
	alive = false
	queue_free()
