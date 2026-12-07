class_name Decoy
extends Node3D
## A decoy flare (Flares ability, docs/abilities.md): a burning magnesium point thrown out of the
## ship that missile seekers may take for the ship. Moved by Battle._sim_step (deterministic);
## a missile homing on it passes it and misses.

const LIFE := 5.0

var battle: Battle
var velocity := Vector3.ZERO
var alive := true
var age := 0.0
var _glow: MeshInstance3D


func setup(p_battle: Battle, pos: Vector3, vel: Vector3) -> void:
	battle = p_battle
	velocity = vel
	position = pos
	_glow = MeshInstance3D.new()
	_glow.mesh = Fx.make_sphere_mesh()
	_glow.material_override = Fx.glow_material(Color(1.0, 0.93, 0.8), 6.0)
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)


func step(dt: float) -> void:
	if not alive:
		return
	age += dt
	global_position += velocity * dt
	if age >= LIFE:
		alive = false
		queue_free()


func _process(_delta: float) -> void:
	if not alive:
		return
	# A few pixels across at any range, flickering, fading over the last second.
	var px := Fx.pixel_world(global_position)
	var fade := clampf(LIFE - age, 0.0, 1.0)
	_glow.scale = Vector3.ONE * maxf(px * 3.5 * Fx.vrand_range(0.7, 1.2) * fade, 0.3)
