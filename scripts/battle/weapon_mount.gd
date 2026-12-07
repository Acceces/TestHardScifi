class_name WeaponMount
extends RefCounted
## One weapon installed on one hardpoint. Holds ammo/cooldown/charge state and runs the
## targeting computer for that weapon every frame. See docs/weapons.md and docs/targeting.md.

## Fire-at-will only shoots when the targeting computer rates the hit odds at least this.
const FAW_CONFIDENCE := 0.5
## AI ships hold every trigger but skip shots below these odds (no autocannon spray at 15 km).
const AI_MIN_CONFIDENCE := 0.1
## Sideways acceleration a target is assumed to dodge with: its RCS (no turn needed), or this
## share of its main drive if that is more (it has to turn first). Used by the hit odds.
const DODGE_ACCEL_FRACTION := 0.15
## Temporary (2026-12-06, user request): reserves never run out; magazines still reload.
## Set false to restore WeaponDef.total_ammo per battle.
const UNLIMITED_AMMO := true
## Strike missiles rate their hit odds good inside this share of their max range.
const MISSILE_ODDS_RANGE := 0.7
## Auto-fire railgun (2026-12-07): starts a charge at these hit odds, and not while the target
## accelerates sideways faster than RAIL_AUTO_MAX_SIDE_ACCEL m/s² (the lead assumes a constant
## velocity; a jinking target would dodge the slug anyway).
const RAIL_AUTO_CONFIDENCE := 0.3
## Share of streamed launches that are a pair of missiles.
const STREAM_PAIR_CHANCE := 0.2
const RAIL_AUTO_MAX_SIDE_ACCEL := 12.0

var ship: Ship
var hp: Dictionary
var def: WeaponDef
## Hardpoint id.
var id := ""
## Point-defense mode: auto-engage incoming missiles first (flak / interceptors only).
var pd_mode := false

# --- set each frame by Ship._resolve_fire
## 0 = hold, 1 = fire at will (good odds only: auto-fire), 2 = trigger held (manual / AI).
var fire_level := 0

var cooldown := 0.0
## Point defense: the missile being tracked, and how long until the track is good enough to fire.
var _pd_track: Projectile
var _pd_settle := 0.0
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
## Targeting computer's hit-odds estimate for the current solution, 0..1.
var confidence := 0.0
var laser_active := false

var _salvo_left := 0
var _salvo_timer := 0.0
var _beam: MeshInstance3D
var _laser_end := Vector3.ZERO
var _persist := false


func _init(p_ship: Ship, p_hp: Dictionary, p_def: WeaponDef) -> void:
	ship = p_ship
	hp = p_hp
	def = p_def
	id = String(hp.get("id", ""))
	mag = def.magazine
	reserve = -1 if UNLIMITED_AMMO else def.total_ammo


## Range at which it starts firing at a ship on its own (spawn distance, Battle._engage_range):
## strike missiles where their hit odds turn good (70% of max range), guns their max range.
## Charged weapons (the railgun: fires on hit odds, not range) and PD launchers don't count.
func engage_range() -> float:
	if def.charge_time > 0.0 or (def.kind == WeaponDef.Kind.MISSILE and pd_mode):
		return 0.0
	if def.kind == WeaponDef.Kind.MISSILE:
		return def.max_range * MISSILE_ODDS_RANGE
	return def.max_range


## Strike missile launchers stream (2026-12-07): one missile at a time at their sustained rate
## instead of dumping the magazine and reloading. Magazine and reload only set that rate
## (docs/abilities.md). PD launchers keep magazine and reload.
func is_stream() -> bool:
	return def.kind == WeaponDef.Kind.MISSILE and not pd_mode


## Seconds between streamed missiles (WeaponDef.stream_interval).
func stream_interval() -> float:
	return def.stream_interval()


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


