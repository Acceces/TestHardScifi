# Player agency: auto-fire, abilities, enemy status (2026-12-07)

Problem (user): the player had little agency and skill expression. The decisive things (weapons
firing on hit odds, point defense, interceptors, never-missing missiles) happened without them.
Answer: the ship handles routine fire; the player handles **timing and resources**.

## Decisions (user, 2026-12-07)
| Topic | Decision |
|---|---|
| Hardpoints | **Fire automatically by default**; the railgun stayed manual at first, then auto-fired too (user, same day) |
| Abilities | A new **Abilities** section in the loadout (3 slots, keys 1-3): flares, coolant ejection, hardpoint overclock now; jamming and a missile swarm module next (both built 2026-12-07) |
| Flares | The **soft** version: missiles in flight may chase a flare (the 5 s launch block was removed 2026-12-07) |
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
**Removed 2026-12-08 (user): Jammer, Coolant Ejection and Hardpoint Overclock**, together with
all heat mechanics (`ships.md`). Three abilities remain (Interceptors, Flares, Missile Swarm),
exactly one per slot, so the Wildcard's ability roll always gives all three. Their sounds
(jammer hum, overclock whine, coolant vent, overheat alarm) went too. The rows and the Jammer
section below are kept as history.

## Slot categories (2026-12-09, user)
Ability slots come in **categories**, like module groups (`modules.md`). The hull says how many
slots of each it has (`HullDef.ability_slots`, defaults in `HullDef.default_abilities`); each
ability belongs to one category (`Ability.DEFS[id]["category"]`, list in `Ability.CATEGORIES`):
| Category | Harrow slots | Keys | Abilities | Default |
|---|---|---|---|---|
| **Cells** | 2 | 1, 2 | Interceptors, Missile Swarm | Interceptors, Missile Swarm |
| **Countermeasures** | 1 | 3 | Flares (more to come; one option for now, user's call) | Flares |
- **The same ability may fill several slots of its category** (the "no ability twice" rule of
  2026-12-07 is gone): two cell slots means all swarm (two swarms, each with its own cooldown; a
  second one fired mid-ripple adds its 14 missiles), all interceptors (two racks, 5 charges each)
  or one of each. Cells are the offence-vs-defence choice.
- Keys run across the categories in `Ability.CATEGORIES` order (cells first). **Key order changed:**
  1 / 2 / 3 were interceptors / flares / swarm, now interceptors / swarm / flares. `Ability.KEYS`
  (3) caps the slots a ship can use until more ability keys exist.
- `config["abilities"]` is category -> [ids] (like `config["modules"]`; a category left out uses
  the hull's defaults); `Ability.list_for(hull, config)` builds the ship's list in key order.
  There is no empty slot any more.
- Loadout menu: one section per category (`CELLS  FILLED 2 / 2`, `COUNTERMEASURES  FILLED 1 / 1`, like the hardpoints header), each slot
  a picker of that category's abilities.
- **AI:** an opponent's cells follow its pilot (`Ability.cells_for_pilot`): `PilotProfile.cells`
  if set, else by temperament: aggression - caution >= 0.25 takes all swarms, <= -0.25 all
  interceptors, otherwise one of each (every current pilot: one of each, so the Rival is
  unchanged). `EnemyDef.abilities` (category -> ids) overrides it. The Wildcard rolls each slot
  at random (repeats allowed). The AI's swarm-opening check sums the target's interceptor
  charges over all its racks.
- Debug: `--cells=swarm,swarm` fits the player's cells.
- The ability keys are rebindable in the loadout menu (`controls.md`, 2026-12-09).
- Future (user, 2026-12-09): more hull types with different slot counts, and slots bought in the
  campaign. Undecided: whether charges and cooldowns stay per ability or become a shared cell
  magazine per slot (kept per ability for now).

History: three slots (`Ability.SLOTS`) until 2026-12-09, no ability twice since 2026-12-07,
default **interceptors / flares / swarm**, activated with **1 / 2 / 3**. Charge abilities (`charges`, `recharge` in `Ability.DEFS`) spend one
charge per use and refill one at a time; the HUD card shows `n / 5  +Ns`. A controller appends the slot index
to `ability_requests`; `Ship._update_abilities` starts it if it's off cooldown (cooldown runs from
activation and includes the duration). Requests are part of the replay frame.

**Holding a key (2026-12-07):** while 1 / 2 / 3 is held, `PlayerController.tick` requests the
slot every tick, so the ability fires the moment it's ready: holding a cooldown ability uses it
as its cooldown ends, holding Interceptors spends a charge every 0.3 s while missiles are
inbound. A request that can't start (cooldown, no charge, no inbound missile, no live target for
the swarm) spends nothing.

