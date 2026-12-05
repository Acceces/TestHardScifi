# AI

`scripts/battle/ai_controller.gd` (`AIController`), tuning in `data/enemies/*.tres` (`EnemyDef`).
The AI writes exactly the same inputs as the player controller; it has no extra powers.

## Behaviour per frame
1. **Target:** nearest hostile ship.
2. **Range keeping:** desired closing speed = `(range − preferred_range) × 0.12`, clamped to
   ±`max_closing`. Thrust radially to match it. Boost when the speed error is above 60 m/s.
3. **Jink:** every `jink_interval` (random min..max) seconds, pick a new random sideways push
   of strength `jink_strength`. This is what makes lead solutions miss.
4. **Lateral brake:** if sideways relative speed exceeds `max_lateral_speed`, push against it.
5. **Facing:** `face_target` ships keep the nose on the spinal weapon's lead (or on the
   target); others point the nose along their thrust so they get full main-drive acceleration.
6. **Weapons:** `Ship.ai_fire_all` — every trigger held, salvo (AI ignores fire groups).
7. **Threats** (every `reaction_time` s, only when the quick boost is ready):
   - an enemy railgun is charging at it and past 40% charge → quick boost sideways with
     probability `dodge_chance`;
   - a missile homing on it gets within 900 m → one dodge roll per missile.

## Enemy archetypes
| Enemy | Preferred range | Style |
|---|---|---|
| Kite | 700 m | fast, heavy jinking, autocannon turret, dodges 50% |
| Mauler | 2 km | keeps its railgun on you, flak on PD, slow to turn |
| Harrier | 4 km | missile salvos from two pods, flak on PD, faces its thrust |

## Debug autopilot
`--autopilot` flies the player with an `EnemyDef` built in code (`preferred_range` 1500,
`face_target` true, `dodge_chance` 0.5) for unattended tests.