## Phase 1 (every frame, before Ship._resolve_fire): timers, target, solution, hit odds.
func update_solution(dt: float) -> void:
	cooldown -= dt
	if reload_left > 0.0:
		reload_left -= dt
		if reload_left <= 0.0:
			_finish_reload()
	laser_active = false
	_pick_target()
	_pd_settle -= dt
	if engaged_target is Projectile:
		(engaged_target as Projectile).mark_targeted()
	if engaged_target is Projectile and engaged_target != _pd_track:
		_pd_track = engaged_target
		_pd_settle = def.pd_acquire_time if def.pd_launch_delay < 0.0 else 0.0
	_compute_solution()


## Phase 2 (after Ship._resolve_fire): decide and fire.
func update_fire(dt: float) -> void:
	var pd_engaging := pd_mode and engaged_target is Projectile and _pd_settle <= 0.0
	var wants := pd_engaging
	if not wants and fire_level > 0:
		wants = fire_level >= 2 or confidence >= FAW_CONFIDENCE or (charging and def.charge_time > 0.0)
		if fire_level == 1 and def.charge_time > 0.0 and not charging:
			wants = confidence >= RAIL_AUTO_CONFIDENCE and _target_side_accel() <= RAIL_AUTO_MAX_SIDE_ACCEL
		if ship.ai_fire_all and not charging:
			var min_odds := ship.ai_railgun_min_odds if def.charge_time > 0.0 else ship.ai_min_odds
			if confidence < maxf(min_odds, AI_MIN_CONFIDENCE) or ship.ai_hold_fire:
				wants = false
	if engaged_target is Projectile and _pd_settle > 0.0:
		wants = false  # still acquiring the missile
	if def.charge_time > 0.0:
		_tick_charge(dt, wants)
	elif wants and can_fire():
		_fire(dt)
	_tick_salvo(dt)
	_update_beam()


## Sideways (across the line of fire) acceleration of the engaged ship, m/s².
func _target_side_accel() -> float:
	if not (engaged_target is Ship):
		return 0.0
	var t := engaged_target as Ship
	var los := (t.global_position - ship.global_position).normalized()
	var acc := t.last_accel
	return (acc - los * acc.dot(los)).length()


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
		return "PD ENGAGING" if _pd_settle <= 0.0 else "PD TRACKING"
	if def.kind == WeaponDef.Kind.MISSILE and engaged_target is Ship and (engaged_target as Ship).ability_active("flares"):
		return "FLARES"
	if not in_range:
		return "OUT OF RANGE"
	if not in_arc:
		return "NO ARC"
	if laser_active:
		return "FIRING"
	if is_stream() and cooldown > 0.0:
		return "NEXT %.1fs" % cooldown
	if cooldown > 0.0:
		return "CYCLING"
	if fire_level == 1 and confidence < FAW_CONFIDENCE:
		return "LOW ODDS"
	return "READY"


func ammo_text() -> String:
	if is_stream():
		return "%.1fs" % stream_interval()
	if def.magazine <= 0:
		return "--"
	if reserve < 0:
		return "%d" % mag
	return "%d/%d" % [mag, reserve]


# ------------------------------------------------------------------ targeting

func _pick_target() -> void:
	engaged_target = null
	if pd_mode:
		# Guns stay on the tracked missile while it is still a threat in range (launchers don't:
		# each interceptor claims its own missile, see Battle.find_pd_target).
		if def.kind != WeaponDef.Kind.MISSILE and is_instance_valid(_pd_track) and _pd_track.alive \
				and _pd_track.global_position.distance_to(ship.global_position) < def.pd_range:
			engaged_target = _pd_track
			return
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
	if def.pd_launch_delay >= 0.0 and engaged_target is Projectile:
		in_range = true  # launch reaction: meet the missile wherever it is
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
	# Flares: no missile launches at a ship while its flares burn (docs/abilities.md).
	if def.kind == WeaponDef.Kind.MISSILE and engaged_target is Ship and (engaged_target as Ship).ability_active("flares"):
		has_solution = false
	confidence = _estimate_confidence(m.distance_to(tpos))


