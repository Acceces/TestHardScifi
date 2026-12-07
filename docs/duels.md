# Duels: the shift to one-on-one fights (plan, 2026-12-06)

Note (2026-12-07): the Kite / Mauler / Harrier opponents and their pilots were replaced by a
single versatile opponent, the **Rival** (a Harrow with the Versatile pilot; the Ace pilot since later that day), to balance combat
as a mirror match (`ai.md`). The balance numbers below predate the glass-cannon shift (`glass_cannon.md`); APS mentions are historical.

Status (2026-12-06): **phases 1–4 built** (opponent data, duel AI, `--duel` harness + first balance
pass, opponent picker). Phase 5 waits for the map layer. Details of the AI: `ai.md`.

## Decisions (user, 2026-12-06)
| Topic | Decision |
|---|---|
| Campaign framing | **A gauntlet of duels.** Almost every encounter is one ship against one ship (bounty hunting / ship duels across the orbital chart). Occasional exceptions add drones, an escort or a missile platform so point defense and target priority still matter now and then. |
| Opponents | **Peers + pilot profiles.** Opponents fly real hulls with hardpoint sizes and loadouts built like the player's (Kite / Mauler / Harrier become peer hulls), plus a pilot profile (sniper, brawler, missile boat, ...) that drives behaviour. Loadouts can vary between encounters. |
| AI | The duel AI gets the player's toolset, all four: **RCS dodging, range control, weapon discipline, reading the player.** |
| Pace | Was **60–120 s per duel**; superseded 2026-12-06 by the glass-cannon shift (fast TTK, duels decided by avoidance and point defense: `glass_cannon.md`). |

Why: the camera, HUD and controls are already one-on-one (lock-on telephoto camera, target
ring, telescope, nose tracking, velocity matching); it fits the Armored Core reference; two ships
circling each other don't drift away as a crowd; and duels are easier to read and balance.

## What changes, in build order

### Phase 1 — Opponent data: hull + loadout + pilot
- New `PilotProfile` resource (`data/pilots/*.tres`), the behaviour half of an opponent:
  - range band: `range_min` / `range_max` (where it wants to fight) instead of one preferred range
  - aggression (how hard it presses an advantage), caution (when it breaks off)
  - dodge skill: reaction time, how often it dodges, RCS vs turn-and-burn
  - weapon discipline: minimum hit odds per weapon kind, railgun timing, heat ceiling, PD policy
  - aim noise / skill (a lever for difficulty)
- `EnemyDef` becomes an **opponent**: name, hull, one or more loadout variants, PD modes, pilot.
  Existing Kite / Mauler / Harrier turn into opponents with a fitting pilot (Kite = brawler,
  Mauler = sniper, Harrier = missile boat). Enemy hulls follow the same hardpoint-size rules as the
  player.
- Done when: the three opponents load from data and fight with today's AI unchanged.

### Phase 2 — Duel AI (the big one)
Rebuild `AIController` in layers, keeping it a pure input-writer like the player controller:
1. **Sensing:** own state (APS, Integrity, heat, reloads), the player's state (APS, heat, railgun
   charging, reloading), incoming threats (railgun charge, missiles), range and relative velocity.
