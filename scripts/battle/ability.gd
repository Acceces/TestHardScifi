class_name Ability
extends RefCounted
## An in-battle ability fitted in one of the ship's ability slots (loadout menu, keys 1-3).
## Activated by a controller writing Ship.ability_requests; Ship.tick runs it. See
## docs/abilities.md.

## Slots per ship.
const SLOTS := 3

## id -> definition. `cooldown` starts at activation (it includes `duration`).
const DEFS := {
	"flares": {
		"name": "Flares",
		"short": "FLARES",
		"duration": 5.0,
		"cooldown": 20.0,
		"desc": "Fires a spread of decoy flares.",
		"pros": ["Each missile homing on you has a 70% chance to chase a flare and miss", "No missile can be launched at you for 5 s"],
		"cons": ["20 s cooldown: wasted if fired before a wave is close"],
	},
	"coolant": {
		"name": "Coolant Ejection",
		"short": "COOLANT",
		"duration": 1.5,
		"cooldown": 25.0,
		"desc": "Vents coolant into space.",
		"pros": ["Dumps 70% of heat capacity in 1.5 s", "Brings an overheated ship back online fast"],
		"cons": ["25 s cooldown"],
	},
	"overclock": {
		"name": "Hardpoint Overclock",
		"short": "OVERCLOCK",
		"duration": 8.0,
		"cooldown": 30.0,
		"desc": "Runs every hardpoint past its limits.",
		"pros": ["Fire rate x1.6, railgun charge x1.6 faster, for 8 s"],
		"cons": ["Heat per shot x1.5 plus 6% of heat capacity per second", "30 s cooldown"],
	},
}
const DEFAULT_LOADOUT := ["flares", "coolant", "overclock"]

## Flares: an initial burst (the decoys missiles get pulled onto), then a spray of
## FLARE_SPRAY_COUNT more every FLARE_SPRAY_STEP s for FLARE_SPRAY_TIME s (~44 in all); chance a
## homing missile takes one.
const FLARE_COUNT := 8
const FLARE_SPRAY_TIME := 1.4
const FLARE_SPRAY_STEP := 0.12
const FLARE_SPRAY_COUNT := 3
const FLARE_DECOY_CHANCE := 0.7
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


func _init(p_id: String) -> void:
	id = p_id


func def() -> Dictionary:
	return DEFS.get(id, {})


func display_name() -> String:
	return String(def().get("name", id))


func short_name() -> String:
	return String(def().get("short", id.to_upper()))


func ready() -> bool:
	return cooldown_left <= 0.0


func active() -> bool:
	return active_left > 0.0


func start() -> void:
	active_left = float(def().get("duration", 0.0))
	cooldown_left = float(def().get("cooldown", 0.0))


func tick(dt: float) -> void:
	active_left = maxf(active_left - dt, 0.0)
	cooldown_left = maxf(cooldown_left - dt, 0.0)


static func list_from_ids(ids: Array) -> Array[Ability]:
	var out: Array[Ability] = []
	for i in ids:
		var s := String(i)
		if DEFS.has(s) and out.size() < SLOTS:
			out.append(Ability.new(s))
	return out
