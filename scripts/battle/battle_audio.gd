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
## Recent damage to the listening ship, [battle time, amount] (hull_stress trigger), and when it
## last played.
var _recent_hits: Array = []
## Own-ability blips (real time, ms): when the last one is due, so several abilities used together
## blip one after another instead of on top of each other (user 2026-12-09: "cannot hear the ping").
var _blip_due := 0
const BLIP_GAP_MS := 120
var _stress_at := -100.0
## Hull stress (2026-12-09, user): this share of max Integrity lost within STRESS_WINDOW s plays the
## mast-strike groan, at most once per STRESS_COOLDOWN s.
const STRESS_SHARE := 0.25
const STRESS_WINDOW := 2.0
const STRESS_COOLDOWN := 6.0


## The engine module's drive pitch (docs/modules.md): Torch 1.0, Vector higher, Cold-gas lower.
func _drive_pitch(s: Ship) -> float:
    return s.engine.drive_pitch if s.engine else 1.0


## Rewind: forget edges and running loops from the moment just left.
func reset() -> void:
    _prev.clear()
    _recent_hits.clear()
    _stress_at = -100.0
    _seen_missiles.clear()
    _chirps_due = 0
    _pd_on_t = 0.0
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
    Sfx.loop("autocannon", "autocannon_loop", stream, "Ship", AUTOCANNON_DB + _pd_settle_db(v, stream, delta), 1.0, 0.0, 0.05)
    # Warnings.
    var sens := sensors()
    _missile_alerts(v, sens and alive, delta)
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
        # Own ability used: the plain HUD blip (2026-12-09, user; the enemy's uses blip heavier, from
        # the HUD), once per activation (Ability.uses): spammed flares blip every time (they blipped
        # only once per 2 s until the user noticed), held interceptors once per launch.
        var uk := "uses|%d" % i
        if sens and _prev.has(uk):
            for n in mini(a.uses - int(_prev[uk]), 3):
                _ability_blip()
        _prev[uk] = a.uses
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
    if ship != battle.view():
        var n := "hit_light" if amount <= 3.0 else ("hit_medium" if amount < 15.0 else ("hit_heavy" if amount < 35.0 else "hit_railgun"))
        emit(ship, n, 2.0)
        return
    if muted():
        return
    # Our hull (2026-12-09, user's pick): the Metal Boom, louder and lower the bigger the hit; the
    # autocannon's tiny hits get its short cut so a stream doesn't wash into one long boom.
    var k := clampf(amount / 40.0, 0.0, 1.0)
    if amount <= 3.0:
        Sfx.play("hit_metal_short", "Ship", -5.0, 1.15)
    else:
        Sfx.play("hit_metal", "Ship", lerpf(-3.0, 5.0, k), lerpf(1.1, 0.85, k))
    # A lot of damage in a short time: the hull groans (the mast strike).
    var now := battle.elapsed
    _recent_hits.append([now, amount])
    var sum := 0.0
    for h: Array in _recent_hits.duplicate():
        if now - float(h[0]) > STRESS_WINDOW:
            _recent_hits.erase(h)
        else:
            sum += float(h[1])
    if sum >= ship.hull.max_integrity * STRESS_SHARE and now - _stress_at >= STRESS_COOLDOWN:
        _stress_at = now
        # Clear, not muffled (2026-12-09, user): the Explosion bus's light treatment instead of the
        # Ship bus's 2.8 kHz low-pass, with the rest of the fight ducked under it.
        Sfx.play("hull_stress", "Explosion", 0.0, 1.0, 0.0, true)
        Sfx.duck()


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


## Missile alerts (2026-12-09, user: the warning looped whenever any missile homed on us, nearly
## always): a short chirp for every missile launched at us (2026-12-09, user: swarms too; queued
## CHIRP_GAP s apart so missiles launched together, in pairs, are each heard), and a
## beeper only when one is about to hit (time to impact under BEEP_TTI s) that nothing of ours is
## handling (no interceptor on it, no PD gun on it: a leaker, act now), pulsing faster as it
## closes (BEEP_SLOW -> BEEP_FAST s between beeps). Measured (2 duels): beeping 9-18 s of 72-82 s;
## with every missile under 4 s it beeped ~60 s of them (they accelerate at 3,000 m/s²).
const CHIRP_GAP := 0.05
const CHIRP_QUEUE_MAX := 16
const BEEP_TTI := 2.0
const BEEP_SLOW := 0.5
const BEEP_FAST := 0.12
var _seen_missiles: Dictionary = {}
var _chirp_t := 0.0
var _chirps_due := 0
var _beep_t := 0.0


