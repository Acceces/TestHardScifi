# Skirmish test bench

`scripts/ui/skirmish_menu.gd` (`SkirmishMenu`). A temporary front end while only the combat
layer exists (decision N). It will be replaced by the map layer's station refits and encounters.
Field Console style (`ui_style.md`).

## Layout (re-designed 2026-12-06: the ship is the centrepiece)
Full screen, 16 px margins, three columns. **No top ribbon** (removed 2026-12-08, user; it held
the title, a `< MAIN MENU (ESC)` button and HULL / OPPONENT readouts): **Esc** returns to the
main menu and keeps the configuration (`main_menu.md`).

- **Specification panel** (left, 400 px, full height), tag `PLAYER`: description, PROFILE
  field grid in two columns (integrity, main drive, turn accel, turn
  rate, radiators, heat sink), each value with a tooltip. HARDPOINTS section (`FILLED n / 4`)
  with one card per mount: mount name and size, e.g. `DORSAL M` (tooltip: mount type, what sizes
  it takes, arc), weapon dropdown listing only what fits (tooltip: description, pros, stats as
  notes — missile stats as scaled for that hardpoint — cons) and a **PD** toggle (accent when on; disabled with
  the reason in its tooltip for weapons without PD). ABILITIES section (`KEYS 1-3`, 2026-12-07):
  three slot cards (`SLOT n` and an ability dropdown, tooltip: description, pros, duration and
  cooldown, cons), saved as `config["abilities"]` (`abilities.md`).
- **Stage** (centre, fills all remaining space): the ship viewer (below).
- (The weapon groups panel under the stage was removed 2026-12-07 with fire groups; the stage
  takes the whole centre column.)
- **Opponent panel** (right, 380 px, full height, tag `DUEL`; replaced the enemy-count steppers on
  2026-12-06): PICK ONE section (shows the picked opponent's name) with one selectable card per
  opponent: name, `PILOT | HULL CLASS`, its weapons (variants as "A or B"), and the pilot's
  one-line style; tooltip with range band, durability, armament and traits. Click a card to pick
  it (again to unpick): accent stripe and `SELECTED`. Footer: equal-size **CLEAR LOADOUT** and
  **LAUNCH** (disabled with "Pick an opponent first" until one is picked). Multi-enemy fights remain only as a debug option (`--enemies=`).

### Ship viewer stage (`scripts/ui/ship_viewer.gd`, `ShipViewer`)
- The hull in 3D (own `World3D` in a native-resolution SubViewport, shadowed key light + cool
  rim light) over a dark stage with a faint drafting grid that fades from the centre.
- Title block top-left: hull name (26 px) and `CLASS | PLAYER`; top-right `MOUNTS n / 4`;
  bottom hint `Drag to turn | wheel to zoom | click a mount to fit it`.
- The model is framed from its real bounds so it fills the area
  between the callout columns, and turns slowly about its centre after 2 s idle. **Drag** turns
  it (yaw; pitch within ±70°), **mouse wheel** zooms (0.55–1.6x).
- Weapons have no models of their own; the callouts show what is fitted.
- Every hardpoint has a marker (filled square = weapon fitted, hollow = empty; dimmed when
  the mount faces away) and a leader line to a callout: mount name (with an accent `PD` tag
  when PD mode is on) over the weapon name (16 px). The mount name carries its size (`DORSAL  M`). Callouts stack in left and right columns
  along the stage edges, ordered by height and spread so they never overlap.
- **Click** a marker or callout to open a weapon picker (same choices as the card's dropdown,
  console dropdown style); picking updates the dropdown, PD toggle and the model.
  Hovering a mount brightens its hardpoint card; hovering a card highlights the mount.

**Starts as a blank slate** (`SkirmishMenu.default_config()`): every mount empty, all six
the default abilities, no opponent picked; LAUNCH is greyed out until one is. After a battle,
the menu reopens with the previous configuration. `--autostart` uses `SkirmishMenu.test_config()`
instead: the hull's default loadout in a duel against the Rival.

## Trimmed (2026-12-09, user)
Removed: the `PLAYER` tag on the Specification header and `| Player` under the hull name, the
`DUEL` tag on the Opponent header, the `PICK ONE / <opponent>` section row, the pilot description
on each opponent card (still in its tooltip), `F1 in battle lists every control.`, and the viewer's
`Drag to turn | wheel to zoom | click a mount to fit it` hint.
