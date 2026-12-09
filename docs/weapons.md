# Weapons

Code: `scripts/battle/weapon_mount.gd` (`WeaponMount`, one per filled hardpoint) and
`scripts/battle/projectile.gd`. Data: `data/weapons/*.tres` (`WeaponDef`).

## Kinds
| Kind | Behaviour |
|---|---|
| `KINETIC` | Unguided round with travel time. Inherits the ship's velocity. Optional `charge_time` (railgun): the weapon must hold a solution for that long before it fires; letting go bleeds the charge off. |
| `FLAK` | Unguided shell with a **time fuse** set to the predicted intercept time plus a **proximity fuse** (`fuse_radius`). Blast damage falls off linearly to `blast_radius`. Also kills missiles in the blast (40%: `Projectile.FLAK_PD_KILL_CHANCE`). |
| `LASER` | (Removed 2026-12-07 with the pulse laser; the enum value stays so saved kinds keep their numbers.) |
| `MISSILE` | Launched from cells along the hardpoint axis, then self-guided. **Never misses** (2026-12-07): guidance (line-of-sight drift cancel whose gain rises as range closes, capped per step) and the motor run for the whole flight (**always full burn, no fuel limit**, 2026-12-07), with up to `missile_max_lateral` of sideways acceleration, and a **25 m proximity fuse** around the target hull's box (`MISSILE_FUSE_RADIUS`). Each missile approaches on its own bearing (offset point ~5° off the target, `APPROACH_OFFSET`) until 3 km out (`APPROACH_TERMINAL`), then homes straight in, so a salvo enters PD range spread out. **Misses** (it came within 800 m and the range is opening again, its target is gone, or its lifetime ran out): motor off, **greyed out** (dark body, grey HUD marker), disarmed (no hits, not a PD target or threat), coasts and **self-destructs 3 s later** (`MISS_DESTRUCT_TIME`). Strike launchers **stream** one missile at a time (`abilities.md`); PD launchers fire `salvo` missiles 0.18 s apart. The counter is point defense, not dodging. **Evasion** (2026-12-07): while a PD mount engages it or an interceptor homes on it (`Projectile.mark_targeted`, lasts 0.3 s after the last call), a missile flies a sideways pattern on top of its homing, picked at launch: **weave** (side to side), **jolt** (a new random sideways velocity every 0.3–0.6 s) or **corkscrew** (spiral); strength `missile_evade_accel`, position swing ≈ accel / ω² with ω ≈ 4.4–6.9 rad/s; off within 600 m of its own target so it still hits. |

## No magazines or ammo (2026-12-09, user)
Weapons have no magazines, reloads or ammo counts (`WeaponDef.magazine` / `reload_time` /
`total_ammo` and the mount's `mag` / `reserve` / `reload_left`, `_tactical_reload`, the
`RELOAD` / `EMPTY` statuses and HUD lines are gone). Each weapon is limited only by its fire
interval, tuned to the old sustained rates: railgun one every 3.5 s (no more 6 s reload after 10
shots), Missiles stream one every 3.5 s (`fire_interval` 14 / `salvo` 4; S / L hardpoints 7 s /
2.3 s). The AI's crank and PRESS timing use the railgun's time to its next
shot instead of its reload (`ai.md`). Older sections below still mention magazines as history.

## No PD mode on Missiles (2026-12-09, user)
Missiles have no point-defense mode (their PD button is disabled); interceptors are only the
Interceptors ability (`abilities.md`). The leftover code for PD missile launchers is gone:
`WeaponDef.pd_variant` (the 2026-12-07 "merged module": Missiles in PD mode became an interceptor
launcher), `pd_launch_delay` (launch reaction), `pd_gap_fraction`, `Projectile.pd_react`, and the
claim / reach branch of `Battle.pd_candidates` (only PD guns use it now). Older sections below
describe them as history.

