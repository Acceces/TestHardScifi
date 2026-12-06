# APS, APS Reserve and Integrity

APS = **Active Protection System**: hard-kill interceptors that shoot incoming rounds down,
like a modern tank's APS. Every ship has one, enemies included.

## Bars
| Bar | Meaning |
|---|---|
| **APS** | Interceptor readiness/charge. Spent by interception attempts. At 0 the APS stops engaging. |
| **APS Reserve** | Stored interceptor munitions/energy. Regenerating APS drains it 1:1. Empty = no more regen. |
| **Integrity** | Hull. Anything the APS does not stop hits this. 0 = ship destroyed. |

## How interception works (`Battle._update_aps`, `Ship.aps_try_intercept`)
Each frame, for every ship whose APS is **ready** (APS > 0 and the `aps_intercept_interval`
cooldown has elapsed):
1. Look at hostile projectiles inside `aps_range` (Harrow 1.8 km since the 2026-12-06 speed
   scaling, so even 15 km/s slugs spend a few frames inside it) that are closing and will pass within 2× the
   ship's radius (missiles homing on the ship always count). Lasers (`bypass_aps`) are ignored.
2. Pick the one that will arrive soonest. Each projectile only ever gets **one roll per ship**.
3. Roll its weapon's `aps_intercept_chance`:
   - success → projectile destroyed, APS −`aps_cost`
   - failure → projectile continues, APS −25% of `aps_cost`
4. The intercept cooldown starts and the regen delay resets. A cyan beam shows a kill, a grey
   one a miss.

Consequences:
- **Saturation:** the APS engages at most one round per interval (Harrow: 0.15 s ≈ 6.7/s).
  An autocannon firing 9 rounds/s overwhelms it even though each round is easy to stop.
- **Penetration:** railgun slugs have a 5% intercept chance, so they nearly always land.
- **Missiles** are easy (60%) but expensive (15 APS each), so salvos drain APS fast.

## Regeneration
After `aps_regen_delay` seconds without an interception attempt or a hit, APS regenerates at
`aps_regen_rate`, pulling the same amount out of APS Reserve. Reserve never refills during a
battle.

## Between battles (map layer, not built)
- APS refills to full after every battle.
- **APS Reserve does not refill** — it is bought/salvaged at stations and events, and ships
  can store a lot of it.
- Integrity persists and is repaired at stations/events.

## Damage flow summary
```
round fired ──> enters APS envelope ──> APS ready? ──no──> hits hull ──> Integrity −damage
                                          │yes
                                          └─ roll ── success ─> destroyed (APS −cost)
                                                  └─ fail ────> continues (APS −cost/4) ─> may hit Integrity
laser ─────────────────────────────────────────────────────────> Integrity −dps×falloff
flak blast (shell not intercepted) ─────────────────────────────> Integrity, scaled by distance
```
