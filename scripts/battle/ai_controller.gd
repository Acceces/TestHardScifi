class_name AIController
extends RefCounted
## Enemy (and debug autopilot) pilot. Drives the same Ship inputs as the player.
## Behaviour: hold preferred range with velocity control, jink sideways at random,
## keep the nose on target (spinal ships) or on the thrust vector, light the main drive
## when the nose lines up with the needed thrust, hold every trigger, and dodge railgun
## charges and incoming missiles with a hard sideways RCS burst. See docs/ai.md.

## Seconds a dodge burst lasts, and the minimum gap between dodges.
const DODGE_TIME := 0.9
const DODGE_COOLDOWN := 2.0

var battle: Battle
var ship: Ship
var def: EnemyDef
var _jink := Vector3.ZERO
var _jink_timer := 0.0
var _think_timer := 0.0
var _dodged: Dictionary = {}
var _dodge_dir := Vector3.ZERO
var _dodge_left := 0.0
var _dodge_cooldown := 0.0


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
		ship.thrust_input = Vector3.ZERO
		ship.main_drive = false
		return

	var to := t.global_position - ship.global_position
	var dist := to.length()
	var dir := to / maxf(dist, 0.01)
	var rel_v := ship.velocity - t.velocity
	var closing := rel_v.dot(dir)

	# Range keeping: pick a closing speed proportional to range error, thrust to match it.
	var desired_closing := clampf((dist - def.preferred_range) * 0.12, -def.max_closing, def.max_closing)
	var radial_cmd := clampf((desired_closing - closing) / 25.0, -1.0, 1.0)

	_jink_timer -= dt
	if _jink_timer <= 0.0:
		_jink_timer = randf_range(def.jink_interval.x, def.jink_interval.y)
		_jink = FireControl.random_unit() * def.jink_strength
	var lateral := _jink - dir * _jink.dot(dir)
	var lat_v := rel_v - dir * closing
	if lat_v.length() > def.max_lateral_speed:
		lateral -= lat_v.normalized() * 0.8

	var input := dir * radial_cmd + lateral
	_dodge_cooldown -= dt
	if _dodge_left > 0.0:
		_dodge_left -= dt
		input = _dodge_dir
	ship.thrust_input = input.limit_length(1.0)
	# Main drive only when the nose already points where the thrust is needed.
	ship.main_drive = _dodge_left <= 0.0 and input.length() > 0.5 \
		and ship.forward().dot(input.normalized()) > 0.85 and absf(desired_closing - closing) > 20.0

	var face := dir
	if def.face_target:
		for m in ship.mounts:
			if m.mount_type() == "spinal" and m.engaged_target == t:
				face = m.aim_dir
				break
	elif input.length() > 0.4:
		face = input.normalized()
	ship.desired_basis = FireControl.look_basis(face, ship.global_basis.y)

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
		# Missiles close at ~2-3 km/s at these ranges: react with a few seconds to spare.
		if to_p.length() < 4000.0:
			_dodged[id] = true
			if randf() < def.dodge_chance:
				_dodge(to_p.normalized())
				return


func _dodge(threat_dir: Vector3) -> void:
	_dodge_dir = FireControl.perpendicular(threat_dir).rotated(threat_dir, randf() * TAU)
	_dodge_left = DODGE_TIME
	_dodge_cooldown = DODGE_COOLDOWN