## Hardpoint types decide what fits (2026-12-09, user)
A hardpoint takes only weapons of its **type** (hardpoint `"type"`, `WeaponDef.mount`, `WeaponDef.fits`):
| Type (label) | Takes | Harrow |
|---|---|---|
| `spinal` (Spinal) | spinal weapons: Railgun | 1 |
| `turret` (Turret) | turret weapons: Autocannon | 2 (`Turret 1` = dorsal, `Turret 2` = ventral) |
| `launcher` (Cells) | missiles: Missiles | 1 |
`WeaponDef.mount` is empty for most weapons (missiles -> cells, anything else -> turret); the railgun
sets `spinal`. The loadout menu and the 3D viewer label hardpoints by type, numbered when a hull
has several (`HullDef.hardpoint_label`; was id + size, e.g. `DORSAL M`). Hardpoint sizes stay in
the data only to scale missiles (table below); weapon sizes are gone. With one weapon per type for
now, the Wildcard's rolled weapons always match the Rival's (only its PD modes, abilities and
engine vary).

## Module sizes (2026-12-06; fitting by size replaced by types 2026-12-09)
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
| Autocannon | S |
| Flak Cannon | M |
| Railgun | L |
| Missiles | any (scaled by hardpoint) |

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
- wants: it auto-fires (all player weapons, the railgun at odds 0.3) and the
  hit odds are good (`abilities.md`), *or* it is in PD mode and has a missile to engage;
- can: has a target, solution in range and arc, cooldown elapsed, not
  reloading, rounds in the magazine.

## Ammo
**Currently unlimited** (`WeaponMount.UNLIMITED_AMMO = true`, 2026-12-06, user request): reserves
never run out, so nothing goes EMPTY; magazines and reloads still apply and the HUD shows only the
magazine count. With the switch off: `magazine` rounds, then a `reload_time` reload drawing from
`total_ammo` (−1 = unlimited). `magazine = 0` means no ammo at all (laser). Ammo resets each battle.

## Flak removed (2026-12-08, user)
User is cutting "fluff" (features not unique enough or without enough entertaining gameplay),
to add content back one complete feature (mechanics, sounds, VFX) at a time. After the PD changes
flak and the autocannon filled nearly the same role (both automatic, both engaging every missile
from launch at any range); flak's only distinct parts were ~30 chip damage per fight and
multi-kill bursts against swarms, which APS, interceptors and flares already counter. Removed:
`data/weapons/flak.tres`, its fuse / burst detonation (`Projectile._check_fuse`, `_detonate`),
barrage targeting (`WeaponMount._barrage_plan`), `fuse_radius` / `blast_radius`, the
`flak_shot` sound, its info text. `WeaponDef.Kind.FLAK` stays as a reserved enum value (kinds
are stored as numbers in .tres files). The Harrow's default ventral mount and the Rival's are now
a second autocannon (PD): with unique PD targets the two cover two missiles at once. Seen in one
duel after the change (not measured): no missile landed on either side.
The flak sections below are history.

## Point-defense roles (2026-12-07 rework, user)
User: flak becomes "a consistent damage dealer" (long range, hard to dodge, very low damage
against ships and low damage against missiles); the autocannon becomes the **reliable
single-missile defence** that is weak against massed missiles; flak aims at **missile barrages
as a whole** with a **fixed (time) fuze**, a second counter to mass-missile tactics.
- **Flak against ships:** 2 damage per burst (was 25), 55 m blast falloff, 40 m proximity fuse
  on ships, range 24 km (was 18), spread 0.25 deg (was 0.4). Nearly every shell does something
  (~1 damage on average): steady chip damage nobody can dodge, ~30 per ship per fight.
