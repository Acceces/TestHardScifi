# APS: active protection shield (back 2026-12-07, removed 2026-12-09)

**Removed 2026-12-09 (user).** It was a passive, automatic layer stacked on the PD autocannons,
interceptors and flares (missiles rarely landed). Removed: `Battle._run_aps`, the hard-kill VFX
(`spawn_aps_kill`) and sound (`aps_zap`), `Ship.aps`, the hull's `aps_*` fields, the HUD pips.
The AI's flare / interceptor thresholds that counted APS charges now use
`AIController.PD_HANDLES` (1: point defense handles one missile at a time); "target APS low"
is no longer a swarm opening. Everything below is history.

User request: **APS replaces the CIWS gun** and comes back as a simple shield: a refilling bar of
**3 charges**, and **one charge shoots down one missile**. It is a ship system (every hull),
not a hardpoint.

## How it works (`Battle._run_aps`, `Ship.aps`, `HullDef.aps_*`)
- `Ship.aps` holds the charges (fractional while refilling); it starts full and refills at one
  charge per `aps_recharge` seconds (Harrow: 3 charges, 8 s each).
- Every simulation step, after projectiles move and before they collide, each ship with a whole
  charge checks the hostile missiles **homing on it** (decoyed and missed missiles don't count):
  any whose path this step came within `aps_range` (1.5 km, tested in the ship's frame like
  hits) is destroyed, one charge each (`destroy_by_pd`, so it counts as a PD kill). Interceptors
  and rounds are ignored.
- Look (`Battle.spawn_aps_kill`, 2026-12-07, after a real hard-kill APS photo; was a blue zap):
  a launcher flash on the hull side facing the missile, then a ragged fireball at the missile:
  small white-hot core, six offset orange puffs of different sizes and lives, three dim embers,
  a spark spray and tumbling wreckage carried on along the missile's path.
- No roll, no misses: a charge is a guaranteed kill. Saturation beats it: a wave bigger than
  the charges left gets through (stack missiles with RMB, `abilities.md`).
- AI: flares when more missiles close in than it has whole APS charges (`_use_abilities`).
- HUD: own `APS n / 3  +Ns` (seconds to the next charge) in the overlay's left column; the
  enemy's APS as three pips in the enemy block (`hud.md`).

## Measured (4 Rival duels, default loadouts)
Duels 62-99 s (were 47-56 s); missiles land 0-2 per side, the railgun 2-3; APS kills show as the
first `front` bin (close to the ship). Replays MATCH.

## History

The Active Protection System (an automatic interceptor with its own charge bar and a large
regenerating reserve, effectively a second health bar) was **removed** in the glass-cannon shift.
Hard-kill defense now comes only from fitted point-defense weapons in PD mode (autocannon, flak,
interceptor missiles, the CIWS gun) and from not being hit at all. See `glass_cannon.md`.

What it was, for history: each ship engaged one incoming round per intercept interval inside its
APS range, rolling the round's intercept chance and spending APS charge; APS regenerated from a
finite reserve. It lives in git history before the glass-cannon commit.
