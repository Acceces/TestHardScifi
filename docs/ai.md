# AI

`scripts/battle/ai_controller.gd` (`AIController`), tuning in `data/enemies/*.tres` (`EnemyDef`).
The AI writes exactly the same inputs as the player controller; it has no extra powers.

## Behaviour per frame
The AI only pushes along its nose with the main drive. (RCS was removed on 2026-12-06 and
re-enabled for the player the same day; the AI does not use it yet.) Every change of velocity therefore costs a turn away from the target, and the
AI is built around that trade-off.
1. **Target:** nearest hostile ship.
2. **Range keeping:** desired closing speed = `(range − preferred_range) × 0.12`, clamped to
   ±`max_closing`. Only the closing speed is steered: matching the target's sideways velocity
   would mean turning away every time it jinks (tried first; both sides spent whole fights
   nose-off and soak runs stalled for 4+ minutes).
3. **Manoeuvre vs attack (hysteresis):** when the closing-speed error exceeds the deadband
   (`max(max_closing × 0.3, 150)` m/s) the AI **manoeuvres**: turns the nose along the needed
   change and burns once within ~20° (`ALIGN_COS` 0.94). It stops below 40% of the deadband,
   then **attacks** for at least `ATTACK_MIN_TIME` (2.5 s): nose on the target (on the
   spinal weapon's lead for `face_target` ships). Inside that window only an error above 3×
   the deadband starts a new manoeuvre.
4. **Jink:** every `jink_interval` × 3 (`JINK_INTERVAL_SCALE`) seconds, if not in the attack
   window, a short sideways burn worth `max_lateral_speed × jink_strength × 0.5` m/s,
   perpendicular to the target line on the side closest to where the nose already points.
   This is what makes lead solutions miss.
5. **Weapons:** `Ship.ai_fire_all` — every trigger held, salvo (AI ignores fire groups), but a
   shot is skipped when the targeting computer's hit odds are below `AI_MIN_CONFIDENCE` (0.1),
   so the AI doesn't spray autocannon fire at targets 15 km away. Turrets keep firing during
   manoeuvres; the spinal railgun only when the nose comes back.
6. **Threats** (every `reaction_time` s, at most one dodge per `DODGE_COOLDOWN` 2.5 s):
   - an enemy railgun is charging at it and past 40% charge → **dodge** with probability
     `dodge_chance`: turn to the nearest direction perpendicular to the threat and burn for
     `DODGE_TIME` (0.8 s of burn; turning time is extra, capped at 3 s);
   - a missile homing on it gets within range → one dodge roll per missile.

7. **Asteroid avoidance** (overrides everything): if the course would run into the asteroid within
   `AVOID_TIME` (4 s, with 3 ship radii of margin), turn and burn straight away from it.

## Enemy archetypes
| Enemy | Preferred range | Style |
|---|---|---|
| Kite | 3.5 km | fast, heavy jinking, autocannon turret, dodges 50% |
| Mauler | 10 km | keeps its railgun on you, flak on PD, slow to turn |
| Harrier | 20 km | missile salvos from two pods, flak on PD, faces its thrust |

## Debug autopilot
`--autopilot` flies the player with an `EnemyDef` built in code (`preferred_range` 7500,
`face_target` true) for unattended tests.
