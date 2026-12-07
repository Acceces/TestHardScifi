# Frontline: the battle in the gap (design, 2026-12-07)

The duel moves away from two ships trading shots and toward a **mini battlefield in the space
between them**. Missiles, interceptors, flak bursts, drones, mines and decoys meet and fight there;
the two ships act as **carriers / support**: they deploy into the gap, feed it, cover it with
guns, and take damage when their side of the front collapses and something breaks through.

## Decisions (user, 2026-12-07)
| Topic | Decision |
|---|---|
| Direct fire | **Kept but nerfed.** Railgun, autocannon and laser can still hit a ship across the gap, but rarely land on an alert target; mostly they shoot into the battlefield (missiles, drones, mines). |
| Control | **Launch only.** The player picks what to launch and when; everything acts on its own after launch. No in-flight orders. |
| New units | All four, built in order: **loitering drones**, **flak mines / pickets**, **decoys / flares**, **escort missiles**. |
| Pace | **1–3 min tug of war.** Projectiles linger 10–20 s in the gap; the front visibly shifts; a ship dies when its side of the front collapses. |

## The model
- **Speed.** Today a missile crosses the gap in ~4 s and is decided at the ship (CIWS kills in
  the last few hundred metres). Gap units get a **cruise speed relative to their target** (strike
  missiles ~700 m/s, interceptors ~1200 m/s), so a 10–15 km gap holds them for 10–20 s and they
  meet in the middle.
- **Everything hostile is a target.** Point defense is no longer only "the missile about to hit
  me": flak, autocannon, interceptors and drones engage hostile gap units wherever they are in
  reach. The CIWS stays the last-ditch layer at the hull.
- **Roles of gap units** (`WeaponDef` data):
  - *strike*: goes for the enemy ship (guided missiles, escort missiles);
  - *intercept*: goes for hostile strike units (interceptor missiles);
  - *screen*: holds a point in the gap and shoots or bursts on hostile units passing (drones,
    flak mines);
  - *decoy*: pulls hostile seekers off their target (flares).
- **Where the front is.** No explicit line: it emerges where the two sides' screens and
  interceptors meet. A launch-only screen unit stations at a fixed fraction of the gap from its
  own ship; the side with more surviving screen pushes the meeting point toward the enemy.
- **Ships as support.** Magazines and launch timing matter (resupply = reload); guns cover the
  gap; railgun / laser punish a ship that drifts or overheats.

## Build order
### Phase 1 — slow the gap war down (core)
- Strike missiles and interceptors get a cruise speed (relative to their target) instead of
  accelerating until burnout; longer lifetimes; propellant used only while thrusting.
- Flak and autocannon PD reach the gap (flak = the gap's area weapon, autocannon = gun cover);
  CIWS stays short.
- Direct fire nerf (railgun damage / odds) so the gap decides fights.
- Measure: projectiles alive in the gap, where kills happen (distance from each ship), duel
  length (target 1–3 min).

**Built 2026-12-07.** Cruise speeds: strike missiles 700 m/s, interceptors 1200 m/s closing
(`WeaponDef.missile_cruise_speed`). Gun PD also engages enemy interceptors (half priority). Flak PD
8 km / 60% kill, autocannon PD 5 km, both on by default. Default loadout (Harrow, Rival): railgun,
interceptors (dorsal), flak (ventral), guided missiles (cells). Missiles 40 damage in salvos of 4
every 8 s (magazine 8, 32 total, 20 s reload); interceptors 24 total; railgun 40 damage.
`[Summary]` gained `front [...]` (kills per fifth of the gap).

Results (8 Rival duels vs the average-pilot autopilot): **26–86 s** (most 50–75 s), 30–60 kills in
the gap per duel spread over the first four fifths from each ship (e.g. `front [8, 6, 2, 6, 1]`),
2–4 missile hits per side, railgun 0–3 hits. Along the way: with 60-damage missiles in 2-salvos
every 4 s duels ended in 35 s once both magazines emptied; launch cadence sets the pace.
Still short of the 1–3 min target; the next units (drones, mines) should lengthen it.

**Aggressive missiles (2026-12-07, after play).** Missiles were too passive: a ship could outrun
them. Cruise became a minimum closing speed (missiles 1500 m/s, interceptors 3000 m/s) with
far more thrust (3000 / 6000 m/s²) and a full-burn sprint inside 3 km. Missiles and interceptors
now clash head-on in the **middle of the gap** (`front` bins peak at 0.4–0.6), but duels got
shorter and very uniform: **~35 s** in 5 of 5, with the railgun back to 1–3 hits per side.

**Always burning (2026-12-07, user).** Missiles and interceptors now burn at full thrust with no
fuel limit (the cruise speeds above are gone); a missile that misses greys out and self-destructs
after 3 s (`weapons.md`). The gap war is faster: duels 17–32 s.

**Missile stream + spawn range (2026-12-07, user).** Strike launchers stream one missile every
3.5 s instead of dumping magazines, and ships start just outside engagement range (33.5 km):
duels 47–56 s, a steady flow through the gap (`abilities.md`, `combat.md`).

**Evasion (2026-12-07).** Missiles and interceptors weave, jolt or corkscrew while targeted
(`weapons.md`); drones (phase 2) should reuse `Projectile._update_evasion`.

### Phase 2 — loitering drones
Small gun drones launched from cells/turret mounts: fly to a station in the gap (a fixed
fraction of the way to the enemy, held relative to both ships), shoot hostile gap units within
~2 km, have a little Integrity, can be shot down by flak, guns, interceptors and other drones.
Expire after a while or when out of ammo.

### Phase 3 — flak mines / pickets
Slow charges seeded into the gap that park at a station and burst on hostile units (and ships)
passing close. Cheap area denial; a carpet of them is a wall a missile wave has to break.

### Phase 4 — decoys / flares
Launched toward the incoming threat axis; each hostile missile seeker nearby has a chance to
re-target the decoy. Cheap, short-lived, soft-kill.

### Phase 5 — escort missiles
Strike missiles that fly with a small escort that shoots down interceptors (and decoys) heading
for the strike missile.

### Phase 6 — reading the battlefield
HUD / camera for the gap: markers for own and hostile units in the gap, a sense of where the
front is (e.g. a ribbon between the ships showing who holds how much), kill events in the
middle. AI: launch timing (waves, screening before striking, answering a wave with interceptors).
