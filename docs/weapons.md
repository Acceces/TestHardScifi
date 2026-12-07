# Weapons

Code: `scripts/battle/weapon_mount.gd` (`WeaponMount`, one per filled hardpoint) and
`scripts/battle/projectile.gd`. Data: `data/weapons/*.tres` (`WeaponDef`).

## Kinds
| Kind | Behaviour |
|---|---|
| `KINETIC` | Unguided round with travel time. Inherits the ship's velocity. Optional `charge_time` (railgun): the weapon must hold a solution for that long before it fires; letting go bleeds the charge off. |
| `FLAK` | Unguided shell with a **time fuse** set to the predicted intercept time plus a **proximity fuse** (`fuse_radius`). Blast damage falls off linearly to `blast_radius`. Also kills missiles in the blast (40%: `Projectile.FLAK_PD_KILL_CHANCE`). |
| `LASER` | Continuous beam while firing. Cannot be intercepted. `damage` is per second; full up to `falloff_start`, linear to 0 at `max_range`. Uses `heat_per_second`. |
| `MISSILE` | Launched from cells along the hardpoint axis, then self-guided. **Never misses** (2026-12-07): guidance (line-of-sight drift cancel whose gain rises as range closes, capped per step) and the motor run for the whole flight (**always full burn, no fuel limit**, 2026-12-07), with up to `missile_max_lateral` of sideways acceleration, and a **25 m proximity fuse** around the target hull's box (`MISSILE_FUSE_RADIUS`). Each missile approaches on its own bearing (offset point ~5° off the target, `APPROACH_OFFSET`) until 3 km out (`APPROACH_TERMINAL`), then homes straight in, so a salvo enters PD range spread out. **Misses** (it came within 800 m and the range is opening again, its target is gone, or its lifetime ran out): motor off, **greyed out** (dark body, grey HUD marker), disarmed (no hits, not a PD target or threat), coasts and **self-destructs 3 s later** (`MISS_DESTRUCT_TIME`). Fires `salvo` missiles 0.18 s apart. The counter is point defense, not dodging. **Evasion** (2026-12-07): while a PD mount engages it or an interceptor homes on it (`Projectile.mark_targeted`, lasts 0.3 s after the last call), a missile flies a sideways pattern on top of its homing, picked at launch: **weave** (side to side), **jolt** (a new random sideways velocity every 0.3–0.6 s) or **corkscrew** (spiral); strength `missile_evade_accel`, position swing ≈ accel / ω² with ω ≈ 4.4–6.9 rad/s; off within 600 m of its own target so it still hits. |

## Module sizes (2026-12-06)
Every weapon and every hardpoint has a module size: **S**, **M**, **L** or **XL**
(`WeaponDef.size`, hardpoint `"size"`).
- A gun fits any hardpoint of **its size or larger** (`WeaponDef.fits`): an S autocannon goes
  on S, M, L or XL; an L railgun only on L or XL.
- **Missiles fit every hardpoint**, and their stats depend on the hardpoint size
  (`WeaponDef.for_hardpoint`, applied when the ship is built; M = the `.tres` stats):

  | Hardpoint | Salvo (and magazine) | Warhead | Guided Missiles example |
  |---|---|---|---|
  | S | x0.5 (min 1) | x0.75 | salvo 1, mag 2, 26 dmg |
  | M | x1 | x1 | salvo 2, mag 4, 35 dmg |
  | L | x1.5 | x1.25 | salvo 3, mag 6, 44 dmg |
  | XL | x2 | x1.5 | salvo 4, mag 8, 53 dmg |

| Weapon | Size |
|---|---|
| Autocannon, Pulse Laser | S |
| Flak Cannon | M |
| Railgun | L |
| Guided / Interceptor Missiles | any (scaled by hardpoint) |

Mount **type** (below) is now only geometry: it decides the firing arc, not what can be fitted.

## Mount types and arcs
- **spinal** — fixed along the keel; fires only if the lead direction is within `arc`
  (2–4°) of the nose. Aim it with the whole ship (toggle nose tracking with middle mouse).
