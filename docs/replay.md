# After-battle replay (2026-12-06)

After a battle, **R** on the end panel replays it. The replay is a **re-simulation**, not a
recording of positions: the battle runs again from the same seed with the same time steps, and
the player ship gets its recorded controls. Every ship, round, missile, flare, wreck and effect
plays back exactly as it happened, from any camera, at any speed.

## How it works
- `ReplayData` (`scripts/battle/replay_data.gd`): the battle config, the RNG seed, each
  simulation step's dt (64-bit), and the player ship's control state per step (main drive,
  throttle cap, RCS thrust, desired orientation as an exact `Basis`, tracking, target index, aim
  point, the manual-fire trigger, ability requests, the missile hold, and the AI firing gates so an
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
| ← / → | **Skip back / forward 10 s** (2026-12-08, user; they changed the playback speed before, now always 1x). Forward runs the recorded steps at once in place (`Battle._seek_forward`, sound muted meanwhile). Back can't run the simulation backwards: Main starts a fresh replay of the same recording, swaps it in with no transition, and it fast-forwards to the earlier time on its first frame (`replay_seek_to`), restoring the free camera, view mode, followed ship and pause (`_replay_view_state` / `_apply_replay_view`). Long replays take a moment to seek back |
| Tab | Switch the point of view to the next ship: camera and HUD |
| F | Free camera on / off |
| V | Technical mode on / off (below) |
| C | LOCK / FREE camera (mouse orbits in FREE) |
| Wheel | Zoom (FREE: field of view) |
| Backspace | Restart the replay |
| Esc / Enter | Exit to the skirmish setup |

There is no rewinding: Backspace restarts and → fast-forwards.

## Point of view (2026-12-06)
`Battle.view_ship` / `Battle.view()`: the ship whose point of view is shown (the player, or in a
replay the ship Tab switched to). The HUD (target ring, gauges, weapon list, warnings,
markers, flight aids, ability bar, enemy status panel), camera shake and tracer orientation all read it, so
following the opponent shows the duel from its cockpit: your ship becomes the hostile target.
Visual only: the simulation never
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

## View modes (V, 2026-12-08)
V cycles three modes (`TechView.Mode`, user): **Off** (no overlays at all: no HUD markers, ring or
technical lines; only the replay bar), **Technical** (default, below), **Schematic**. The replay
bar's right tag names the mode (PAUSED wins while paused).

**Schematic** (user: "a very graphically stripped down mode ... simple to read geometric shapes
like tacview"): the camera renders only `TechView.LAYER` (render layer 20), so ship models,
plumes, effects, dust, stars and lens flares vanish; the background is flat dark
(`SCHEMATIC_BG`), glow off. The grid, trails, drop lines and ship labels stay, and every object
is drawn as a wireframe shape at least a few pixels across (`TechView._draw_schematic`): ships as
a team-coloured dart along the nose (with a fin on top) plus a 4 s velocity line in the fight's
frame, destroyed ships as a grey X, missiles as small diamonds (grey once missed), rounds as short
streaks, decoy flares as small orange crosses. Leaving schematic restores the camera mask,
background, glow and lens flares.

## Technical mode (V, 2026-12-07)
A stylized, Tacview-like analysis overlay (`scripts/battle/tech_view.gd`, `TechView`, created
for replays only; labels in `BattleHUD._draw_tech_labels`). **On by default**; V cycles the view modes above.
Works in any camera; best in the free camera. Visual only. (A free-camera auto-zoom that scaled
with the ships' separation was tried the same day and rolled back.)
- **Grid:** six range rings on the horizontal plane through the fight centre, spacing a round
  number (0.5-50 km) giving about four rings across the fight, spokes every 30°.
- **Flight paths:** the last 40 s of every ship (team colours: blue / red) and every missile
  (lighter; grey once missed), sampled every 0.1 s of battle time and drawn in a frame that
  **drifts with the fight's average velocity** (smoothed over 20 s), so they show the
  manoeuvring rather than the pair's shared km/s drift. (They were first drawn relative to the
  fight centre, the midpoint of the two ships: offsets from a midpoint are exact negatives of
  each other, so each ship's path looked like a mirror of the other's, as if the AI copied the
  player. Fixed 2026-12-07.) Paths of
  dead ships and gone missiles drain away.
- **Drop lines** from each ship to the grid plane, with a cross at the foot (height above /
  below the fight plane at a glance).
- **Range line** (green) from the point-of-view ship to its target. (Its range / aspect box at
  the middle was removed 2026-12-08, user; `TechView.aspect()` is kept but unused.)
- **Ship labels:** boxed name, speed in the fight's frame, Integrity (the spectator view's own
  names and bars are hidden meanwhile).
- The replay bar shows TECHNICAL while it's on (PAUSED wins while paused); its key hint reads
  `V mode` (renamed from `V technical` 2026-12-08, user). Lines draw through everything (no depth test).

## Spectator HUD (free camera)
In the free camera there is no single cockpit, so the HUD switches to a neutral spectator view
(`BattleHUD.spectator()`). Its top bar (`SPECTATOR <player> vs <opponent>`, range, closing,
time) and the two side cards (hull class, Integrity / heat bars, weapon status) were removed
2026-12-08 (user). It shows both ships marked the
same way in the world (bracket, name, Integrity bar, edge arrow when off screen) and
both sides' missiles. The POV-only parts (target ring, weapon list, ability bar, enemy status panel, warnings) are
hidden.

## HUD
A **REPLAY** bar at the bottom centre (the speed readout is gone; key hint `← → skip 10 s` re-added 2026-12-08): time / total, speed (or PAUSED / END), the point-of-view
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
