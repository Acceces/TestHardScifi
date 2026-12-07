# AI (duel pilot)

`scripts/battle/ai_controller.gd` (`AIController`), rebuilt 2026-12-06 for one-on-one duels
(`duels.md`). Behaviour comes from a **pilot profile** (`scripts/data/pilot_profile.gd`,
`data/pilots/*.tres`); an opponent (`EnemyDef`, `data/enemies/*.tres`) is hull + loadout (+
variants) + pilot. The AI writes exactly the same inputs as the player controller (main drive,
RCS thrust, desired orientation, aim point); it has no extra powers.

## Layers (every frame)
1. **Sensing:** range and direction to the target, relative velocity, own Integrity / heat, the
   target's state (Integrity, overheated, main gun reloading, how long it has burned straight),
   threats (railgun charging at it, missiles homing on it).
2. **Intent**, re-chosen every `reaction_time` with hysteresis (`intent`, shown in `--log`):
   - **HOLD:** stay inside the pilot's range band `range_min`–`range_max`.
   - **PRESS:** the target is weak (Integrity < 35%, overheated, or its spinal gun reloading) and
     a roll against `aggression` succeeds: close to 70% of `range_min` for 6–10 s.
   - **BREAK:** own Integrity below `0.25 + 0.3·caution` and a roll against `caution`: open to
     `max(1.8·range_max, 18 km)` for 15 s, or until the target turns weak (glass cannon: fire
     from far away is easier to dodge; there is no APS to rebuild since 2026-12-06).
3. **Movement on relative velocity.** Wanted relative velocity = a closing speed toward the
   intent's range (`0.1/s` per metre outside it, capped at `max_closing`) and **zero sideways
   drift**, so a duel stays local instead of the pair drifting off together.
   - Errors below the burn threshold are flown with **RCS**, proportional (full RCS at 1 s worth
     of RCS acceleration), with the nose kept on the target.
   - Errors above `max(220, burn_threshold, 5 s of RCS)` m/s start a **turn-and-burn** with the
     main drive (burn within ~20° of the wanted direction), ending below `max(60, 1.5 s of RCS)`;
     afterwards an attack window of 2.5 s doubles the threshold. `burn_threshold` is per pilot:
     high for spinal snipers (550 m/s: the Mauler used to spend half the duel turned away
     burning, its railgun out of arc), low for brawlers (240).
   - **RCS jinks:** every `jink_interval` s, 0.6–1.2 s of sideways RCS at `jink_strength`.
   - **Dodges:** a railgun charging at it past 40%, or a homing missile inside 9 km, triggers
     (with `dodge_chance`) 1.3 s of full RCS sideways, on the side it already drifts; the main
     drive joins in if the nose already points roughly that way. 2 s cooldown.
   - Facing: the burn direction while manoeuvring, otherwise the target (the spinal weapon's lead
     for `face_target` pilots).
4. **Weapons** (`Ship.ai_fire_all` with per-pilot gates read by `WeaponMount.update_fire`):
   - fire only above `min_odds` (railgun: `railgun_min_odds`, ×0.6 while the target has burned
     in a straight line for 1.5 s, and **no new charge while the target accelerates sideways**
     faster than 12 m/s²: the lead assumes constant velocity and a slug takes ~1 s);
   - hold fire (except point defense) above `heat_ceiling` of heat capacity;
   - the aim point wanders over the target hull by `aim_error` metres per 10 km of range.

5. **Missiles and abilities** (2026-12-07, `abilities.md`): the missile launcher streams (salvo
   stacking was removed); `_use_abilities`: flares, coolant, overclock, interceptors (one at
   the nearest unclaimed inbound missile inside 30 km), missile swarm (target inside 30 km).

## Pilot profiles
| Pilot | Range | Character | Used by |
|---|---|---|---|
| Versatile | 5–11 km | aggression 0.65, caution 0.5, dodge 0.7, reaction 0.3 s, aim error 6 m, burn threshold 380 | the Rival |
| Average pilot | 4–9 km | middling everything: stands in for a player in tests | `--autopilot` |

(Brawler, sniper and missile-boat pilots were removed with the Kite / Mauler / Harrier on
2026-12-07.)

## Opponents
| Opponent | Hull | Loadout | Pilot |
|---|---|---|---|
| Rival | Harrow (160 Integrity, the player's model) | railgun, autocannon (PD), flak (PD), Missiles; abilities interceptors / flares / swarm | Versatile |

One versatile opponent for now so combat can be balanced as a mirror match (2026-12-07). In 10
duels against the average-pilot autopilot: 5 wins, 5 losses, 13–68 s, decided by the railgun
(missiles rarely landed). Since missiles never miss and CIWS is the counter (2026-12-07): duels
13–24 s, about half the missiles get through, missiles decide fights. The missile dodge (above)
no longer saves a ship; it still breaks the railgun's lead.

## Debug autopilot
`--autopilot` flies the player's Harrow with the **average pilot** profile. Balance numbers in
`duels.md` come from duels against it (`--duel=<id> --autopilot`).
