# Ships

`scripts/battle/ship.gd` (`Ship`), data in `data/hulls/*.tres` (`HullDef`).

Every ship — player or AI — is the same class. A controller writes these inputs each frame:
`main_drive`, `desired_basis`, `target`,
`aim_local`, and the fire group triggers (`groups`, or `ai_fire_all` for AI).

## Translation: main drive only (revised 2026-12-06)
- **Main drive** — **Shift**. Lights the drive at `main_accel` (Harrow 540 m/s², ≈55 g; 9x the
  original after two tripling passes on 2026-12-06) and pushes the ship **wherever the nose
  points**. Adds `drive_heat_per_second` while it burns.
- **No RCS.** Sideways translation thrusters (W/S/A/D/Q/E, `rcs_accel`) were removed on
  2026-12-06 at the user's request: the ship is moved by the main drive and mouse rotation only.

So **where you point the ship decides where acceleration goes**: to change velocity you must
swing the nose (and the drive) that way, which takes the spinal railgun off target. Dodging a
railgun charge means turning sideways and burning. This is the core movement/facing trade-off.

There is no flight assist and no quick boost (both removed 2026-12-05): velocity persists
until you cancel it yourself by turning and burning the drive.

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
battle's delta-v budget (Harrow 4000 m/s); every m/s of main-drive acceleration is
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
- `hardpoints` — `{id, size, type, pos, axis, arc, group}`. `size` is `S` / `M` / `L` / `XL`
  and decides what fits (`weapons.md` "Module sizes"). `type` (geometry only) is `spinal` / `turret` /
  `launcher`. Spinal arcs are measured from the nose, turret arcs from `axis`. `group` (0–5)
  is the hardpoint's **default** fire group; players regroup freely (`weapon_groups.md`).
- `aim_points` — up to 5 `{name, pos}` presets for keys 1–5 when this hull is targeted.
- `model_parts`, `drive_nozzles`, `drive_scale` — placeholder visuals (`ShipModelBuilder`).

## Current hulls
| Hull | Role | Integrity | APS / Reserve | Main drive | Turn | Hardpoints |
|---|---|---|---|---|---|---|
| Harrow (player) | corvette | 300 | 120 / 400 | 540 m/s² | 70°/s | spinal L, dorsal turret M, ventral turret M, cells M |
| Kite | interceptor | 90 | 40 / 60 | 810 m/s² | 120°/s | dorsal turret S |
| Mauler | gunship | 260 | 140 / 300 | 360 m/s² | 45°/s | spinal XL, dorsal turret M, ventral turret M |
| Harrier | missile boat | 150 | 80 / 150 | 495 m/s² | 60°/s | 2 launchers M, dorsal turret M |

## Weapon modules (2026-12-06)
`ShipModelBuilder.add_weapon_module(root, hardpoint, weapon)` adds a small model of each fitted
weapon on its hardpoint, oriented by the mount axis and scaled by module size (S 0.8x, M 1x, L 1.3x,
XL 1.6x; guns by their own size, missiles by the hardpoint's). The shape follows the weapon, not the
mount: missiles are always cells, guns on spinal or launcher mounts get the turret shape (only the
railgun on a spinal gets rails): autocannon = ring + twin barrels, flak =
ring + one fat gun with a muzzle brake, laser = ring + rod with a glowing lens in the beam
colour, missile/interceptor cells = a box with four hatches and a glow strip, spinal railgun =
two rails with a glow strip. Battle ships (`Ship.setup`) and the loadout viewer use the same
builder. The parts are plain MeshInstance3Ds on the model, so they break off with the wreck.

Hull models (`HullDef.model_parts`) have **no built-in turret shapes** (removed 2026-12-06): an
empty turret mount is bare hull, and every turret module brings its own pedestal reaching
down into the hull, since turret hardpoints sit 1–1.5 m above the surface. Spinal muzzles and
the launcher deck plates (accent livery) are still part of the hull models.

## Destruction (2026-12-06, made violent the same day)
At 0 Integrity `Ship._die` shuts the mounts down, spawns the death blast
(`Battle.spawn_explosion`, moving with the ship's velocity) and calls `_break_apart`: the
model's parts are split into 4–6 chunks at random cut points along the hull (Z), and each part
has a 30% chance to tear loose on its own (hulls with more than 4 parts). Every chunk becomes a
`Wreck` node (`scripts/battle/wreck.gd`) under the battle's effects root with:
- the ship's velocity plus an outward kick of 50–130 m/s (2x for 1–2 part chunks) and ±25 m/s
  of random spread;
- a fast tumble, 0.8–2.2 rad/s (2.5x for small chunks);
- scorched, darkened materials (window strips and radiators go dark); about 40% of the parts
  glow orange-hot and cool over a few seconds (`Wreck.COOL_TIME` 3 s);
- a trail of orange sparks while hot;
- 0–2 **secondary blasts** (`Battle.spawn_secondary`, fuel/ammo cooking off) 0.25–2 s after
  the kill, each shoving the chunk 20–60 m/s, spinning it up and re-heating it.

Wrecks persist for the rest of the battle, stop while paused, and have no collision. The dead
`Ship` node stays hidden but keeps coasting with its last velocity, so the camera's 0.5 s kill
hold and the telescope (which keeps following the last viewed ship) stay centred on the wreck.
