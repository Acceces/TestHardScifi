class_name AIController
extends RefCounted
## Duel pilot (rebuilt 2026-12-06 for one-on-one duels, docs/duels.md + docs/ai.md). Writes the
## same Ship inputs as the player: main drive, RCS thrust, desired orientation, aim point.
## Behaviour comes from a PilotProfile.
##
## Layers, every frame:
## 1. Sensing: range, relative velocity, own and target state, threats.
## 2. Intent (re-chosen every reaction_time, with hysteresis): HOLD (stay in the range band),
##    PRESS (close in while the target is weak: damaged, overheated, reloading), BREAK (open to
##    long range when badly damaged: fire from far away is easier to dodge).
## 3. Movement on RELATIVE velocity: the wanted relative velocity is a closing speed toward the
##    intent's range and zero sideways drift (so a duel stays local). Small errors, jinks and
##    dodges use RCS with the nose kept on the target; only big errors turn the ship and burn the
##    main drive (hysteresis + an attack window afterwards).
## 4. Weapons: per-pilot minimum hit odds (stricter for the railgun, relaxed while the target
##    burns in a straight line), a heat ceiling, and an aim point that wanders by the pilot's
##    aim error.

## Burn the main drive when the nose is within this of the wanted direction (cosine).
const ALIGN_COS := 0.94
## After a main-drive manoeuvre, keep the nose on the target at least this long.
const ATTACK_MIN_TIME := 2.5
## Velocity errors (m/s) that start / end a main-drive manoeuvre: at least these, scaled up with
## RCS strength (what RCS can fix in a few seconds is left to RCS).
const MAIN_ON_MIN := 220.0
const MAIN_OFF_MIN := 60.0
## RCS proportional gain: full RCS thrust at this many seconds' worth of RCS acceleration.
const RCS_GAIN_TIME := 1.0
## Range control: closing speed per metre outside the wanted range.
const RANGE_GAIN := 0.1
## Dodge: seconds of full RCS sideways, and the minimum gap between dodges.
const DODGE_TIME := 1.3
const DODGE_COOLDOWN := 2.0
## React to homing missiles inside this range.
const MISSILE_REACT_RANGE := 9000.0
## PRESS lasts this long (random) before it is re-evaluated.
const PRESS_TIME := Vector2(6.0, 10.0)
## BREAK opens to at least this range, for this long before re-evaluating.
const BREAK_RANGE_MIN := 18000.0
const BREAK_TIME := 15.0

var battle: Battle
var ship: Ship
var pilot: PilotProfile
## Current intent: "HOLD", "PRESS" or "BREAK" (shown in --log).
var intent := "HOLD"

var _intent_left := 0.0
var _think_timer := 0.0
var _manoeuvring := false
var _attack_left := 0.0
var _jink := Vector3.ZERO
var _jink_left := 0.0
var _jink_timer := 0.0
var _dodge_dir := Vector3.ZERO
var _dodge_left := 0.0
## This dodge is a main-drive burn (own Jammer on: the missiles can't follow acceleration, so
## the ship swings its nose sideways and burns instead of only using RCS).
var _dodge_burn := false
const JAM_DODGE_TIME := 2.8
## Tactics: this dodge burns the main drive along the CURRENT nose (it already points well off
## the threat's line), no turn.
var _dodge_burn_nose := false
## Tactics: a railgun dodge armed to start at this battle time (the predicted shot), -1 = none.
var _rail_dodge_at := -1.0
var _rail_dodge_len := 0.0
var _rail_threat_dir := Vector3.ZERO
## Tactics: the side the nose is cranked to while the own railgun reloads (ZERO = not cranking).
var _crank_side := Vector3.ZERO
var _dodge_cooldown := 0.0
var _dodged: Dictionary = {}
var _aim_timer := 0.0
var _target_burn_time := 0.0
## Each AI has its own RNG, seeded from the battle seed: its decisions are reproducible in a
## replay, and they don't share a sequence with the rest of the simulation (docs/replay.md).
var rng := RandomNumberGenerator.new()
## Missile Swarm timing (rolled per battle from the AI's own seeded rng).
var _swarm_not_before := 0.0
var _swarm_last_chance := 0.0
var _swarm_patience := 30.0


