# AI (duel pilot)

`scripts/battle/ai_controller.gd` (`AIController`), rebuilt 2026-12-06 for one-on-one duels
(`duels.md`). Behaviour comes from a **pilot profile** (`scripts/data/pilot_profile.gd`,
`data/pilots/*.tres`); an opponent (`EnemyDef`, `data/enemies/*.tres`) is hull + loadout (+
variants) + pilot. The AI writes exactly the same inputs as the player controller (main drive,
RCS thrust, desired orientation, aim point); it has no extra powers.

## Layers (every frame)
1. **Sensing:** range and direction to the target, relative velocity, own Integrity, the
   target's state (Integrity, main gun just fired, how long it has burned straight),
   threats (railgun charging at it, missiles homing on it).
2. **Intent**, re-chosen every `reaction_time` with hysteresis (`intent`, shown in `--log`):
   - **HOLD:** stay inside the pilot's range band `range_min`–`range_max`.
   - **PRESS:** the target is weak (Integrity < 35% or its spinal gun fired within the last ~2 s: cooldown > 1.5 s; was "reloading" until magazines went, 2026-12-09) and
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
   - the aim point wanders over the target hull by `aim_error` metres per 10 km of range.

5. **Missiles and abilities** (2026-12-07, `abilities.md`): the missile launcher streams (salvo
   stacking was removed); `_use_abilities`: flares, coolant, overclock; **jammer** (if fitted) when a wave is close, and
   while it's on each missile dodge is a 2.8 s sideways main-drive burn (`_dodge_burn`); **interceptors** only when
   the unclaimed inbound wave inside 12 km is more than its APS can take (or when hurt, or a 15%
   gamble); **missile swarm** on an opening (the target's APS at 1 charge or less, interceptors
   nearly out, or flares on cooldown), never before a random first moment (6-20 s,
   rolled per battle) or into active flares, and after a random 25-45 s patience window anyway.
   (2026-12-07: it used to swarm within ~4 s of coming into range in nearly every battle; over
   six seeds the first swarm now came at 15-48 s and interceptors at 8-23 s.)

## Tactics (`PilotProfile.tactics`, 2026-12-07)
(2026-12-09: the railgun dodge and cranking now depend on the ship's **engine module**
(`ModuleDef.ai_dodge`, `docs/modules.md`): Torch cranks and burns along the nose as below, Vector
swings onto the dodge line and burns, Cold-gas jinks sideways on its thrusters; only Torch
cranks. APS was removed, so flare / interceptor thresholds use `PD_HANDLES` = 1.)
(2026-12-08: heat, the Jammer, Coolant and Overclock were removed; the AI's heat ceiling,
jammed-missile burn dodges, Jammer-aware missile holding and coolant / overclock use went with
them. Mentions below are history.)
User: "make the AI opponents as intelligent as possible, then dumb them down if needed". The
Rival got the **Ace** profile (above) and a tactics layer that plays to the actual rules. Each
piece is a dial for dumbing down later: `tactics` off returns to the older pilot; `dodge_chance`,
`reaction_time` and `aim_error` scale the rest.
- **Railgun dodge timed to the shot** (`_evaluate_threats_tactical`, `_start_rail_dodge`). A
  slug's lead assumes constant velocity, so only acceleration after the shot leaves the barrel
  moves the ship off the aim point. When an enemy railgun charges at it, the dodge is armed for
  just before the charge completes and lasts the slug's flight time + 0.35 s. If the nose points
  well off the line of fire it burns the main drive along the nose (tens of metres in a slug's
  flight); otherwise full RCS on a random side of the line.
- **Cranking** between its own railgun shots (more than 1.8 s to the next; was "while it reloads" until 2026-12-09) and the target carries a
  railgun: the nose sits ~55 degrees off the line of fire, so the main-drive dodge is ready;
  it swings back in time to charge its own shot.
- **Missiles**: no wasted RCS dodges (an unjammed missile never misses). With its own Jammer on
  it swings the nose across the nearest missile's line and burns, timed by time to impact.
- **Flares** when the missiles arriving within 3 s are more than APS can stop (a swarm gets the
  whole spread; flares only decoy what is in flight).
