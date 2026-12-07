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
var _dodge_cooldown := 0.0
var _dodged: Dictionary = {}
var _aim_timer := 0.0
var _target_burn_time := 0.0
## Each AI has its own RNG, seeded from the battle seed: its decisions are reproducible in a
## replay, and they don't share a sequence with the rest of the simulation (docs/replay.md).
var rng := RandomNumberGenerator.new()
## Salvo stacking (hold-and-release): 0 = undecided, 1 = launch normally, 2+ = salvos to stack.
var _stack_goal := 0
var _stack_time := 0.0


func _init(p_battle: Battle, p_ship: Ship, p_pilot: PilotProfile) -> void:
	battle = p_battle
	ship = p_ship
	pilot = p_pilot
	# Keyed by ship name, not by controller order: a replay has no AI for the player ship.
	rng.seed = hash([battle.seed_value, ship.display_name])
	_think_timer = rng.randf() * pilot.reaction_time
	_jink_timer = rng.randf_range(pilot.jink_interval.x, pilot.jink_interval.y)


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
	_update_stacking(dt)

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
	if _dodge_left > 0.0:
		_dodge_left -= dt
		thrust = _dodge_dir
		# Already pointing roughly sideways? Add the main drive for a bigger sidestep.
		if ship.forward().dot(_dodge_dir) > 0.75:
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
	if burn_dir != Vector3.ZERO and _dodge_left <= 0.0:
		face = burn_dir
	elif pilot.face_target:
		for m in ship.mounts:
			if m.mount_type() == "spinal" and m.engaged_target == t:
				face = m.aim_dir
				break
	ship.desired_basis = FireControl.look_basis(face, ship.global_basis.y)
	ship.main_drive = burn_dir != Vector3.ZERO and ship.forward().dot(burn_dir) > ALIGN_COS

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
				return


## Abilities (docs/abilities.md), checked every reaction_time:
## - Flares when a wave is close: 2+ missiles homing on it inside 6 km (1 when below half
##   Integrity), with dodge_chance;
## - Coolant at 75% heat or when overheated;
## - Overclock while pressing a weak target with heat below 35%, with aggression.
func _use_abilities(t: Ship) -> void:
	var close := 0
	for p in battle.projectiles:
		if p.alive and p.is_missile and not p.missed and p.target == ship \
				and p.global_position.distance_to(ship.global_position) < 6000.0:
			close += 1
	var hurt := ship.integrity < ship.hull.max_integrity * 0.5
	if close >= (1 if hurt else 2) and rng.randf() < pilot.dodge_chance:
		_request("flares")
	if ship.overheated or ship.heat >= ship.hull.heat_capacity * 0.75:
		_request("coolant")
	if (intent == "PRESS" or _target_weak(t)) and ship.heat < ship.hull.heat_capacity * 0.35 and rng.randf() < pilot.aggression:
		_request("overclock")


## Hold-and-release: when its strike launcher comes ready, sometimes (aggression x 0.6) stack two
## salvos into one wave to saturate the target's point defense (gives up after 14 s).
func _update_stacking(dt: float) -> void:
	ship.missile_hold = false
	var launcher: WeaponMount = null
	for m in ship.mounts:
		if m.def.kind == WeaponDef.Kind.MISSILE and not m.pd_mode:
			launcher = m
			break
	if launcher == null:
		return
	if _stack_goal == 0 and launcher.cooldown <= 0.0 and launcher.reload_left <= 0.0:
		_stack_goal = 2 if rng.randf() < pilot.aggression * 0.6 else 1
		_stack_time = 0.0
	if _stack_goal >= 2:
		_stack_time += dt
		var room := (launcher.stacked + 1) * launcher.def.salvo <= launcher.mag
		if launcher.stacked < _stack_goal and room and _stack_time < 14.0:
			ship.missile_hold = true
		elif launcher.stacked == 0:
			_stack_goal = 0
	elif _stack_goal == 1 and launcher.cooldown > 0.0:
		_stack_goal = 0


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
	_dodge_cooldown = DODGE_COOLDOWN
	_manoeuvring = false


func _rand_unit() -> Vector3:
	var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	while v.length_squared() < 0.01 or v.length_squared() > 1.0:
		v = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	return v.normalized()