- **turret** — fires if the lead direction is within `arc` of the mount's `axis`
  (e.g. dorsal turret: 100° from straight up, so it covers the upper hemisphere plus a bit).
  Pitching/yawing the ship changes which turrets bear.
- **launcher** — deck cells; a gun fitted here acts like a turret with the cell's 180° arc.
- **Missiles are always "in arc"** on any mount type: they launch along the mount axis and turn on
  their own.

## Firing
A mount fires when it **wants to** and **can**:
- wants: one of its fire groups is held/latched, *or* one of its groups is on fire at will and
  the hit odds are good, *or* it is in PD mode and has a missile to engage (`weapon_groups.md`);
- can: has a target, solution in range and arc, not overheated, cooldown elapsed, not
  reloading, rounds in the magazine.

## Ammo
**Currently unlimited** (`WeaponMount.UNLIMITED_AMMO = true`, 2026-12-06, user request): reserves
never run out, so nothing goes EMPTY; magazines and reloads still apply and the HUD shows only the
magazine count. With the switch off: `magazine` rounds, then a `reload_time` reload drawing from
`total_ammo` (−1 = unlimited). `magazine = 0` means no ammo at all (laser). Ammo resets each battle.

## Point-defense mode
Weapons with `pd_capable` (CIWS, autocannon, flak, interceptor missiles) can be set to PD mode in the
skirmish menu (PD toggle per mount; the in-battle B toggle was removed 2026-12-06). A PD mount first looks for
the nearest hostile missile homing on its team within `pd_range` and engages it automatically
(no key needed). With no missiles around, it behaves like a normal mount on the locked target.
**CIWS is the main counter to missiles** (2026-12-07); the others are part-timers.
- **Acquire time** (`pd_acquire_time`, 0.25 s): a mount stays on the missile it tracks while it
  is in range, and needs this long on each new missile before it fires (HUD: `PD TRACKING`). A
  missile arriving right behind the one just killed can get through: salvos saturate a mount.
- **CIWS** (PD on by default, reach 3 km): a ~33 rounds/s stream; a round passing within 3 m of
  a missile kills it (`Projectile.PD_HIT_RADIUS`). Kills come in the last few hundred metres.
- **Autocannon** (PD on by default, reach 5 km): same kill rule, a third of the rate.
- **Flak** (PD on by default, reach 8 km): time- and proximity-fused shells; blasts kill missiles
  60% of the time (`Projectile.FLAK_PD_KILL_CHANCE`).
- **Evading missiles** spoil the guns' constant-velocity lead (rounds kill only within 3 m).
  Measured with an autocannon + CIWS player vs the Rival (3 duels each): gun PD kills 5–10 with
  no evasion, 3–10 at 300 m/s² (kept: guided missiles 300, ~10 m swing; interceptors 500), 1–3 at
  600, 1 at 1200. Interceptors (proportional homing) and flak (blast radius) are hurt far less.
- **Gap targets** (frontline, 2026-12-07): gun PD (CIWS, autocannon, flak) also engages the
  enemy's interceptors hunting our missiles, at half priority (distance counts double);
  interceptor launchers only take strike missiles. `Battle.find_pd_target`.
- **Interceptor missiles** (PD on by default): **launch reaction** (`pd_launch_delay` 0.5 s,
  2026-12-07): an interceptor goes out 0.5 s after an enemy missile homing on its team is
  launched, at any range, with no acquire time. One launcher fires every 0.5 s, so the second
  missile of a salvo gets its interceptor ~0.9 s after launch. Each interceptor "claims" a
  missile so several launchers don't all chase the same one. In three Rival duels with a dorsal
  interceptor launcher plus the CIWS, no Rival missile got through.

In a test against two Harriers (autopilot, three runs each), the player died in 35–45 s with the
dorsal autocannon off PD, and survived the full 3 minutes (one outright win) with it on PD.

