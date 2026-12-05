# Ships

`scripts/battle/ship.gd` (`Ship`), data in `data/hulls/*.tres` (`HullDef`).

Every ship — player or AI — is the same class. A controller writes these inputs each frame:
`thrust_input` (world vector, ≤1), `boost`, `quick_boost_request`, `flight_assist`,
`fire_groups[4]`, `desired_basis`, `target`, `aim_local`.

## Translation: main drive vs RCS
The thrust request is split in two:
- the part along the ship's **nose** (positive only) uses the **main drive**: `main_accel`,
  multiplied by `boost_mult` while Shift is held;
- everything else (sideways, backwards) uses **RCS**: `rcs_accel` (much weaker).

So **where you point the ship decides how hard you can accelerate in a given direction**. To
open range fast you must turn the drive toward the enemy, which takes the spinal railgun off
target. This is the core movement/facing trade-off.

Harrow: main 60 m/s² (≈6 g), boost ×2 (≈12 g), RCS 18 m/s².

## Rotation
The attitude controller steers toward `desired_basis` with a bang-bang profile limited by
`max_turn_rate` (deg/s) and `turn_accel` (deg/s²), so heavy ships swing slowly and overshoot
is avoided. The player's mouse moves `desired_basis` (shown as a small cross on the HUD), up
to 80° ahead of the actual nose.

## Flight assist (Z)
When on and there is no thrust input, the ship thrusts to **cancel its velocity relative to
its target** (or to zero if there is no target), never overshooting. It spends propellant
like any other thrust, and is limited by the same drive/RCS split. AI ships fly with it off.

## Quick boost (V)
Instant `quick_boost_dv` (Harrow 45 m/s) in the current input direction (or along the nose
if no input). Costs that much propellant plus `quick_boost_heat`, has `quick_boost_cooldown`,
and is unavailable while overheated. This is the main tool for dodging railgun slugs: a
45 m/s sidestep moves ~50 m during a slug's ~1 s flight.

## Propellant
`propellant_dv` is the battle's delta-v budget (Harrow 4000 m/s). Every m/s of acceleration
(drive, RCS, flight assist, quick boost) is subtracted. At zero the ship can only rotate.
Refills after each battle (decision #14).

## Heat
`heat_capacity` and `heat_dissipation` (radiators). Weapons add `heat_per_shot` /
`heat_per_second`; boosting adds `boost_heat_per_second`; quick boost adds a lump. At 100%
the ship is **overheated**: weapons and quick boost go offline until heat drops below 40%.
Radiator panels on the model glow orange as heat rises.

## Hull fields (HullDef)
See the comments in `scripts/data/hull_def.gd`. Layout fields:
- `half_extents` — the oriented hit box.
- `hardpoints` — `{id, type, pos, axis, arc, group}`. `type` is `spinal` / `turret` /
  `launcher`. Spinal arcs are measured from the nose, turret arcs from `axis`. `group` (0–5)
  is the hardpoint's **default** fire group; players regroup freely (`weapon_groups.md`).
- `aim_points` — up to 5 `{name, pos}` presets for keys 1–5 when this hull is targeted.
- `model_parts`, `drive_nozzles`, `drive_scale` — placeholder visuals (`ShipModelBuilder`).

## Current hulls
| Hull | Role | Integrity | APS / Reserve | Main / RCS | Turn | Hardpoints |
|---|---|---|---|---|---|---|
| Harrow (player) | corvette | 300 | 120 / 400 | 60 / 18 | 70°/s | spinal, dorsal turret, ventral turret, launcher cells |
| Kite | interceptor | 90 | 40 / 60 | 90 / 30 | 120°/s | dorsal turret |
| Mauler | gunship | 260 | 140 / 300 | 40 / 12 | 45°/s | spinal, dorsal turret, ventral turret |
| Harrier | missile boat | 150 | 80 / 150 | 55 / 18 | 60°/s | 2 launchers, dorsal turret |
