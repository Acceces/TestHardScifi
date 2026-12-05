# HUD

`scripts/ui/battle_hud.gd` (`BattleHUD`, a CanvasLayer) in the Field Console style
(`ui_style.md`). Everything is immediate-mode drawn each frame. Panels are anchored to the
screen edges with 8 px gaps. The telescope panel is a separate control (`targeting.md`).

## Layout
| Element | Where | Contents |
|---|---|---|
| **Ribbon** | top, full width, 30 px | `TARGET name` (accent, it's the chosen thing), `RANGE`, `CLOSING` (+ = closing) \| `HOSTILES` \| `TIME`; right: `F1 Controls`, `Esc Pause` |
| **Warning cards** | top centre under the ribbon | Cards with a red/amber stripe: RAIL CHARGE \| ship, MISSILES INBOUND \| n, APS DOWN, APS RESERVE EXHAUSTED, PROPELLANT LOW, OVERHEAT. Wipe in 0.25 s, collapse 0.15 s |
| **Ship panel** | bottom-left, 450 px | Header: hull name + tags `DRIVE` (main drive burning) and `TRACK` (nose tracking on), accent when on. Bars: APS (azure), APS reserve, Integrity (muted health colour), Heat, Propellant. Section WEAPONS: one card per mount. Section GROUPS: one chip per non-empty fire group |
| **Telescope panel** | bottom-right, 420 px | See `targeting.md` |
| **Controls drawer** | top-left under the ribbon | F1. Key captions + actions |
| **Pause / result panel** | centre | Title (Paused / Targets destroyed / Ship lost / Disengaged / Aborted), readouts TIME, INTEGRITY, HOSTILES DOWN, key prompts as equal-width buttons |
| **Weapon group editor** | under the pause panel, while paused | `GroupEditor` (`weapon_groups.md`), wipes in/out |

## Weapon cards
`[group keys]  Name  ammo  STATUS  [PD]`
- Group keys: every group the mount is in; accent while a group is forcing it to fire.
- Stripe: FRIENDLY normally, **ACCENT while the weapon is actively firing/charging/engaging**.
- Bottom 2 px bar: reload progress (amber), railgun charge (accent), long cooldowns (grey).
- Status colours: READY green; FIRING / PD ENGAGING / CHARGING accent; CYCLING / RELOAD amber;
  NO ARC / OUT OF RANGE / NO TARGET faint; OVERHEAT / EMPTY red.
- PD tag is accent-tinted when on. LOW ODDS (faint) = its fire-at-will group is holding fire.

## Group chips
`KEY  Name  AUTO|RPL` — stripe accent while firing or latched, name accent while latched.

## World markers
| Marker | Meaning |
|---|---|
| Accent corner-tick bracket + name + range | Locked target. Sweeps in when the target changes |
| Small hostile diamond + name | Other enemies |
| Line chevron at the screen edge | Off-screen ship (labelled if it's the target) |
| Small triangles (friendly blue / hostile red) | Missiles |
| Circle with dot (strong text colour) | Where the **nose** points (projected at target range) |
| Small cross (muted) | Where the mouse is **steering** the nose |
| Diamond (green in arc / amber not) + accent ring while charging | **Railgun lead pip**: put the nose circle on it |
| Circle with three ticks + m/s (muted) | Velocity **relative to the target** |