func _init(p_battle: Battle, p_ship: Ship, p_pilot: PilotProfile) -> void:
	battle = p_battle
	ship = p_ship
	pilot = p_pilot
	# Keyed by ship name, not by controller order: a replay has no AI for the player ship.
	rng.seed = hash([battle.seed_value, ship.display_name])
	# This battle's style (PilotProfile.variance): rolled first, from the seeded RNG.
	pilot = p_pilot.rolled(rng)
	if p_pilot.variance > 0:
		print("[AI] %s (%s, variance %d): %s" % [ship.display_name, p_pilot.display_name, p_pilot.variance, pilot.style_line()])
	_think_timer = rng.randf() * pilot.reaction_time
	_jink_timer = rng.randf_range(pilot.jink_interval.x, pilot.jink_interval.y)
	_swarm_not_before = rng.randf_range(6.0, 20.0)
	_swarm_last_chance = _swarm_not_before
	_swarm_patience = rng.randf_range(25.0, 45.0)


func tick(dt: float) -> void:
	if not ship.alive:
		return
	ship.ai_fire_all = true
	var t := ship.target
	if t == null or not t.alive:
		t = battle.nearest_enemy(ship)
		ship.target = t
	if t == null:
		ship.main_drive = false
		ship.thrust_input = Vector3.ZERO
		return

	# --- 1. sensing
	var to := t.global_position - ship.global_position
	var dist := to.length()
	var dir := to / maxf(dist, 0.01)
	var rv := ship.velocity - t.velocity          # my velocity relative to the target
	_target_burn_time = _target_burn_time + dt if (t.main_drive and t.drive_throttle > 0.0) else 0.0

	_think_timer -= dt
	if _think_timer <= 0.0:
		_think_timer = pilot.reaction_time
		_choose_intent(t)
		_evaluate_threats(dir)
		_use_abilities(t)

	# --- 2. wanted range for the intent
	var goal := dist
	match intent:
		"PRESS":
			goal = pilot.range_min * 0.7
		"BREAK":
			goal = maxf(pilot.range_max * 1.8, BREAK_RANGE_MIN)
		_:
			goal = clampf(dist, pilot.range_min, pilot.range_max)
	var desired_closing := clampf((dist - goal) * RANGE_GAIN, -pilot.max_closing, pilot.max_closing)

	# --- 3. movement on relative velocity: closing speed toward the goal, no sideways drift.
	var err := dir * desired_closing - rv
	var rcs := maxf(ship.hull.rcs_accel, 1.0)
	var main_on := maxf(maxf(MAIN_ON_MIN, pilot.burn_threshold), rcs * 5.0)
	var main_off := maxf(MAIN_OFF_MIN, rcs * 1.5)
	_attack_left -= dt
	if _manoeuvring and err.length() < main_off:
		_manoeuvring = false
		_attack_left = ATTACK_MIN_TIME
	elif not _manoeuvring and _dodge_left <= 0.0 and err.length() > main_on * (2.0 if _attack_left > 0.0 else 1.0):
		_manoeuvring = true

	var thrust := Vector3.ZERO
	var burn_dir := Vector3.ZERO
	_dodge_cooldown -= dt
	if _rail_dodge_at >= 0.0 and battle.elapsed >= _rail_dodge_at:
		_rail_dodge_at = -1.0
		_start_rail_dodge()
	if _dodge_left > 0.0:
		_dodge_left -= dt
		thrust = _dodge_dir
		if _dodge_burn_nose:
			burn_dir = ship.forward()
		# Already pointing roughly sideways? Add the main drive for a bigger sidestep.
		elif _dodge_burn or ship.forward().dot(_dodge_dir) > 0.75:
			burn_dir = _dodge_dir
	elif _manoeuvring:
		burn_dir = err.normalized()
	else:
		thrust = err / (rcs * RCS_GAIN_TIME)
		# RCS jinks: short random sideways pushes that make lead solutions miss.
		_jink_timer -= dt
		if _jink_timer <= 0.0:
			_jink_timer = rng.randf_range(pilot.jink_interval.x, pilot.jink_interval.y)
			var j := _rand_unit()
			_jink = (j - dir * j.dot(dir)).normalized() * pilot.jink_strength
			_jink_left = rng.randf_range(0.6, 1.2)
		if _jink_left > 0.0:
			_jink_left -= dt
			thrust += _jink
	ship.thrust_input = thrust.limit_length(1.0)

	var face := dir
	if burn_dir != Vector3.ZERO and (_dodge_left <= 0.0 or _dodge_burn):
		face = burn_dir
	elif pilot.face_target:
		for m in ship.mounts:
			if m.mount_type() == "spinal" and m.engaged_target == t:
				face = m.aim_dir
				# Tactics: crank while the own railgun reloads (and there's time to swing back):
				# nose ~55 deg off the line of fire, so a main-drive dodge is ready when the
				# target's railgun fires.
				if pilot.tactics and m.reload_left > 1.8 and _target_has_railgun(t):
					if _crank_side == Vector3.ZERO or absf(_crank_side.dot(dir)) > 0.3:
						_crank_side = FireControl.perpendicular(dir).rotated(dir, rng.randf() * TAU)
					face = (dir * 0.57 + (_crank_side - dir * _crank_side.dot(dir)).normalized() * 0.82).normalized()
				else:
					_crank_side = Vector3.ZERO
				break
	ship.desired_basis = FireControl.look_basis(face, ship.global_basis.y)
	ship.main_drive = burn_dir != Vector3.ZERO and ship.forward().dot(burn_dir) > ALIGN_COS
	if _dodge_left > 0.0 and _dodge_burn_nose:
		face = ship.forward()
		ship.desired_basis = ship.global_basis
		ship.main_drive = true

	# --- 4. weapon discipline
	ship.ai_min_odds = pilot.min_odds
	# A target burning in a straight line is predictable: take railgun shots more readily. One
	# accelerating sideways (jink / dodge) is not: the lead assumes constant velocity and a slug
	# takes ~1 s, so don't start a charge then.
	var side_accel := t.last_accel - dir * t.last_accel.dot(dir)
	if side_accel.length() > 12.0:
		ship.ai_railgun_min_odds = 2.0 if side_accel.length() > 12.0 else pilot.railgun_min_odds
	else:
		ship.ai_railgun_min_odds = pilot.railgun_min_odds * (0.6 if _target_burn_time > 1.5 else 1.0)
	ship.ai_hold_fire = ship.heat > ship.hull.heat_capacity * pilot.heat_ceiling
	# Tactics: a jamming target can dodge missiles with a sideways burn; keep the magazine for
	# when its Jammer is down.
	ship.ai_hold_missiles = pilot.tactics and t.ability_active("jammer")
	_aim_timer -= dt
	if _aim_timer <= 0.0:
		_aim_timer = rng.randf_range(0.8, 1.6)
		var e := pilot.aim_error * dist / 10000.0
		ship.aim_local = _rand_unit() * e * rng.randf()