## Hit odds: target size against the miss expected from dispersion at this range plus how
## far the target could dodge (turn and burn) during the round's flight time. Missiles and
## lasers use range bands instead. Point-defense targets always count as good odds.
func _estimate_confidence(dist: float) -> float:
	if not (engaged_target is Ship):
		return 1.0
	match def.kind:
		WeaponDef.Kind.LASER:
			return 1.0 if dist <= def.falloff_start else 0.0
		WeaponDef.Kind.MISSILE:
			return 1.0 if dist <= def.max_range * MISSILE_ODDS_RANGE else 0.0
	var t := engaged_target as Ship
	var size := t.radius() * 0.6
	var spread_miss := dist * tan(deg_to_rad(def.spread_deg))
	# Without RCS a target dodges by turning and burning: allow a fraction of its main drive.
	var dodge := 0.5 * maxf(t.hull.rcs_accel, t.hull.main_accel * DODGE_ACCEL_FRACTION) * lead_time * lead_time
	return clampf(size / maxf(spread_miss + dodge, 0.01), 0.0, 1.0)


# ------------------------------------------------------------------ firing

func _tick_charge(dt: float, wants: bool) -> void:
	if wants and can_fire():
		charging = true
		charge += dt * ship.fire_rate_mult()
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
			_salvo_timer = 0.0
			if is_stream():
				# Irregular stream (2026-12-07): the gap to the next launch varies 45-155% of the
				# interval, and 1 in 5 launches is a pair (the gap after it doubles), so the
				# average rate is unchanged. Gameplay RNG: deterministic in replays.
				var pair := randf() < STREAM_PAIR_CHANCE
				_salvo_left = 2 if pair else 1
				cooldown = stream_interval() * randf_range(0.45, 1.55) * (2.0 if pair else 1.0) / ship.fire_rate_mult()
			else:
				_salvo_left = def.salvo
				cooldown = def.fire_interval / ship.fire_rate_mult()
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
	ship.add_shot_heat(def.heat_per_shot)
	if not is_stream():
		_consume_round()
	ship.battle.on_weapon_fired(self)


func _shoot_projectile() -> void:
	var dir := FireControl.spread(aim_dir, def.spread_deg)
	var p := ship.battle.spawn_projectile(def, ship, muzzle(), ship.velocity + dir * def.muzzle_speed, engaged_target)
	p.pd_shot = engaged_target is Projectile
	if def.kind == WeaponDef.Kind.FLAK:
		p.fuse_time = lead_time if lead_time > 0.0 else def.lifetime
	cooldown = def.fire_interval / ship.fire_rate_mult()
	ship.add_shot_heat(def.heat_per_shot)
	_consume_round()
	ship.battle.on_weapon_fired(self)


func _fire_laser(dt: float) -> void:
	laser_active = true
	ship.add_shot_heat(def.heat_per_second * dt)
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
	var dmg := def.damage * falloff * dt * ship.fire_rate_mult()
	t.take_damage(dmg, hit)
	ship.battle.record_damage(ship.team, def.id, dmg, false)
	if Fx.vrandf() < dt * 10.0:
		# Ablation: a few hot sparks boiling off the hull.
		ship.battle.spawn_debris(hit, t.velocity, (m - hit).normalized(), 3, Vector2(10, 40), 50.0, Vector2(0.15, 0.4), Color(1.0, 0.6, 0.3), 4.0, 0.08, false)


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
		# Dim and thin: lasers read as faint dark-red lines, not glowing beams.
		_beam = ship.battle.make_beam(def.tracer_color, 1.3)
	_beam.visible = laser_active
	if laser_active:
		var a := muzzle()
		# The narrower of the two ends' screen widths: a hair-thin line along its whole length.
		var w := minf(Fx.screen_width(def.tracer_width, a), Fx.screen_width(def.tracer_width, _laser_end))
		_beam.global_transform = Fx.beam_transform(a, _laser_end, w)
		# Persistence: faint fading copies draw the arc left as the beam sweeps.
		_persist = not _persist
		if _persist:
			ship.battle.spawn_beam(a, _laser_end, def.tracer_color, w, 0.3, 0.15)
