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
| ~~Ribbon~~ | — | Removed 2026-12-08 (user); it was the replay spectator view's top bar (sides, range, closing, time). The help panel now starts at the top edge (spectator side cards removed too) |
| **Controls drawer** | top-left | F1. Key captions + actions |
| **Pause / result panel** | centre | Title (Paused / Targets destroyed / Ship lost / Aborted), readouts TIME, INTEGRITY, HOSTILES DOWN, key prompts as equal-width buttons |

## Ship overlay ring
**Minimal mirrored halves** (2026-12-07; the full mirrored version came first, from the HUD
Workbench artifact, then the user asked for a minimalist take): your ship on the left of the
ring, the target on the right, each half the mirror of the other (`_draw_half(ship, side)`),
text only for what needs a decision.
- **Ring arcs** carry the constant values: per side, Integrity (left = you, right = the target).
  The inner heat arc was removed with heat, 2026-12-08.
- **Each half:** the ship's name; its Integrity as one large number (tinted by health); its
  **engine module** in small caps under it (TORCH / VECTOR / COLD-GAS, readable on the enemy's
  half too; 2026-12-09); (APS pips removed with APS, 2026-12-09); an **event list** that appears only when something happens (`_half_events`);
  a **vertical column** of compact **ability chips** just outside the name / Integrity block
  (key 1 on top; event lines start below the column), 68 px each (key and a three-letter code from
  `Ability.abbr()`: INT, FLR, SWM, JAM, CLT, OVC; then RDY / seconds; a hairline bar; your
  chips carry the 1-3 keys). Narrowed from a 114 px row on user feedback, then stacked vertically.
  **Charge pips** (2026-12-07, user mock-up; replaced the `n/5` text): charge abilities
  (interceptors, flares) draw one slim bar per charge on the chip's outer side (left of yours,
  right of the target's), filled per charge held, the refilling one filled from the bottom,
  missing ones outlined; they drain from the outer end toward the chip (left to right on
  yours, mirrored on the target's) (`_charge_pips`). The chip then reads RDY when full, else seconds to
  the next charge, and its hairline bar shows that charge's progress.
- **Events, yours:** a weapon charging (accent). (Reloading / empty lines went with magazines 2026-12-09, overheat lines with heat 2026-12-08.)
  **The target's:** threats in red (railgun charging; an ability active, or `<ability> launched`
  for 2 s after any activation, so instant ones like interceptors also get a line and its blip:
  every enemy ability use pings, 2026-12-09 user; `Ability.announce_left`), openings in green
  (none since magazines went, 2026-12-09). On the target's chips a
  ready ability is amber (threat) and a cooldown or empty charges green (opening).
  A new event line flashes the accent colour once, like a new warning (`_flash_for`, keyed by
  the event, not its countdown, so a ticking reload doesn't re-flash).
  On both halves, the Integrity number, the APS pips and each ability chip also flash the accent
  colour once when their value changes: a hit, a charge spent or back, an ability used, ready
  again or a charge spent / regained (`_flash_change`; the first sighting doesn't flash).
- **Centre:** range and closing speed above the ring, warnings stacking over them (a new
  warning flashes the accent colour once: accent text on an accent band, fading to its own
  colour over 0.7 s, `WARN_FLASH_TIME`); below it only
  the tags that are on (TRACK / MATCH / HOLD, with LOCK); the key hint only for the first 8 s.
- Dropped from the full version: PD, heat and propellant rows, weapon lines while nothing
  happens, idle tags, the permanent key hint.
- No target: only your half and `No target`.
The ring is clamped so this whole block stays on screen (`TOP_H`, `BOTTOM_H`).

Drawn without a panel, as shadowed text and arcs centred on the locked target's screen position
(screen centre without a target). The centre follows the target smoothly (so camera shake does
not make the text swim) and is clamped so both columns stay on screen.

| Part | Contents |
|---|---|
| **Arc gauges** (radius 118) | Left: Integrity (health colour; APS removed 2026-12-06). Right: Heat (outer, amber / red when overheated) and Propellant (inner, blue). All fill bottom to top; they sweep in when the target changes |
| **Above** | Target name (accent) and range |
| **Left column** | `PD` (point-defense mounts, and how many are engaging), `INTEGRITY`, `HEAT`, `PROPELLANT` (shows "Unlimited" for now) values, right-aligned against the ring, each with a colour tick matching its arc |
| **Weapon rows** (each half) | One line per weapon: `PD` tag for point-defense mounts, name (accent while firing/charging), ammo, status (+ `PD`), with a hairline progress bar for reload (amber) or railgun charge (accent). Then the groups: key, name, `AUTO`; accent while firing or latched |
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
During a replay a bar at the bottom centre shows REPLAY, time / total, a progress line, a PAUSED
or TECHNICAL tag and the keys (`Space pause | Tab ship | C camera | F free cam | V mode | Bksp
restart | Esc exit`, with `← → skip 10 s` re-added after `Space pause` the same day; the speed and
followed-ship readouts were removed 2026-12-08, user); the end/pause panel is hidden (`replay.md`). The
end panel of a live battle has two prompts: R Watch replay, Enter Return to setup (pause: Esc
Resume, Enter Abort battle). **They are buttons** (2026-12-09, user): hover highlights them
(accent frame and text, pointing hand, hover click), a click does what the key does
(`Battle.watch_replay` / `toggle_pause` / `leave`). The key names come from `Controls`. The
replay bar widens to fit its controls hint (it ran past the right edge). With the free camera on,
the hint swaps Tab / C / F for `F exit free cam | Wheel speed | Alt + wheel zoom` (2026-12-09). In the replay's plain
mode (V to tech mode OFF, minimal overlays) the bar fades out over 0.25 s and a faint
`V  SHOW REPLAY CONTROLS` line sits at the bottom edge instead; V again (Technical) brings the
bar back (2026-12-09, user). The line fades out after 3 s and back in for 3 s on any key press or
mouse click (`BattleHUD.HINT_SHOW`).

## Point of view (2026-12-06)
Everything above is drawn for `Battle.view()`: the player in a live battle, the followed ship in a
replay (`replay.md`). Hostile / friendly colours are relative to that ship's team.

## Damage glitch (2026-12-09, user)
When the watched ship takes damage the **UI glitches**, scaling with the damage: strength rises by
`damage / 40` (a railgun hit full), at least to 0.18 on any hit so autocannon rounds glitch a
little (user; by damage alone 0.05, `GLITCH_MIN_HIT`), capped at 1, and fades out over
0.7 s (`BattleHUD.GLITCH_FULL`, `GLITCH_FADE`). A canvas shader on the HUD root (`GLITCH_SHADER`;
children draw with the parent material) so only the UI is affected, never the 3D view: bands of
UI jump sideways (tearing, in each item's own space), colours slip toward red or cyan, elements
flicker, and the HUD layer shakes a few pixels. The pattern re-rolls ~20 times a second. Not while
rewinding, fast-forwarding or paused. The fragment starts from `COLOR` (it already holds the
texture and the MSDF font coverage), so text stays crisp.

