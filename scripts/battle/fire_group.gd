class_name FireGroup
extends RefCounted
## One player-configurable fire group. Members are hardpoint (mount) ids, so any mount
## can be in several groups, and future utility mounts (flares, jammers) join the same
## way. Each group carries its own key bindings (unbound by default). A loadout starts
## with one group; more can be added up to MAX. See docs/weapon_groups.md.
##
## Trigger levels a group gives its members (WeaponMount.fire_level):
##   2 "forced"  — group key held (hold mode) or latched (toggle mode): fire on any solution
##   1 "auto"    — fire at will: fire only when the targeting computer rates the hit odds good
##   0           — nothing

const MAX := 6

var name := ""
## Fire key and fire-at-will toggle key: {} = unbound, {"key": code} or {"mouse": button}.
var fire_key: Dictionary = {}
var faw_key: Dictionary = {}
var members: Array[String] = []
## false = fires while the key is held; true = a press latches firing on/off.
var trigger_toggle := false
var fire_at_will := false
## false = salvo (members fire together); true = ripple (one member at a time).
var ripple := false
var ripple_interval := 0.3

# runtime
var held := false
var latched := false
var _timer := 0.0
var _next := 0


func active() -> bool:
	return latched if trigger_toggle else held


func level() -> int:
	if active():
		return 2
	return 1 if fire_at_will else 0


func has_member(mount_id: String) -> bool:
	return members.has(mount_id)


func set_member(mount_id: String, on: bool) -> void:
	if on and not members.has(mount_id):
		members.append(mount_id)
	elif not on:
		members.erase(mount_id)


## Ripple bookkeeping: returns the member that may fire next, or "" (called by Ship).
func ripple_pick(dt: float, can_fire: Callable) -> String:
	_timer -= dt
	if _timer > 0.0 or members.is_empty():
		return ""
	for i in members.size():
		var idx := (_next + i) % members.size()
		if can_fire.call(members[idx]):
			_next = (idx + 1) % members.size()
			_timer = ripple_interval
			return members[idx]
	return ""


func to_dict() -> Dictionary:
	return {"name": name, "members": members.duplicate(), "fire_key": fire_key.duplicate(), "faw_key": faw_key.duplicate(), "trigger_toggle": trigger_toggle,
		"fire_at_will": fire_at_will, "ripple": ripple, "ripple_interval": ripple_interval}


static func from_dict(d: Dictionary) -> FireGroup:
	var g := FireGroup.new()
	g.name = String(d.get("name", ""))
	for m in d.get("members", []):
		g.members.append(String(m))
	g.fire_key = (d.get("fire_key", {}) as Dictionary).duplicate()
	g.faw_key = (d.get("faw_key", {}) as Dictionary).duplicate()
	g.trigger_toggle = bool(d.get("trigger_toggle", false))
	g.fire_at_will = bool(d.get("fire_at_will", false))
	g.ripple = bool(d.get("ripple", false))
	g.ripple_interval = float(d.get("ripple_interval", 0.3))
	return g


## Groups from config dicts; never fewer than one (an empty, unbound "Group 1").
static func list_from_dicts(list: Array) -> Array[FireGroup]:
	var out: Array[FireGroup] = []
	for d in list:
		if out.size() < MAX:
			out.append(from_dict(d))
	if out.is_empty():
		out.append(new_group(1))
	return out


static func new_group(number: int) -> FireGroup:
	var g := FireGroup.new()
	g.name = "Group %d" % number
	return g


static func list_to_dicts(groups: Array[FireGroup]) -> Array:
	var out: Array = []
	for g in groups:
		out.append(g.to_dict())
	return out


## Test setup (--autostart only): one group per hardpoint `group` index, named after the
## weapon, bound to LMB, RMB, R, F with fire at will on 6-9. Players start from one
## unbound group instead.
static func defaults(hull: HullDef, loadout: Dictionary) -> Array:
	var fire_keys := [{"mouse": MOUSE_BUTTON_LEFT}, {"mouse": MOUSE_BUTTON_RIGHT}, {"key": KEY_R}, {"key": KEY_F}, {"key": KEY_G}, {"key": KEY_X}]
	var faw_keys := [{"key": KEY_6}, {"key": KEY_7}, {"key": KEY_8}, {"key": KEY_9}, {"key": KEY_0}, {"key": KEY_MINUS}]
	var groups: Array[FireGroup] = []
	for hp: Dictionary in hull.hardpoints:
		var i := clampi(int(hp.get("group", 0)), 0, MAX - 1)
		while groups.size() <= i:
			var g := new_group(groups.size() + 1)
			g.fire_key = fire_keys[groups.size()]
			g.faw_key = faw_keys[groups.size()]
			groups.append(g)
		var hid := String(hp["id"])
		groups[i].members.append(hid)
		var w := GameDB.get_weapon(String(loadout.get(hid, "")))
		if w and groups[i].members.size() == 1:
			groups[i].name = w.display_name
	return list_to_dicts(groups)
