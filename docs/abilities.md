# Player agency: auto-fire, abilities, salvo stacking, enemy status (2026-12-07)

Problem (user): the player had little agency and skill expression. The decisive things (weapons
firing on hit odds, point defense, interceptors, never-missing missiles) happened without them.
Answer: the ship handles routine fire; the player handles **timing and resources**.

## Decisions (user, 2026-12-07)
| Topic | Decision |
|---|---|
| Hardpoints | **Fire automatically by default**; the **railgun stays manual** (the skill shot: lead, timing, the telegraphed charge, feints) |
| Abilities | A new **Abilities** section in the loadout (3 slots, keys 1-3): flares, coolant ejection, hardpoint overclock now; jamming and a missile swarm module next |
| Flares | The **soft** version: missiles in flight may chase a flare; no new launches for 5 s |
| Telescope | **Removed** with the aim point and its presets: at this speed nobody aims at a part of a hull, and ships die long before system damage could matter. No subsystem damage planned |
| Also built | Suggestions 2 and 3 from the discussion: **readable windows** (enemy status panel) and **hold-and-release salvos** |

## Auto-fire (`Ship.auto_fire`, `WeaponMount.is_manual`)
The player ship has `auto_fire`: every mount except manual ones fires at will (level 1: only on
good hit odds, `weapon_groups.md`) on its own, in or out of groups. **Manual** = charged weapons
(`charge_time > 0`: the railgun). Groups still force-fire (level 2) whatever they hold. The
default group is "Group 1" on **LMB**; a newly fitted railgun joins it, other weapons don't.
AI ships are unchanged (`ai_fire_all`).

## Abilities (`scripts/battle/ability.gd`, `Ship.abilities`, `Ship.ability_requests`)
Three slots (`Ability.SLOTS`), chosen in the loadout menu (`config["abilities"]`, default
flares / coolant / overclock), activated with **1 / 2 / 3**. A controller appends the slot index
to `ability_requests`; `Ship._update_abilities` starts it if it's off cooldown (cooldown runs from
activation and includes the duration). Requests are part of the replay frame.

| Ability | Duration | Cooldown | Effect |
|---|---|---|---|
| **Flares** | 5 s | 20 s | Throws out 6 decoys (`Decoy`, magnesium-white points flying off at 150-350 m/s). Each missile homing on the ship has a 70% chance to re-target a decoy; it passes it and misses (greys out, self-destructs). While active, no missile launcher can fire at the ship (status `FLARES`); interceptors and guns ignore decoyed missiles |
| **Coolant Ejection** | 1.5 s | 25 s | Removes 70% of heat capacity over 1.5 s (white coolant spray); brings an overheated ship back fast |
| **Hardpoint Overclock** | 8 s | 30 s | Fire rate and railgun charge speed x1.6 (lasers: damage x1.6); heat per shot x1.5 plus 6% of heat capacity per second |

AI (`AIController._use_abilities`, every reaction time): flares when 2+ missiles home on it
inside 6 km (1 when below half Integrity), with `dodge_chance`; coolant at 75% heat or
overheated; overclock while pressing a weak target with heat below 35%, with `aggression`.
Opponents list their abilities in `EnemyDef.abilities` (default all three).

## Hold-and-release salvos (`Ship.missile_hold`, `WeaponMount.stacked`)
Hold **RMB**: strike missile launchers (not PD launchers) stop launching and **stack** each salvo
that comes ready (cooldown and magazine still apply: Guided Missiles stack up to 2 salvos = 8
missiles). Release: the whole stack launches as one wave (0.18 s apart). Mount status
`STACKED xN`; a MISSILE STACK box joins the ability bar. The cost is time: a stacked salvo isn't
in the air. The AI stacks two salvos at about `aggression x 0.6` of its launch decisions
(`_update_stacking`), to saturate interceptors.

## Readable windows: enemy status panel (`BattleHUD._draw_enemy_panel`)
Bottom right, where the telescope was: the locked enemy's Integrity and heat, every mount's live
status and magazine, and its abilities. **Openings are green** (reloading, empty, overheated,
flares blocking its launches, abilities on cooldown), **threats red** (railgun charging, salvos
stacked, PD engaging, abilities active), ready abilities amber. Example use: launch a stacked
wave while its interceptors reload or its flares are on cooldown.

## HUD
- **Ability bar** (bottom centre, `_draw_ability_bar`): one card per slot: key, name, READY /
  ACTIVE with a draining bar / cooldown seconds with a filling bar; plus the MISSILE STACK card.
- Both are hidden in the replay spectator view.

## Measured (Rival duels vs the average-pilot autopilot, 2026-12-07)
Durations 14-36 s; flares used ~1 per side per duel and decoy 1-3 guided missiles each time;
overclock used by the Rival in most duels; coolant rarely (heat seldom gets high); one stacked
8-missile wave seen per side in some duels. Replays MATCH (abilities and the stack are recorded).

## Next (step 2)
Jamming (30 s: enemy missiles turn slower and lag, so hard manoeuvres make them overshoot) and a
missile swarm module (many small missiles: deliberate saturation).
