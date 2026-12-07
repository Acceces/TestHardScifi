# HUD

`scripts/ui/battle_hud.gd` (`BattleHUD`, a CanvasLayer) in the Field Console style
(`ui_style.md`). Everything is immediate-mode drawn each frame. Panels are anchored to the
screen edges with 8 px gaps. (The telescope panel was removed 2026-12-07.) **Since 2026-12-07 every
in-battle readout lives in the overlay around the locked target** (user request): the ribbon,
warning cards, ability bar and enemy status panel were folded into it.

## Layout
| Element | Where | Contents |
|---|---|---|
| **Ship overlay ring** | around the locked target (so nothing needs a glance away from it) | Everything in battle; see below |
| **Ribbon** | top, full width, 30 px | Replay spectator view only (`replay.md`) |
| **Controls drawer** | top-left | F1. Key captions + actions |
| **Pause / result panel** | centre | Title (Paused / Targets destroyed / Ship lost / Aborted), readouts TIME, INTEGRITY, HOSTILES DOWN, key prompts as equal-width buttons |

## Ship overlay ring
Layout (2026-12-07), top to bottom:
- **Above the ring:** warnings (red / amber caps: RAIL CHARGE | ship, MISSILES INBOUND | n,
  OVERHEAT, fading in and out); the target's **name**; **range, closing speed, battle time**; its
  **Integrity** bar, **APS** pips and **heat**; its **weapons** two per line with live status
  (openings green: reloading, empty, overheated, flares blocking; threats red: charging,
  PD engaging); its **abilities** (READY amber, ON red, cooldown green).
- **Left column:** own APS (`n / 3  +Ns`), PD, Integrity, heat, propellant.
- **Right column:** own weapons (`PD` tag for point-defense mounts, name, ammo or stream interval, status).
- **Below the ring:** TRACK / MATCH / HOLD tags (`TRACK LOCK` / `MATCH LOCK` when double-click-locked); one compact card per **ability** (key, name,
  READY / ACTIVE / cooldown with a bar) ; a faint
  `F1 Controls  Esc Pause` hint.
The ring is clamped so this whole block stays on screen (`TOP_H`, `BOTTOM_H`).

Drawn without a panel, as shadowed text and arcs centred on the locked target's screen position
(screen centre without a target). The centre follows the target smoothly (so camera shake does
not make the text swim) and is clamped so both columns stay on screen.

| Part | Contents |
|---|---|
| **Arc gauges** (radius 118) | Left: Integrity (health colour; APS removed 2026-12-06). Right: Heat (outer, amber / red when overheated) and Propellant (inner, blue). All fill bottom to top; they sweep in when the target changes |
| **Above** | Target name (accent) and range |
| **Left column** | `PD` (point-defense mounts, and how many are engaging), `INTEGRITY`, `HEAT`, `PROPELLANT` (shows "Unlimited" for now) values, right-aligned against the ring, each with a colour tick matching its arc |
| **Right column** | One line per weapon: `PD` tag for point-defense mounts, name (accent while firing/charging), ammo, status (+ `PD`), with a hairline progress bar for reload (amber) or railgun charge (accent). Then the groups: key, name, `AUTO`; accent while firing or latched |
| **Below** | `DRIVE` and `TRACK` tags |

Status colours: READY green; FIRING / PD ENGAGING / CHARGING accent; CYCLING / RELOAD amber;
NO ARC / OUT OF RANGE / NO TARGET / LOW ODDS faint; OVERHEAT / EMPTY red.

## World markers
| Marker | Meaning |
|---|---|
| Accent corner-tick bracket | Locked target (name and range sit above the overlay ring). Sweeps in when the target changes |
| Small hostile diamond + name | Other enemies |
| Line chevron at the screen edge | Off-screen ship (labelled if it's the target) |
| Small triangles (friendly blue / hostile red) | Missiles |
| Circle with dot (strong text colour) | Where the **nose** points (projected at target range) |
| Small cross (muted) | Where the mouse is **steering** the nose |
| Diamond (green in arc / amber not) + accent ring while charging | **Railgun lead pip**: put the nose circle on it |
| Circle with three ticks + m/s (muted) | Velocity **relative to the target** |

## Edge-arrow labels (2026-12-06)
Edge-arrow labels are kept inside the screen instead of clipping at the side edges.

## Ring when the target is off screen (2026-12-06)
When the locked target is off screen (FREE camera mode, fast flybys) the overlay ring no longer falls
back to the screen centre (where it covered your own ship): it rides the edge of its allowed
area in the target's direction, like an edge arrow. The ring's tag row reads TRACK, MATCH (velocity matching) and the attitude hold (DRIVE and FREE
were removed 2026-12-06 at the user's request; the plume and the camera already show them) (`HOLD`, `RETRO` while R is held).

## FREE camera mode flight aids (2026-12-06)
`BattleHUD._draw_flight_aids`, drawn only in FREE mode (LOCK mode's nose circle, steering cross and
relative-velocity marker are hidden then). All are projected 100 km out so they sit at infinity:
| Marker | Meaning |
|---|---|
| Circle with a centre dot (white) | aim: where mouse-aim is steering the ship |
| Cross with a centre dot (blue-grey) | nose: where the ship points now (catches up to the aim) |
| Circle with three ticks / circle with an X (green) | own velocity prograde / retrograde, with speed |
| Same pair in orange, `REL n m/s` | velocity relative to the locked target (burn on the X to match) |
Velocity markers hide below 1 m/s. Enemy brackets, edge arrows and the
target ring work as in LOCK mode. The railgun lead diamond shows in both modes.

## Replay bar (2026-12-06)
During a replay a bar at the bottom centre shows REPLAY, time / total, speed (or PAUSED / END),
the followed ship, a progress line and the keys; the end/pause panel is hidden (`replay.md`). The
end panel of a live battle has two prompts: R Watch replay, Enter Return to setup.

## Point of view (2026-12-06)
Everything above is drawn for `Battle.view()`: the player in a live battle, the followed ship in a
replay (`replay.md`). Hostile / friendly colours are relative to that ship's team.

