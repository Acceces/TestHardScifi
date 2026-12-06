class_name Battle
extends Node3D
## Root of one combat encounter. Owns ships, projectiles, effects, the camera and the HUD,
## and runs the simulation in a fixed order each frame. See docs/combat.md.
##
## config keys: hull (String), loadout ({hardpoint: weapon}), pd_modes ({hardpoint: bool}),
##              enemies ({enemy_id: count})

signal finished(result: String)

const PLAYER_TEAM := 0
const ENEMY_TEAM := 1
const ENEMY_SPAWN_DISTANCE := 25000.0

var config: Dictionary = {}
var debug_autopilot := false
var debug_log := false
var debug_show_help := false
var debug_groups_faw := false
## Put the sun just off the initial view direction (lens flare checks).
var debug_sun_ahead := false

var ships: Array[Ship] = []
var projectiles: Array[Projectile] = []
var player: Ship
var player_controller: PlayerController
var ai_controllers: Array[AIController] = []
var camera: BattleCamera
var hud: BattleHUD
var dust: DustField
var flares: LensFlares
var sun: DirectionalLight3D
## "" while fighting, then "victory" / "defeat" / "aborted".
var result := ""
var paused := false
var elapsed := 0.0

var _fx_root: Node3D
var _proj_root: Node3D
var _log_timer := 0.0
## Skirmish terrain: one large asteroid between the fleets (config "asteroid": false skips it).
var asteroid: Asteroid


func _ready() -> void:
	_build_environment()
	_fx_root = Node3D.new()
	_fx_root.name = "Effects"
	add_child(_fx_root)
	_proj_root = Node3D.new()
	_proj_root.name = "Projectiles"
	add_child(_proj_root)
	if config.get("asteroid", true):
		asteroid = Asteroid.new()
		asteroid.name = "Asteroid"
		asteroid.setup(2000.0, 7)
		# Just behind and beside the enemy start (they spawn 25-32.5 km out), so it is the
		# backdrop when you first lock on: the telephoto camera only shows what lies near the
		# line of sight to the target (user report 2026-12-06: "cannot find the asteroid").
		asteroid.position = Vector3(1200, -500, -40000)
		add_child(asteroid)
		# Dim cool fill from opposite the sun, on the asteroid's own layer only ("planet
		# shine"): seen from its night side it was black on black (user report 2026-12-06).
		var fill := DirectionalLight3D.new()
		fill.name = "AsteroidFill"
		fill.light_color = Color(0.55, 0.62, 0.78)
		fill.light_energy = 0.45
		fill.light_cull_mask = Asteroid.FILL_LAYER
		fill.shadow_enabled = false
		add_child(fill)
		fill.global_basis = FireControl.look_basis(sun.global_basis.z + Vector3(0, -0.3, 0), Vector3.UP)
	_spawn_player()
	_spawn_enemies()
	camera = BattleCamera.new()
	camera.ship = player
	add_child(camera)
	camera.make_current()
	camera.snap()
	Fx.camera = camera
	if debug_sun_ahead:
		# Light shines along its -Z, so +Z (toward the sun) goes slightly up-right of the view.
		var cb := camera.global_basis
		var to_sun := (-cb.z + cb.x * 0.045 + cb.y * 0.025).normalized()
		sun.global_basis = FireControl.look_basis(-to_sun, Vector3.UP)
	dust = DustField.new()
	dust.follow = player
	add_child(dust)
	flares = LensFlares.new()
	flares.battle = self
	add_child(flares)
	add_child(CameraGrade.new())
	hud = BattleHUD.new()
	hud.battle = self
	hud.show_help = debug_show_help
	add_child(hud)
	if not debug_autopilot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	var dt := minf(delta, 1.0 / 30.0)
	if not paused:
		elapsed += dt
		if player_controller and result == "":
			player_controller.tick(dt)
		for ai in ai_controllers:
			ai.tick(dt)
		for s in ships:
			s.tick(dt)
			if asteroid and s.alive:
				_asteroid_contact(s)
		_update_aps()
		Fx.observer_velocity = player.velocity
		# Two passes so every hit test sees both objects' motion over the same frame.
		var live := projectiles.duplicate()
		for p in live:
			if p.alive:
				p.move(dt)
		for p in live:
			if p.alive:
				p.collide(dt)
		for i in range(projectiles.size() - 1, -1, -1):
			if not projectiles[i].alive:
				projectiles.remove_at(i)
		_check_end()
		if debug_log:
			_debug_log(dt)
	camera.update_camera(dt)
	dust.update_dust()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and result == "":
		paused = not paused
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("confirm") and (paused or result != ""):
		if result == "":
			result = "aborted"
			save_groups()
		get_viewport().set_input_as_handled()
		finished.emit(result)
	elif event.is_action_pressed("help"):
		hud.show_help = not hud.show_help


