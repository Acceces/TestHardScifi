# Weapons

Code: `scripts/battle/weapon_mount.gd` (`WeaponMount`, one per filled hardpoint) and
`scripts/battle/projectile.gd`. Data: `data/weapons/*.tres` (`WeaponDef`).

## Kinds
| Kind | Behaviour |
|---|---|
| `KINETIC` | Unguided round with travel time. Inherits the ship's velocity. Optional `charge_time` (railgun): the weapon must hold a solution for that long before it fires; letting go bleeds the charge off. |
| `FLAK` | Unguided shell with a **time fuse** set to the predicted intercept time plus a **proximity fuse** (`fuse_radius`). Blast damage falls off linearly to `blast_radius`. Also kills missiles in the blast (85%). |
| `LASER` | Continuous beam while firing. Cannot be intercepted. `damage` is per second; full up to `falloff_start`, linear to 0 at `max_range`. Uses `heat_per_second`. |
| `MISSILE` | Launched from cells along the hardpoint axis, then self-guided (line-of-sight guidance with drift cancel). Burns for `missile_fuel` seconds, then coasts. Fires `salvo` missiles 0.18 s apart. |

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
Weapons with `pd_capable` (autocannon, flak, interceptor missiles) can be set to PD mode in the
skirmish menu (PD toggle per mount; the in-battle B toggle was removed 2026-12-06). A PD mount first looks for
the nearest hostile missile homing on its team within `pd_range` and engages it automatically
(no key needed). With no missiles around, it behaves like a normal mount on the locked target.
- **Autocannon** (PD off by default, reach 8 km): leads the missile and fires a stream; a round
  passing within 3 m of a missile kills it (`Projectile.PD_HIT_RADIUS`). Accuracy comes from
  volume of fire.
- **Flak** (PD on by default, reach 6 km): time- and proximity-fused shells; blasts kill missiles
  85% of the time.
- **Interceptor missiles** (PD on by default, reach 7.5 km): each launcher "claims" a missile so
  several launchers don't all chase the same one.

In a test against two Harriers (autopilot, three runs each), the player died in 35–45 s with the
dorsal autocannon off PD, and survived the full 3 minutes (one outright win) with it on PD.

## Current roster
| Weapon | Size | Dmg | Rate | Mag | Speed | Range | Heat | Notes |
|---|---|---|---|---|---|---|---|---|
| Railgun | L | 90 | 1 / 3.5 s + 1.5 s charge | 10 | 15000 m/s | 35 km | 25/shot | can't be shot down, only dodged; telegraphed |
| Autocannon | S | 6 | 9/s | 80 | 4200 m/s | 15 km | 0.7/shot | PD on by default (8 km), falls back to the target |
| CIWS | S | 1.5 | ~33/s | 300 | 3500 m/s | 4 km | 0.12/shot | PD on by default (3 km); last-ditch missile killer |
| Flak Cannon | M | 25 area | 2.2/s | 24 | 2700 m/s | 12.5 km | 2.5/shot | fuse 40 m, blast 55 m, PD reach 6 km, default on |
| Pulse Laser | S | 30/s | continuous | — | light | 12 km (full to 3) | 20/s | can't be dodged or shot down; short |
| Guided Missiles | any (M stats) | 60 | salvo 2 / 4 s | 4 | 120 + 700 m/s² | 45 km | 3/missile | 8 s burn (~5.6 km/s), 20 s life |
| Interceptor Missiles | any (M stats) | 6 | 1 / 0.5 s | 6 | 180 + 4000 m/s² | 12.5 km | 1/missile | 3 s burn, PD reach 7.5 km, default on |

Glass cannon (2026-12-06, `glass_cannon.md`): damage raised, APS removed, guided missiles slowed
(from 2000 m/s² for 5 s) so point defense and evasion get a ~5 s window.

Ranges were stretched 5x on 2026-12-06; then, to keep up with the 9x main drives, gun muzzle
speeds went up 3x and missile acceleration/agility 9x (with shorter burns). A railgun slug now
crosses 10 km in ~0.7 s. Unguided weapons are only accurate far inside
their maximum range: fire at will and the AI both wait for reasonable hit odds.
Balance status: first pass only (see `roadmap.md`).
