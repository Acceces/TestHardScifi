# Player agency: auto-fire, abilities, enemy status (2026-12-07)

Problem (user): the player had little agency and skill expression. The decisive things (weapons
firing on hit odds, point defense, interceptors, never-missing missiles) happened without them.
Answer: the ship handles routine fire; the player handles **timing and resources**.

## Decisions (user, 2026-12-07)
| Topic | Decision |
|---|---|
| Hardpoints | **Fire automatically by default**; the railgun stayed manual at first, then auto-fired too (user, same day) |
| Abilities | A new **Abilities** section in the loadout (3 slots, keys 1-3): flares, coolant ejection, hardpoint overclock now; jamming and a missile swarm module next |
| Flares | The **soft** version: missiles in flight may chase a flare; no new launches for 5 s |
| Telescope | **Removed** with the aim point and its presets: at this speed nobody aims at a part of a hull, and ships die long before system damage could matter. No subsystem damage planned |
| Also built | Suggestions 2 and 3 from the discussion: **readable windows** (enemy status) and hold-and-release salvos (removed the same day) |

## Auto-fire (`Ship.auto_fire`, `Ship._resolve_fire`)
The player ship has `auto_fire`: every mount fires at will on its own (level 1: only on good hit
odds, `weapon_groups.md`). **The railgun is manual again** (user, later 2026-12-07): it charges only while LMB is held
(`Ship.manual_fire`, recorded in replays), on any solution; LMB also faces the target, so the
spinal gun is on the lead while it charges. (For a while it auto-fired at hit odds 0.3.) LMB now holds / locks nose tracking
(was middle mouse; `controls.md`). Fire groups and manual fire were removed the same day.
AI ships are unchanged (`ai_fire_all`).

## Abilities (`scripts/battle/ability.gd`, `Ship.abilities`, `Ship.ability_requests`)
Three slots (`Ability.SLOTS`), chosen in the loadout menu (`config["abilities"]`, default
**interceptors / flares / swarm** since 2026-12-07; coolant and overclock remain options), activated with **1 / 2 / 3**. Charge abilities (`charges`, `recharge` in `Ability.DEFS`) spend one
charge per use and refill one at a time; the HUD card shows `n / 5  +Ns`. A controller appends the slot index
to `ability_requests`; `Ship._update_abilities` starts it if it's off cooldown (cooldown runs from
activation and includes the duration). Requests are part of the replay frame.

| Ability | Duration | Cooldown | Effect |
|---|---|---|---|
| **Interceptors** (2026-12-07) | — | 5 charges, one back every 9 s (0.3 s between uses) | Launches **one interceptor per charge** at the nearest unclaimed missile homing on the ship (no charge spent with nothing inbound). Moved here from the Missiles module's PD mode (user). The interceptor re-targets if its missile is destroyed first, fires its proximity warhead within 60 m, and kills 65% of the time |
| **Missile Swarm** (2026-12-07) | 0.8 s | 35 s | Ripples out **14 small, fast missiles** (12 damage each, `data/weapons/swarm_missile.tres`, hidden) at the target in pairs 0.1 s apart: a burst that saturates APS, interceptors and flak |
| **Flares** | 5 s | 20 s | Sprays ~44 decoys (`Decoy`): a burst of 8 on activation (the ones missiles get pulled onto), then 3 every 0.12 s for 1.4 s, fanned mostly backward and sideways at 120-300 m/s with a slight curl. Look (2026-12-07, like real flares): a hot point ~2 px across at any range (no bloom ball; they were far too bright in replays) with a thin fading trail drawn in the launching ship's frame, so the fan of arcs reads. Each missile homing on the ship has a 70% chance to re-target a decoy; it passes it and misses (greys out, self-destructs). While active, no missile launcher can fire at the ship (status `FLARES`); interceptors and guns ignore decoyed missiles |
| **Coolant Ejection** | 1.5 s | 25 s | Removes 70% of heat capacity over 1.5 s (white coolant spray); brings an overheated ship back fast |
| **Hardpoint Overclock** | 8 s | 30 s | Fire rate and railgun charge speed x1.6 (lasers: damage x1.6); heat per shot x1.5 plus 6% of heat capacity per second |

AI (`AIController._use_abilities`, every reaction time): flares when 2+ missiles home on it
inside 6 km (1 when below half Integrity), with `dodge_chance`; coolant at 75% heat or
overheated; overclock while pressing a weak target with heat below 35%, with `aggression`.
Opponents list their abilities in `EnemyDef.abilities` (default all three).

## Missile stream and hold-and-release (`WeaponMount.is_stream`, `Ship.missile_hold`)
**Stream by default (2026-12-07, user):** strike missile launchers no longer dump the magazine,
reload, dump again. They launch **one missile at a time** at their sustained rate
(`WeaponDef.stream_interval`: the old magazine cycle spread over its missiles, so the throughput
is unchanged; Guided Missiles (M): (8 s + 20 s) / 8 = **one every 3.5 s**). Magazine and reload
now only set that rate; PD (interceptor) launchers keep magazine and reload.
Mount status `NEXT n s`; the HUD shows the interval where the magazine was.

**Irregular stream (2026-12-07, user: encounters felt robotic):** the gap to the next launch
varies 45-155% of the interval and 1 in 5 launches is a pair (the gap after it doubles), so the
average rate is the same. Per missile, thrust varies ±20% and the defender's interceptor
reaction varies (0.3-1.5 s after launch, `Projectile.pd_react`); an interceptor that reaches its
missile kills it 80% of the time (`INTERCEPT_KILL_CHANCE`), otherwise it's a dud and the missile
can be claimed again. Measured: duels 42-87 s, replays MATCH.

**Hold-and-release stacking (RMB) was removed later the same day (user);** RMB is now match
velocity. The AI no longer banks missiles either.

Measured (5 Rival duels, with the spawn change below): duels **47–56 s** (were 14–36 s), 3–4
missile hits per side, kills mostly in the middle of the gap; replays MATCH.

## Readable windows: enemy status (`BattleHUD._draw_enemy_block`)
In the overlay above the ring (was a bottom-right panel until it was folded into the overlay the
same day, `hud.md`): the locked enemy's Integrity and heat, every mount's live
status and magazine, and its abilities. **Openings are green** (reloading, empty, overheated,
flares blocking its launches, abilities on cooldown), **threats red** (railgun charging, PD engaging,
abilities active), ready abilities amber. Example use: close in or overclock while its
interceptors reload or its flares are on cooldown.

## HUD
- **Ability cards** (in the overlay under the ring, `_draw_abilities`): one card per slot: key, name, READY /
  ACTIVE with a draining bar / cooldown seconds with a filling bar; plus the MISSILE STACK card.
- Both are hidden in the replay spectator view.

## Measured (Rival duels vs the average-pilot autopilot, 2026-12-07)
Durations 14-36 s; flares used ~1 per side per duel and decoy 1-3 guided missiles each time;
overclock used by the Rival in most duels; coolant rarely (heat seldom gets high); Replays MATCH (ability requests are
recorded).

## Next (step 2)
Jamming (30 s: enemy missiles turn slower and lag, so hard manoeuvres make them overshoot) and a
missile swarm module (many small missiles: deliberate saturation).
