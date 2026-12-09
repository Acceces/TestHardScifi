class_name SimSnapshot
extends RefCounted
## Whole-simulation snapshots for replay rewind (2026-12-08, docs/replay.md). A snapshot holds
## every simulation object's script variables plus the battle's clock, stats and random
## generator state; restoring it puts the battle back exactly, so playing on from it is
## identical to having played there (replays stay deterministic).
##
## Generic by reflection: each object's script variables are copied, with references between
## simulation objects (ships, weapon mounts, abilities, AI controllers, projectiles, decoys)
## stored as keys and remapped on restore. Variables holding anything else that's an Object
## (visual nodes, materials, the Battle) are skipped: those stay as they are. Resources
## (weapon / hull / pilot definitions) are shared and kept by reference. RandomNumberGenerators
## are stored by state.
##
## Ships, mounts, abilities and AI controllers live for the whole battle and are restored in
## place. Projectiles and decoys are rebuilt (visuals only: their setup code would draw gameplay
## random numbers). A ship rewound to before it broke apart gets its model rebuilt and its
## wreck chunks removed. Transient effects are cleared.

static var _SKIP := RefCounted.new()
static var _var_cache: Dictionary = {}


# ------------------------------------------------------------------ capture

static func capture(b: Battle) -> Dictionary:
	var key_of := {}
	var objs := {}  # key -> object (capture order)
	for i in b.ships.size():
		var s := b.ships[i]
		key_of[s] = "s%d" % i
		objs["s%d" % i] = s
		for j in s.mounts.size():
			key_of[s.mounts[j]] = "m%d_%d" % [i, j]
			objs["m%d_%d" % [i, j]] = s.mounts[j]
		for j in s.abilities.size():
			key_of[s.abilities[j]] = "a%d_%d" % [i, j]
			objs["a%d_%d" % [i, j]] = s.abilities[j]
	for i in b.ai_controllers.size():
		key_of[b.ai_controllers[i]] = "ai%d" % i
		objs["ai%d" % i] = b.ai_controllers[i]
	var proj_keys: Array = []
	for i in b.projectiles.size():
		var p := b.projectiles[i]
		if not p.alive:
			continue
		key_of[p] = "p%d" % i
		objs["p%d" % i] = p
		proj_keys.append("p%d" % i)
	var decoy_keys: Array = []
	for i in b.decoys.size():
		var d := b.decoys[i]
		if not is_instance_valid(d) or not d.alive:
			continue
		key_of[d] = "d%d" % i
		objs["d%d" % i] = d
		decoy_keys.append("d%d" % i)
	var vars := {}
	for k: String in objs:
		vars[k] = _capture_vars(objs[k], key_of)
	var xf := {}
	for k: String in objs:
		var o: Object = objs[k]
		if o is Node3D:
			xf[k] = (o as Node3D).global_transform
	var ship_extra := []
	for s in b.ships:
		ship_extra.append({"visible": s.visible, "model_xf": s._model.transform if is_instance_valid(s._model) else Transform3D.IDENTITY})
	return {
		"t": b.elapsed, "replay_i": b._replay_i, "result": b.result, "end_time": b._end_time,
		"stats": b.stats.duplicate(true), "rng": Battle.rng.state, "next_uid": b._next_uid,
		"vars": vars, "xf": xf, "proj": proj_keys, "decoys": decoy_keys, "ships": ship_extra,
	}


static func _capture_vars(o: Object, key_of: Dictionary) -> Dictionary:
	var out := {}
	for name: String in _script_vars(o):
		var e: Variant = _enc(o.get(name), key_of)
		if not (e is RefCounted and e == _SKIP):
			out[name] = e
	return out


static func _enc(v: Variant, key_of: Dictionary) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			if v == null or not is_instance_valid(v):
				return null
			if key_of.has(v):
				return {"__ref": key_of[v]}
			if v is RandomNumberGenerator:
				return {"__rng": (v as RandomNumberGenerator).state}
			if v is Resource:
				return v
			# A simulation object that isn't in the snapshot (dead, removed): no reference.
			if v is Projectile or v is Decoy or v is Ship:
				return null
			return _SKIP
		TYPE_ARRAY:
			var out := []
			for x: Variant in v:
				var e: Variant = _enc(x, key_of)
				if e is RefCounted and e == _SKIP:
					return _SKIP
				out.append(e)
			return out
		TYPE_DICTIONARY:
			var out := {}
			for k: Variant in v:
				var e: Variant = _enc(v[k], key_of)
				if e is RefCounted and e == _SKIP:
					return _SKIP
				out[k] = e
			return out
		_:
			return v


static func _script_vars(o: Object) -> Array:
	var script: Script = o.get_script()
	if _var_cache.has(script):
		return _var_cache[script]
	var names: Array = []
	for p: Dictionary in o.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(p["name"])
	_var_cache[script] = names
	return names


