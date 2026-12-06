# Skirmish test bench

`scripts/ui/skirmish_menu.gd` (`SkirmishMenu`). A temporary front end while only the combat
layer exists (decision N). It will be replaced by the map layer's station refits and encounters.
Field Console style (`ui_style.md`).

## Layout
- **Ribbon** (top): `TESTHARDSCIFI | COMBAT TEST BENCH`, right: `HULL`, `HOSTILES`.
- **Ship panel** (left, 520 px): hull name, tag `CLASS | PLAYER`. Description, PROFILE field
  grid (integrity, APS | reserve, propellant, main drive, turn accel, turn rate, radiators, heat
  sink, hardpoints) — each value has a tooltip with the specifics. HARDPOINTS section
  (`FILLED n / 4`) with one card per mount: mount name (tooltip: mount type and arc),
  weapon dropdown (tooltip: description, pros, stats as notes, cons) and a **PD** toggle
  (accent when on; disabled with the reason in its tooltip for weapons without PD).
- **Weapon groups panel** (centre): the `GroupEditor` (`weapon_groups.md`) — one row per group
  (one to start, ADD GROUP up to six): fire key, fire-at-will key, name, mount membership
  toggles, trigger, FAW, sequence, remove. Changing
  a weapon updates the column captions; groups are kept.
- **Opposition panel** (right, 460 px): SHIPS section (`TOTAL n`), one hostile-striped card per
  enemy archetype with name (tooltip: description, range, durability, armament) and a − / + stepper
  (0–5). Footer: equal-size **CLEAR LOADOUT** and **LAUNCH** (disabled with "Needs at least one
  hostile ship" when the total is 0).

**Starts as a blank slate** (`SkirmishMenu.default_config()`): every mount empty, all six
one empty, unbound fire group, no enemies; LAUNCH is greyed out until a hostile is added.
When a weapon is fitted to a mount that is in no group, it joins the first group, so binding
that group's fire key is enough to fire it; CLEAR GROUPS in the editor undoes that. After a battle, the
menu reopens with the previous configuration. `--autostart` uses `SkirmishMenu.test_config()`
instead: the hull's default loadout and groups vs 1 Kite + 1 Mauler.
