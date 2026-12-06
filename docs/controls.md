# Controls

Registered in code in `scripts/autoload/controls.gd` (physical keys, so they work on any
layout). Keep this table in sync with that file and with `BattleHUD.HELP_ROWS`.
Weapon-group keys are set per group in the group editor and start **unbound**
(`weapon_groups.md`); the other controls are fixed for now.

| Input | Action | Notes |
|---|---|---|
| Shift (hold) | Main drive | full thrust wherever the nose points |
| W / S | RCS forward / back | camera relative: in LOCK mode toward / away from the target |
| A / D | RCS left / right | camera right |
| E / Q | RCS up / down | camera up (E up, Q down) |
| X (hold) | Brake against the target | points at relative retrograde, burns automatically until the relative speed is 0 |
| Z (hold) | Speed up along relative prograde | burns automatically while held |
| V (hold) | Burn toward the target | burns automatically while held |
| R (hold) | Stop (own retrograde) | burns automatically until your own speed is 0 |
| Mouse | Steer the nose | yaw/pitch around camera axes |
| C | Camera mode: LOCK / FREE | LOCK (default): camera on the target, mouse steers the nose. FREE: mouse moves the camera, the ship turns toward where it points (mouse-aim); see camera.md |
| Alt (FREE mode) | Look around without steering | the ship holds its heading; on release the view returns to the aim the ship was following |
| Wheel (FREE mode) | Field of view 15–60° | instead of camera distance |
| Middle mouse | Nose tracking on/off | keeps the nose on the target / railgun lead; mouse steering ignored while on |
| T | Next target | resets the aim point (was Space until 2026-12-06) |
| Space | Match velocity on / off | station-keeping with the locked target, see below; Shift also cancels |
| Alt (hold) + mouse | Move the aim point in the telescope window | mouse stops steering while held |
| 1–5 | Aim presets on the target hull | |
| (group fire key) | Fire that group | unbound by default; hold, or press to latch in toggle mode |
| (group auto key) | Toggle fire at will for that group | unbound by default |
| B | Toggle PD mode on all PD-capable weapons | |
| Mouse wheel | Camera zoom (distance) | |
| Esc | Pause / resume | the pause menu includes the weapon group editor; Enter aborts the battle |
| Enter | Return to skirmish setup after the battle ends | |
| F1 | Show/hide controls overlay | |

No flight assist, quick boost, roll or Tab (removed 2026-12-05). Ctrl, T, V, Z, C and Tab are unbound.
Clicking while the mouse is free recaptures it.

## Velocity matching (Space, 2026-12-06)
`PlayerController._match_velocity`. Toggles a station-keeping autopilot on the **locked target**:
1. It turns the nose against the velocity difference (overriding mouse steering and nose
   tracking) and burns once within ~3° (`MATCH_ALIGN`). The last frames of a burn use a partial
   throttle (`Ship.throttle_cap`) so it stops exactly instead of overshooting by up to 9 m/s.
2. Below 10 m/s (`MATCH_DONE`) it **lets go**: mouse steering, tracking and Shift work normally.
3. It corrects again when the difference grows past 40 m/s (`MATCH_REDO`), but not within
   1.5 s of settling (`MATCH_HOLD_MIN`) unless it passes 150 m/s (`MATCH_URGENT`).
4. Space again, Shift, or losing the target turns it off. The HUD tag `MATCH` is lit while on.

Matching a coasting target settles and stays settled. AI ships burn a lot (to keep range, jink
and dodge), so against them it keeps correcting, about once a second against a Mauler closing
in, leaving windows of hands-off flight in between. You can't hold still relative to a ship that
keeps accelerating; this is as close as a turn-and-burn ship gets. (Matching a time-averaged
target velocity was tried and lagged hundreds of m/s behind ships burning steadily.)

## Attitude holds (X / Z / V / R, 2026-12-06)
`PlayerController._attitude_hold`. While a hold key is down the ship turns to and keeps that
direction, **overriding every other steering** (mouse, mouse-aim, nose tracking, velocity
matching); the camera stays where it is, so you can flip and burn without looking backward.
Once the nose is within ~3° (`MATCH_ALIGN`) the **main drive fires automatically** (added
2026-12-06): X and R burn the speed off and stop exactly (partial throttle on the last frames,
`Ship.throttle_cap`, so they don't overshoot and flip round; tested: 423 m/s to 0.02 m/s with R),
Z and V burn for as long as the key is held. Shift still works on top. Directions that don't exist (no target, < 1 m/s of relative motion) leave
the heading alone. The HUD's fifth tag shows the active hold (`REL RETRO`, `REL PRO`, `TARGET`,
`RETRO`), `HOLD` when none.

Releasing: in LOCK mode the ship keeps the heading it was left at; in FREE mode mouse-aim takes
over again, so the nose swings back to where the camera points.

Tested: FREE mode, camera forward, hold X + Shift: flipped from 175° off to aligned in ~3 s, then
burned 690 m/s of relative speed off with the camera unmoved.
