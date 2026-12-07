class_name PilotProfile
extends Resource
## How an AI pilot fights a duel: the behaviour half of an opponent (EnemyDef = hull +
## loadout + pilot). One .tres per profile in res://data/pilots/. See docs/duels.md, docs/ai.md.

@export var id: String = ""
@export var display_name: String = ""
## One line on the fighting style, shown in the opponent picker.
@export_multiline var description: String = ""

@export_group("Range")
## The band it wants to fight in (metres). Inside it, it only kills relative drift.
@export var range_min := 6000.0
@export var range_max := 12000.0
## Fastest closing / opening speed it uses to get back into the band (m/s).
@export var max_closing := 600.0
## Velocity error (m/s) worth turning the nose away from the target for a main-drive burn;
## smaller errors are left to RCS. High for spinal snipers (keep the gun on target), low for
## brawlers. Never below ~5 s worth of the hull's RCS.
@export var burn_threshold := 300.0

@export_group("Temperament")
## 0..1: how hard it presses when the target is weak (damaged, overheated, reloading).
@export var aggression := 0.5
## 0..1: how early it breaks off when damaged (higher = earlier).
@export var caution := 0.5

@export_group("Variance")
## 0-100: how far this pilot's STYLE is re-rolled each battle (rolled(), docs/ai.md): range band,
## closing speed, burn threshold, aggression, caution, jinks, fire pickiness, heat ceiling. Skill
## (reactions, aim, dodge chance, tactics) is never rolled, so difficulty stays put while the
## way it fights changes. 0 = the same pilot every battle.
@export_range(0, 100) var variance := 0
@export_group("Tactics")
## Advanced tactics (docs/ai.md, 2026-12-07): railgun dodges timed to the shot and flown on the
## main drive, missile dodges only when they can work (own Jammer on), missiles and the swarm
## saved while the target jams and fired into spent flares. Off = the older, simpler pilot.
@export var tactics := false
@export_group("Evasion")
## Chance to sidestep an incoming railgun charge or missile.
@export var dodge_chance := 0.5
## Seconds between threat checks (lower = sharper reactions).
@export var reaction_time := 0.35
## Random RCS jinks: seconds between them, and their strength (0..1 of RCS thrust).
@export var jink_interval := Vector2(1.5, 3.0)
@export var jink_strength := 0.6

@export_group("Weapons")
## Keep the nose on the target (spinal weapons). Otherwise it faces where it burns.
@export var face_target := true
## Minimum hit odds before firing guns / missiles, and before starting a railgun charge.
@export var min_odds := 0.15
@export var railgun_min_odds := 0.3
## Stops firing (except point defense) above this fraction of its heat capacity.
@export var heat_ceiling := 0.8
## Aim error at 10 km (metres): its aim point wanders this far over the target hull.
@export var aim_error := 8.0


## A copy with this battle's style rolled from `rng` (the AI's seeded RNG, so a replay rolls the
## same). At variance 100: range band x0.5-2, closing speed and burn threshold x0.6-1.6,
## aggression and caution +-0.45, jinks x0.4-1.6 as strong and x0.6-1.6 as often, minimum hit
## odds x0.5-2, heat ceiling +-0.15.
func rolled(rng: RandomNumberGenerator) -> PilotProfile:
	var p := duplicate() as PilotProfile
	var v := clampf(float(variance) / 100.0, 0.0, 1.0)
	if v <= 0.0:
		return p
	var f := func(span: float) -> float:  # multiplicative factor, symmetric in log space
		return pow(span, rng.randf_range(-1.0, 1.0) * v)
	var band: float = f.call(2.0)
	p.range_min = range_min * band
	p.range_max = range_max * band
	p.max_closing = max_closing * f.call(1.6)
	p.burn_threshold = burn_threshold * f.call(1.6)
	p.aggression = clampf(aggression + rng.randf_range(-0.45, 0.45) * v, 0.05, 1.0)
	p.caution = clampf(caution + rng.randf_range(-0.45, 0.45) * v, 0.0, 1.0)
	p.jink_strength = clampf(jink_strength * f.call(1.6), 0.0, 1.0)
	var ji: float = f.call(1.6)
	p.jink_interval = jink_interval * ji
	var picky: float = f.call(2.0)
	p.min_odds = clampf(min_odds * picky, 0.02, 0.6)
	p.railgun_min_odds = clampf(railgun_min_odds * picky, 0.04, 0.7)
	p.heat_ceiling = clampf(heat_ceiling + rng.randf_range(-0.15, 0.15) * v, 0.55, 0.95)
	return p


## One line for logs: this battle's rolled style.
func style_line() -> String:
	return "range %.1f-%.1f km, closing %d m/s, burn at %d, aggression %.2f, caution %.2f, jink %.2f every %.1f-%.1f s, min odds %.2f / rail %.2f, heat ceiling %.2f" % [
		range_min / 1000.0, range_max / 1000.0, int(max_closing), int(burn_threshold), aggression, caution,
		jink_strength, jink_interval.x, jink_interval.y, min_odds, railgun_min_odds, heat_ceiling]

