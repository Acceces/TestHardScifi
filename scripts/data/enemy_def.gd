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


func pick_loadout() -> Dictionary:
	if loadout_variants.is_empty():
		return loadout
	var all: Array = [loadout] + loadout_variants
	return all[randi() % all.size()]
