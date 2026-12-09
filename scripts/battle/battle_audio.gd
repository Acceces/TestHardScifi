class_name BattleAudio
extends Node
## What a battle sounds like (docs/audio.md), heard from the listening ship: Battle.view() (the
## player live, the followed ship in a replay). Its own guns, drive, hits and abilities come
## through the hull (Sfx "Ship" bus); everything else is outside (Sfx "External": low-passed,
## quieter with distance). Loops and warnings are polled from state every frame; one-off events
## are called in by the simulation (Battle, Ship, Projectile). Presentation only: reads the
## simulation, never writes it, never uses the gameplay RNG.

var battle: Battle
## Autocannon stream and tail level (dB).
const AUTOCANNON_DB := -14.0
## Edge detection: key -> last value.
var _prev: Dictionary = {}
var _listener: Ship
var _rcs_cooldown := 0.0
## The drive's ignition one-shot, cut short if the burn ends first.
var _ignite: AudioStreamPlayer


## The engine module's drive pitch (docs/modules.md): Torch 1.0, Vector higher, Cold-gas lower.
func _drive_pitch(s: Ship) -> float:
	return s.engine.drive_pitch if s.engine else 1.0


## Rewind: forget edges and running loops from the moment just left.
func reset() -> void:
	_prev.clear()
	_ignite = null
	Sfx.stop_loops()


func _exit_tree() -> void:
	Sfx.stop_loops()


## Cockpit sensor sounds (warnings, alerts, ability pings, HUD blips): not in the replay free
## camera, where there is no cockpit to hear them from (user, 2026-12-08).
func sensors() -> bool:
	return not (battle.replay != null and battle.camera.freecam)


func muted() -> bool:
	return Sfx.leaving or battle.replay_check or battle.seeking or battle.paused or (battle.replay != null and (battle.replay_paused or battle.replay_speed > 3.0))


func _process(delta: float) -> void:
	if muted():
		Sfx.stop_loops()
		return
	var v := battle.view()
	if v != _listener:
		_listener = v
		_prev.clear()
	var alive := v.alive
	# Main drive (one recording cut three ways, docs/audio.md): ignition when it lights, the burn
	# loop fading in under it (louder with the throttle), and a cut-off when it stops. The
	# ignition is cut short if the burn ends first, so taps don't stack.
	var burning := alive and v.drive_throttle > 0.02
	var was := bool(_prev.get("drive", false))
	if burning and not was:
		_ignite = Sfx.play("drive_ignite", "Ship", -4.0, _drive_pitch(v), 0.02)
	elif was and not burning:
		Sfx.fade_out(_ignite, 0.06)
		_ignite = null
		Sfx.play("drive_shutdown", "Ship", -4.0, _drive_pitch(v), 0.02)
	_prev["drive"] = burning
	Sfx.loop("drive", "drive_loop", burning, "Ship", linear_to_db(0.35 + 0.65 * v.drive_throttle) - 4.0, _drive_pitch(v), 0.9, 0.06)
	# RCS: a puff when a translation burn starts, and a cold-gas hiss for as long as any
	# thruster fires (translation or rotation), following how hard they fire (2026-12-09).
	_rcs_cooldown -= delta
	var rcs := alive and v.thrust_input.length() > 0.3
	var rcs_db := v.engine.rcs_db if v.engine else 0.0
	if rcs and not _prev.get("rcs", false) and _rcs_cooldown <= 0.0:
		Sfx.play("rcs_puff", "Ship", -12.0 + rcs_db, 1.0, 0.1)
		_rcs_cooldown = 0.15
	_prev["rcs"] = rcs
	var hiss := alive and v.rcs_level > 0.05
	Sfx.loop("rcs", "rcs_loop", hiss, "Ship", -16.0 + rcs_db + linear_to_db(0.3 + 0.7 * v.rcs_level), 1.0, 0.05, 0.12)
	# Own guns: railgun charge (pitch rises with the charge), autocannon stream while firing.
	var charge := -1.0
	var stream := false
	for m in v.mounts:
		if not alive:
			break
		if m.charging and m.def.charge_time > 0.0:
			charge = m.charge / m.def.charge_time
		if m.def.kind == WeaponDef.Kind.KINETIC and m.def.charge_time <= 0.0 and battle.elapsed - m.last_fire < 0.35:
			stream = true
	Sfx.loop("rail_charge", "railgun_charge", charge >= 0.0, "Ship", -4.0, 0.7 + 0.9 * maxf(charge, 0.0))
	# Stream loop while firing (gaps up to 0.35 s, e.g. settling onto the next missile, count as
	# continuous); the burst's tail when it stops.
	# Level AUTOCANNON_DB: -14 dB (was -5, then -9; user 2026-12-08: "reduce ... by a bit", "quieter").
	if not stream and bool(_prev.get("stream", false)):
		Sfx.play("autocannon_tail", "Ship", AUTOCANNON_DB, 1.0, 0.02)
	_prev["stream"] = stream
	Sfx.loop("autocannon", "autocannon_loop", stream, "Ship", AUTOCANNON_DB, 1.0, 0.0, 0.05)
	# Warnings.
	var sens := sensors()
	Sfx.loop("missile_warning", "missile_warning_loop", sens and alive and battle.missiles_targeting(v) > 0, "Ui", -14.0)
	for s in battle.enemies_of(v):
		for m in s.mounts:
			var key := "rail|%d|%s" % [s.get_instance_id(), m.id]
			var on := m.charging and m.engaged_target == v
			if sens and on and not _prev.get(key, false):
				Sfx.play("rail_warning", "Ui", -8.0, 1.0, 0.0)
			_prev[key] = on
	# Abilities ready again, charges back.
	for i in v.abilities.size():
		var a := v.abilities[i]
		var rk := "ready|%d" % i
		var ck := "charges|%d" % i
		var ready := a.ready()
		var ch := int(a.charges)
		if sens and _prev.has(rk):
			if ready and not bool(_prev[rk]):
				Sfx.play("ability_ready", "Ui", -14.0, 1.0, 0.0)
			elif a.charges >= 0.0 and ch > int(_prev[ck]):
				Sfx.play("charge_tick", "Ui", -10.0, 1.0, 0.0)
		_prev[rk] = ready
		_prev[ck] = ch


