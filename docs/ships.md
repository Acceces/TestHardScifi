# Ships

`scripts/battle/ship.gd` (`Ship`), data in `data/hulls/*.tres` (`HullDef`).

Every ship — player or AI — is the same class. A controller writes these inputs each frame:
`thrust_input` (RCS direction, world vector, ≤1), `main_drive`, `desired_basis`, `target`,
`aim_local`, and the fire group triggers (`groups`, or `ai_fire_all` for AI).

## Translation: RCS and the main drive (revised 2026-12-05)
Two separate systems:
- **RCS** — the translation keys (W/S/A/D/Q/E). Thrusters that push in any direction at
  `rcs_accel` (Harrow 18 m/s², ≈1.8 g). Weak, but independent of facing.
- **Main drive** — **Shift**. Lights the drive at `main_accel` (Harrow 540 m/s², ≈55 g; 9x the original after two tripling passes on 2026-12-06) and
  pushes the ship **wherever the nose points**, whatever the translation keys are doing.
  Adds `drive_heat_per_second` while it burns.

Both can run at once (their accelerations add). So **where you point the ship decides where
real acceleration goes**: to change velocity fast you must swing the nose (and the drive)
that way, which takes the spinal railgun off target. This is the core movement/facing trade-off.

There is no flight assist and no quick boost (both removed 2026-12-05): velocity persists
until you cancel it yourself with RCS or by turning and burning the drive.

## Rotation
The attitude controller steers toward `desired_basis` with a bang-bang profile limited by
`max_turn_rate` (deg/s) and `turn_accel` (deg/s²), so heavy ships swing slowly and overshoot
is avoided. The player's mouse moves `desired_basis` (shown as a small cross on the HUD), up
to 80° ahead of the actual nose. There are no roll controls.

**Nose tracking (middle mouse, toggle):** while on, the attitude computer keeps the nose on the
target — on the railgun's lead if a spinal weapon is engaged — and mouse steering is ignored
until it is toggled off. HUD tag `TRACK`.

## Propellant
**Currently unlimited** (`Ship.UNLIMITED_PROPELLANT = true`, 2026-12-06, user request): nothing is
used up and the HUD/loadout show "Unlimited". With the switch off, `propellant_dv` is the
battle's delta-v budget (Harrow 4000 m/s); every m/s of acceleration (main drive and RCS) is
subtracted, and at zero the ship can only rotate.
Refills after each battle (decision #14).

## Heat
`heat_capacity` and `heat_dissipation` (radiators). Weapons add `heat_per_shot` /
`heat_per_second`; the main drive adds `drive_heat_per_second`. At 100% the ship is
**overheated**: weapons go offline until heat drops below 40%.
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
| Hull | Role | Integrity | APS / Reserve | Main drive / RCS | Turn | Hardpoints |
|---|---|---|---|---|---|---|
| Harrow (player) | corvette | 300 | 120 / 400 | 540 / 18 | 70°/s | spinal, dorsal turret, ventral turret, launcher cells |
| Kite | interceptor | 90 | 40 / 60 | 810 / 30 | 120°/s | dorsal turret |
| Mauler | gunship | 260 | 140 / 300 | 360 / 12 | 45°/s | spinal, dorsal turret, ventral turret |
| Harrier | missile boat | 150 | 80 / 150 | 495 / 18 | 60°/s | 2 launchers, dorsal turret |