# ------------------------------------------------------------------ setup

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/starfield.gdshader")
	sky.sky_material = mat
	env.sky = sky
	# Grade (docs/visual_style.md): one hard key light, almost no fill, near-monochrome,
	# high contrast. Colour survives only in emissive accents (radiators, lasers, gunfire).
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.12, 0.12, 0.13)
	env.ambient_light_energy = 0.3
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 0.85
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 40, 0)
	sun.light_energy = 3.2
	sun.light_color = Color(1.0, 0.98, 0.95)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 4000.0
	add_child(sun)


func _spawn_player() -> void:
	var hull := GameDB.get_hull(String(config.get("hull", "harrow")))
	player = Ship.new()
	player.name = "Player"
	player.is_player = true
	player.setup(self, hull, config.get("loadout", hull.default_loadout), config.get("pd_modes", {}), PLAYER_TEAM, hull.display_name)
	add_child(player)
	player.groups = FireGroup.list_from_dicts(config.get("groups", []))
	Controls.apply_groups(player.groups)
	if debug_groups_faw:
		for g in player.groups:
			g.fire_at_will = true
	player.global_position = Vector3.ZERO
	player.desired_basis = player.global_basis
	ships.append(player)
	if debug_autopilot:
		var profile := EnemyDef.new()
		profile.preferred_range = 7500.0
		profile.max_closing = 300.0
		profile.face_target = true
		profile.dodge_chance = 0.5
		ai_controllers.append(AIController.new(self, player, profile))
	else:
		player_controller = PlayerController.new()
		player_controller.battle = self
		player_controller.ship = player
		add_child(player_controller)


func _spawn_enemies() -> void:
	var counts: Dictionary = config.get("enemies", {})
	var n := 0
	for eid: String in counts:
		var def := GameDB.get_enemy(eid)
		if def == null:
			push_warning("Unknown enemy '%s'" % eid)
			continue
		for i in int(counts[eid]):
			n += 1
			var s := Ship.new()
			s.name = "Enemy%d" % n
			s.setup(self, def.hull, def.loadout, def.pd_modes, ENEMY_TEAM, "%s-%d" % [def.display_name.to_upper(), n])
			add_child(s)
			s.global_position = Vector3(randf_range(-4500, 4500), randf_range(-2000, 2000), -ENEMY_SPAWN_DISTANCE - randf_range(0, 7500))
			s.global_basis = FireControl.look_basis(player.global_position - s.global_position, Vector3.UP)
			s.desired_basis = s.global_basis
			ships.append(s)
			ai_controllers.append(AIController.new(self, s, def))
	player.target = nearest_enemy(player)


# ------------------------------------------------------------------ queries

func enemies_of(ship: Ship) -> Array[Ship]:
	var out: Array[Ship] = []
	for s in ships:
		if s.alive and s.team != ship.team:
			out.append(s)
	return out


func nearest_enemy(ship: Ship) -> Ship:
	var best: Ship = null
	var best_d := INF
	for s in enemies_of(ship):
		var d := s.global_position.distance_squared_to(ship.global_position)
		if d < best_d:
			best_d = d
			best = s
	return best


