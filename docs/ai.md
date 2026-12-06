# AI

`scripts/battle/ai_controller.gd` (`AIController`), tuning in `data/enemies/*.tres` (`EnemyDef`).
The AI writes exactly the same inputs as the player controller; it has no extra powers.

## Behaviour per frame
1. **Target:** nearest hostile ship.
2. **Range keeping:** desired closing speed = `(range − preferred_range) × 0.12`, clamped to
   ±`max_closing`. Thrust radially with RCS to match it. The main drive is lit when the nose points within
   ~30° of the needed thrust and the speed error is above 20 m/s.
3. **Jink:** every `jink_interval` (random min..max) seconds, pick a new random sideways push
   of strength `jink_strength`. This is what makes lead solutions miss.
4. **Lateral brake:** if sideways relative speed exceeds `max_lateral_speed`, push against it.
5. **Facing:** `face_target` ships keep the nose on the spinal weapon's lead (or on the
   target); others point the nose along their thrust so they get full main-drive acceleration.
6. **Weapons:** `Ship.ai_fire_all` — every trigger held, salvo (AI ignores fire groups), but a
   shot is skipped when the targeting computer's hit odds are below `AI_MIN_CONFIDENCE` (0.1),
   so the AI doesn't spray autocannon fire at targets 15 km away.
7. **Threats** (every `reaction_time` s, at most one dodge per 2 s):
   - an enemy railgun is charging at it and past 40% charge → **dodge**: full sideways RCS
     for 0.9 s (overrides other movement), with probability `dodge_chance`;
   - a missile homing on it gets within 4 km → one dodge roll per missile.

## Enemy archetypes
| Enemy | Preferred range | Style |
|---|---|---|
| Kite | 3.5 km | fast, heavy jinking, autocannon turret, dodges 50% |
| Mauler | 10 km | keeps its railgun on you, flak on PD, slow to turn |
| Harrier | 20 km | missile salvos from two pods, flak on PD, faces its thrust |

## Debug autopilot
`--autopilot` flies the player with an `EnemyDef` built in code (`preferred_range` 1500,
`face_target` true, `dodge_chance` 0.5) for unattended tests.
