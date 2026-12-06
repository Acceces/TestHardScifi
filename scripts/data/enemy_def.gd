class_name EnemyDef
extends Resource
## An enemy archetype: a hull, its loadout and AI behaviour parameters.
## One .tres per enemy in res://data/enemies/. See docs/ai.md.

@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var hull: HullDef
## hardpoint id -> weapon id
@export var loadout: Dictionary = {}
## hardpoint id -> bool (point-defense mode for PD-capable weapons)
@export var pd_modes: Dictionary = {}

@export_group("AI")
@export var preferred_range := 2000.0
## Max closing / opening speed the AI tries to hold while adjusting range.
@export var max_closing := 160.0
## Above this sideways speed relative to its target the AI starts braking.
@export var max_lateral_speed := 120.0
## Min/max seconds between random sideways jink changes.
@export var jink_interval := Vector2(0.6, 1.6)
@export var jink_strength := 0.7
## Chance to dodge (turn sideways and burn the main drive) when it sees a railgun charging at it or a missile closing.
@export var dodge_chance := 0.4
@export var reaction_time := 0.35
## Keep the nose on the target (needed for spinal weapons). Otherwise faces its thrust.
@export var face_target := true