| Ability | Duration | Cooldown | Effect |
|---|---|---|---|
| **Interceptors** (2026-12-07) | — | 5 charges, one back every 9 s, **0.3 s between uses** (2026-12-09; none 2026-12-08) | **One per press** (2026-12-09, user): a press launches one interceptor at the nearest incoming missile no interceptor has claimed yet; **holding** the key launches another every 0.3 s (the cooldown) while missiles are inbound and charges last (`Ship._update_abilities`). The AI launches one per decision (every reaction time) while its interceptor condition holds. (2026-12-08 to 12-09 it was a **salvo**: one press launched at every unclaimed incoming missile at once.) A missile the guns are already shooting at still gets one (only an interceptor's claim blocks another, `Battle.interceptor_target`). An interceptor that reaches its missile (60 m proximity warhead) **always kills it** (2026-12-08; was 65%). It re-targets if its missile is destroyed first |
| **Jammer** (2026-12-07) | 20 s | 50 s | Missiles homing on the ship turn at 15% of their normal rate (see below): a sideways main-drive burn dodges them; holding course or RCS jinks don't |
| **Missile Swarm** (2026-12-07) | 0.8 s | 35 s | Ripples out **14 small, fast missiles** (12 damage each, `data/weapons/swarm_missile.tres`, hidden) at the target in pairs 0.1 s apart: a burst that saturates APS, interceptors and flak |
| **Flares** | 5 s | 3 charges, one back every 20 s (1 s between uses; 2026-12-07, was a 20 s cooldown) | Sprays ~44 decoys (`Decoy`): a burst of 8 on activation (the ones missiles get pulled onto), then 3 every 0.12 s for 1.4 s, fanned mostly backward and sideways at 120-300 m/s with a slight curl. Look (2026-12-07, like real flares): a hot point ~2 px across at any range (no bloom ball; they were far too bright in replays) with a thin fading trail drawn in the launching ship's frame, so the fan of arcs reads. Since 2026-12-08 (user) they burn **orange** (`Decoy.COLOR`) with bloom (glow energy 7, ~3 px point) and a small flickering **lens flare** each (`LensFlares`, strength 0.28, fading with the pellet); the deploy flash is orange too. **Distance fade** (2026-12-08, user: "very distracting when viewed from longer distances": ~44 blooming pellets merged into one glowing cloud far away): by metres per pixel at the pellet (`Decoy.NEAR_PX` 0.2 -> `FAR_PX` 1.0), the glow drops from energy 7 to 3.5 (over the 1.2 bloom threshold: a modest halo; 2 was too faint to tell from projectiles), the point shrinks from ~3 px to ~2 px, the trail dims to 50% and the lens flare drops to 30% (`Decoy.near_k`, `flare_k()`; user: keep "just a little bit of bloom and lens flare" far away). Each missile homing on the ship has a 70% chance to re-target a decoy; it passes it and misses (greys out, self-destructs). Flares no longer block launches at the ship (removed 2026-12-07, user; for a while they stopped every missile launcher and the swarm for 5 s). Interceptors and guns ignore decoyed missiles |
| **Coolant Ejection** | 1.5 s | 25 s | Removes 70% of heat capacity over 1.5 s (white coolant spray); brings an overheated ship back fast |
| **Hardpoint Overclock** | 8 s | 30 s | Fire rate and railgun charge speed x1.6 (lasers: damage x1.6); heat per shot x1.5 plus 6% of heat capacity per second |

AI (`AIController._use_abilities`, every reaction time): flares when 2+ missiles home on it
inside 6 km (1 when below half Integrity), with `dodge_chance`; coolant at 75% heat or
overheated; overclock while pressing a weak target with heat below 35%, with `aggression`.
Opponents list their abilities in `EnemyDef.abilities` (default all three).

## Jammer (2026-12-07, removed 2026-12-08; user: "a missile counter that lets you dodge with good evasive manoeuvres")
Flares break a missile's lock by chance; the Jammer instead makes the **pilot's flying** decide
the outcome. While it is on, every missile whose target is the ship (`Projectile.jammed`) steers
with only **15% of its sideways acceleration** (`Ability.JAM_LATERAL_MULT`): a guided missile
3000 -> 450 m/s^2, a swarm missile 3600 -> 540. It still burns full thrust down the line of
sight and keeps its 25 m proximity fuse.

That is plenty to follow a ship holding course or jinking on RCS (54 m/s^2), but not a
**sideways main-drive burn** (540 m/s^2): swing the nose across the incoming missile's line and
burn in the last second or two, and it can't turn in time; it passes, greys out and
self-destructs as usual. Burning straight toward or away from it does nothing. The HUD warning
reads `Missiles inbound | n  JAMMED: burn sideways` while it is on.

(The first version, the same day, fed jammed missiles a late, noisy position fix every
0.8-1.6 s and had them dead-reckon in between; replaced by the simpler turn-rate cut at the
user's suggestion.)

The AI uses it when a wave is close (like flares), and while jammed every missile dodge becomes
a main-drive burn sideways (`AIController._dodge_burn`, 2.8 s).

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
abilities on cooldown), **threats red** (railgun charging, PD engaging,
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
