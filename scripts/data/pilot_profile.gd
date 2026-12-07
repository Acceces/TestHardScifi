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
