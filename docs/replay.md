# After-battle replay (2026-12-06)

After a battle, **R** on the end panel replays it. The replay is a **re-simulation**, not a
recording of positions: the battle runs again from the same seed with the same time steps, and
the player ship gets its recorded controls. Every ship, round, missile, flare, wreck and effect
plays back exactly as it happened, from any camera, at any speed.

## How it works
- `ReplayData` (`scripts/battle/replay_data.gd`): the battle config, the RNG seed, each
  simulation step's dt (64-bit), and the player ship's control state per step (main drive,
  throttle cap, RCS thrust, desired orientation as an exact `Basis`, tracking, target index, aim
  point, each fire group's held / latched / fire-at-will, and the AI firing gates so an
  autopilot battle replays too). Recording stops 4 s after the result (`RECORD_AFTER_END`).
- `Battle._sim_step(dt)` is the whole simulation step. Live: the player controller writes the
  controls and the step is recorded. Replay: `_apply_player_frame` writes the recorded controls
  instead; enemy AIs run normally.
- **Determinism rules** (also in AGENT.md):
  - Gameplay randomness uses the global RNG, seeded per battle (`seed(seed_value)` first thing
    in `Battle._ready`, before spawns and loadout variants).
  - Each `AIController` has its own `RandomNumberGenerator`, seeded from the battle seed and its
    **ship name** (not controller order: a replay has no AI for the player ship).
  - Anything purely visual uses `Fx.vrng` (`Fx.vrandf`, `vrand_range`, `vrand_unit`, `vspread`):
    debris, wreck chunks and their secondary blasts (which run on real frame time), camera
    shake, dust, thruster puffs, plume flicker, laser ablation sparks. If visuals touched the
    global RNG, a replay watched at another speed or camera would drift.
  - Store replay values exactly: a quaternion round trip of the desired orientation or a 32-bit
    dt both made replays diverge within a second.
  - Test `.alive`, never only `is_instance_valid()`, in simulation code: a removed projectile is
    `queue_free`d at the end of the rendered frame, so live (one step per frame) and a full-speed
    replay (several steps per frame) see it valid for different numbers of steps. (2026-12-07:
    PD targeting accepted interceptors whose prey had just died; ~2 in 5 replays diverged.)
- Debug-only actions outside the simulation step (e.g. `--kill-at`) are not recorded and will not
  replay.

## Controls (replay)
| Key | Action |
|---|---|
| Space | Pause / resume |
| ← / → | Slower / faster: 0.25x, 0.5x, 1x, 2x, 4x, 8x |
| Tab | Switch the point of view to the next ship: camera and HUD |
| F | Free camera on / off |
| C | LOCK / FREE camera (mouse orbits in FREE) |
| Wheel | Zoom (FREE: field of view) |
| Backspace | Restart the replay |
| Esc / Enter | Exit to the skirmish setup |

There is no rewinding: Backspace restarts and → fast-forwards.

## Point of view (2026-12-06)
`Battle.view_ship` / `Battle.view()`: the ship whose point of view is shown (the player, or in a
replay the ship Tab switched to). The HUD (ribbon, target ring, gauges, weapon list, warnings,
markers, flight aids, ability bar, enemy status panel), camera shake and tracer orientation all read it, so
following the opponent shows the duel from its cockpit: your ship becomes the hostile target.
The pause-menu group editor still edits the player's groups. Visual only: the simulation never
reads `view_ship`, so replays stay exact.

## Free camera (2026-12-06)
Entering it **frames the fight**: the camera jumps to look at the centre of the fight from the side
of the line between the ships (slightly above), far enough back that every living ship fits in the
view with ~35% margin (`BattleCamera._frame_fight`).
**F** detaches the camera (`BattleCamera.freecam`): **W/A/S/D** fly, **E/Q** up / down, mouse
looks, **Shift** 8x, **wheel** changes the base speed (20 m/s – 20 km/s, default 250). It moves
with the **centre of the fight** (the midpoint of the living ships; the fight travels at km/s),
so you fly an offset around that point. When a ship dies the centre jumps to the survivor; the
offset is re-based so the camera itself doesn't jump. Tab still switches the point of view (HUD) but not the free camera's anchor. F again returns to the ship camera.

## Spectator HUD (free camera)
In the free camera there is no single cockpit, so the HUD switches to a neutral spectator view
(`BattleHUD.spectator()`): the top bar reads `SPECTATOR <player> vs <opponent>` with range,
closing speed and time; a card per side (player top-left, opponent top-right, in side colours)
with hull class, Integrity / heat bars and each weapon's live status; both ships marked the
same way in the world (bracket, name, Integrity bar, edge arrow when off screen) and
both sides' missiles. The POV-only parts (target ring, weapon list, ability bar, enemy status panel, warnings) are
hidden.

## HUD
A **REPLAY** bar at the bottom centre: time / total, speed (or PAUSED / END), the point-of-view
ship (and "free cam"), a progress line and the keys. The end/pause panel is hidden during a
replay; the rest of the HUD shows the point-of-view ship.

## Verification
`--replay-test` (with `--exit-on-end`, usually `--autopilot` and `--duel`): after the battle, the
replay runs at full speed and compares a per-step fingerprint (projectile count, each ship's
Integrity, position, velocity, controls) with the recording, printing `[Replay] DIVERGED
at step N` with both fingerprints at the first difference, and `MATCH` / `MISMATCH` for the final
state. Verified 2026-12-06: Kite (66 s), Mauler (137 s), Harrier (79 s) duels headless, and a
windowed real-time run with the full renderer, all **MATCH**.

```bash
godot --headless --fixed-fps 30 --disable-vsync --path . -- --duel=rival --autopilot --exit-on-end --replay-test --max-time=150
```