## Closest hostile missile that is homing on `ship`'s team, inside the mount's PD range.
## Interceptor launchers skip missiles that already have an interceptor assigned.
func find_pd_target(ship: Ship, mount: WeaponMount) -> Projectile:
	var best: Projectile = null
	var best_d := mount.def.pd_range
	var use_claims := mount.def.kind == WeaponDef.Kind.MISSILE
	for p in projectiles:
		if not p.alive or not p.is_missile or p.team == ship.team:
			continue
		if not is_instance_valid(p.target) or not (p.target is Ship):
			continue
		if (p.target as Ship).team != ship.team:
			continue
		if use_claims and p.pd_claims >= 1:
			continue
		var d := p.global_position.distance_to(ship.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


func missiles_targeting(ship: Ship) -> int:
	var n := 0
	for p in projectiles:
		if p.alive and p.is_missile and p.target == ship:
			n += 1
	return n


# ------------------------------------------------------------------ APS

## Each ship's APS engages at most one threat per intercept interval: the hostile round
## inside its envelope that will arrive soonest and would actually pass close to the hull.
## Every projectile gets one roll per defending ship. See docs/aps.md.
func _update_aps() -> void:
	for s in ships:
		if not s.aps_ready():
			continue
		var sid := s.get_instance_id()
		var best: Projectile = null
		var best_t := INF
		var threat_radius := s.radius() * 2.0
		for p in projectiles:
			if not p.alive or p.team == s.team or p.def.bypass_aps or p.aps_rolled.has(sid):
				continue
			var rel := p.global_position - s.global_position
			if rel.length() > s.hull.aps_range:
				continue
			var rv := p.velocity - s.velocity
			var t := -rel.dot(rv) / maxf(rv.length_squared(), 0.01)
			if t < 0.0:
				continue
			if p.target != s and (rel + rv * t).length() > threat_radius:
				continue
			if t < best_t:
				best_t = t
				best = p
		if best == null:
			continue
		best.aps_rolled[sid] = true
		var from := s.global_position + (best.global_position - s.global_position).normalized() * s.radius() * 0.5
		var ok := s.aps_try_intercept(best)
		# The hard-kill burst: a short pale dash arriving at the threat (capped at ~60 px on
		# screen, so a 1.8 km intercept doesn't draw a screen-wide line).
		var tip := best.global_position
		var back := (from - tip)
		var dash := minf(back.length(), Fx.pixel_world(tip) * 60.0)
		var tail := tip + back.normalized() * dash if back.length() > 0.01 else from
		spawn_beam(tail, tip, Color(1.0, 0.85, 0.8) if ok else Color(0.6, 0.6, 0.6), Fx.screen_width(0.1, tip), 0.07, 1.6)
		if ok:
			best.destroy_intercepted()


# ------------------------------------------------------------------ end conditions

func _check_end() -> void:
	if result != "":
		return
	if not player.alive:
		_end("defeat")
		return
	# No retreat: burning away no longer ends the battle (removed 2026-12-06, user request).
	if enemies_of(player).is_empty():
		_end("victory")


func _end(r: String) -> void:
	if player:
		player.thrust_input = Vector3.ZERO
	result = r
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for s in ships:
		if s.is_player:
			for g in s.groups:
				g.held = false
				g.latched = false
			s.main_drive = false
	save_groups()
	print("[Battle] ended: %s after %.1fs" % [r, elapsed])


## Writes the player's (possibly edited mid-battle) groups back into the shared config,
## so the next battle and the loadout screen keep them.
func save_groups() -> void:
	config["groups"] = FireGroup.list_to_dicts(player.groups)


# ------------------------------------------------------------------ spawning & events

func spawn_projectile(def: WeaponDef, source: Ship, pos: Vector3, vel: Vector3, target: Object) -> Projectile:
	var p := Projectile.new()
	p.setup(self, def, source, vel, target)
	_proj_root.add_child(p)
	p.global_position = pos
	p.prev_position = pos
	p.orient_now()
	projectiles.append(p)
	return p


## Muzzle fire: a pinpoint flash and a few short warm sparks thrown out along the shot.
func on_weapon_fired(mount: WeaponMount) -> void:
	var m := mount.muzzle()
	var v := mount.ship.velocity
	var px := Fx.pixel_world(m)
	match mount.def.kind:
		WeaponDef.Kind.MISSILE:
			spawn_flash(m, Color(1.0, 0.95, 0.85), maxf(0.4, px * 1.5), 0.08, 3.0, v)
		WeaponDef.Kind.LASER:
			pass
		_:
			if mount.def.charge_time > 0.0:
				# Railgun: a hard white flash and a spray of hot fragments off the rails.
				spawn_flash(m, mount.def.tracer_color, maxf(0.8, px * 2.0), 0.06, 6.0, v)
				spawn_debris(m, v, mount.aim_dir, 14, Vector2(60, 160), 18.0, Vector2(0.15, 0.4), Color(1.0, 0.75, 0.45), 4.0, 0.12, false)
				add_flare(m, mount.def.tracer_color, 0.9, 0.2, v)
				if mount.ship == player:
					camera.add_shake(0.35)
			else:
				spawn_flash(m, Color(1.0, 0.7, 0.35), maxf(0.25, px * 1.2), 0.04, 4.0, v)
				spawn_debris(m, v, mount.aim_dir, 3, Vector2(40, 110), 25.0, Vector2(0.08, 0.2), Color(1.0, 0.65, 0.3), 4.0, 0.08, false)


func on_ship_hit(ship: Ship, amount: float, at: Vector3) -> void:
	if ship == player:
		camera.add_shake(clampf(amount / 50.0, 0.04, 0.6))


## A round striking a hull: a pinpoint flash, a cone of white fragment glints streaming on
## along the round's path, and a few warm sparks.
func spawn_impact(pos: Vector3, def: WeaponDef, round_vel := Vector3.ZERO, target_vel := Vector3.ZERO) -> void:
	var px := Fx.pixel_world(pos)
	spawn_flash(pos, Color(1.0, 0.92, 0.8), maxf(clampf(def.damage * 0.015, 0.25, 1.2), px * 1.5), 0.06, 5.0, target_vel)
	var rel := round_vel - target_vel
	var dir := rel.normalized() if rel.length_squared() > 1.0 else Vector3.ZERO
	# A small lens flare at the impact, riding with the target (bigger hits flare more).
	add_flare(pos, Color(1.0, 0.9, 0.75), clampf(def.damage / 70.0, 0.25, 0.8), 0.25, target_vel)
	var n := clampi(int(def.damage * 0.5), 6, 40)
	spawn_debris(pos, target_vel, dir, n, Vector2(15, 60), 35.0, Vector2(1.0, 2.5), Color(1, 1, 1), 2.5, 0.12, true)
	spawn_debris(pos, target_vel, -dir if dir != Vector3.ZERO else dir, 4, Vector2(20, 70), 60.0, Vector2(0.1, 0.3), Color(1.0, 0.65, 0.3), 4.0, 0.08, false)


## Fragment glints (twinkle = true) or sparks (twinkle = false). See Fx.Debris.
func spawn_debris(pos: Vector3, base_vel: Vector3, dir: Vector3, n: int, speed: Vector2, cone_deg: float,
		life: Vector2, color: Color, energy: float, size: float, twinkle: bool) -> void:
	var d := Fx.Debris.new()
	d.twinkle = twinkle
	d.setup(pos, base_vel, dir, n, speed, cone_deg, life, color, energy, size)
	_fx_root.add_child(d)


func spawn_flash(pos: Vector3, color: Color, radius: float, life := 0.25, energy := 5.0, vel := Vector3.ZERO) -> void:
	var f := Fx.FxFade.new()
	f.mesh = Fx.make_sphere_mesh()
	f.base_color = Color(color.r * energy, color.g * energy, color.b * energy)
	f.mat = Fx.new_glow_material(color, energy)
	f.material_override = f.mat
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.life = life
	f.grow = 0.6
	f.base_scale = Vector3.ONE * radius
	f.velocity = vel
	_fx_root.add_child(f)
	f.global_position = pos
	f.scale = f.base_scale


## A short-lived lens flare source (explosions, railgun discharges). See LensFlares.
func add_flare(pos: Vector3, color: Color, strength: float, life: float, vel := Vector3.ZERO) -> void:
	if flares:
		flares.add_transient(pos, color, strength, life, vel)


## Lens flare where a round or missile is shot down (APS, PD fire, flak). Bright enough to
## read as a kill at any range (the earlier 0.2-0.3 flares went unnoticed; 2026-12-06).
func add_kill_flare(pos: Vector3, vel: Vector3, missile: bool, color := Color(1.0, 0.9, 0.75)) -> void:
	add_flare(pos, color, 1.0 if missile else 0.65, 0.4 if missile else 0.3, vel)


## Ships can't pass through the asteroid: pushed back out to the surface, the inward
## velocity removed, and damage for anything harder than a gentle touch.
func _asteroid_contact(s: Ship) -> void:
	var margin := s.radius() * 0.6
	if not asteroid.contains(s.global_position, margin):
		return
	var n := asteroid.outward(s.global_position)
	# Step out along the normal until clear.
	var p := s.global_position
	for _i in 40:
		if not asteroid.contains(p, margin):
			break
		p += n * 20.0
	s.global_position = p
	var vn := s.velocity.dot(n)
	if vn < 0.0:
		s.velocity -= n * vn * 1.15   # a slight bounce
		if -vn > 40.0:
			s.take_damage((-vn - 40.0) * 0.08, p - n * margin)
			spawn_debris(p - n * margin, Vector3.ZERO, n, 25, Vector2(5, 60), 70.0, Vector2(1.0, 3.0), Color(0.8, 0.75, 0.7), 1.5, 0.3, true)


## Adds a tumbling chunk of a destroyed ship (Ship._break_apart).
func add_wreck(w: Wreck) -> void:
	_fx_root.add_child(w)


## A ship's death blast (made violent 2026-12-06): blinding flash and flare, a fireball, a
## fast shell of white-hot fragments and sparks, then a slower glinting cloud. Everything moves
## with the dying ship's velocity so it doesn't get left behind at km/s.
func spawn_explosion(pos: Vector3, radius: float, vel := Vector3.ZERO) -> void:
	add_flare(pos, Color(1.0, 0.9, 0.8), clampf(radius / 15.0, 1.0, 2.6), 0.9, vel)
	spawn_flash(pos, Color(1.0, 0.97, 0.9), radius * 1.1, 0.35, 16.0, vel)
	spawn_flash(pos, Color(1.0, 0.6, 0.25), radius * 0.7, 1.1, 6.0, vel)
	spawn_flash(pos, Color(1.0, 0.35, 0.1), radius * 0.45, 1.8, 3.0, vel)
	# Fast fragment shell, sparks, then the slow glint cloud.
	spawn_debris(pos, vel, Vector3.ZERO, 120, Vector2(150, 450), 180.0, Vector2(0.6, 1.6), Color(1.0, 0.85, 0.6), 6.0, 0.35, false)
	spawn_debris(pos, vel, Vector3.ZERO, 80, Vector2(60, 260), 180.0, Vector2(0.5, 1.4), Color(1.0, 0.5, 0.2), 5.0, 0.25, false)
	spawn_debris(pos, vel, Vector3.ZERO, 220, Vector2(10, 110), 180.0, Vector2(3.0, 7.0), Color(1, 1, 1), 2.5, 0.25, true)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.4)
	l.omni_range = radius * 10.0
	_fx_root.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	l.light_energy = 24.0
	tw.tween_property(l, "light_energy", 0.0, 1.6)
	tw.tween_callback(l.queue_free)
	if camera:
		var d := pos.distance_to(player.global_position)
		camera.add_shake(clampf(1.0 - d / 30000.0, 0.15, 0.7))