func _missile_alerts(v: Ship, on: bool, delta: float) -> void:
    _chirp_t -= delta
    _beep_t -= delta
    var tti := INF
    var fresh := 0
    var live := {}
    for p in battle.missiles:
        if not p.alive or p.missed or p.target != v:
            continue
        live[p.uid] = true
        if not _seen_missiles.has(p.uid):
            fresh += 1
        # Time to impact: closing speed now plus the motor's push along the line of sight.
        var rel := v.global_position - p.global_position
        var d := rel.length()
        var c := (p.velocity - v.velocity).dot(rel / maxf(d, 1.0))
        var a := maxf(p.def.missile_accel, 1.0)
        var t := (-c + sqrt(maxf(c * c + 2.0 * a * d, 0.0))) / a
        if p.pd_claims < 1 and not battle.pd_taken(v, p):
            tti = minf(tti, t)
    _seen_missiles = live
    if not on:
        return
    _chirps_due = mini(_chirps_due + fresh, CHIRP_QUEUE_MAX)
    if _chirps_due > 0 and _chirp_t <= 0.0:
        Sfx.play("missile_beep", "Ui", -16.0, 1.4, 0.03, true)
        _chirps_due -= 1
        _chirp_t = CHIRP_GAP
    if tti < BEEP_TTI and _beep_t <= 0.0:
        Sfx.play("missile_beep", "Ui", -10.0, 1.0, 0.0)
        _beep_t = lerpf(BEEP_FAST, BEEP_SLOW, clampf((tti - 0.3) / (BEEP_TTI - 0.3), 0.0, 1.0))


## PD autocannon stream (2026-12-09, user: it played at full level for as long as the guns fired
## at missiles): after PD_SETTLE_AFTER s on the same missile(s) it eases PD_SETTLE_DB lower; a new
## target brings it straight back up. Firing at a ship stays at full level.
const PD_SETTLE_AFTER := 1.5
const PD_SETTLE_DB := -7.0
var _pd_targets: Array = []
var _pd_on_t := 0.0
var _pd_db := 0.0


func _pd_settle_db(v: Ship, stream: bool, delta: float) -> float:
    var targets: Array = []
    var at_ship := false
    for m in v.mounts:
        if m.def.kind == WeaponDef.Kind.KINETIC and m.def.charge_time <= 0.0 and battle.elapsed - m.last_fire < 0.35:
            # The missile may already be freed (a full-speed replay runs several steps per frame and
            # frees removed projectiles at the end of the frame): skip it. This crashed replays,
            # which the editor's debugger showed as a freeze (2026-12-09).
            var et: Object = m.engaged_target
            if not is_instance_valid(et):
                continue
            if et is Projectile:
                targets.append((et as Projectile).uid)
            else:
                at_ship = true
    targets.sort()
    if not stream or at_ship or targets != _pd_targets:
        _pd_on_t = 0.0
    else:
        _pd_on_t += delta
    _pd_targets = targets
    var want := PD_SETTLE_DB if _pd_on_t > PD_SETTLE_AFTER else 0.0
    # Down over ~0.5 s, back up fast.
    _pd_db = move_toward(_pd_db, want, delta * (14.0 if want < _pd_db else 60.0))
    return _pd_db


## One own-ability blip: its own player (the shared voice pool could hand it to another sound in a
## busy fight), a little louder than the HUD blips (the launch sounds go off at the same moment),
## spaced BLIP_GAP_MS after the previous one.
func _ability_blip() -> void:
    var now := Time.get_ticks_msec()
    var at := maxi(now, _blip_due + BLIP_GAP_MS)
    _blip_due = at
    if at <= now:
        Sfx.play("blip", "Ui", -7.0, 1.0, 0.0, true)
    else:
        get_tree().create_timer(float(at - now) / 1000.0).timeout.connect(func() -> void:
            if is_inside_tree() and not muted():
                Sfx.play("blip", "Ui", -7.0, 1.0, 0.0, true))


## Orion drive pulse: a boom through our hull, or heard from outside for the other ship.
func drive_pulse(ship: Ship, k: float) -> void:
    emit(ship, "orion_pulse", -6.0 + linear_to_db(0.5 + 0.5 * k))


func ability_used(ship: Ship, id: String) -> void:
    match id:
        "interceptors":
            emit(ship, "interceptor_launch", -6.0)
        "swarm":
            emit(ship, "swarm_launch", -8.0)
        "flares":
            emit(ship, "flares_launch", -4.0)
