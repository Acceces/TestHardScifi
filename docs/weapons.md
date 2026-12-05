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

## Mount types and arcs
- **spinal** — fixed along the keel; fires only if the lead direction is within `arc`
  (2–4°) of the nose. Aim it with the whole ship (toggle nose tracking with middle mouse).
- **turret** — fires if the lead direction is within `arc` of the mount's `axis`
  (e.g. dorsal turret: 100° from straight up, so it covers the upper hemisphere plus a bit).
  Pitching/yawing the ship changes which turrets bear.
- **launcher** — always "in arc"; missiles turn on their own.

## Firing
A mount fires when it **wants to** and **can**:
- wants: one of its fire groups is held/latched, *or* one of its groups is on fire at will and
  the hit odds are good, *or* it is in PD mode and has a missile to engage (`weapon_groups.md`);
- can: has a target, solution in range and arc, not overheated, cooldown elapsed, not
  reloading, rounds in the magazine.

## Ammo
`magazine` rounds, then a `reload_time` reload drawing from `total_ammo` (−1 = unlimited).
`magazine = 0` means no ammo at all (laser). Ammo resets each battle for now.

## Point-defense mode
Weapons with `pd_capable` (flak, interceptor missiles) can be set to PD mode in the skirmish
menu or toggled in battle with **B**. A PD mount first looks for the nearest hostile missile
homing on its team within `pd_range` and engages it automatically (no key needed). With no
missiles around, it behaves like a normal mount on the locked target. Interceptor launchers
"claim" a missile so several launchers don't all shoot at the same one.

## Current roster
| Weapon | Slot | Dmg | Rate | Mag / reserve | Speed | Range | APS chance / cost | Heat | Notes |
|---|---|---|---|---|---|---|---|---|---|
| Railgun | spinal | 55 | 1 / 3.5 s + 1.5 s charge | 10 / 20 | 5000 m/s | 7 km | 5% / 25 | 25/shot | near-unstoppable, telegraphed |
| Autocannon | turret | 4 | 9/s | 80 / ∞ | 1400 m/s | 3 km | 35% / 2 | 0.7/shot | saturates APS |
| Flak Cannon | turret | 14 area | 2.2/s | 24 / ∞ | 900 m/s | 2.5 km | 30% / 5 | 2.5/shot | fuse 25 m, blast 35 m, PD default on |
| Pulse Laser | turret | 22/s | continuous | — | light | 5 km (full to 1.5) | bypasses APS | 20/s | runs hot fast |
| Guided Missiles | launcher | 35 | salvo 2 / 4 s | 4 / 8 | 40 + 220 m/s² | 9 km | 60% / 15 | 3/missile | 10 s burn |
| Interceptor Missiles | launcher | 6 | 1 / 0.5 s | 6 / 18 | 60 + 450 m/s² | 2.5 km | 50% / 5 | 1/missile | 4 s burn, PD default on |

Balance status: first pass only (see `roadmap.md`).