## A smaller blast on a wreck chunk (fuel/ammo cooking off) a moment after the kill.
func spawn_secondary(pos: Vector3, vel: Vector3, radius: float) -> void:
	add_flare(pos, Color(1.0, 0.75, 0.5), clampf(radius / 20.0, 0.5, 1.2), 0.5, vel)
	spawn_flash(pos, Color(1.0, 0.85, 0.6), radius, 0.25, 10.0, vel)
	spawn_flash(pos, Color(1.0, 0.45, 0.15), radius * 0.6, 0.7, 4.0, vel)
	spawn_debris(pos, vel, Vector3.ZERO, 50, Vector2(60, 220), 180.0, Vector2(0.4, 1.1), Color(1.0, 0.6, 0.25), 5.0, 0.25, false)
	if camera and pos.distance_to(player.global_position) < 15000.0:
		camera.add_shake(0.12)


func spawn_beam(a: Vector3, b: Vector3, color: Color, width: float, life: float, energy := 4.0) -> void:
	var f := Fx.FxFade.new()
	f.mesh = Fx.make_beam_mesh()
	f.base_color = Color(color.r * energy, color.g * energy, color.b * energy)
	f.mat = Fx.new_glow_material(color, energy)
	f.material_override = f.mat
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.life = life
	f.grow = 0.0
	f.layers = Fx.LAYER_NO_TELESCOPE
	_fx_root.add_child(f)
	f.global_transform = Fx.beam_transform(a, b, width)
	var s := f.transform.basis.get_scale()
	f.base_scale = s


## A persistent beam mesh (lasers). The caller positions it with Fx.beam_transform.
func make_beam(color: Color, energy: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Fx.make_beam_mesh()
	mi.material_override = Fx.glow_material(color, energy)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = Fx.LAYER_NO_TELESCOPE
	_fx_root.add_child(mi)
	return mi


func _debug_log(dt: float) -> void:
	_log_timer -= dt
	if _log_timer > 0.0:
		return
	_log_timer = 2.0
	var parts: Array[String] = []
	for s in ships:
		parts.append("%s[%s] I%.0f A%.0f R%.0f H%.0f P%.0f d%.0f" % [s.display_name, "ok" if s.alive else "X", s.integrity, s.aps, s.aps_reserve, s.heat, s.propellant, s.global_position.distance_to(player.global_position)])
	print("[t=%.0f] proj=%d  %s" % [elapsed, projectiles.size(), " | ".join(parts)])