- **Missile discipline**: holds the launcher (`Ship.ai_hold_missiles`) while the target's Jammer
  is on. **Swarm** straight into spent flares (they can't decoy new launches), not into an
  active Jammer; a Jammer on cooldown counts as an opening.

Measured (12 seeds vs the `--autopilot` average pilot, 150 s cap): the Versatile Rival won 7/12;
the Ace won 10/12, and the autopilot's railgun went from 10/62 hits to 0/63 (every charge dodged)
while the Ace's own railgun went from 10/73 to 18/72. With tactical flare timing and 3-charge
flares added it won 12/12 (ending at 11-160 Integrity).

### Measuring the AI
`tools/duel_batch.sh` runs autopilot duels on seeds 1..SEEDS, JOBS at a time (defaults 12 and
6: ~2 min instead of ~10 sequentially), and prints result, duration and both ships' Integrity
per seed plus the autopilot's win count. Extra arguments go to the game, e.g.
`SEEDS=20 tools/duel_batch.sh --max-time=120`. Don't edit scripts while it runs: each duel
loads the code when it starts.

## Per-battle style (`PilotProfile.variance`, 2026-12-07)
User idea: a value that randomly changes a pilot's behaviour each battle, so a player can't learn
one fixed opponent. `variance` (0-100) re-rolls the pilot's **style** around its profile when
the battle starts (`PilotProfile.rolled`, called in `AIController._init` from the AI's own
seeded RNG, so a replay rolls the same pilot). At 100: range band x0.5-2, closing speed and
burn threshold x0.6-1.6, aggression and caution +-0.45, jink strength x0.4-1.6 and interval
x0.6-1.6, minimum hit odds x0.5-2; the swing scales down linearly with the
value. **Skill is never rolled** (reaction time, aim error, dodge chance, tactics), so the
difficulty stays put while the way it fights changes. The rolled style prints at battle start
(`[AI] RIVAL-1 (Ace, variance 50): range 4.1-8.9 km, ...`).

Measured at variance 50 (12 seeds, `tools/duel_batch.sh`): the Ace won 10/12 (12/12 without it),
the fights ending at 33-160 Integrity.

## Pilot profiles
| Pilot | Range | Character | Used by |
|---|---|---|---|
| **Ace** (2026-12-07) | 5–11 km (rolled) | **tactics on**, **variance 50**, aggression 0.7, caution 0.5, dodge 1.0, reaction 0.12 s, aim error 0 m, burn threshold 380 | the Rival |
| Versatile | 5–11 km | aggression 0.65, caution 0.5, dodge 0.7, reaction 0.3 s, aim error 6 m, burn threshold 380 | the Rival until 2026-12-07 (kept as a weaker option) |
| Average pilot | 4–9 km | middling everything: stands in for a player in tests | `--autopilot` |

(Brawler, sniper and missile-boat pilots were removed with the Kite / Mauler / Harrier on
2026-12-07.)

## Opponents
| Opponent | Hull | Loadout | Pilot |
|---|---|---|---|
| Rival | Harrow (160 Integrity, the player's model) | railgun, two autocannons (PD; ventral was flak until 2026-12-08), Missiles; cells by pilot (one interceptor rack + one swarm for its versatile pilot) + flares | Ace |
| **Wildcard** (2026-12-07) | Harrow | **random every battle**: a weapon for each hardpoint from whatever fits it (railgun only on the spinal), PD modes as those weapons default, a random ability per slot, repeats allowed (two swarms, two interceptor racks; `EnemyDef.randomized`, `roll_kit`) | Ace (style rolled too) |

The Wildcard's kit roll uses its own RNG seeded from the battle seed (`Battle._spawn_enemies`),
so a replay rolls the same kit; it prints at battle start (`[Battle] WILDCARD-1 kit: ...`).
User request: "keep the current preset enemy ship, but add a second option for a random enemy".
First batch (12 seeds vs the autopilot): won 10/12. Its two all-flak rolls won easily (117 and
149 Integrity left), more evidence that flak has no counterplay (see Tactics above).

One versatile opponent for now so combat can be balanced as a mirror match (2026-12-07). In 10
duels against the average-pilot autopilot: 5 wins, 5 losses, 13–68 s, decided by the railgun
(missiles rarely landed). Since missiles never miss and CIWS is the counter (2026-12-07): duels
13–24 s, about half the missiles get through, missiles decide fights. The missile dodge (above)
no longer saves a ship; it still breaks the railgun's lead.

## Debug autopilot
`--autopilot` flies the player's Harrow with the **average pilot** profile. Balance numbers in
`duels.md` come from duels against it (`--duel=<id> --autopilot`).
