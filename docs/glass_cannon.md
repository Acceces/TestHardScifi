# Glass cannon: fragile ships, defense by not being hit (design, 2026-12-06)

The game shifts toward a **glass cannon** feel: ships are fragile and weapons are very powerful
(later: mass missile barrage modules and the like). An undefended ship dies in seconds. Survival
comes from avoidance, speed, point defense and other ways of neutralizing incoming fire, not from
armour or a damage-soaking shield.

## The survivability onion
Outer layers first; the game is about the outer four (user's framing, 2026-12-06).

| Layer | In this game | Status |
|---|---|---|
| **Don't be there** | movement and position: speed, range control, the drive, not being where the shot arrives | have: main drive, RCS, range bands, attitude holds |
| **Don't be detected** | signature: drive plume, heat, radiators, firing make you visible; running cold and dark hides you | **phase 2** |
| **Don't be acquired / identified** | target lock and firing-solution quality; breaking locks, decoys, jamming, flying so the lead solution is poor | phase 2 (lock), later (decoys, jamming) |
| **Don't be hit** | dodging, jinking, and **point defense**: fitted PD guns, flak, interceptors, a dedicated CIWS gun | phase 1 |
| Don't be penetrated | (thin hull: no armour model) | de-emphasized |
| Don't be killed | Integrity is small: what lands hurts badly | phase 1 |

## Decisions (user, 2026-12-06)
| Topic | Decision |
|---|---|
| APS | (Reversed 2026-12-07: APS is back as a 3-charge shield that replaced the CIWS, `aps.md`.) **Folded into point defense.** No APS bar, charge or reserve; hard-kill comes from fitted PD weapons in PD mode (autocannon, flak, interceptor missiles) and a new dedicated short-range **CIWS** gun. Defense = what you fit and how you fly. |
| Fragility | **Seconds:** an undefended ship dies in ~5–15 s of focused fire, or to one good missile barrage / 2–3 railgun hits. Duels last as long as both sides keep avoiding and intercepting. |
| Sensors | (Deferred 2026-12-07: no signature / stealth mechanics for now.) Planned: **Signature + lock**: each ship has a signature (drive, heat, radiators, firing raise it); detection range and target lock depend on it; running cold breaks or prevents locks; lock quality affects hit odds and missile guidance. No fog-of-war map; the HUD shows what your sensors see. |
| First step | This doc, then the core rebalance (phase 1). |

## Phase 1 — core rebalance (built 2026-12-06)
Results: hulls Harrow 160 / Kite 100 / Mauler 200 / Harrier 140; railgun 90, missiles 60,
autocannon 6, flak 25, laser 30/s (full to 3 km); new CIWS; guided missiles slowed to ~5.6 km/s
(at ~10 km/s they decided duels in 4–8 s before PD could act); autocannon PD on by default.
Duels then ran 6–96 s with 4–6 PD kills each; point defense and dodging decide them.
1. Remove APS from the simulation, data and HUD (`aps.md` becomes history).
2. Fragile hulls, powerful weapons; a CIWS PD gun (S, PD by default, short range, very high rate).
3. Duel AI: evasion first (dodges, jinks), PD use, no APS-based intents; BREAK / PRESS react to
   Integrity, heat, reloads and the target's PD state instead.
4. Measure: undefended TTK per weapon, duel lengths and results (`--duel`), and record them.

## Phase 2 — don't be detected / acquired (DEFERRED 2026-12-07)
Built once and reverted the same day at the user's request: **no signature / stealth mechanics
for now.** The design below stays as a possible later step.
- `signature` per ship each frame: base hull size + drive throttle + heat + radiators + firing.
- Detection range from signature; contacts beyond it are not shown (or only as a bearing).
- Target lock: takes time to acquire, quality grows with signature and shrinks with range,
  jinking and running cold; lock quality feeds the hit odds and missile seekers; a ship can break
  a lock by going cold, by range, or by manoeuvring.
- AI uses the same rules (it can lose you).

## Missiles never miss (2026-12-07)
User direction: guided missiles are perfectly accurate; their counter is point defense (CIWS
first), later flares and jammers, not dodging. Built: whole-flight guidance and a 25 m proximity
fuse, per-missile approach bearings, CIWS as the default PD mount, a PD acquire time so salvos
saturate a mount, autocannon / flak demoted to part-time PD (`weapons.md`).

## Later
- Flares (decoys that pull a missile's seeker) and jammers (degrade guidance), as soft-kill
  counters next to CIWS.
- Mass missile barrage modules (many small missiles; PD saturation becomes the core contest).
- Decoys / flares, jamming, sensor drones.
- Heat as a real stealth cost: radiators extended = cooler but bigger signature.
