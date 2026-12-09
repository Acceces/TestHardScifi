# Controls

Registered in code in `scripts/autoload/controls.gd` (physical keys, so they work on any
layout). Keep this table in sync with that file and with `BattleHUD.HELP_ROWS`.
**Hold-or-lock (2026-12-07):** face target (LMB) and match velocity (RMB) are on while held; a
double-click (second press within 0.3 s) locks one on, another double-click unlocks it
(`PlayerController.DOUBLE_CLICK_MS`).

All controls are fixed for now (fire groups and their per-group keys were removed 2026-12-07).

| Input | Action | Notes |
|---|---|---|
| Shift (hold) | Main drive | full thrust wherever the nose points |
| W / S | RCS forward / back | camera relative: in LOCK mode toward / away from the target |
| A / D | RCS left / right | camera right |
| E / Q | RCS up / down | camera up (E up, Q down) |
| R (hold) | Stop (own retrograde) | burns automatically until your own speed is 0 |
| Mouse | Steer the nose | yaw/pitch around camera axes |
| C | Camera mode: LOCK / FREE | LOCK (default): camera on the target, mouse steers the nose. FREE: mouse moves the camera, the ship turns toward where it points (mouse-aim); see camera.md |
| Alt (FREE mode) | Look around without steering | the ship holds its heading; on release the view returns to the aim the ship was following |
| Wheel (FREE mode) | Field of view 15–60° | instead of camera distance |
| LMB | Face target + charge the railgun | **hold**: the nose tracks the target / railgun lead and the railgun charges (it fires when the charge completes; releasing bleeds the charge off). **Double-click** locks facing on without charging (double-click again unlocks; HUD `TRACK LOCK`). Mouse steering is ignored while facing. (Was a middle-mouse toggle; the railgun auto-fired for part of 2026-12-07.) |
| T | Next target | (was Space until 2026-12-06) |
| RMB | Match target velocity | **hold**, or **double-click to lock** (HUD `MATCH LOCK`; Shift or another double-click unlocks); station-keeping, see below (was a Space toggle until 2026-12-07) |
| 1 / 2 / 3 | Ability slots | **rebindable** (below); keys run across the slot categories: 1-2 cells, 3 countermeasure; interceptors, swarm, flares by default (was interceptors, flares, swarm until 2026-12-09; `abilities.md`); **hold** to use it again as soon as it's ready (spams interceptor charges); the 1-5 aim presets were removed 2026-12-07 |
| Mouse wheel | Camera zoom (distance) | |
| Esc | Pause / resume | Enter aborts the battle |
| Enter | Return to skirmish setup after the battle ends | |
| F1 | Show/hide controls overlay | |
| F2 (Shift+F2: back) | Next post-processing grade (Baseline, Jupiter; 2026-12-09; `visual_style.md`) | also in replays; the name shows top centre for 2 s |

No flight assist, quick boost, roll or Tab (removed 2026-12-05). Ctrl, T, V, Z, C and Tab are unbound.
Clicking while the mouse is free recaptures it.

## Velocity matching (RMB, 2026-12-06; was Space)
`PlayerController._match_velocity`. Toggles a station-keeping autopilot on the **locked target**:
1. It turns the nose against the velocity difference (overriding mouse steering and nose
   tracking) and burns once within ~3° (`MATCH_ALIGN`). The last frames of a burn use a partial
   throttle (`Ship.throttle_cap`) so it stops exactly instead of overshooting by up to 9 m/s.
2. Below 10 m/s (`MATCH_DONE`) it **lets go**: mouse steering, tracking and Shift work normally.
3. It corrects again when the difference grows past 40 m/s (`MATCH_REDO`), but not within
   1.5 s of settling (`MATCH_HOLD_MIN`) unless it passes 150 m/s (`MATCH_URGENT`).
4. Releasing RMB (unless locked), unlocking (double-click or Shift), or losing the target turns it off. The HUD tag `MATCH` is lit while on (`MATCH LOCK` when locked).

Matching a coasting target settles and stays settled. AI ships burn a lot (to keep range, jink
and dodge), so against them it keeps correcting, about once a second against a Mauler closing
in, leaving windows of hands-off flight in between. You can't hold still relative to a ship that
keeps accelerating; this is as close as a turn-and-burn ship gets. (Matching a time-averaged
target velocity was tried and lagged hundreds of m/s behind ships burning steadily.)

## Attitude hold: stop (R, 2026-12-06)
`PlayerController._attitude_hold`. While R is held the ship turns against its own velocity and
keeps that direction, **overriding every other steering** (mouse, mouse-aim, nose tracking,
velocity matching); the camera stays where it is. Once the nose is within ~3° (`MATCH_ALIGN`) the
**main drive fires automatically** and burns the speed off, stopping exactly (partial throttle on
the last frames, `Ship.throttle_cap`; tested: 423 m/s to 0.02 m/s). Below 1 m/s it leaves the
heading alone. The HUD's last tag reads `RETRO` while held, `HOLD` otherwise. Releasing: LOCK mode
keeps the heading, FREE mode's mouse-aim takes over again.

Removed 2026-12-06 (user request): the X / Z / V holds (relative retrograde, relative prograde,
toward the target), Alt + mouse dragging the telescope aim point, and B toggling point defense in
battle (PD is set per mount in the loadout screen).

## After the battle
**R** on the end panel watches the replay; **Enter** returns to the setup. Replay controls are in
`replay.md` (Space pause, hold ← / → rewind / fast-forward, Tab ship, C camera, F free cam, V view mode, Backspace restart, Esc exit).

## Rebinding the ability keys (2026-12-09, user)
The three ability keys can be changed in the loadout menu: each ability slot has a key button
(left of its name). Click it, then press a key or a mouse button (M4 / M5 work; the wheel doesn't);
**Esc** cancels; **right-click** resets that slot to its default (1 / 2 / 3).
- **Several ability slots may share one key** (2026-12-09, user): one press fires every slot on
  it, holding keeps requesting them all; the "denied" click plays only if none of them is ready.
  (Earlier the same day, taking another slot's key swapped the two.)
- A key any other action uses (including replay keys such as F, V, Tab and the arrows) is refused:
  the section header shows `TAKEN: <action>` for 2 s.
- Saved to `user://controls.cfg` (`Controls.SAVE_PATH`, section `keys`) and applied over the
  defaults at start (`Controls._load`). `Controls.REBINDABLE` lists the actions that may be
  rebound (`ability_1`..`ability_3`); `Controls.bind` / `reset` / `action_text`, signal
  `bindings_changed`.
- The HUD ability chips, the F1 controls list and the key buttons show the current keys.

