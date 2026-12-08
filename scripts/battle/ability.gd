class_name Ability
extends RefCounted
## An in-battle ability fitted in one of the ship's ability slots (loadout menu, keys 1-3).
## Activated by a controller writing Ship.ability_requests; Ship.tick runs it. See
## docs/abilities.md.

## Slots per ship.
const SLOTS := 3

## id -> definition. `cooldown` starts at activation (it includes `duration`). Charge abilities
## also have `charges` (max) and `recharge` (seconds per charge); each use spends one and
## `cooldown` is only the gap between uses.
const DEFS := {
	"interceptors": {
		"name": "Interceptors",
		"short": "INTERCEPT",
		"abbr": "INT",
		"duration": 0.0,
		"cooldown": 0.0,
		"charges": 5,
		"recharge": 9.0,
		"desc": "Launches an interceptor at every incoming missile at once (one charge each).",
		"pros": ["5 charges, one interceptor each", "Always kills the missile it reaches"],
		"cons": ["One charge back every 9 s", "Does nothing with no missile inbound"],
	},
	"swarm": {
		"name": "Missile Swarm",
		"short": "SWARM",
		"abbr": "SWM",
		"duration": 0.8,
		"cooldown": 35.0,
		"desc": "Ripples out a swarm of small missiles at the target.",
		"pros": ["14 fast missiles in under a second: saturates APS, interceptors and flak"],
		"cons": ["12 damage each", "35 s cooldown"],
	},
	"flares": {
		"name": "Flares",
		"short": "FLARES",
		"abbr": "FLR",
		"duration": 5.0,
		"cooldown": 1.0,
		"charges": 3,
		"recharge": 20.0,
		"desc": "Fires a spread of decoy flares.",
		"pros": ["3 charges", "Each missile homing on you has a 70% chance to chase a flare and miss"],
		"cons": ["One charge back every 20 s", "Only decoys missiles already in flight: wasted if fired before a wave is close"],
	},
	"jammer": {
		"name": "Jammer",
		"short": "JAMMER",
		"abbr": "JAM",
		"duration": 20.0,
		"cooldown": 50.0,
		"desc": "Jams the seekers of every missile homing on you: they can only turn sluggishly.",
		"pros": ["20 s: missiles turn at 15% of their normal rate", "A hard sideways main-drive burn near impact makes them miss"],
		"cons": ["Does nothing if you hold your course or only use thrusters", "50 s cooldown"],
	},
	"coolant": {
		"name": "Coolant Ejection",
		"short": "COOLANT",
		"abbr": "CLT",
		"duration": 1.5,
		"cooldown": 25.0,
		"desc": "Vents coolant into space.",
		"pros": ["Dumps 70% of heat capacity in 1.5 s", "Brings an overheated ship back online fast"],
		"cons": ["25 s cooldown"],
	},
	"overclock": {
		"name": "Hardpoint Overclock",
		"short": "OVERCLOCK",
		"abbr": "OVC",
		"duration": 8.0,
		"cooldown": 30.0,
		"desc": "Runs every hardpoint past its limits.",
		"pros": ["Fire rate x1.6, railgun charge x1.6 faster, for 8 s"],
		"cons": ["Heat per shot x1.5 plus 6% of heat capacity per second", "30 s cooldown"],
	},
}
const DEFAULT_LOADOUT := ["interceptors", "flares", "swarm"]
## Missile Swarm: missiles per activation, launched SWARM_STEP s apart in pairs.
const SWARM_COUNT := 14
const SWARM_STEP := 0.1

## Flares: an initial burst (the decoys missiles get pulled onto), then a spray of
## FLARE_SPRAY_COUNT more every FLARE_SPRAY_STEP s for FLARE_SPRAY_TIME s (~44 in all); chance a
## homing missile takes one.
const FLARE_COUNT := 8
const FLARE_SPRAY_TIME := 1.4
const FLARE_SPRAY_STEP := 0.12
const FLARE_SPRAY_COUNT := 3
const FLARE_DECOY_CHANCE := 0.7
## Jammer: a missile homing on a jamming ship steers with only this share of its sideways
## acceleration (guided 3000 -> 450 m/s^2, swarm 3600 -> 540). Enough to follow RCS jinks
## (54 m/s^2), not a sideways main-drive burn (540 m/s^2).
const JAM_LATERAL_MULT := 0.15
## Coolant: share of heat capacity removed over the duration.
const COOLANT_DUMP := 0.7
## Overclock: fire-rate / charge-speed multiplier, heat-per-shot multiplier, extra heat per
## second as a share of capacity.
const OVERCLOCK_RATE := 1.6
const OVERCLOCK_HEAT_MULT := 1.5
const OVERCLOCK_HEAT_PER_SEC := 0.06

var id := ""
var active_left := 0.0
var cooldown_left := 0.0
## Charge abilities: charges left (fractional while refilling); -1 = not a charge ability.
var charges := -1.0


func _init(p_id: String) -> void:
	id = p_id
	if def().has("charges"):
		charges = float(def()["charges"])


func def() -> Dictionary:
	return DEFS.get(id, {})


func display_name() -> String:
	return String(def().get("name", id))


## Three-letter code for compact HUD chips.
func abbr() -> String:
	return String(def().get("abbr", short_name().left(3)))


func short_name() -> String:
	return String(def().get("short", id.to_upper()))


func ready() -> bool:
	return cooldown_left <= 0.0 and (charges < 0.0 or charges >= 1.0)


func max_charges() -> int:
	return int(def().get("charges", 0))


func active() -> bool:
	return active_left > 0.0


func start() -> void:
	active_left = float(def().get("duration", 0.0))
	cooldown_left = float(def().get("cooldown", 0.0))
	if charges >= 0.0:
		charges -= 1.0


func tick(dt: float) -> void:
	active_left = maxf(active_left - dt, 0.0)
	cooldown_left = maxf(cooldown_left - dt, 0.0)
	if charges >= 0.0 and charges < float(max_charges()):
		charges = minf(charges + dt / float(def().get("recharge", 10.0)), float(max_charges()))


static func list_from_ids(ids: Array) -> Array[Ability]:
	var out: Array[Ability] = []
	var seen: Array[String] = []
	for i in ids:
		var s := String(i)
		# No ability twice (2026-12-07): a repeat is dropped.
		if DEFS.has(s) and out.size() < SLOTS and not seen.has(s):
			seen.append(s)
			out.append(Ability.new(s))
	return out
