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
  "enemies": {"rival": 1},       # enemy id -> count; duels have exactly one (more only via --enemies)
}
```

## Setup
- Player spawns at the origin facing -Z, team 0.
- Each enemy spawns **just outside weapons range** (2026-12-07): `max(reach + 2 km, reach x 1.06)`
  from the player, where reach is the longer of the two ships' engagement ranges
  (`WeaponMount.engage_range`: strike missiles 70% of max range, guns their max range; the manual
  railgun and PD launchers don't count). Default loadouts: 31.5 km reach, spawn 33.5 km; the
  first missiles launch ~4 s in. Direction: down -Z, up to ~14° off sideways / ~6° vertically.
  Facing the player, team 1. (Was 16–22 km, 2026-12-06.)
- The player's target starts as the nearest enemy.
- Environment: procedural star sky, one directional "sun" with shadows, low ambient, glow.

## Terrain
None. A skirmish asteroid existed on 2026-12-06 (procedural cratered rock that blocked rounds,
beams and ships, with a HUD marker and AI avoidance) and was removed the same day at the user's
request: fights drifted away from it and it added little. It is in git history (commit bb41a19).

## Frame order (`Battle._process`, dt clamped to 1/30 s)
The simulation itself is `Battle._sim_step(dt)`, also used by replays (`replay.md`): live battles
run one step per frame (and record it); replays run recorded steps at the playback speed.
1. `PlayerController.tick` (skipped once the battle has a result)
2. `AIController.tick` for each AI ship (enemies, and the player in `--autopilot`)
3. `Ship.tick` for each ship → rotation, translation, heat, every `WeaponMount.tick` (point
   defense engages missiles here)
4. (APS interception step removed 2026-12-06)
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

Once there is a result, **no more ships are destroyed** (2026-12-09, user): hits from rounds and
missiles still in flight land and show, but Integrity stops at 1 (`Ship.take_damage`). Before,
a winner could still die to the loser's last missiles.
| `aborted` | Player pauses (Esc) and presses Enter |

There is no retreat/disengage result (removed 2026-12-06, user request): flying away from the
fight no longer ends it.

The simulation keeps running behind the end banner (enemies drift, effects finish), but the
player's controls are cut. Enter returns to the skirmish menu.

## Pause
Esc toggles `Battle.paused` (the simulation stops; effects already spawned finish fading).
The mouse is released while paused.

## Fight statistics (`Battle.stats`, `print_summary`, 2026-12-06)
Per team: shots, hits and damage per weapon id (lasers count damage only), and point-defense kills (missiles / rounds it shot down).
Printed as `[Summary]` lines when the battle ends (and on a `--max-time` cut-off): result and
duration, then per side Integrity left, `weapon hits/shots damage`, PD kills, and `front [a, b, c,
d, e]`: that side's missile kills binned by fifths of the gap from its own ship to the opponent
(where the front is, `frontline.md`; `Battle.record_pd_kill`), and `missed {id: n}`: that side's
missiles that missed and self-destructed. Used for duel
balance (`duels.md`, `--duel`).

## Events/hooks on Battle
`on_weapon_fired`, `on_ship_hit` — currently visual (muzzle flashes,
camera shake). They are the place to hook audio and stats later.