## HOLD / PRESS / BREAK with hysteresis, re-evaluated every reaction_time. Glass-cannon rules
## (no APS since 2026-12-06): a damaged ship breaks off to long range, where incoming fire takes
## longer and is easier to dodge, and comes back in when its target turns vulnerable.
func _choose_intent(t: Ship) -> void:
	var int_r := ship.integrity / maxf(ship.hull.max_integrity, 1.0)
	var break_at := 0.25 + pilot.caution * 0.3
	_intent_left -= pilot.reaction_time
	match intent:
		"BREAK":
			if _intent_left <= 0.0 or _target_weak(t):
				intent = "HOLD"
		"PRESS":
			if _intent_left <= 0.0 or not _target_weak(t):
				intent = "HOLD"
		_:
			if _target_weak(t) and rng.randf() < pilot.aggression:
				intent = "PRESS"
				_intent_left = rng.randf_range(PRESS_TIME.x, PRESS_TIME.y)
			elif int_r < break_at and rng.randf() < pilot.caution:
				intent = "BREAK"
				_intent_left = BREAK_TIME


## The target is open to pressure: badly damaged, overheated, or its main gun reloading.
func _target_weak(t: Ship) -> bool:
	if t.integrity / maxf(t.hull.max_integrity, 1.0) < 0.35 or t.overheated:
		return true
	for m in t.mounts:
		if m.mount_type() == "spinal" and m.reload_left > 0.0:
			return true
	return false


func _evaluate_threats(dir_to_target: Vector3) -> void:
	if pilot.tactics:
		_evaluate_threats_tactical(dir_to_target)
		return
	if _dodge_cooldown > 0.0:
		return
	for s in battle.enemies_of(ship):
		for m in s.mounts:
			if m.charging and m.engaged_target == ship and m.charge > m.def.charge_time * 0.4:
				if rng.randf() < pilot.dodge_chance:
					_dodge(dir_to_target)
				_dodge_cooldown = DODGE_COOLDOWN
				return
	for p in battle.projectiles:
		if not p.alive or not p.is_missile or p.missed or p.target != ship:
			continue
		var id := p.get_instance_id()
		if _dodged.has(id):
			continue
		var to_p := p.global_position - ship.global_position
		if to_p.length() < MISSILE_REACT_RANGE:
			_dodged[id] = true
			if rng.randf() < pilot.dodge_chance:
				_dodge(to_p.normalized())
				if ship.ability_active("jammer"):
					_dodge_burn = true
					_dodge_left = JAM_DODGE_TIME
				return



