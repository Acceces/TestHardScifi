# Weapon groups (REMOVED 2026-12-07)

Fire groups were removed at the user's request once auto-fire made them redundant
(`abilities.md`): every weapon fires at will on its own (the railgun too, later the same day;
LMB now toggles nose tracking). `FireGroup`,
`GroupEditor`, the loadout-screen groups panel, the pause-menu editor, the per-group key slots in
`Controls` and `--groups-faw` are gone. The hit-odds rule below still drives auto-fire (level 1).
If several manual weapons ever need separate keys, a simple per-weapon key can come back.

History (the design as it was):


Decided 2026-12-05: a customizable fire-group system replaces the fixed one-key-per-mount
hotkeys. Code: `scripts/battle/fire_group.gd` (`FireGroup`), `Ship._resolve_groups`,
`WeaponMount.update_solution / update_fire`, `scripts/ui/group_editor.gd` (`GroupEditor`),
key rebinding in `scripts/autoload/controls.gd`.

**Auto-fire (2026-12-07, `abilities.md`):** every weapon except manual ones (the railgun) now
fires at will on its own; groups matter for the railgun (Group 1 on LMB by default) and for
force-firing (level 2).

## Model
- **One group by default, up to six.** A loadout starts with a single empty "Group 1" on LMB
  (unbound before 2026-12-07). ADD GROUP adds more (up to `FireGroup.MAX` = 6); each row's red cross removes one
  (at least one always stays). Groups below a removed one move up and keep their keys.
- **Members are mount (hardpoint) ids**, and a mount can be in **any number of groups**
  (e.g. railgun alone in one group and also in an "alpha" group with everything else).
- **Keys belong to the group** (`FireGroup.fire_key`, `faw_key`) and are **unbound by
  default**. `Controls.apply_groups` copies them onto the slot actions `group_fire_N` /
  `group_faw_N` (N = the group's position) whenever groups change and at battle start.
- Groups are generic: when utility equipment (flares, jammers) arrives as its own mount type,
  it joins groups the same way.

| Setting | Values | Effect |
|---|---|---|
| Trigger | **Hold** / **Toggle** | Hold: the group fires while its key is held. Toggle: a press latches firing on, the next press off |
| FAW (fire at will) | on / off | The targeting computer fires the group by itself, **only when its hit odds are good** (below) |
| Sequence | **Salvo** / **Ripple** | Salvo: all members fire as soon as each can. Ripple: members fire one at a time, 0.3 s apart, in member order |

## Trigger levels and hit odds
Each frame a group gives its members a level (`FireGroup.level()`):
- **2 — forced:** key held (hold mode) or latched (toggle mode). Members fire on any firing
  solution, whatever the odds.
- **1 — auto:** fire at will. Members fire only if `WeaponMount.confidence >= 0.5`.
- **0:** nothing.

A mount takes the strongest level among its groups. It fires freely if any engaged salvo group
holds it; if it is only in engaged ripple groups, it waits for that group's ripple token.

**Hit odds** (`WeaponMount._estimate_confidence`):
- unguided rounds: `target size / (dispersion miss at range + dodge distance during the
  round's flight time)`, the dodge being the target's RCS, or 15% of its main drive if that is
  more (`DODGE_ACCEL_FRACTION`; it would have to turn before burning). Re-tuned 2026-12-06: the
  old 25%-of-main-drive model made railgun odds so low the AI never fired — so fire at will holds fire at long range against agile targets and
  opens up as the range closes or against sluggish ships;
- lasers: good only inside full-power range (`falloff_start`);
- missiles: good within 70% of max range;
- point-defense targets: always good.

The HUD shows **LOW ODDS** on a weapon whose group is on fire at will but is holding fire.
Point-defense mode (set per mount in the loadout) is independent of groups: a PD mount always engages incoming missiles.

## Keys
Every group has two key slots in the editor: **Fire** and **Auto** (fire-at-will toggle).
Both start unbound (`--`). Click a slot, then press any key or mouse button (wheel excluded).
Esc cancels, Backspace unbinds. If another group already uses that input, it moves here and
that slot gets this slot's old key (a swap, or unbound if this slot was empty). Inputs used by
fixed controls (movement, Space, Esc...) are refused with the reason shown.
Bindings live in the group config (in memory for the session, carried between battles); they
are not saved to disk.

## Where groups are edited
- **Loadout screen** (skirmish test bench now, station refits later): the Weapon groups panel.
- **Pause menu** in battle: the same editor appears under the pause panel. Groups are wiring,
  not hardware, so they can change mid-fight. Edits apply immediately and are written back to
  the battle config, so they carry into the next battle.

Editor row: `[fire key] [auto key] [name] [one IN toggle per mount] [HOLD/TOGGLE] [FAW] [SALVO/RIPPLE] [x remove]`.
Footer: status line, ADD GROUP, CLEAR GROUPS (remove every member; names, keys and settings stay).

## Defaults
- **Player loadouts:** one empty, unbound group. In the loadout screen a newly fitted weapon
  that is in no group joins the first group, so binding one key is enough to fire it.
- **`--autostart` test config** (`FireGroup.defaults`): one group per hardpoint `group` index,
  named after the weapon, bound to LMB / RMB / R / F with fire at will on 6 / 7 / 8 / 9.

## In the HUD
- In the overlay ring's weapon lines, each weapon shows the keys of every group it is in
  (`G2` for an unbound group; accent while a group is forcing it).
- Below the weapons, one entry per non-empty group: key (`--` if unbound), name, `AUTO` when
  fire at will is on; accent while it fires or is latched.

## AI
AI ships don't use groups: `Ship.ai_fire_all` holds every trigger (level 2, salvo).
