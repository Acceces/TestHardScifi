class_name EnemyDef
extends Resource
## A duel opponent: hull + loadout (with optional variants) + pilot profile.
## One .tres per opponent in res://data/enemies/. See docs/duels.md, docs/ai.md.

@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var hull: HullDef
## hardpoint id -> weapon id
@export var loadout: Dictionary = {}
## hardpoint id -> bool (point-defense mode for PD-capable weapons)
@export var pd_modes: Dictionary = {}

## Other loadouts this opponent may turn up with (hardpoint id -> weapon id each); one of
## `loadout` + these is picked at random per battle (pick_loadout).
@export var loadout_variants: Array[Dictionary] = []
## Ability slots (docs/abilities.md), used by the AI.
@export var abilities: Array[String] = ["interceptors", "flares", "swarm"]
## How it flies and fights (docs/duels.md).
@export var pilot: PilotProfile
## Random kit (2026-12-07, docs/ai.md): every battle rolls a weapon for each hardpoint (any that
## fits), point-defense modes as the weapons default them, and Ability.SLOTS distinct abilities;
## `loadout`, `pd_modes` and `abilities` above are ignored.
@export var randomized := false


func pick_loadout() -> Dictionary:
	if loadout_variants.is_empty():
		return loadout
	var all: Array = [loadout] + loadout_variants
	return all[Battle.rng.randi() % all.size()]


## This battle's kit: {"loadout", "pd_modes", "abilities"}. Fixed opponents return their own
## (with pick_loadout's variant pick); randomized ones roll it from `rng` (seeded from the
## battle seed, so a replay rolls the same kit).
func roll_kit(rng: RandomNumberGenerator) -> Dictionary:
	if not randomized:
		return {"loadout": pick_loadout(), "pd_modes": pd_modes, "abilities": abilities}
	var lo := {}
	var pd := {}
	for hp: Dictionary in hull.hardpoints:
		var opts := GameDB.weapons_for_hardpoint(hp)
		if opts.is_empty():
			continue
		var w: WeaponDef = opts[rng.randi() % opts.size()]
		lo[hp["id"]] = w.id
		if w.pd_capable:
			pd[hp["id"]] = bool(hull.default_pd_modes.get(hp["id"], w.pd_default))
	var ids: Array = Ability.DEFS.keys()
	ids.sort()
	var picked: Array[String] = []
	while picked.size() < mini(Ability.SLOTS, ids.size()):
		var a: String = ids[rng.randi() % ids.size()]
		if not picked.has(a):
			picked.append(a)
	return {"loadout": lo, "pd_modes": pd, "abilities": picked}

