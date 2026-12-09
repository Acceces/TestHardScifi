class_name HullDef
extends Resource
## Static definition of a ship hull: durability, propulsion, hardpoints and model.
## One .tres per hull in res://data/hulls/. See docs/ships.md.
## Convention: ship forward is -Z, up is +Y, units are metres.

@export var id: String = ""
@export var display_name: String = ""
@export var class_label: String = ""
@export_multiline var description: String = ""
## Oriented bounding box used for hit detection.
@export var half_extents := Vector3(5, 4, 20)

@export_group("Durability")
@export var max_integrity := 300.0

@export_group("Propulsion")
## Main drive acceleration (m/s^2), only along the ship's nose, while the drive is lit.
@export var main_accel := 60.0
## RCS translation thrust in any direction (m/s^2): W/A/S/D/Q/E. Re-enabled 2026-12-06 at
## about 10% of the main drive (the old 18 m/s² values predate the 9x drive boost).
@export var rcs_accel := 6.0
@export var max_turn_rate := 70.0
@export var turn_accel := 140.0


@export_group("Modules")
## Fixed module slots (docs/modules.md): group -> slot count, and the module ids fitted by default
## (group -> [ids]).
@export var module_slots: Dictionary = {"engine": 1}
@export var default_modules: Dictionary = {"engine": ["torch"]}
## Ability slots per category (docs/abilities.md; Ability.CATEGORIES), and the defaults fitted.
## Future hulls get different counts; the campaign may buy more.
@export var ability_slots: Dictionary = {"cells": 2, "countermeasures": 1}
@export var default_abilities: Dictionary = {"cells": ["interceptors", "swarm"], "countermeasures": ["flares"]}

@export_group("Layout")
## Array of Dictionaries: {id, size ("S"/"M"/"L"/"XL", see WeaponDef.fits), type (mount geometry:
## "spinal" = along the nose, "turret" = arc around axis, "launcher" = cells), pos, axis, arc, group}
@export var hardpoints: Array = []
## hardpoint id -> weapon id
@export var default_loadout: Dictionary = {}
## hardpoint id -> PD mode for the default loadout, overriding the weapons' pd_default.
@export var default_pd_modes: Dictionary = {}
## Array of Dictionaries describing primitive parts. See ShipModelBuilder.
@export var model_parts: Array = []
## Local positions of drive nozzles (plumes extend toward +Z).
@export var drive_nozzles: Array = []
@export var drive_scale := 1.0
## Drive plume colours: the hot core at the nozzle, and the haze it fades into.
@export var drive_color := Color(0.45, 0.85, 1.0)
@export var drive_haze_color := Color(0.55, 0.5, 1.0)
## Attitude thruster blocks (ship-local positions). Each has nozzles up, down, outward,
## forward and aft that puff when the ship's rotation speeds up or brakes (Ship._update_rcs).
## Empty = eight default blocks at the hull's corners.
@export var rcs_ports: Array[Vector3] = []
## Visual length of a full-strength RCS jet, metres.
@export var rcs_jet_length := 6.0


## A hardpoint's label: its type ("Spinal", "Turret", "Cells"), numbered when the hull has several of
## that type ("Turret 1", "Turret 2"). (Was its id and size, e.g. "DORSAL M", until 2026-12-09.)
func hardpoint_label(hid: String) -> String:
	var type := ""
	for hp: Dictionary in hardpoints:
		if String(hp["id"]) == hid:
			type = String(hp.get("type", "turret"))
	var n := 0
	var idx := 0
	for hp: Dictionary in hardpoints:
		if String(hp.get("type", "turret")) == type:
			n += 1
			if String(hp["id"]) == hid:
				idx = n
	return WeaponDef.mount_name(type) + ("  %d" % idx if n > 1 else "")

