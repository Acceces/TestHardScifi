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

## Terrain
None. A skirmish asteroid existed on 2026-12-06 (procedural cratered rock that blocked rounds,
beams and ships, with a HUD marker and AI avoidance) and was removed the same day at the user's
request: fights drifted away from it and it added little. It is in git history (commit bb41a19).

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
