class_name WeaponMount
extends RefCounted
## One weapon installed on one hardpoint. Holds ammo/cooldown/charge state and runs the
## targeting computer for that weapon every frame. See docs/weapons.md and docs/targeting.md.

var ship: Ship
var hp: Dictionary
var def: WeaponDef
var group := 0
## Point-defense mode: auto-engage incoming missiles first (flak / interceptors only).
var pd_mode := false
## Fire automatically whenever a solution exists (player toggles; AI always on).
var fire_at_will := false

var cooldown := 0.0
var reload_left := 0.0
var mag := 0
## Rounds left outside the magazine. -1 = unlimited.
var reserve := -1
var charge := 0.0
var charging := false

# --- targeting computer output (read by HUD / AI)
var engaged_target: Object = null  # Ship or Projectile
var has_solution := false
var in_arc := false
var in_range := false
var aim_dir := Vector3.FORWARD
var lead_time := 0.0
var laser_active := false

var _salvo_left := 0
var _salvo_timer := 0.0
var _beam: MeshInstance3D
var _laser_end := Vector3.ZERO


func _init(p_ship: Ship, p_hp: Dictionary, p_def: WeaponDef) -> void:
	ship = p_ship
	hp = p_hp
	def = p_def
	group = int(hp.get("group", 0))
	mag = def.magazine
	reserve = def.total_ammo


func mount_type() -> String:
	return String(hp.get("type", "turret"))


func muzzle() -> Vector3:
	return ship.global_transform * (hp.get("pos", Vector3.ZERO) as Vector3)


func axis() -> Vector3:
	return (ship.global_basis * (hp.get("axis", Vector3.FORWARD) as Vector3)).normalized()


func out_of_ammo() -> bool:
	return def.magazine > 0 and mag <= 0 and reserve == 0 and reload_left <= 0.0


func can_fire() -> bool:
	return ship.alive and not ship.overheated and cooldown <= 0.0 and reload_left <= 0.0 \
		and (def.magazine <= 0 or mag > 0) and has_solution


func tick(dt: float) -> void:
	cooldown -= dt
	if reload_left > 0.0:
		reload_left -= dt
		if reload_left <= 0.0:
			_finish_reload()
	laser_active = false
	_pick_target()
	_compute_solution()
	var wants := fire_at_will or ship.fire_groups[group] or (pd_mode and engaged_target is Projectile)
	if def.charge_time > 0.0:
		_tick_charge(dt, wants)
	elif wants and can_fire():
		_fire(dt)
	_tick_salvo(dt)
	_update_beam()


func shutdown() -> void:
	laser_active = false
	charging = false
	_update_beam()


func status_text() -> String:
	if ship.overheated:
		return "OVERHEAT"
	if out_of_ammo():
		return "EMPTY"
	if reload_left > 0.0:
		return "RELOAD %.1fs" % reload_left
	if charging:
		return "CHARGING %d%%" % int(charge / def.charge_time * 100.0)
	if engaged_target == null:
		return "NO TARGET"
	if engaged_target is Projectile:
		return "PD ENGAGING"
	if not in_range:
		return "OUT OF RANGE"
	if not in_arc:
		return "NO ARC"
	if laser_active:
		return "FIRING"
	if cooldown > 0.0:
		return "CYCLING"
	return "READY"


func ammo_text() -> String:
	if def.magazine <= 0:
		return "--"
	if reserve < 0:
		return "%d" % mag
	return "%d/%d" % [mag, reserve]


# ------------------------------------------------------------------ targeting

func _pick_target() -> void:
	engaged_target = null
	if pd_mode:
		var m := ship.battle.find_pd_target(ship, self)
		if m:
			engaged_target = m
			return
	if ship.target and ship.target.alive:
		engaged_target = ship.target


func _compute_solution() -> void:
	has_solution = false
	in_arc = false
	in_range = false
	if engaged_target == null:
		return
	var tpos: Vector3
	var tvel: Vector3
	if engaged_target is Ship:
		var t := engaged_target as Ship
		tpos = t.global_transform * (ship.aim_local if t == ship.target else Vector3.ZERO)
		tvel = t.velocity
	else:
		var p := engaged_target as Projectile
		tpos = p.global_position
		tvel = p.velocity
	var m := muzzle()
	in_range = m.distance_to(tpos) <= def.max_range
	match def.kind:
		WeaponDef.Kind.LASER, WeaponDef.Kind.MISSILE:
			aim_dir = (tpos - m).normalized()
			lead_time = 0.0
		_:
			var sol := FireControl.lead(m, ship.velocity, tpos, tvel, def.muzzle_speed)
			if sol.is_empty():
				return
			aim_dir = sol["dir"]
			lead_time = sol["time"]
	if def.kind == WeaponDef.Kind.MISSILE:
		in_arc = true
	else:
		var ref := ship.forward() if mount_type() == "spinal" else axis()
		in_arc = rad_to_deg(ref.angle_to(aim_dir)) <= float(hp.get("arc", 180.0))
	has_solution = in_arc and in_range


