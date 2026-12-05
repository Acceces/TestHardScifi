class_name WeaponDef
extends Resource
## Static definition of a weapon type. One .tres per weapon in res://data/weapons/.
## See docs/weapons.md for what every field means in play.

enum Kind { KINETIC, FLAK, LASER, MISSILE }

@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var kind: Kind = Kind.KINETIC
## Which hardpoint type accepts this weapon: "spinal", "turret" or "launcher".
@export var slot_type: String = "turret"

@export_group("Fire")
## Damage per hit. Lasers: damage per second at full power. Flak: damage at blast centre.
@export var damage := 10.0
## Seconds between shots (or between salvos for missiles).
@export var fire_interval := 0.5
## Missiles launched per trigger pull.
@export var salvo := 1
## Rounds per magazine. 0 = no magazine / unlimited (lasers).
@export var magazine := 10
@export var reload_time := 3.0
## Rounds carried outside the magazine for one battle. -1 = unlimited.
@export var total_ammo := -1
## Seconds the weapon must hold a firing solution before it discharges (railgun).
@export var charge_time := 0.0
## Random dispersion cone (degrees). Pointing error for lasers.
@export var spread_deg := 0.1
@export var max_range := 5000.0
@export var heat_per_shot := 2.0
@export var heat_per_second := 0.0

@export_group("Projectile")
## Muzzle speed relative to the firing ship (projectiles inherit ship velocity).
@export var muzzle_speed := 1500.0
@export var lifetime := 6.0
@export var tracer_color := Color(1.0, 0.8, 0.4)
@export var tracer_length := 20.0
@export var tracer_width := 0.6

@export_group("APS interaction")
## Chance that a defending APS shoots this projectile down when it engages it.
@export var aps_intercept_chance := 0.3
## APS charge spent to intercept it (a failed attempt costs 25% of this).
@export var aps_cost := 5.0
## Cannot be intercepted at all (lasers).
@export var bypass_aps := false

@export_group("Flak")
@export var fuse_radius := 0.0
@export var blast_radius := 0.0

@export_group("Missile")
@export var missile_accel := 200.0
## Seconds of motor burn.
@export var missile_fuel := 8.0
## Max sideways acceleration the seeker can command.
@export var missile_max_lateral := 150.0
@export var missile_launch_speed := 40.0

@export_group("Laser")
## Full damage up to this range, then linear falloff to zero at max_range.
@export var falloff_start := 1500.0

@export_group("Point defense")
## Can be switched into PD mode (engages incoming missiles automatically).
@export var pd_capable := false
@export var pd_default := false
@export var pd_range := 2500.0
