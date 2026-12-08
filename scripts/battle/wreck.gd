class_name Wreck
extends Node3D
## One tumbling chunk of a destroyed ship. Ship._break_apart splits the model's parts into a
## few chunks along the hull and hands each one here. Chunks keep the ship's velocity plus
## a small outward kick, spin slowly, and their torn parts glow orange-hot and cool down.
## Hot chunks shed spark trails and may cook off in 1-2 secondary blasts in the first
## seconds. They persist for the rest of the battle. See docs/ships.md "Destruction".

## Seconds for the hot glow to fall to ~37%.
const COOL_TIME := 3.0

var battle: Battle
## The ship it broke off (rewind removes the wreck when the ship is restored whole).
var ship: Ship
var velocity := Vector3.ZERO
## Axis * radians per second.
var spin := Vector3.ZERO
var _mats: Array[StandardMaterial3D] = []
var _heat := 1.0
## Battle-seconds until each pending secondary blast.
var _secondaries: Array[float] = []
var _spark_timer := 0.0
var _size := 10.0


## Takes over `parts` (MeshInstance3D children of a ship model), keeping their world placement.
func setup(p_battle: Battle, parts: Array, p_velocity: Vector3, p_spin: Vector3, heat: float) -> void:
	battle = p_battle
	velocity = p_velocity
	spin = p_spin
	_heat = heat
	for mi: MeshInstance3D in parts:
		mi.reparent(self)
		var m := StandardMaterial3D.new()
		var src := mi.material_override as StandardMaterial3D
		var base := src.albedo_color if src else Color(0.7, 0.7, 0.7)
		if mi.material_override is ShaderMaterial:
			var a: Variant = (mi.material_override as ShaderMaterial).get_shader_parameter("albedo")
			if a is Color:
				base = a
		# Glowing parts (windows) and radiators go dark; everything is scorched a little.
		if src and src.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			base = Color(0.15, 0.15, 0.15)
		m.albedo_color = base.darkened(0.35)
		m.roughness = 0.8
		m.metallic = 0.3
		m.emission_enabled = true
		m.emission = Color(1.0, 0.32, 0.08)
		m.emission_energy_multiplier = 0.0
		mi.material_override = m
		# Only some parts were torn hot; the rest is just scorched.
		mi.set_meta("glow", Fx.vrand_range(0.4, 1.0) if Fx.vrandf() < 0.4 else 0.0)
		_mats.append(m)
	var aabb := AABB()
	for mi: MeshInstance3D in parts:
		aabb = aabb.merge(AABB(mi.position - Vector3.ONE, Vector3.ONE * 2.0))
	_size = maxf(aabb.size.length() * 0.5, 4.0)
	for i in Fx.vrng.randi_range(0, 2):
		_secondaries.append(Fx.vrand_range(0.25, 2.0))
	_apply_heat()


func _process(_delta: float) -> void:
	var delta := Fx.frame_dt  # sim time this frame (Fx.frame_dt): moves in step with the ships
	if battle and battle.paused:
		return
	global_position += velocity * delta
	if spin.length_squared() > 0.0:
		global_basis = Basis(spin.normalized(), spin.length() * delta) * global_basis
	for i in range(_secondaries.size() - 1, -1, -1):
		_secondaries[i] -= delta
		if _secondaries[i] <= 0.0:
			_secondaries.remove_at(i)
			battle.spawn_secondary(global_position, velocity, _size * 1.5)
			# The blast shoves the chunk and spins it up, and re-heats it.
			velocity += Fx.vrand_unit() * Fx.vrand_range(20.0, 60.0)
			spin += Fx.vrand_unit() * Fx.vrand_range(0.5, 1.5)
			_heat = minf(_heat + 0.6, 1.2)
	if _heat > 0.01:
		_heat *= exp(-delta / COOL_TIME)
		_apply_heat()
		# Burning chunks shed a trail of sparks while hot.
		_spark_timer -= delta
		if _heat > 0.25 and _spark_timer <= 0.0:
			_spark_timer = 0.08
			battle.spawn_debris(global_position, velocity, Vector3.ZERO, 3, Vector2(5, 30), 180.0, Vector2(0.4, 1.2), Color(1.0, 0.5, 0.2), 4.0 * _heat, 0.2, false)


func _apply_heat() -> void:
	var i := 0
	for c in get_children():
		if c is MeshInstance3D and i < _mats.size():
			_mats[i].emission_energy_multiplier = 1.2 * _heat * float(c.get_meta("glow", 1.0))
			i += 1