# ------------------------------------------------------------------ firing

func _tick_charge(dt: float, wants: bool) -> void:
	if wants and can_fire():
		charging = true
		charge += dt
		if charge >= def.charge_time:
			charge = 0.0
			charging = false
			_shoot_projectile()
	else:
		charging = false
		charge = maxf(charge - dt * 2.0, 0.0)


func _fire(dt: float) -> void:
	match def.kind:
		WeaponDef.Kind.LASER:
			_fire_laser(dt)
		WeaponDef.Kind.MISSILE:
			_salvo_left = def.salvo
			_salvo_timer = 0.0
			cooldown = def.fire_interval
		_:
			_shoot_projectile()


func _tick_salvo(dt: float) -> void:
	if _salvo_left <= 0:
		return
	_salvo_timer -= dt
	if _salvo_timer > 0.0:
		return
	if mag <= 0 or not ship.alive:
		_salvo_left = 0
		return
	_salvo_timer = 0.18
	_salvo_left -= 1
	var tgt: Object = engaged_target
	if tgt == null:
		tgt = ship.target
	var dir := (axis() + FireControl.random_unit() * 0.25).normalized()
	ship.battle.spawn_projectile(def, ship, muzzle(), ship.velocity + dir * def.missile_launch_speed, tgt)
	if tgt is Projectile:
		(tgt as Projectile).pd_claims += 1
	ship.heat += def.heat_per_shot
	_consume_round()
	ship.battle.on_weapon_fired(self)


func _shoot_projectile() -> void:
	var dir := FireControl.spread(aim_dir, def.spread_deg)
	var p := ship.battle.spawn_projectile(def, ship, muzzle(), ship.velocity + dir * def.muzzle_speed, engaged_target)
	if def.kind == WeaponDef.Kind.FLAK:
		p.fuse_time = lead_time if lead_time > 0.0 else def.lifetime
		p.pd_shot = engaged_target is Projectile
	cooldown = def.fire_interval
	ship.heat += def.heat_per_shot
	_consume_round()
	ship.battle.on_weapon_fired(self)


func _fire_laser(dt: float) -> void:
	laser_active = true
	ship.heat += def.heat_per_second * dt
	var m := muzzle()
	var dir := FireControl.spread(aim_dir, def.spread_deg)
	var end := m + dir * def.max_range
	_laser_end = end
	var t := engaged_target as Ship
	if t == null:
		return
	var th := t.segment_hit_t(m, end)
	if th < 0.0:
		return
	var hit := m.lerp(end, th)
	_laser_end = hit
	var dist := m.distance_to(hit)
	var falloff := 1.0
	if dist > def.falloff_start:
		falloff = clampf(1.0 - (dist - def.falloff_start) / (def.max_range - def.falloff_start), 0.0, 1.0)
	t.take_damage(def.damage * falloff * dt, hit)
	if randf() < dt * 12.0:
		ship.battle.spawn_flash(hit, def.tracer_color, 2.0, 0.15, 4.0)


func _consume_round() -> void:
	if def.magazine <= 0:
		return
	mag -= 1
	if mag <= 0 and reserve != 0:
		reload_left = def.reload_time


func _finish_reload() -> void:
	reload_left = 0.0
	if reserve < 0:
		mag = def.magazine
	else:
		var take := mini(def.magazine - mag, reserve)
		mag += take
		reserve -= take


func _update_beam() -> void:
	if def.kind != WeaponDef.Kind.LASER:
		return
	if _beam == null:
		if not laser_active:
			return
		_beam = ship.battle.make_beam(def.tracer_color, 4.0)
	_beam.visible = laser_active
	if laser_active:
		var w := def.tracer_width * randf_range(0.8, 1.2)
		_beam.global_transform = Fx.beam_transform(muzzle(), _laser_end, w)
