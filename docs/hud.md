# HUD

`scripts/ui/battle_hud.gd` (`BattleHUD`, a CanvasLayer). Everything is drawn immediately each
frame on one overlay Control. The targeting window is a separate child (`targeting.md`).

## World markers
| Marker | Meaning |
|---|---|
| Corner bracket (red) + name, range, closing speed | Locked target (`+` = closing) |
| Small diamond + name | Other enemies |
| Triangle at screen edge | Off-screen ship (labelled if it is the target) |
| Small triangles (cyan / red) | Friendly / hostile missiles |
| Circle with dot (cyan) | Where your **nose** points (projected at target range) |
| Small cross (grey) | Where the mouse is **steering** the nose (desired orientation) |
| Diamond (green / amber) | **Railgun lead pip**: put the nose circle on it. Green = in arc. A ring fills while charging |
| Circle with three ticks (green) + m/s | Your velocity **relative to the target** (prograde) |

## Panels
- **Bottom-left:** weapons list (`[key] NAME  ammo  STATUS  FAW/PD`), then APS (with Reserve),
  Integrity, Heat, Propellant, flight assist state, quick boost cooldown, BOOST indicator.
- **Top-centre:** target name/class, its APS and Integrity bars.
- **Below that:** warnings — RAIL CHARGE (an enemy railgun charging at you), MISSILES INBOUND,
  APS DOWN, APS RESERVE EXHAUSTED, PROPELLANT LOW, OVERHEAT. Red ones blink.
- **Top-left:** F1 help overlay with all controls.
- **Centre banner:** PAUSED / TARGETS DESTROYED / SHIP LOST / DISENGAGED.

Weapon status strings: READY, FIRING, CYCLING, CHARGING n%, RELOAD n s, NO ARC, OUT OF RANGE,
NO TARGET, PD ENGAGING, OVERHEAT, EMPTY.
