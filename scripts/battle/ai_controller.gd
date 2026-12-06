class_name AIController
extends RefCounted
## Enemy (and debug autopilot) pilot. Drives the same Ship inputs as the player: only the
## main drive along the nose plus rotation (no RCS since 2026-12-06). See docs/ai.md.
##
## Each frame it works out the relative velocity it wants (range keeping plus a random
## sideways jink) and the change needed to get there. When that change is large it
## MANOEUVRES: turns the nose toward it and burns once aligned. Otherwise it ATTACKS: nose on
## the target (railgun lead for spinal ships). Hysteresis stops it flip-flopping. Dodges
## (railgun charges, incoming missiles) are short turn-and-burns sideways to the threat.

## Seconds of burn per dodge, and the minimum gap between dodges.
const DODGE_TIME := 0.8
const DODGE_COOLDOWN := 2.5
## Burn when the nose is within this of the wanted direction (cosine).
const ALIGN_COS := 0.94
## A jink now costs a turn away from the target, so jinks come this much less often than
## the EnemyDef interval (tuned back when RCS jinked without turning).
const JINK_INTERVAL_SCALE := 3.0
## After a manoeuvre, keep the nose on the target at least this long so guns get to fire,
## unless the velocity error grows past URGENT x the deadband.
const ATTACK_MIN_TIME := 2.5
const URGENT := 3.0
## Seconds of look-ahead for asteroid avoidance.
const AVOID_TIME := 4.0

var battle: Battle
var ship: Ship
var def: EnemyDef
var _jink_timer := 0.0
var _think_timer := 0.0
var _dodged: Dictionary = {}
var _dodge_dir := Vector3.ZERO
var _dodge_left := 0.0
var _dodge_cooldown := 0.0
var _manoeuvring := false
var _attack_left := 0.0
var _dodge_turn_left := 0.0


func _init(p_battle: Battle, p_ship: Ship, p_def: EnemyDef) -> void:
	battle = p_battle
	ship = p_ship
	def = p_def
	_think_timer = randf() * def.reaction_time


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
		return

	var to := t.global_position - ship.global_position
	var dist := to.length()
	var dir := to / maxf(dist, 0.01)
	var rel_v := ship.velocity - t.velocity
	var closing := rel_v.dot(dir)

	# Only the closing speed is steered. Matching the target's sideways velocity would mean
	# turning away every time it jinks, so both sides would spend the fight nose-off.
	var desired_closing := clampf((dist - def.preferred_range) * 0.12, -def.max_closing, def.max_closing)
	var dv := dir * (desired_closing - closing)

	# Hysteresis on how big a closing error is worth turning away from the target for.
	var deadband := maxf(def.max_closing * 0.3, 150.0)
	_attack_left -= dt
	if _manoeuvring and dv.length() < deadband * 0.4:
		_manoeuvring = false
		_attack_left = ATTACK_MIN_TIME
	elif not _manoeuvring and _dodge_left <= 0.0 and dv.length() > deadband * (URGENT if _attack_left > 0.0 else 1.0):
		_manoeuvring = true

	# Jinks: short sideways burns (same mechanics as a dodge), never inside the attack window.
	_jink_timer -= dt
	if _jink_timer <= 0.0:
		_jink_timer = randf_range(def.jink_interval.x, def.jink_interval.y) * JINK_INTERVAL_SCALE
		if _attack_left <= 0.0 and not _manoeuvring and _dodge_left <= 0.0:
			var burn := def.max_lateral_speed * def.jink_strength * 0.5 / maxf(ship.hull.main_accel, 1.0)
			_sidestep(dir, burn)

	_dodge_cooldown -= dt
	var face := dir
	var burn_dir := Vector3.ZERO
	if _dodge_left > 0.0:
		# The clock runs only while burning (turning to the dodge heading is free), with a cap.
		_dodge_turn_left -= dt
		if ship.forward().dot(_dodge_dir) > ALIGN_COS:
			_dodge_left -= dt
		if _dodge_turn_left <= 0.0:
			_dodge_left = 0.0
		burn_dir = _dodge_dir if _dodge_left > 0.0 else Vector3.ZERO
	elif _manoeuvring:
		burn_dir = dv.normalized()
	# Asteroid avoidance beats everything: if the current course runs into the rock within
	# AVOID_TIME, turn and burn straight away from it.
	var rock := battle.asteroid
	if rock and ship.velocity.length_squared() > 1.0:
		var ahead := ship.global_position + ship.velocity * AVOID_TIME
		if rock.segment_hit_t(ship.global_position, ahead, ship.radius() * 3.0) >= 0.0:
			burn_dir = rock.outward(ship.global_position)
			_manoeuvring = false
	if burn_dir != Vector3.ZERO:
		face = burn_dir
	elif def.face_target:
		for m in ship.mounts:
			if m.mount_type() == "spinal" and m.engaged_target == t:
				face = m.aim_dir
				break
	ship.desired_basis = FireControl.look_basis(face, ship.global_basis.y)
	ship.main_drive = burn_dir != Vector3.ZERO and ship.forward().dot(burn_dir) > ALIGN_COS

	_think_timer -= dt
	if _think_timer <= 0.0:
		_think_timer = def.reaction_time
		_evaluate_threats(dir)


func _evaluate_threats(dir_to_target: Vector3) -> void:
	if _dodge_cooldown > 0.0:
		return
	for s in battle.enemies_of(ship):
		for m in s.mounts:
			if m.charging and m.engaged_target == ship and m.charge > m.def.charge_time * 0.4:
				if randf() < def.dodge_chance:
					_dodge(dir_to_target)
				return
	for p in battle.projectiles:
		if not p.alive or not p.is_missile or p.target != ship:
			continue
		var id := p.get_instance_id()
		if _dodged.has(id):
			continue
		var to_p := p.global_position - ship.global_position
		# Missiles close at up to ~10 km/s: react while there is still time to sidestep.
		if to_p.length() < 9000.0:
			_dodged[id] = true
			if randf() < def.dodge_chance:
				_dodge(to_p.normalized())
				return


## Sidestep a threat: a burn perpendicular to it.
func _dodge(threat_dir: Vector3) -> void:
	_sidestep(threat_dir, DODGE_TIME)
	_dodge_cooldown = DODGE_COOLDOWN
	_manoeuvring = false


## Burn `seconds` perpendicular to `axis`, picking the sideways direction closest to where the
## nose already points so the turn is as short as possible.
func _sidestep(axis: Vector3, seconds: float) -> void:
	var nose := ship.forward()
	var side := nose - axis * nose.dot(axis)
	if side.length_squared() < 0.01:
		side = FireControl.perpendicular(axis)
	_dodge_dir = side.normalized()
	_dodge_left = seconds
	_dodge_turn_left = seconds + 3.0
