class_name HullDef
extends Resource
## Static definition of a ship hull: durability, propulsion, heat, hardpoints and model.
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
@export var max_aps := 120.0
## APS Reserve carried into battle. Regenerating APS drains it 1:1. Does not refill on its own.
@export var aps_reserve := 400.0
@export var aps_regen_rate := 10.0
## Seconds without APS activity / hits before regeneration starts.
@export var aps_regen_delay := 3.0
## Minimum seconds between two interception attempts (APS saturation).
@export var aps_intercept_interval := 0.2
@export var aps_range := 600.0

@export_group("Propulsion")
## Main drive acceleration (m/s^2), only along the ship's nose, while the drive is lit.
@export var main_accel := 60.0
## RCS translation thrust in any direction (m/s^2): W/A/S/D/Q/E. Re-enabled 2026-12-06 at
## about 10% of the main drive (the old 18 m/s² values predate the 9x drive boost).
@export var rcs_accel := 6.0
@export var max_turn_rate := 70.0
@export var turn_accel := 140.0
## Total delta-v budget for one battle (m/s).
@export var propellant_dv := 4000.0

@export_group("Thermal")
@export var heat_capacity := 100.0
@export var heat_dissipation := 12.0
## Heat added per second while the main drive burns.
@export var drive_heat_per_second := 6.0

@export_group("Layout")
## Array of Dictionaries: {id, size ("S"/"M"/"L"/"XL", see WeaponDef.fits), type (mount geometry:
## "spinal" = along the nose, "turret" = arc around axis, "launcher" = cells), pos, axis, arc, group}
@export var hardpoints: Array = []
## hardpoint id -> weapon id
@export var default_loadout: Dictionary = {}
## Array of Dictionaries: {name, pos}. Number keys 1-5 snap the aim marker to these.
@export var aim_points: Array = []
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
