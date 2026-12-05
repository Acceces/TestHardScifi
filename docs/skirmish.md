# Skirmish test bench

`scripts/ui/skirmish_menu.gd` (`SkirmishMenu`). A temporary front end while only the combat
layer exists (decision N). It will be replaced by the map layer's station refits and encounters.
Field Console style (`ui_style.md`).

## Layout
- **Ribbon** (top): `TESTHARDSCIFI | COMBAT TEST BENCH`, right: `HULL`, `HOSTILES`.
- **Ship panel** (left, 520 px): hull name, tag `CLASS | PLAYER`. Description, PROFILE field
  grid (integrity, APS | reserve, propellant, main drive, RCS, turn rate, quick boost, heat
  sink, hardpoints) — each value has a tooltip with the specifics. HARDPOINTS section
  (`FILLED n / 4`) with one card per mount: mount name (tooltip: mount type and arc),
  weapon dropdown (tooltip: description, pros, stats as notes, cons) and a **PD** toggle
  (accent when on; disabled with the reason in its tooltip for weapons without PD).
- **Weapon groups panel** (centre): the `GroupEditor` (`weapon_groups.md`) — six rows of
  fire key, fire-at-will key, name, mount membership toggles, trigger, FAW and sequence. Changing
  a weapon updates the column captions; groups are kept.
- **Opposition panel** (right, 460 px): SHIPS section (`TOTAL n`), one hostile-striped card per
  enemy archetype with name (tooltip: description, range, durability, armament) and a − / + stepper
  (0–5). Footer: equal-size **RESET LOADOUT** and **LAUNCH** (disabled with "Needs at least one
  hostile ship" when the total is 0).

After a battle, the menu reopens with the previous configuration. Default config
(`SkirmishMenu.default_config()`): Harrow with its default loadout vs 1 Kite + 1 Mauler.
