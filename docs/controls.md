# Controls

Registered in code in `scripts/autoload/controls.gd` (physical keys, so they work on any
layout). Keep this table in sync with that file and with `BattleHUD.HELP_ROWS`.
Weapon-group keys are rebindable and saved to `user://settings.cfg` (`weapon_groups.md`);
the other controls are fixed for now.

| Input | Action | Notes |
|---|---|---|
| W / S | Thrust toward / away from target | relative to the target line |
| A / D | Strafe left / right | camera right |
| Space / Ctrl | Strafe up / down | camera up |
| Shift (hold) | Boost | multiplies main-drive thrust only (nose direction) |
| V | Quick boost | instant dv in input direction (or along the nose) |
| Mouse | Steer the nose | yaw/pitch around camera axes |
| Q / E | Roll | |
| C (hold) | Nose to target | aligns with the railgun lead if a spinal weapon is engaged |
| Z | Flight assist on/off | cancels velocity relative to the target |
| Tab | Next target | resets the aim point |
| Alt (hold) + mouse | Move the aim point in the telescope window | mouse stops steering while held |
| 1–5 | Aim presets on the target hull | |
| LMB / RMB / R / F / G / X | Fire weapon group 1–6 | rebindable; hold, or press to latch in toggle mode |
| 6 / 7 / 8 / 9 / 0 / - | Toggle fire at will for group 1–6 | rebindable |
| B | Toggle PD mode on all PD-capable weapons | |
| Mouse wheel | Camera zoom (distance) | |
| Esc | Pause / resume | the pause menu includes the weapon group editor; Enter aborts the battle |
| Enter | Return to skirmish setup after the battle ends | |
| F1 | Show/hide controls overlay | |

Clicking while the mouse is free recaptures it.
