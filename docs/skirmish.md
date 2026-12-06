# Skirmish test bench

`scripts/ui/skirmish_menu.gd` (`SkirmishMenu`). A temporary front end while only the combat
layer exists (decision N). It will be replaced by the map layer's station refits and encounters.
Field Console style (`ui_style.md`).

## Layout (re-designed 2026-12-06: the ship is the centrepiece)
Full screen under the ribbon, 16 px margins, three columns:

- **Ribbon** (top): `TESTHARDSCIFI | COMBAT TEST BENCH | < MAIN MENU (ESC)` (button; Esc does the
  same and keeps the configuration, `main_menu.md`), right: `HULL`, `HOSTILES`.
- **Specification panel** (left, 400 px, full height), tag `PLAYER`: description, PROFILE
  field grid in two columns (integrity, APS | reserve, propellant, main drive, turn accel, turn
  rate, radiators, heat sink), each value with a tooltip. HARDPOINTS section (`FILLED n / 4`)
  with one card per mount: mount name and size, e.g. `DORSAL M` (tooltip: mount type, what sizes
  it takes, arc), weapon dropdown listing only what fits (tooltip: description, pros, stats as
  notes — missile stats as scaled for that hardpoint — cons) and a **PD** toggle (accent when on; disabled with
  the reason in its tooltip for weapons without PD).
- **Stage** (centre, fills all remaining space): the ship viewer (below).
- **Weapon groups panel** (centre, under the stage, fixed at the height of six rows —
  `SkirmishMenu._reserve_group_rows` measures a real row — so adding or removing groups never
  resizes the stage): the `GroupEditor`
  (`weapon_groups.md`) — one row per group (one to start, ADD GROUP up to six): fire key,
  fire-at-will key, name, mount membership toggles, trigger, FAW, sequence, remove. Changing a
  weapon updates the column captions; groups are kept.
- **Opposition panel** (right, 380 px, full height): SHIPS section (`TOTAL n`), one
  hostile-striped card per enemy archetype with name (tooltip: description, range, durability,
  armament) and a − / + stepper (0 up, no upper cap since 2026-12-06). Footer: equal-size **CLEAR LOADOUT** and **LAUNCH**
  (disabled with "Needs at least one hostile ship" when the total is 0).

### Ship viewer stage (`scripts/ui/ship_viewer.gd`, `ShipViewer`)
- The hull in 3D (own `World3D` in a native-resolution SubViewport, shadowed key light + cool
  rim light) over a dark stage with a faint drafting grid that fades from the centre.
- Title block top-left: hull name (26 px) and `CLASS | PLAYER`; top-right `MOUNTS n / 4`;
  bottom hint `Drag to turn | wheel to zoom | click a mount to fit it`.
- The model is framed from its real bounds (hull parts + weapon modules) so it fills the area
  between the callout columns, and turns slowly about its centre after 2 s idle. **Drag** turns
  it (yaw; pitch within ±70°), **mouse wheel** zooms (0.55–1.6x).
- Fitted weapons are built on the model as modules (`ShipModelBuilder.add_weapon_module`, the
  same parts the battle ship carries), so a swap is visible at once.
- Every hardpoint has a marker (filled square = weapon fitted, hollow = empty; dimmed when
  the mount faces away) and a leader line to a callout: mount name (with an accent `PD` tag
  when PD mode is on) over the weapon name (16 px). The mount name carries its size (`DORSAL  M`). Callouts stack in left and right columns
  along the stage edges, ordered by height and spread so they never overlap.
- **Click** a marker or callout to open a weapon picker (same choices as the card's dropdown,
  console dropdown style); picking updates the dropdown, PD toggle, auto-grouping and the model.
  Hovering a mount brightens its hardpoint card; hovering a card highlights the mount.

**Starts as a blank slate** (`SkirmishMenu.default_config()`): every mount empty, all six
one empty, unbound fire group, no enemies; LAUNCH is greyed out until a hostile is added.
When a weapon is fitted to a mount that is in no group, it joins the first group, so binding
that group's fire key is enough to fire it; CLEAR GROUPS in the editor undoes that. After a battle, the
menu reopens with the previous configuration. `--autostart` uses `SkirmishMenu.test_config()`
instead: the hull's default loadout and groups vs 1 Kite + 1 Mauler.