- **Flak point defense = barrage fire** (`WeaponMount._barrage_plan`): for every engageable
  missile it solves the intercept time, predicts every candidate's position at that time
  (constant acceleration), and picks the point with the most missiles within 200 m
  (`BARRAGE_RADIUS`; the other side's interceptors count half). It only fires at missiles when
  that cluster weighs **2 or more** (`BARRAGE_MIN`): lone missiles are left to the autocannon and
  the flak keeps shelling the ship. The shell is aimed at the cluster's predicted centroid and
  bursts on its **time fuse only** (no proximity fuse against missiles); every missile within
  220 m (`FLAK_FRAG_RADIUS`) dies with 30% at the centre falling to 12% at the edge
  (`FLAK_PD_KILL_CHANCE`). Bursts aimed at clusters caught 2-4 missiles each (9 kills in 15
  cluster bursts over 4 duels). Shells fired at the ship still kill missiles they happen to burst
  near (missiles cross the gap), so flak also gets incidental kills.
- **Autocannon = reliable single-missile defence**: reach 9 km (was 5), and a **walk-in**: the
  longer it stays on one missile, the tighter its spread (down to 15% after 0.4 s,
  `PD_WALK_MIN` / `PD_WALK_TIME`) and the wider each round's effective hit radius against that
  missile (5 m up to 25 m, `Projectile.PD_WALK_RADIUS`: the stream covering the missile's weave).
  Once walked in it kills that missile almost every time; it still handles one missile at a
  time with a 0.25 s acquire each, so a swarm overwhelms it. (A second autocannon added nothing
  until unique targets, below: both locked the nearest missile.)
- **Measured** (12 seeds, Rival vs autopilot, both sides summed). Point-defense kills before ->
  after: flak 177 -> 105, APS 129 -> 143, interceptors 79 -> 125, autocannon 11 -> 176. Flak
  damage to ships 1265 -> 770 (on 780 of 1006 shells). Guided missiles landing: 5/347 -> 4/418.
  Swarm counter (player's ventral mount, Rival's swarms): with flak 46/322 swarm missiles hit
  (14%), with a second autocannon instead 54/252 (21%).
- **Unique targets** (2026-12-07, user): each ship distributes its missiles across its point
  defense (`Battle.pd_taken`). A missile is taken if an interceptor claims it or another PD gun
  of the same ship (autocannon, flak's cluster anchor) is engaging it; gun picks
  (`pd_candidates`), flak's cluster anchors and the Interceptors ability
  (`interceptor_target`, and the AI's count of unclaimed missiles) prefer untaken missiles.
  **Guns fall back to a taken missile rather than idle** (2026-12-08, user: "PD seems to not be
  firing at all sometimes"): with strict exclusion an autocannon sat idle about a quarter of the
  time missiles were in reach, usually because an interceptor had claimed the only missile and
  was still on its way.
  Flak still counts every missile toward a cluster's size (a burst hits them all); only its
  anchor must be free. APS is exempt (last-ditch, anything inside 1.5 km). Effect: two
  autocannons now cover two missiles at once (before, both locked the nearest). Measured, the
  Rival's swarm vs the player's ventral mount: flak 43/322 hit (13%), a second autocannon
  10-22% across two 12-seed runs (noisy: the Rival's own flak changes each fight).
- **Tactical reload** (2026-12-08): a PD gun under half a magazine reloads when no missile
  homing on its ship is within twice its PD reach (`WeaponMount._tactical_reload`), so it
  doesn't run dry mid-wave. Autocannon time with missiles in reach (4 seeds), before -> after
  both fixes: firing 42% -> 59%, idle with every missile taken 24% -> 0, reloading 9-16% -> 11%,
  settling onto a new missile (0.25 s acquire) ~25% either way.
- **Engage on launch, no reloads** (2026-12-08, user: "make PD auto fire on any incoming
  missiles 0.5 seconds after they are launched"): PD guns (autocannon, flak) engage every
  hostile missile from 0.5 s after its launch (`Battle.PD_GUN_REACT`) at **any range**, firing
  even when the shells expire short of it (user: "fire regardless"). The autocannon's 9 km
  `pd_range` and flak's 85%-of-the-gap gate no longer apply to guns (interceptor launch logic
  unchanged). Flak **lost its barrage-only rule** (user choice): it engages lone missiles too,
  still aiming at a cluster's centroid when there is one (`BARRAGE_MIN` 0.5). Both guns have **no
  magazine** any more (`magazine = 0`): they fire continuously (no heat either since 2026-12-08); the
  tactical reload no longer applies to them.
- **Stream fire** (2026-12-08, user: make the autocannon look like a stream): ~29 rounds/s at
  2 damage (was 9/s at 6; same damage and heat per second, magazine 250 for the same seconds of
  fire). Guns may now fire several rounds per simulation step (`WeaponMount.update_fire`): the
  cooldown keeps its leftover time, and a round that came due earlier in the step starts where it
  would be by now, so a frame's rounds string out instead of clumping. Kinetic guns only. The
  shift uses the round's velocity **relative to the ship** (the muzzle has already moved with
  it): the full velocity put rounds up to a step of ship travel (~100 m at km/s) ahead of the
  gun, so streams seemed to come from beside the ship (user, fixed 2026-12-08). That still left
  every projectile, from both ships, a step of ship travel ahead of its gun: in a step ships move
  first, then fire, then all projectiles move by their velocity, which includes the launcher's
  km/s the ship had already travelled. A projectile now skips the move in the step it is spawned
  (`Projectile._fresh`), so it starts exactly at the muzzle (user, fixed later the same day). The same day the
  flak burst flash and the missile-kill flash started riding with their source (0.6x the shell's
  velocity, the missile's velocity) instead of staying put in absolute space.
- `STATS=1 tools/duel_batch.sh` totals PD kills and damage by weapon over the batch.
- PD kills are counted per weapon in the battle summary (`pd kills N {"autocannon": ...}`,
  `Battle.record_pd_kill`).

## Point-defense mode
Weapons with `pd_capable` (autocannon, flak, interceptor missiles) can be set to PD mode in the
skirmish menu (PD toggle per mount; the in-battle B toggle was removed 2026-12-06). A PD mount first looks for
the nearest hostile missile homing on its team within `pd_range` and engages it automatically
(no key needed). With no missiles around, it behaves like a normal mount on the locked target.
(The CIWS gun was removed 2026-12-07: the ship's **APS** shield took its place, `aps.md`.)
- **Acquire time** (`pd_acquire_time`, 0.25 s): a mount stays on the missile it tracks while it
  is in range, and needs this long on each new missile before it fires (HUD: `PD TRACKING`). A
  missile arriving right behind the one just killed can get through: salvos saturate a mount.
- **Autocannon** (PD on by default; reach 9 km and walk-in since the rework above).
- **Flak** (PD on by default, 2026-12-07; barrage fire since the rework above, so the
  proximity fuse and kill numbers in this bullet are historical): shells at **8 km/s**.
  It engages a missile once it is within **85% of the gap** (this ship to the missile's
  launcher, `WeaponDef.pd_gap_fraction`; hard cap `pd_range` 30 km, separate from the 18 km
  anti-ship range), so the first bursts meet missiles **around the middle of the gap** (user
  request). Against missiles a burst kills out to 150 m (`FLAK_FRAG_RADIUS`), 35% at the centre
  falling to 14% at the edge (60% / 24% until the missile rebalance); the closest approach of shell and missile over the step counts (an
  end-of-step test made nearly every fused burst miss before). Its lead includes the missile's
  acceleration (`FireControl.lead_accel`, scan + bisection: missiles always burn). Measured
  (3 seeded duels): strike-missile kills mostly at 0.3-0.5 of the gap from the defender (mean
  0.36; was 0.25 with 2.7 km/s shells and a fixed 16 km reach), plus enemy interceptors hunted
  near the far ship and missiles caught leaving the enemy's cells by flak fired at the ship.
- **Evading missiles** spoil the guns' constant-velocity lead (rounds kill only within 3 m).
  Measured with an autocannon + CIWS player vs the Rival (3 duels each): gun PD kills 5–10 with
  no evasion, 3–10 at 300 m/s² (kept: guided missiles 300, ~10 m swing; interceptors 500), 1–3 at
  600, 1 at 1200. Interceptors (proportional homing) and flak (blast radius) are hurt far less.
- **Gap targets** (frontline, 2026-12-07): gun PD (autocannon, flak) also engages the
  enemy's interceptors hunting our missiles, at half priority (distance counts double);
  interceptor launchers only take strike missiles. `Battle.find_pd_target`.
- **Interceptor missiles** (since 2026-12-07 an **ability** with 5 charges, `abilities.md`; before that briefly the Missiles module's PD mode, and before that their own launcher). Notes below are the old launcher behaviour: **launch reaction** (`pd_launch_delay` 0.5 s,
  2026-12-07): an interceptor goes out 0.5 s after an enemy missile homing on its team is
  launched, at any range, with no acquire time. One launcher fires every 0.5 s, so the second
  missile of a salvo gets its interceptor ~0.9 s after launch. Each interceptor "claims" a
  missile so several launchers don't all chase the same one. In three Rival duels with a dorsal
  interceptor launcher plus the CIWS, no Rival missile got through.

In a test against two Harriers (autopilot, three runs each), the player died in 35–45 s with the
dorsal autocannon off PD, and survived the full 3 minutes (one outright win) with it on PD.

## Current roster
Heat was removed 2026-12-08: the Heat column below is history.

| Weapon | Size | Dmg | Rate | Mag | Speed | Range | Heat | Notes |
|---|---|---|---|---|---|---|---|---|
| Railgun | L | 40 | 1 / 3.5 s + 1.5 s charge | 10 | 22500 m/s (15000 until 2026-12-09, user: faster) | 35 km | 25/shot | can't be shot down, only dodged; telegraphed |
| Autocannon | S | 2 | ~29/s (a stream; was 6 dmg at 9/s until 2026-12-08) | 250 | 4200 m/s | 15 km | 0.22/shot | PD on by default (9 km): walks onto one missile at a time, reliable single-missile defence |
| ~~Flak Cannon~~ (removed 2026-12-08) | M | 2 area | 2.2/s | 24 | 8000 m/s | 24 km (PD: 85% of the gap, 30 km cap) | 2.5/shot | ships: fuse 40 m, blast 55 m, steady chip damage; PD on by default: barrage fire into clusters of 2+ missiles, time fuse, frag cloud 220 m |
| Missiles (strike only) | any (M stats) | 40 | **stream: one / 3.5 s** (from salvo 4 / 8 s, mag 8, 20 s reload) | stream | 120 + 3000 m/s², always full burn | 45 km | 3/missile | no fuel limit, 40 s life, 3000 m/s² steering, never misses; can't be outrun (5.5x a Harrow's thrust) |
| Interceptors (ability) | — | 6 | 1 / 0.5 s | 6 (24 total) | 180 + 6000 m/s², always full burn | 12.5 km | 1/missile | no fuel limit, 20 s life, 5000 m/s² steering, PD on by default: launches 0.5 s after an enemy missile, any range |

Glass cannon (2026-12-06, `glass_cannon.md`): damage raised, APS removed, guided missiles slowed
(from 2000 m/s² for 5 s) so point defense and evasion get a ~5 s window.

Perfectly accurate missiles (2026-12-07): missiles stopped missing (see `MISSILE` above) and CIWS
became the dedicated counter: the Harrow's default ventral flak became a CIWS, autocannon and
flak PD went off by default with 3 km reach, flak's blast kill chance fell to 40%, and PD mounts
got an acquire time. In Rival duels (both ships with one CIWS) about half the missiles get
through (CIWS stops the first of each 2-missile salvo, the second often leaks); duels run
13–24 s and missiles decide them. Before the acquire time a single CIWS stopped every missile,
because rounds aimed at the first missile hit the second flying in the same lane.

Missile rebalance (2026-12-07, user): flak's kill chance on missiles 60% -> 35% at the burst
centre; interceptors moved to the Interceptors ability (5 charges) with a 65% kill chance (was
80%), a 60 m proximity warhead (was 12 m) and re-targeting; a new Missile Swarm ability (14 x 12
damage). The Missiles module is strike-only again (no PD mode); default dorsal mount is an
autocannon (PD). Rival duels: 35-48 s; swarms land 3-10 of 14-28, guided missiles 0-2.

Loadout merge (2026-12-07, user): the **pulse laser was removed**; Guided and Interceptor Missiles
became one **Missiles** module (PD off: strike stream; PD on: interceptor launcher; Harrow default
and Rival: dorsal Missiles in PD, cells Missiles strike, `HullDef.default_pd_modes`); flak reach
16 km with acceleration-aware lead and a 150 m fragment cloud vs missiles. Duels 65-96 s; missiles
now rarely land (0-3 per side), the railgun decides most fights.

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
