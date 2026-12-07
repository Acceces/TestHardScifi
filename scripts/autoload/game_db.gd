extends Node
## Loads every data resource at startup and serves them by id.
## Add a new weapon/hull/enemy by dropping a .tres into the matching data folder.

const WEAPON_DIR := "res://data/weapons"
const HULL_DIR := "res://data/hulls"
const ENEMY_DIR := "res://data/enemies"

var weapons: Dictionary = {}
var hulls: Dictionary = {}
var enemies: Dictionary = {}


func _ready() -> void:
	_load_dir(WEAPON_DIR, weapons)
	_load_dir(HULL_DIR, hulls)
	_load_dir(ENEMY_DIR, enemies)
	print("[GameDB] loaded %d weapons, %d hulls, %d enemies" % [weapons.size(), hulls.size(), enemies.size()])


func get_weapon(id: String) -> WeaponDef:
	return weapons.get(id) as WeaponDef


func get_hull(id: String) -> HullDef:
	return hulls.get(id) as HullDef


func get_enemy(id: String) -> EnemyDef:
	return enemies.get(id) as EnemyDef


## Weapons that fit hardpoint `hp` (by size; missiles fit everywhere), by name.
func weapons_for_hardpoint(hp: Dictionary) -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	var sz := WeaponDef.hp_size(hp)
	for w: WeaponDef in weapons.values():
		if w.fits(sz) and not w.hidden:
			out.append(w)
	out.sort_custom(func(a: WeaponDef, b: WeaponDef) -> bool: return a.display_name < b.display_name)
	return out


func _load_dir(path: String, into: Dictionary) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		push_error("[GameDB] cannot open %s" % path)
		return
	for f in dir.get_files():
		# Exported builds list "foo.tres.remap" instead of "foo.tres".
		var file := f.trim_suffix(".remap")
		if not file.ends_with(".tres"):
			continue
		var res: Resource = load(path.path_join(file))
		if res == null or not ("id" in res) or String(res.get("id")).is_empty():
			push_error("[GameDB] bad resource %s" % file)
			continue
		into[String(res.get("id"))] = res