# ------------------------------------------------------------------ restore

static func restore(b: Battle, snap: Dictionary) -> void:
	var obj_of := {}
	for i in b.ships.size():
		var s := b.ships[i]
		obj_of["s%d" % i] = s
		for j in s.mounts.size():
			obj_of["m%d_%d" % [i, j]] = s.mounts[j]
		for j in s.abilities.size():
			obj_of["a%d_%d" % [i, j]] = s.abilities[j]
	for i in b.ai_controllers.size():
		obj_of["ai%d" % i] = b.ai_controllers[i]
	# Projectiles and decoys: drop the current ones, make empty ones for the snapshot's.
	for p in b.projectiles:
		if is_instance_valid(p):
			p.alive = false
			p.queue_free()
	b.projectiles.clear()
	b.missiles.clear()
	for d in b.decoys:
		if is_instance_valid(d):
			d.alive = false
			d.queue_free()
	b.decoys.clear()
	for k: String in snap["proj"]:
		obj_of[k] = Projectile.new()
	for k: String in snap["decoys"]:
		obj_of[k] = Decoy.new()
	# Every object's variables (references remapped to this battle's objects).
	var vars: Dictionary = snap["vars"]
	for k: String in vars:
		_apply_vars(obj_of[k], vars[k], obj_of)
	var xf: Dictionary = snap["xf"]
	# Projectiles: visuals only (setup would draw gameplay random numbers).
	for k: String in snap["proj"]:
		var p: Projectile = obj_of[k]
		p.battle = b
		p._build_visual()
		b._proj_root.add_child(p)
		p.global_transform = xf[k]
		p.orient_now()
		if p.missed and p._body:
			p._body.material_override = Fx.hull_material(Color(0.32, 0.32, 0.33))
		b.projectiles.append(p)
		if p.is_missile:
			b.missiles.append(p)
	for k: String in snap["decoys"]:
		var d: Decoy = obj_of[k]
		var pos: Vector3 = (xf[k] as Transform3D).origin
		var samples: Array = d._samples.duplicate(true)
		var age := d.age
		d.setup(b, pos, d.velocity, d.base_velocity, d.curl)
		d._samples = samples
		d.age = age
		b._fx_root.add_child(d)
		d.global_position = pos
		b.decoys.append(d)
	# Ships: transform, model (rebuilt if it had broken apart), wrecks, lights.
	var extra: Array = snap["ships"]
	for i in b.ships.size():
		var s := b.ships[i]
		s.global_transform = xf["s%d" % i]
		var whole := s.alive or s._crippled
		if whole:
			s.rebuild_model_if_broken()
		s._model.transform = extra[i]["model_xf"]
		s.visible = bool(extra[i]["visible"])
		if s.alive and s._drive_light:
			s._drive_light.visible = true
		for c in b._fx_root.get_children():
			if c is Wreck and (c as Wreck).ship == s and whole:
				c.queue_free()
	# Transient effects belong to a different moment: clear them.
	for c in b._fx_root.get_children():
		if c is Fx.FxFade or c is Fx.Debris:
			c.queue_free()
	if b.flares:
		b.flares._transients.clear()
	# The battle's clock, stats and random generator.
	b.elapsed = snap["t"]
	b._replay_i = snap["replay_i"]
	b._replay_acc = 0.0
	b._replay_done = b._replay_i >= b.replay.dts.size() if b.replay else false
	b.result = snap["result"]
	b._end_time = snap["end_time"]
	b.stats = (snap["stats"] as Dictionary).duplicate(true)
	Battle.rng.state = snap["rng"]
	b._next_uid = snap["next_uid"]
	# Presentation that remembers the moment just left.
	if b.tech:
		b.tech.reset_trails()
	if b.audio:
		b.audio.reset()


static func _apply_vars(o: Object, vars: Dictionary, obj_of: Dictionary) -> void:
	for name: String in vars:
		var v: Variant = vars[name]
		if v is Dictionary and (v as Dictionary).has("__rng"):
			var r: RandomNumberGenerator = o.get(name)
			r.state = (v as Dictionary)["__rng"]
			continue
		var d: Variant = _dec(v, obj_of)
		var cur: Variant = o.get(name)
		if cur is Array and d is Array:
			(cur as Array).assign(d)
		else:
			o.set(name, d)


static func _dec(v: Variant, obj_of: Dictionary) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var dv := v as Dictionary
			if dv.has("__ref"):
				return obj_of.get(dv["__ref"])
			var out := {}
			for k: Variant in dv:
				out[k] = _dec(dv[k], obj_of)
			return out
		TYPE_ARRAY:
			var out := []
			for x: Variant in v:
				out.append(_dec(x, obj_of))
			return out
		_:
			return v
