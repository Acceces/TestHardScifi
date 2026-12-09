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
- **Determinism rules** (also in CLAUDE.md):
  - Gameplay randomness uses `Battle.rng`, seeded per battle (it was the global RNG until
    2026-12-08; the global one's state can't be saved for rewind) (`rng.seed = seed_value` first thing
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
| ← / → (hold) | **Rewind / fast-forward** (2026-12-08, user), each ramping 2x -> 8x over ~1 s; release returns to 1x. The bar shows `<< 8x` / `>> 8x`. (Earlier the same day they skipped 10 s, which froze while simulating; before that they changed the playback speed.) See "Rewind" below |
| Tab | Switch the point of view to the next ship: camera and HUD |
| F | Free camera on / off |
| V | Technical mode on / off (below) |
| C | LOCK / FREE camera (mouse orbits in FREE) |
| Wheel | Zoom (FREE: field of view; free camera: fly speed, **Alt + wheel: field of view**, 1-170° (uncapped), mouse look scaled with it so zoomed-in aiming stays steady, 2026-12-09) |
| Backspace | Restart the replay |
| Esc / Enter | Exit to the skirmish setup |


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

## Rewind: whole-simulation snapshots (2026-12-08)
User asked for gradual rewind ("make the arrows speed up and revert simulation gradually"). The
simulation can't run backwards, so a replay takes a **snapshot of the whole simulation every
0.5 s** of battle time as it plays (`Battle.SNAP_EVERY`, `Battle._snaps`, also at t = 0).
Holding **←** walks the shown time back (2x -> 8x); fast-forwarding (hold →) takes the
snapshots as it goes, so every moment played can be rewound to.

**Smooth rewind (2026-12-09, user: "as smooth as the fast forward").** Until then the rewind
restored the snapshot at or before the shown time, so the picture jumped in 0.5 s steps. A
restore costs too much to do every frame (measured at ~510 projectiles: capture ~20 ms, restore
~32 ms), so now (`Battle._rewind`):
- The shown state is the nearest snapshot **at or after** the shown time (the *base*; at the
  start, the live state), restored only when a closer one comes up (every 0.5 s of battle time).
- Every frame, each ship, projectile and flare is placed `base time - shown time` seconds back
  along its velocity and acceleration (ships also turn back by their angular velocity); anything
  launched after the shown time is hidden (`_show_rewound`). Visual only: the simulation isn't
  stepped while rewinding. Effects (flashes, debris) aren't shown; something destroyed inside the
  0.5 s window reappears when the next base is restored.
- **On release** the snapshot at or before the shown time is restored and the replay catches up
  to the shown time exactly, stepping at most `CATCHUP_BUDGET_MS` (25 ms) of simulation per frame
  (`_end_rewind`, `_catch_up`): at most 0.5 s of battle time, a short forward scrub in busy
  moments. Sound stays muted until it is done.
- Measured (seed 3, ~340-540 projectiles, 8x): frames 5-17 ms, 25-34 ms on the frames that
  restore a base; no jumps in ship positions; ~64 ms on the release frame, then ~0.2 s of
  catch-up.

`SimSnapshot` (`scripts/battle/sim_snapshot.gd`) captures by reflection: every script variable of
every simulation object (ships, weapon mounts, abilities, AI controllers incl. their `rng` state,
live projectiles, decoys), with references between them stored as keys (a reference to a dead /
removed one becomes null), plus the battle's clock, recorded-step index, result, stats,
`Battle.rng` state and `_next_uid`. Objects that aren't simulation state (visual nodes,
materials, the Battle) are skipped; definitions (Resources) are shared. Restore: ships, mounts,
abilities and AI are written back in place; projectiles and decoys are rebuilt (visuals only, no
setup: setup draws gameplay random numbers); a ship restored to before it broke apart gets its
model rebuilt (`Ship.rebuild_model_if_broken`) and its wreck chunks removed (`Wreck.ship`);
transient effects, lens-flare transients, technical-view trails (`TechView.reset_trails`) and
battle-audio edges / loops (`BattleAudio.reset`) are cleared.

What this needed:
- **Gameplay randomness moved to `Battle.rng`** (a RandomNumberGenerator: its state can be
  saved). It was Godot's global RNG (`randf()` etc.), whose state can't be read.
- **Projectiles got a serial number** (`Projectile.uid`, from `Battle._next_uid`): the AI's set of
  missiles it already reacted to (`_dodged`) was keyed by engine instance id, which changes when
  projectiles are rebuilt.
- Determinism check: **`--replay-test --rewind-test`** plays the replay to the end, restores the
  middle snapshot and plays to the end again: both ends must MATCH the recording (seeds 3 and 7:
  MATCH / MATCH, including a ship restored from before its death).

Memory: one snapshot per 0.5 s (a 2-minute replay ~240 snapshots of a few hundred objects each).

## Effects move with simulation time (2026-12-08)
A replay plays the recorded steps, which don't line up with the current frames: some frames run
none, some two. Ships only move when a step runs, but flashes, debris, wrecks and lens-flare
transients used to move by the frame delta, so at km/s they drifted against the ships and snapped
back: visible jitter, worst around a kill (user: "particle effects seem to jitter when the enemy
ship gets destroyed in replay mode"). They now advance by `Fx.frame_dt`, the simulation time
stepped this frame (summed in `Battle._sim_step`; Battle has `process_priority` -100 so it runs
before them). Live play is unchanged (one step per frame), and effects now freeze while paused.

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


**Not post-processed (2026-12-09, user):** the technical overlay (grid, trails, drop and range
lines, schematic shapes) is drawn by its own camera into a transparent SubViewport with a plain
environment (linear tonemap, no grade, no glow) and laid over the 3D view under the HUD
(`TechView._vp` / `_ocam`), so the battle's grade (e.g. Jupiter orange) and glow don't tint or
bloom it. The main camera no longer draws `TechView.LAYER`; in schematic mode it draws nothing and
the overlay paints the plain background itself (so schematic no longer switches the battle
environment's glow off).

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