# ------------------------------------------------------------------ events from the simulation

## A sound from `ship`: through our hull if it is the listening ship, else outside, quieter
## with distance (about -10 dB at 10 km, -15 dB at 30 km).
func emit(ship: Ship, name: String, db := 0.0, pitch := 1.0) -> void:
	if ship == null:
		return
	emit_at(ship.global_position, name, db, pitch, ship == battle.view())


func emit_at(pos: Vector3, name: String, db := 0.0, pitch := 1.0, own := false) -> void:
	if muted():
		return
	if own:
		Sfx.play(name, "Ship", db, pitch)
		return
	var d := pos.distance_to(battle.view().global_position)
	var att := -14.0 * log(maxf(d, 2000.0) / 2000.0) / log(10.0)
	Sfx.play(name, "External", db + att, pitch)


func weapon_fired(m: WeaponMount) -> void:
	match m.def.kind:
		WeaponDef.Kind.MISSILE:
			emit(m.ship, "missile_launch", -4.0)
		_:
			if m.def.charge_time > 0.0:
				emit(m.ship, "railgun_shot", 0.0)


## A hit on `ship`: picked by damage (light rounds ping, missiles thud, a railgun slug booms).
func ship_hit(ship: Ship, amount: float) -> void:
	var n := "hit_light" if amount <= 3.0 else ("hit_medium" if amount < 15.0 else ("hit_heavy" if amount < 35.0 else "hit_railgun"))
	emit(ship, n, -2.0 if ship == battle.view() else 2.0)


## The user's explosion recording (2026-12-08): starts at the kill; its blast at 0.51 s is when
## the ship breaks apart (Ship.CRIPPLE_TIME), its later booms the aftershocks.
func ship_destroyed(ship: Ship) -> void:
	if muted():
		return
	# Its own clear bus, no distance fade (the enemy's a little quieter), everything else ducked.
	Sfx.play("ship_explosion", "Explosion", 0.0 if ship == battle.view() else -3.0, 1.0, 0.0, true)
	Sfx.duck()


func pd_kill(pos: Vector3) -> void:
	emit_at(pos, "pd_pop", -6.0, 1.0)


func ability_used(ship: Ship, id: String) -> void:
	match id:
		"interceptors":
			emit(ship, "interceptor_launch", -6.0)
		"swarm":
			emit(ship, "swarm_launch", -8.0)
		"flares":
			emit(ship, "flares_launch", -4.0)