2. **Intent** (picked by simple utility scores, with hysteresis): `HOLD RANGE`, `PRESS` (close in
   and fire when the player is weak: APS down, overheated, reloading), `BREAK OFF` (open range
   beyond the player's effective range to rebuild APS, then return), `EVADE` (incoming threat).
3. **Movement:**
   - range control on **relative velocity**: brake flips (the R / velocity-match logic), approach
     and opening burns, aiming for ~0 relative drift inside the range band, so duels stay local;
   - **RCS dodging**: sidestep railgun charges and missiles with RCS (no turn needed), keeping
     the nose on target; turn-and-burn only for big changes.
4. **Weapons:** fire groups like the player's; railgun only above a hit-odds threshold and not
   while the player is mid-dodge; stop firing near the heat ceiling; reload between pressure
   windows; PD on missiles per the pilot's policy.
5. **Reading the player:** the PRESS / BREAK OFF triggers above, plus punishing predictable
   flight (long straight burns) with the railgun.
- Done when: each pilot profile is visibly different in a duel and none of them drifts off, wastes
  ammo at hopeless odds, or flies into a railgun charge without reacting.

### Phase 3 — Pace and balance (60–120 s)
- A duel test harness: `--duel=<opponent>` (one opponent, no extras) with an end-of-fight summary:
  duration, damage dealt each way by weapon, hits / shots, APS intercepts, who won.
- The player autopilot is too weak to stand in for a player. Give it a pilot profile too (an
  "average player") and run each opponent against it many times.
- Tune Integrity / APS / damage per opponent until typical duels last 60–120 s, and record the
  numbers in this doc.

### Phase 4 — Skirmish screen: opponent picker
- Replace the enemy count steppers with a single **opponent picker**: one card per opponent
  (name, pilot profile, hull, loadout summary, tooltip with specifics), optionally a turning
  preview of its hull (reusing `ShipViewer` showcase mode).
- Keep multi-enemy fights only as a debug option (`--enemies=` still works) for the exceptions.

### Phase 5 — Exceptions (with the map layer)
- Encounter variants that add small extras to a duel: drones, an escort, a missile platform.
  Designed when the map layer exists; not needed for the duel core.

## As built (2026-12-06)
- **Phase 1:** `PilotProfile` (`data/pilots/`: brawler, sniper, missile_boat, average) and
  `EnemyDef` = hull + `loadout` + `loadout_variants` + `pilot`. Kite = brawler (autocannon or
  pulse laser), Mauler = sniper (railgun, guided missiles, flak), Harrier = missile boat.
- **Phase 2:** the AI rebuilt in the four layers above (`ai.md`), plus a per-pilot
  `burn_threshold` (how big a velocity error is worth turning the nose away for).
- **Phase 3:** `--duel=<id>` and `[Summary]` lines (`combat.md`, `debugging.md`). Changes from the
  balance pass: enemy spawn 16–22 km (was 25–32.5); hit-odds dodge model = target RCS or 15% of
  its main drive (the old model made railgun odds so low the AI never fired); Integrity Harrow
  300 → 600, Kite 90 → 240 (APS 70), Mauler 260 → 640 (APS 170), Harrier 150 → 480 (APS 110);
  Mauler's dorsal autocannon → guided missiles; no railgun charge while the target jinks.
- **Phase 4:** the skirmish Opponent panel (`skirmish.md`); `--autostart` is a Mauler duel.

### Balance snapshot (average-pilot autopilot as the player, 5–6 duels each)
| Opponent | Durations (s) | Results for the player | Notes |
|---|---|---|---|
| Kite | 66–240 | ~2 losses in 5, ~1 stalemate (240 s cut-off) | laser variant dangerous (beats APS); autocannon variant can stall at 5–7 km |
| Mauler | 62–152 | wins, Harrow ends with ~60–80% Integrity (one Mauler win seen at 94 s) | railgun still hits rarely against a jinking target |
| Harrier | 46–80 | wins | with L pods (3-missile salvos) it won 4/5 in 22–52 s: too much, reverted to M |

Durations mostly sit inside the 60–120 s target. Open balance work: the Kite stalemate (brawler
vs a kiting player at 5–7 km), the Mauler's railgun accuracy against jinking targets, and win
rates in real play (a human differs from the average-pilot autopilot).

## What stays as is
Player ship, controls and camera modes, weapons and hardpoint sizes, APS / Integrity model,
HUD (already built around one locked target), visual style. Target cycling (T) stays for the
exception encounters.

## Open questions (later)
- Losing a duel in a run: game over, or limp away damaged?
- Rewards: salvage from the opponent's loadout (take its weapons)? Fits peers well.
- Named rivals who come back with upgraded loadouts?