## Tactics (pilot.tactics): dodges that can actually work.
## - Railgun: a slug's lead assumes the ship keeps its velocity, so only acceleration AFTER the
##   shot leaves the barrel moves the ship off the aim point. The dodge is armed to start just
##   before the shooter's charge completes and lasts the slug's flight time. When the nose
##   points well off the line of fire, it burns the main drive along the nose (540 m/s^2, tens
##   of metres in a slug's flight); otherwise full RCS across the line.
## - Missiles: they never miss an unjammed ship, so it doesn't waste moves on them; with its
##   own Jammer on (missiles turn sluggishly) it swings the nose across the nearest missile's
##   line and burns as the missile closes (time to impact, not range).
func _evaluate_threats_tactical(dir_to_target: Vector3) -> void:
	if _dodge_left > 0.0 or _rail_dodge_at >= 0.0:
		return
	for s in battle.enemies_of(ship):
		for m in s.mounts:
			if not (m.charging and m.engaged_target == ship and m.def.charge_time > 0.0):
				continue
			if rng.randf() >= pilot.dodge_chance:
				continue
			var to_fire := (m.def.charge_time - m.charge) / maxf(s.fire_rate_mult(), 0.01)
			var dist := s.global_position.distance_to(ship.global_position)
			_rail_dodge_len = dist / maxf(m.def.muzzle_speed, 1.0) + 0.35
			_rail_threat_dir = (s.global_position - ship.global_position).normalized()
			# Start a hair before the shot (the next think may come after it).
			_rail_dodge_at = battle.elapsed + maxf(to_fire - 0.08, 0.0)
			return
	if not ship.ability_active("jammer"):
		return
	var best: Projectile = null
	var best_tti := INF
	for p in battle.projectiles:
		if not p.alive or not p.is_missile or p.missed or p.target != ship:
			continue
		var to_p := p.global_position - ship.global_position
		var closing := (p.velocity - ship.velocity).dot(-to_p.normalized())
		if closing <= 1.0:
			continue
		var tti := to_p.length() / closing
		if tti < best_tti:
			best_tti = tti
			best = p
	if best == null:
		return
	var los := (best.global_position - ship.global_position).normalized()
	# Time to swing the nose across its line (~70 deg/s) plus a margin, then burn through impact.
	var turn := rad_to_deg(acos(clampf(absf(ship.forward().dot(los)), 0.0, 1.0)))
	var need := (90.0 - turn) / maxf(ship.hull.max_turn_rate, 1.0) + 1.6
	if best_tti < need:
		_dodge(los)
		_dodge_burn = true
		_dodge_left = best_tti + 0.6
		# Swing toward whichever perpendicular is closest to the current nose.
		var nose_perp := ship.forward() - los * ship.forward().dot(los)
		if nose_perp.length() > 0.2:
			_dodge_dir = nose_perp.normalized()


## Live missiles homing on this ship that will arrive within `tti` seconds.
func _imminent_missiles(tti: float) -> int:
	var n := 0
	for p in battle.projectiles:
		if not p.alive or not p.is_missile or p.missed or p.target != ship:
			continue
		var to_p := p.global_position - ship.global_position
		var closing := (p.velocity - ship.velocity).dot(-to_p.normalized())
		if closing > 1.0 and to_p.length() / closing < tti:
			n += 1
	return n


func _target_has_railgun(t: Ship) -> bool:
	for m in t.mounts:
		if m.def.charge_time > 0.0:
			return true
	return false


func _start_rail_dodge() -> void:
	var los := _rail_threat_dir
	var nose_perp := ship.forward() - los * ship.forward().dot(los)
	_dodge(los)
	_dodge_left = _rail_dodge_len
	# Nose well off the line of fire: the main drive along the nose is mostly sideways.
	if nose_perp.length() > 0.5:
		_dodge_burn_nose = true
		_dodge_dir = nose_perp.normalized()
	else:
		# Random side across the line: the shooter can't pre-lean the lead.
		_dodge_dir = FireControl.perpendicular(los).rotated(los, rng.randf() * TAU)


