class_name InfoText
extends RefCounted
## Tooltip texts for game things (weapons, hulls, enemies). Specifics live here so
## panels can stay at-a-glance. Format per docs/ui_style.md: description, then
## pros / notes / cons; multipliers as "1.5x".


## `hp_size` >= 0: describe the weapon as fitted to a hardpoint of that size (missiles scale).
static func weapon(base: WeaponDef, hp_size := -1) -> String:
	var w := base.for_hardpoint(hp_size) if hp_size >= 0 else base
	var notes: Array = []
	if w.is_missile():
		notes.append("Fits any hardpoint; salvo and warhead grow with its size" + (" (here %s)" % WeaponDef.SIZE_NAMES[hp_size] if hp_size >= 0 else ""))
	else:
		notes.append("Size %s: fits %s hardpoints and larger" % [w.size_name(), w.size_name()])
	match w.kind:
		WeaponDef.Kind.LASER:
			notes.append("Damage %s per second up to %.1f km" % [_num(w.damage), w.falloff_start / 1000.0])
			notes.append("Heat %s per second while firing" % _num(w.heat_per_second))
		WeaponDef.Kind.MISSILE:
			notes.append("Warhead %s  |  salvo of %d every %s s" % [_num(w.damage), w.salvo, _num(w.fire_interval)])
			notes.append("Motor %s m/s² for %s s" % [_num(w.missile_accel), _num(w.missile_fuel)])
		WeaponDef.Kind.FLAK:
			notes.append("Damage %s at blast centre, %s m blast" % [_num(w.damage), _num(w.blast_radius)])
			notes.append("One shell every %s s" % _num(w.fire_interval))
		_:
			notes.append("Damage %s per hit, one every %s s" % [_num(w.damage), _num(w.fire_interval)])
			if w.charge_time > 0.0:
				notes.append("Charges %s s before each shot" % _num(w.charge_time))
	if w.kind != WeaponDef.Kind.LASER and w.kind != WeaponDef.Kind.MISSILE:
		notes.append("Muzzle speed %s m/s" % UiStyle.fmt_int(w.muzzle_speed))
	notes.append("Range %.1f km" % (w.max_range / 1000.0))
	if w.magazine > 0:
		notes.append("Magazine %d, %s in reserve, reload %s s" % [w.magazine, "unlimited" if (w.total_ammo < 0 or WeaponMount.UNLIMITED_AMMO) else str(w.total_ammo), _num(w.reload_time)])
	if not w.bypass_aps:
		notes.append("APS intercepts %d%% of rounds" % int(round(w.aps_intercept_chance * 100.0)))
	return Tooltips.compose(w.description, Array(w.pros), notes, Array(w.cons))


static func enemy(e: EnemyDef) -> String:
	var h := e.hull
	var names: Array = []
	for hp: Dictionary in h.hardpoints:
		var w := GameDB.get_weapon(String(e.loadout.get(hp["id"], "")))
		if w and not names.has(w.display_name):
			names.append(w.display_name)
	var notes: Array = [
		"Holds %.1f km from its target" % (e.preferred_range / 1000.0),
		"Integrity %s  |  APS %s  |  reserve %s" % [_num(h.max_integrity), _num(h.max_aps), _num(h.aps_reserve)],
		"Armed with %s" % ", ".join(names),
	]
	var pros: Array = []
	var cons: Array = []
	if e.dodge_chance >= 0.4:
		cons.append("Dodges railgun charges and missiles often")
	if e.face_target:
		notes.append("Turns its nose to the target to fire")
	return Tooltips.compose(e.description, pros, notes, cons)


static func _num(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return UiStyle.fmt_int(v)
	return ("%.2f" % v).rstrip("0").rstrip(".")
