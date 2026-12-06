# Combat (battle layer)

`scripts/battle/battle.gd` — `Battle` is the root node of one encounter. It is created by
`Main.start_battle(config)` and emits `finished(result)` when the player presses Enter on
the end banner (or aborts from pause).

## Config
```gdscript
{
  "hull": "harrow",
  "loadout": {"spinal": "railgun", "dorsal": "autocannon", ...},   # hardpoint id -> weapon id
  "pd_modes": {"ventral": true},                                    # hardpoint id -> bool
  "enemies": {"kite": 1, "mauler": 1},                              # enemy id -> count
}
```

## Setup
- Player spawns at the origin facing -Z, team 0.
- Each enemy spawns ~25–32.5 km down -Z with random ±4.5 km / ±2 km offsets, facing the player, team 1 (ranges stretched 5x on 2026-12-06).
- The player's target starts as the nearest enemy.
- Environment: procedural star sky, one directional "sun" with shadows, low ambient, glow.

## Asteroid (2026-12-06)
Every skirmish has one large asteroid (`scripts/battle/asteroid.gd`, `Battle.asteroid`; config
`"asteroid": false` would skip it), about 4.3 x 2.9 x 3.4 km, at (1.2, −0.5, −40) km: **just behind
and beside the enemy start** (25–32.5 km out). The telephoto camera (6.5° FOV, always looking at
the target) only shows what lies near the line of sight, so the first placement (off to the side
at 18 km) was never on screen (user report 2026-12-06); now it is the backdrop when you lock on.
- **Look:** a subdivided icosphere displaced by layered noise (smooth FBM shape + ridged detail),
  28 bowl-and-rim craters, squashed into a potato shape; rough grey rock with triplanar noise
  colour and normal detail. It casts no shadow (the sun's shadow map is too coarse at km scale).
  It turns very slowly. The rock is dark (albedo 0.2, like a real asteroid; a brighter one washed
  out the HUD text over it). A dim cool fill light from opposite the sun lights **only the
  asteroid** (`Asteroid.FILL_LAYER`), so its night side reads as a silhouette instead of black on
  black.
- **HUD marker** (`BattleHUD._draw_terrain`, muted grey, drawn under ship markers): corner
  brackets with `ASTEROID  xx.x km` (range to its surface) when it is on screen; when it fills the
  frame or its centre is off screen, just the label, pinned inside its near edge and kept clear of
  the target ring; when off screen, an edge arrow with the same label.
- **Collision** uses the same surface function as the mesh (`Asteroid.contains`,
  `segment_hit_t`), so what you see is what blocks:
  - rounds and missiles hitting it are destroyed with an impact burst (flak and missiles flash);
  - laser beams end on the rock and do no damage beyond it;
  - ships can't pass through: pushed back out to the surface, inward velocity removed with a
    slight bounce, and damage of 0.08 per m/s above a 40 m/s touch (`Battle._asteroid_contact`).
- **AI** turns and burns straight away from the rock if its course would hit it within 4 s
  (`AIController.AVOID_TIME`). It does not yet use the rock for cover or seek line of sight.

## Frame order (`Battle._process`, dt clamped to 1/30 s)
1. `PlayerController.tick` (skipped once the battle has a result)
2. `AIController.tick` for each AI ship (enemies, and the player in `--autopilot`)
3. `Ship.tick` for each ship → rotation, translation, heat/APS regen, every `WeaponMount.tick`
4. `Battle._update_aps` → each ready APS engages one incoming round (see `aps.md`)
5. `Projectile.move` for every projectile (guidance, movement; remembers `prev_position`),
   then `Projectile.collide` for every projectile (hits, PD kills, flak fuses, expiry)
6. Dead projectiles are removed; end conditions checked
7. Camera and dust update (also while paused)

No Godot physics bodies are used. Hits are swept segment-vs-oriented-box tests
(`Ship.segment_hit_t`). Because rounds (up to 15 km/s) and ships (km/s) cover 50–250 m per
frame, every test uses **relative motion over the frame**: against ships the round's start point
is shifted by the ship's own displacement; against missiles (PD rounds, interceptors, flak fuses)
the test uses both objects' start and end positions. That is why projectiles update in two passes.

## End conditions
| Result | When |
|---|---|
| `victory` | No living enemies |
| `defeat` | Player Integrity reaches 0 |
| `aborted` | Player pauses (Esc) and presses Enter |

There is no retreat/disengage result (removed 2026-12-06, user request): flying away from the
fight no longer ends it.

The simulation keeps running behind the end banner (enemies drift, effects finish), but the
player's controls are cut. Enter returns to the skirmish menu.

## Pause
Esc toggles `Battle.paused` (the simulation stops; effects already spawned finish fading).
The mouse is released while paused.

## Events/hooks on Battle
`on_weapon_fired`, `on_ship_hit` — currently visual (muzzle flashes,
camera shake). They are the place to hook audio and stats later.
