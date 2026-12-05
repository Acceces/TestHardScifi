# Controls

Registered in code in `scripts/autoload/controls.gd` (physical keys, so they work on any
layout). Keep this table in sync with that file and with `BattleHUD.HELP_ROWS`.
Weapon-group keys are set per group in the group editor and start **unbound**
(`weapon_groups.md`); the other controls are fixed for now.

| Input | Action | Notes |
|---|---|---|
| W / S | RCS toward / away from target | relative to the target line |
| A / D | RCS left / right | camera right |
| Q / E | RCS up / down | camera up |
| Shift (hold) | Main drive | full drive thrust wherever the nose points |
| Mouse | Steer the nose | yaw/pitch around camera axes |
| Middle mouse | Nose tracking on/off | keeps the nose on the target / railgun lead; mouse steering ignored while on |
| Space | Next target | resets the aim point |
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