## Abilities (docs/abilities.md), checked every reaction_time:
## - Flares when a wave is close: more missiles homing on it inside 6 km than it has whole APS
##   charges (1 when below half Integrity), with dodge_chance;
## - Coolant at 75% heat or when overheated;
## - Overclock while pressing a weak target with heat below 35%, with aggression;
## - Interceptors only when the inbound wave inside 12 km is more than its APS can take (or a
##   15% gamble otherwise), so it doesn't burn all five on the first missiles (2026-12-07);
## - Jammer (if fitted) when a wave is close, then each missile dodge is a sideways main-drive
##   burn (_dodge_burn) the jammed seekers can't follow;
## - Missile Swarm on an opening (_swarm_opening), never before a random first moment
##   (_swarm_not_before, 6-20 s) and not into active flares (they'd decoy most of it); after a random patience window
##   (25-45 s since the last chance) it goes anyway. Before 2026-12-07 it swarmed within seconds
##   of coming into range in almost every battle.
func _use_abilities(t: Ship) -> void:
	var close := 0
	var near_unclaimed := 0
	for p in battle.projectiles:
		if not p.alive or not p.is_missile or p.missed or p.target != ship:
			continue
		var d := p.global_position.distance_to(ship.global_position)
		if d < 6000.0:
			close += 1
		if d < 12000.0 and not battle.pd_taken(ship, p):
			near_unclaimed += 1
	var aps_whole := int(ship.aps)
	var hurt := ship.integrity < ship.hull.max_integrity * 0.5
	if pilot.tactics:
		# Flares decoy only what is in flight when they go up: wait until the wave is about to
		# arrive (time to impact under 3 s) and is more than APS can stop, so a swarm gets the
		# whole spread.
		if _imminent_missiles(3.0) > (0 if hurt else aps_whole) and rng.randf() < pilot.dodge_chance:
			_request("flares")
	elif close >= (1 if hurt else aps_whole + 1) and rng.randf() < pilot.dodge_chance:
		_request("flares")
	if ship.overheated or ship.heat >= ship.hull.heat_capacity * 0.75:
		_request("coolant")
	# Jammer: when a wave is on the way (it lasts 20 s, so it can go up early).
	if close >= (1 if hurt else aps_whole) and rng.randf() < pilot.dodge_chance:
		_request("jammer")
	if near_unclaimed > 0 and (near_unclaimed > aps_whole or hurt or rng.randf() < 0.15):
		_request("interceptors")
	# Flares only decoy missiles already in flight when they go up: older pilots wait them out,
	# tactical ones swarm straight into spent flares but not into an active Jammer.
	var swarm_ok := not t.ability_active("jammer") if pilot.tactics else not t.ability_active("flares")
	if t.alive and battle.elapsed >= _swarm_not_before and swarm_ok \
			and t.global_position.distance_to(ship.global_position) < 30000.0:
		var opening := _swarm_opening(t)
		var bored := battle.elapsed - _swarm_last_chance > _swarm_patience
		if (opening and rng.randf() < pilot.aggression * 0.5) or bored:
			_request("swarm")
			_swarm_last_chance = battle.elapsed
			_swarm_patience = rng.randf_range(25.0, 45.0)
	if (intent == "PRESS" or _target_weak(t)) and ship.heat < ship.hull.heat_capacity * 0.35 and rng.randf() < pilot.aggression:
		_request("overclock")


## The target can't stop a swarm well right now: APS at 1 charge or less, interceptors nearly
## out, flares on cooldown, or overheated.
func _swarm_opening(t: Ship) -> bool:
	if t.aps < 2.0 or t.overheated:
		return true
	for a: Ability in t.abilities:
		if a.id == "interceptors" and a.charges < 2.0:
			return true
		if a.id == "flares" and not a.ready() and (pilot.tactics or not a.active()):
			return true
		if pilot.tactics and a.id == "jammer" and not a.ready() and not a.active():
			return true
	return false


func _request(ability_id: String) -> void:
	for i in ship.abilities.size():
		if ship.abilities[i].id == ability_id and ship.abilities[i].ready():
			ship.ability_requests.append(i)
			return


## Sidestep a threat with full RCS perpendicular to its line, on the side the ship is already
## drifting (so the dodge adds to its motion instead of fighting it).
func _dodge(threat_dir: Vector3) -> void:
	var side := ship.velocity - threat_dir * ship.velocity.dot(threat_dir)
	if side.length_squared() < 1.0:
		side = FireControl.perpendicular(threat_dir).rotated(threat_dir, rng.randf() * TAU)
	_dodge_dir = side.normalized()
	_dodge_left = DODGE_TIME
	_dodge_burn = false
	_dodge_burn_nose = false
	_dodge_cooldown = DODGE_COOLDOWN
	_manoeuvring = false


func _rand_unit() -> Vector3:
	var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	while v.length_squared() < 0.01 or v.length_squared() > 1.0:
		v = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	return v.normalized()
