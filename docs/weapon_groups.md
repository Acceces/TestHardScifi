# Weapon groups

Decided 2026-12-05: a customizable fire-group system replaces the fixed one-key-per-mount
hotkeys. Code: `scripts/battle/fire_group.gd` (`FireGroup`), `Ship._resolve_groups`,
`WeaponMount.update_solution / update_fire`, `scripts/ui/group_editor.gd` (`GroupEditor`),
key rebinding in `scripts/autoload/controls.gd`.

## Model
- **Six groups.** Each has a name, a member list, a trigger mode, fire at will, and a sequence.
- **Members are mount (hardpoint) ids**, and a mount can be in **any number of groups**
  (e.g. railgun alone in group 1 and also in an "alpha" group with everything else).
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
- unguided rounds: `target size / (dispersion miss at range + RCS dodge distance during the
  round's flight time)` — so fire at will holds fire at long range against agile targets and
  opens up as the range closes or against sluggish ships;
- lasers: good only inside full-power range (`falloff_start`);
- missiles: good within 70% of max range;
- point-defense targets: always good.

The HUD shows **LOW ODDS** on a weapon whose group is on fire at will but is holding fire.
Point-defense mode (B) is independent of groups: a PD mount always engages incoming missiles.

## Keys
| Group | Fire key | Fire-at-will toggle |
|---|---|---|
| 1 | LMB | 6 |
| 2 | RMB | 7 |
| 3 | R | 8 |
| 4 | F | 9 |
| 5 | G | 0 |
| 6 | X | - |

All twelve are **rebindable** in the group editor: click a key button, then press any key or
mouse button (wheel excluded; Esc cancels). If another group already uses that input, the two
swap; if a non-group control uses it, the rebind is refused with the reason shown. Bindings
are saved to `user://settings.cfg` (`[bindings]` section) and loaded at startup.
Rebinding other controls is not built yet.

## Where groups are edited
- **Loadout screen** (skirmish test bench now, station refits later): the Weapon groups panel.
- **Pause menu** in battle: the same editor appears under the pause panel. Groups are wiring,
  not hardware, so they can change mid-fight. Edits apply immediately and are written back to
  the battle config, so they carry into the next battle.

Editor row: `[fire key] [auto key] [name] [one IN toggle per mount] [HOLD/TOGGLE] [FAW] [SALVO/RIPPLE]`.
Footer: RESET KEYS (default bindings), CLEAR GROUPS (remove every member).

## Defaults
`FireGroup.defaults(hull, loadout)`: each hardpoint's `group` field in the hull data puts it in
that group, and the group is named after the weapon. Harrow: railgun → 1, autocannon → 2,
flak → 3, missiles → 4; groups 5 and 6 start empty. All hold-triggered, salvo, fire at will off.

## In the HUD
- Weapon cards show the keys of every group the mount is in (accent while a group is forcing it).
- The GROUPS section of the ship panel has one chip per non-empty group: key, name,
  `AUTO` when fire at will is on, `RPL` for ripple; the stripe turns accent while it fires or is latched.

## AI
AI ships don't use groups: `Ship.ai_fire_all` holds every trigger (level 2, salvo).