## Current roster
| Weapon | Size | Dmg | Rate | Mag | Speed | Range | Heat | Notes |
|---|---|---|---|---|---|---|---|---|
| Railgun | L | 40 | 1 / 3.5 s + 1.5 s charge | 10 | 15000 m/s | 35 km | 25/shot | can't be shot down, only dodged; telegraphed |
| Autocannon | S | 6 | 9/s | 80 | 4200 m/s | 15 km | 0.7/shot | PD on by default (5 km): gun cover over the gap |
| CIWS | S | 1.5 | ~33/s | 300 | 3500 m/s | 4 km | 0.12/shot | PD on by default (3 km), spread 0.8°; the missile counter |
| Flak Cannon | M | 25 area | 2.2/s | 24 | 2700 m/s | 12.5 km | 2.5/shot | fuse 40 m, blast 55 m, PD on by default (8 km, 60% kill): the gap's area weapon |
| Pulse Laser | S | 30/s | continuous | — | light | 12 km (full to 3) | 20/s | can't be dodged or shot down; short |
| Guided Missiles | any (M stats) | 40 | salvo 4 / 8 s | 8 (32 total, 20 s reload) | 120 + 3000 m/s², always full burn | 45 km | 3/missile | no fuel limit, 40 s life, 3000 m/s² steering, never misses; can't be outrun (5.5x a Harrow's thrust) |
| Interceptor Missiles | any (M stats) | 6 | 1 / 0.5 s | 6 (24 total) | 180 + 6000 m/s², always full burn | 12.5 km | 1/missile | no fuel limit, 20 s life, 5000 m/s² steering, PD on by default: launches 0.5 s after an enemy missile, any range |

Glass cannon (2026-12-06, `glass_cannon.md`): damage raised, APS removed, guided missiles slowed
(from 2000 m/s² for 5 s) so point defense and evasion get a ~5 s window.

Perfectly accurate missiles (2026-12-07): missiles stopped missing (see `MISSILE` above) and CIWS
became the dedicated counter: the Harrow's default ventral flak became a CIWS, autocannon and
flak PD went off by default with 3 km reach, flak's blast kill chance fell to 40%, and PD mounts
got an acquire time. In Rival duels (both ships with one CIWS) about half the missiles get
through (CIWS stops the first of each 2-missile salvo, the second often leaks); duels run
13–24 s and missiles decide them. Before the acquire time a single CIWS stopped every missile,
because rounds aimed at the first missile hit the second flying in the same lane.

Frontline phase 1 (2026-12-07, `frontline.md`): missiles and interceptors **cruise** (hold a
closing speed on their target; thrust only below it, propellant only while thrusting) so they
linger in the gap and meet there. Default loadout (Harrow and Rival) became railgun +
interceptors (dorsal) + flak (ventral) + guided missiles; flak and autocannon PD back on with
gap reach; missiles in bigger, slower salvos; railgun 90 → 40. Also fixed: the guidance's
closing speed had the wrong sign (always 0), so the range-scaled homing gain never applied.
Same day, after play: missiles were too passive (700 m/s², 700 m/s cruise: a Harrow at 540 m/s²
could outrun them). Now the cruise speed is a **floor** (the motor answers at once when the target
burns away), thrust is several times a ship's, and inside 3 km they **sprint** at full burn;
interceptors close on missiles at 3000+ m/s. A ship fleeing at full thrust with no PD took a
whole 4-missile salvo 11 s in (`--flee`).
Then (user, same day): **missiles always burn, with no fuel limit** (cruise speeds and
`missile_fuel` removed), and a missile that misses greys out and self-destructs after 3 s.
Rival duels: 17–32 s; guided missiles never missed; a few interceptors per duel miss (their
missile was shot down by something else, or they passed it). `[Summary]` gained `missed {id: n}`.

Ranges were stretched 5x on 2026-12-06; then, to keep up with the 9x main drives, gun muzzle
speeds went up 3x and missile acceleration/agility 9x (with shorter burns). A railgun slug now
crosses 10 km in ~0.7 s. Unguided weapons are only accurate far inside
their maximum range: fire at will and the AI both wait for reasonable hit odds.
Balance status: first pass only (see `roadmap.md`).
