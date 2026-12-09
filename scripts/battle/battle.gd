class_name Battle
extends Node3D
## Root of one combat encounter. Owns ships, projectiles, effects, the camera and the HUD,
## and runs the simulation in a fixed order each frame. See docs/combat.md.
##
## config keys: hull (String), loadout ({hardpoint: weapon}), pd_modes ({hardpoint: bool}),
##              enemies ({enemy_id: count})

signal finished(result: String)
## After the battle, R: watch the replay of this battle (Main starts it). Also used to restart.
signal replay_requested(data: ReplayData)

const PLAYER_TEAM := 0
const ENEMY_TEAM := 1
## Duels (docs/duels.md): one opponent starts 16-22 km out (was 25-32.5 km for group fights).
## Duels start just outside weapons range (2026-12-07): the opponent spawns this far beyond the
## longer of the two ships' engagement ranges (WeaponMount.engage_range), at least 6% beyond.
const SPAWN_MARGIN := 2000.0
## Fallback distance when neither ship carries an auto-firing weapon.
const ENEMY_SPAWN_DISTANCE := 16000.0

var config: Dictionary = {}
var debug_autopilot := false
## Debug (--flee, with --autopilot): the player ship burns straight away from its target at
## full thrust, to test that missiles run a fleeing ship down.
var debug_flee := false
var debug_log := false
## --perf: print frame-time stats every 2 s (docs/debugging.md, performance).
var debug_perf := false
var _perf := {"t": 0.0, "n": 0, "sum": 0.0, "max": 0.0, "sim": 0.0, "simmax": 0.0, "peakp": 0, "peakd": 0}
var debug_show_help := false
## Put the sun just off the initial view direction (lens flare checks).
var debug_sun_ahead := false

var ships: Array[Ship] = []
var projectiles: Array[Projectile] = []
## The missiles among `projectiles` (interceptors included), same order: PD rounds and the PD /
## AI scans loop over these instead of every gun round (performance, 2026-12-09).
var missiles: Array[Projectile] = []
## Decoy flares in flight (Flares ability).
var decoys: Array[Decoy] = []
## Replay technical mode overlay (replays only).
## The simulation's random generator (seeded per battle; saved in rewind snapshots).
static var rng := RandomNumberGenerator.new()
var tech: TechView
## Sound (docs/audio.md): presentation only, heard from view().
var audio: BattleAudio
## The world environment (TechView's schematic mode swaps the background).
var world_env: Environment
## Shows the post-processing preset name on F2 (world_env carries the PostFx grade).
var grade: CameraGrade
## `finished` was emitted (leaving for the menu): ignore further Enter presses while the
## screen transition plays.
var _left := false
var player: Ship
## Whose point of view the HUD, telescope and camera effects show: the player, or in a replay the
## ship the camera follows. Visual only; the simulation never reads it.
var view_ship: Ship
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
## Fight statistics per team (docs/duels.md, printed by print_summary): shots / hits / damage
## per weapon id, and missiles / rounds its point defense shot down.
var stats := {}

## Replays (docs/replay.md). Every battle is seeded and records itself into `recording`; a battle
## with `replay` set re-simulates a recording instead of reading the player's input.
var seed_value := 0
var recording: ReplayData
var replay: ReplayData
var replay_speed := 1.0
var replay_paused := false
## Debug (--replay-test): run the replay as fast as possible and report whether it matches.
var replay_check := false
const REPLAY_SPEEDS := [0.25, 0.5, 1.0, 2.0, 4.0, 8.0]
## True while rewinding (sound is muted meanwhile).
var seeking := false
## Replay rewind (user, 2026-12-08, docs/replay.md): a whole-simulation snapshot every
## SNAP_EVERY s of battle time (SimSnapshot); holding left walks back through them (2x -> 8x),
## releasing plays on from there. index -> snapshot.
const SNAP_EVERY := 0.5
var _snaps: Dictionary = {}
var _rw_hold := 0.0
## Battle time shown while rewinding (-1 = not rewinding); rewind_speed for the HUD (0 = off).
var _rw_t := -1.0
var rewind_speed := 0.0
## Smooth rewind (2026-12-09, user: "as smooth as the fast forward"): the shown state is the
## nearest snapshot at or after _rw_t (the "base", taken at _rw_base_t), with every ship,
## projectile and flare carried back along its velocity and acceleration by the difference
## (visual only: on release the snapshot at or before _rw_t is restored and the replay catches up
## to _rw_t in budgeted steps, _catchup_t). Base entries: [node, position, velocity, accel,
## basis, angular velocity, age].
var _rw_base: Array = []
var _rw_base_t := -1.0
var _catchup_t := -1.0
const CATCHUP_BUDGET_MS := 25.0
## Next projectile serial number (Projectile.uid; saved in snapshots).
var _next_uid := 0
## Debug (--rewind-test): replay to the end, rewind to the middle, replay to the end again; both
## ends must MATCH the recording.
var debug_rewind_test := false
var _rewind_test_done := false
## Hold-right fast-forward: top speed, and how long the key has been held.
const REPLAY_FF_MAX := 8.0
var _ff_hold := 0.0
## Seconds recorded after the result, so the replay shows the kill / wreck.
const RECORD_AFTER_END := 4.0
var _replay_i := 0
var _replay_acc := 0.0
var _replay_done := false
var _recording_done := false
var _end_time := -1.0
## Debug: record per-step fingerprints (set for --replay-test).
var debug_record_checks := false
var _diverged := false


func _ready() -> void:
	# Before every effect node each frame, so they read this frame's Fx.frame_dt.
	process_priority = -100
	# Seed gameplay randomness first: spawns, loadout variants and AI seeds depend on it.
	if replay:
		config = replay.config.duplicate(true)
		seed_value = replay.seed_value
		debug_autopilot = false
	else:
		seed_value = int(config.get("seed", randi()))
		recording = ReplayData.new()
		recording.config = config.duplicate(true)
		recording.seed_value = seed_value
	# Gameplay randomness uses this generator (its state can be saved: replay rewind snapshots,
	# 2026-12-08); it used to be Godot's global one, whose state can't be read.
	rng.seed = seed_value
	seed(seed_value)
	Fx.vrng.seed = seed_value ^ 0x5bd1e995
	_build_environment()
	_fx_root = Node3D.new()
	_fx_root.name = "Effects"
	add_child(_fx_root)
	_proj_root = Node3D.new()
	_proj_root.name = "Projectiles"
	add_child(_proj_root)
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
	grade = CameraGrade.new()
	add_child(grade)
	PostFx.apply(world_env)
	audio = BattleAudio.new()
	audio.battle = self
	add_child(audio)
	if replay:
		# Technical mode (V): the Tacview-like analysis overlay (docs/replay.md).
		tech = TechView.new()
		tech.battle = self
		add_child(tech)
	hud = BattleHUD.new()
	hud.battle = self
	hud.show_help = debug_show_help
	add_child(hud)
	if not debug_autopilot and not replay_check:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	Projectile.clear_shared()


func _process(delta: float) -> void:
	var dt := minf(delta, 1.0 / 30.0)
	# Effects advance by the simulation time stepped this frame (Fx.frame_dt, summed in
	# _sim_step); this node processes before them (process_priority, _ready).
	Fx.frame_dt = 0.0
	var t0 := Time.get_ticks_usec()
	if replay:
		_replay_process(delta)
	elif not paused:
		_sim_step(dt)
	if debug_perf:
		_perf_frame(delta, float(Time.get_ticks_usec() - t0) / 1000.0)
	Fx.observer_velocity = view().velocity
	camera.update_camera(dt)
	_fit_shadow_splits()
	dust.follow = view()
	dust.update_dust()


## The ship whose point of view is shown (see view_ship).
func view() -> Ship:
	return view_ship if view_ship != null and is_instance_valid(view_ship) else player


## Play the recording back: whole recorded steps, as many as the playback speed allows.
func _replay_process(delta: float) -> void:
	# Hold right: fast-forward, ramping 2x -> 8x over ~1 s; release: 1x (user, 2026-12-08: the
	# 10 s skip froze while it simulated). Steps still run frame by frame, so nothing freezes.
	if not replay_check:
		if Input.is_action_pressed("replay_faster"):
			_ff_hold += delta
			replay_speed = lerpf(2.0, REPLAY_FF_MAX, clampf(_ff_hold, 0.0, 1.0))
		else:
			_ff_hold = 0.0
			replay_speed = 1.0
	var snapping := not replay_check or debug_rewind_test
	if snapping and _snaps.is_empty():
		_snaps[0] = SimSnapshot.capture(self)
	# Hold left: rewind through the snapshots, 2x -> 8x; release: play on from there.
	if not replay_check:
		if Input.is_action_pressed("replay_slower"):
			_rewind(delta)
			return
		if _rw_t >= 0.0:
			_end_rewind()
		if _catchup_t >= 0.0:
			_catch_up()
			return
	if replay_paused or _replay_done:
		return
	_replay_acc += delta * (1.0e6 if replay_check else replay_speed)
	var steps := 0
	while _replay_i < replay.dts.size() and _replay_acc >= replay.dts[_replay_i]:
		_replay_acc -= replay.dts[_replay_i]
		_sim_step(replay.dts[_replay_i])
		if snapping:
			var idx := int(floor(elapsed / SNAP_EVERY + 1e-6))
			if not _snaps.has(idx):
				_snaps[idx] = SimSnapshot.capture(self)
		steps += 1
		if steps > (100000 if replay_check else 600):
			break
	if _replay_i >= replay.dts.size():
		_replay_done = true
		var ok := _snapshot() == replay.end_snapshot
		print("[Replay] finished at %.1fs: %s" % [elapsed, "MATCH" if ok else "MISMATCH\n  recorded: %s\n  replayed: %s" % [replay.end_snapshot, _snapshot()]])
		if debug_rewind_test and not _rewind_test_done:
			# Rewind to the middle and play to the end again: must MATCH too.
			_rewind_test_done = true
			var mid: int = _snaps.keys()[_snaps.size() / 2]
			SimSnapshot.restore(self, _snaps[mid])
			print("[Replay] rewind test: restored the snapshot at %.1fs, playing on" % elapsed)
			return
		if replay_check:
			get_tree().quit()


## One frame of rewinding: move the shown time back and show it (see _rw_base).
func _rewind(delta: float) -> void:
	seeking = true
	_catchup_t = -1.0
	_rw_hold += delta
	rewind_speed = lerpf(2.0, REPLAY_FF_MAX, clampf(_rw_hold, 0.0, 1.0))
	if _rw_t < 0.0:
		_rw_t = elapsed
		_rw_base_t = elapsed
		_capture_rw_base()
	_rw_t = maxf(_rw_t - delta * rewind_speed, 0.0)
	# The nearest snapshot at or after the shown time, if closer than the current base.
	var idx := int(floor(_rw_t / SNAP_EVERY))
	for k in range(idx, idx + 3):
		if not _snaps.has(k):
			continue
		var t: float = _snaps[k]["t"]
		if t + 1e-6 < _rw_t:
			continue
		if t < _rw_base_t - 1e-6:
			SimSnapshot.restore(self, _snaps[k])
			_rw_base_t = t
			_capture_rw_base()
		break
	_show_rewound(_rw_base_t - _rw_t)


func _capture_rw_base() -> void:
	_rw_base.clear()
	for s in ships:
		_rw_base.append([s, s.global_position, s.velocity, s.last_accel, s.global_basis, s.angular_velocity, INF])
	for p in projectiles:
		if p.alive:
			_rw_base.append([p, p.global_position, p.velocity, p.accel if p.thrusting else Vector3.ZERO, p.global_basis, Vector3.ZERO, p.age])
	for d in decoys:
		if is_instance_valid(d) and d.alive:
			_rw_base.append([d, d.global_position, d.velocity, Vector3.ZERO, d.global_basis, Vector3.ZERO, d.age])


## Place everything `back` seconds before the base state (constant-acceleration motion; ships
## also turn back by their angular velocity). Things launched after that moment are hidden.
func _show_rewound(back: float) -> void:
	elapsed = _rw_t
	for e: Array in _rw_base:
		var n: Node3D = e[0]
		if not is_instance_valid(n):
			continue
		var pos: Vector3 = e[1] - (e[2] as Vector3) * back + (e[3] as Vector3) * (0.5 * back * back)
		var w: Vector3 = e[5]
		var b: Basis = e[4]
		if w.length_squared() > 1e-8:
			b = Basis(w.normalized(), -w.length() * back) * b
		n.global_transform = Transform3D(b, pos)
		var age: float = e[6]
		if age != INF:
			n.visible = age - back >= 0.0
			if n is Decoy:
				(n as Decoy).age = maxf(age - back, 0.0)
		if n is Projectile:
			(n as Projectile).orient_now()


## Rewind released: go to the snapshot at or before the shown time, then catch up to it.
func _end_rewind() -> void:
	var target := _rw_t
	_rw_t = -1.0
	_rw_hold = 0.0
	rewind_speed = 0.0
	_rw_base.clear()
	var idx := int(floor(target / SNAP_EVERY))
	while idx > 0 and (not _snaps.has(idx) or float(_snaps[idx]["t"]) > target + 1e-6):
		idx -= 1
	if _snaps.has(idx):
		SimSnapshot.restore(self, _snaps[idx])
	_catchup_t = target
	seeking = true


## Step the replay up to _catchup_t, CATCHUP_BUDGET_MS of work per frame.
func _catch_up() -> void:
	var t0 := Time.get_ticks_usec()
	while _replay_i < replay.dts.size() and elapsed + replay.dts[_replay_i] <= _catchup_t + 1e-6:
		_sim_step(replay.dts[_replay_i])
		var idx := int(floor(elapsed / SNAP_EVERY + 1e-6))
		if not _snaps.has(idx):
			_snaps[idx] = SimSnapshot.capture(self)
		if Time.get_ticks_usec() - t0 > CATCHUP_BUDGET_MS * 1000.0:
			return
	_catchup_t = -1.0
	_replay_acc = 0.0
	seeking = false


## One simulation step. Player controls come from the controller, or from the recording in a
## replay; everything else is the same deterministic code either way.
func _sim_step(dt: float) -> void:
	elapsed += dt
	Fx.frame_dt += dt
	if replay:
		_apply_player_frame(replay.frames[_replay_i])
		_replay_i += 1
	elif player_controller and result == "":
		player_controller.tick(dt)
	for ai in ai_controllers:
		ai.tick(dt)
	if debug_flee and not replay and player.alive and player.target and player.target.alive:
		var away := (player.global_position - player.target.global_position).normalized()
		player.desired_basis = FireControl.look_basis(away, player.global_basis.y)
		player.main_drive = player.forward().dot(away) > 0.95
		player.throttle_cap = 1.0
	if recording and not _recording_done:
		recording.dts.append(dt)
		recording.frames.append(_capture_player_frame())
	for s in ships:
		s.tick(dt)
	for d in decoys:
		d.step(dt)
	for i in range(decoys.size() - 1, -1, -1):
		if not decoys[i].alive:
			decoys.remove_at(i)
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
	for i in range(missiles.size() - 1, -1, -1):
		if not missiles[i].alive:
			missiles.remove_at(i)
	_check_end()
	if debug_log:
		_debug_log(dt)
	if replay_check or (recording and not _recording_done and debug_record_checks):
		var fp := _step_fingerprint()
		if recording and not _recording_done:
			recording.checks.append(fp)
		elif replay_check and _replay_i - 1 < replay.checks.size() and not _diverged:
			var want: Array = replay.checks[_replay_i - 1]
			if str(want) != str(fp):
				_diverged = true
				print("[Replay] DIVERGED at step %d (t=%.3f)\n  recorded: %s\n  replayed: %s" % [_replay_i - 1, elapsed, str(want), str(fp)])
	if recording and not _recording_done and _end_time >= 0.0 and elapsed - _end_time >= RECORD_AFTER_END:
		_finish_recording()


func _unhandled_input(event: InputEvent) -> void:
	# Post-processing preset (experiment, 2026-12-09): F2 next, Shift+F2 previous.
	if event.is_action_pressed("post_fx"):
		var shift := event is InputEventKey and (event as InputEventKey).shift_pressed
		var p := PostFx.cycle(-1 if shift else 1)
		PostFx.apply(world_env)
		if grade:
			grade.show_name("POST  %d / %d   %s" % [PostFx.index + 1, PostFx.PRESETS.size(), String(p["name"]).to_upper()])
		get_viewport().set_input_as_handled()
		return
	if replay:
		_replay_input(event)
		return
	if event.is_action_pressed("watch_replay") and result != "" and recording:
		get_viewport().set_input_as_handled()
		watch_replay()
		return
	if event.is_action_pressed("pause") and result == "":
		get_viewport().set_input_as_handled()
		toggle_pause()
	elif event.is_action_pressed("confirm") and (paused or result != ""):
		get_viewport().set_input_as_handled()
		leave()
	elif event.is_action_pressed("help"):
		hud.show_help = not hud.show_help


## End / pause panel actions (keys R, Esc, Enter, or its buttons; battle_hud.gd).
func watch_replay() -> void:
	if result == "" or recording == null:
		return
	_finish_recording()
	replay_requested.emit(recording)


func toggle_pause() -> void:
	if result != "":
		return
	paused = not paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED


## Abort (paused) or return to setup (ended).
func leave() -> void:
	if result == "":
		result = "aborted"
	if not _left:
		_left = true
		finished.emit(result)


# ------------------------------------------------------------------ replay

func _capture_player_frame() -> Array:
	var p := player
	return [p.main_drive, p.throttle_cap, p.thrust_input, p.desired_basis,
		p.tracking, ships.find(p.target), p.aim_local,
		[p.ai_fire_all, p.ai_min_odds, p.ai_railgun_min_odds],
		p.ability_requests.duplicate(), p.manual_fire]


func _apply_player_frame(f: Array) -> void:
	var p := player
	p.main_drive = f[0]
	p.throttle_cap = f[1]
	p.thrust_input = f[2]
	p.desired_basis = f[3]
	p.tracking = f[4]
	var ti: int = f[5]
	p.target = ships[ti] if ti >= 0 and ti < ships.size() else null
	p.aim_local = f[6]
	var a: Array = f[7]
	p.ai_fire_all = a[0]
	p.ai_min_odds = a[1]
	p.ai_railgun_min_odds = a[2]
	p.ability_requests.assign(f[8])
	p.manual_fire = f[9]


func _step_fingerprint() -> Array:
	var out: Array = [projectiles.size()]
	for s in ships:
		out.append([s.display_name, snappedf(s.integrity, 0.001), s.global_position.snapped(Vector3.ONE * 0.01), s.velocity.snapped(Vector3.ONE * 0.01), s.main_drive, s.thrust_input.snapped(Vector3.ONE * 0.001), s.desired_basis.get_rotation_quaternion()])
	return out


## State fingerprint (positions to 0.1 m, Integrity to 0.01) for the replay self-check.
func _snapshot() -> String:
	var parts: Array[String] = ["t%.3f" % elapsed, result]
	for s in ships:
		var q := s.global_position
		parts.append("%s:%.2f:%.1f,%.1f,%.1f" % [s.display_name, s.integrity, q.x, q.y, q.z])
	return "|".join(parts)


func _finish_recording() -> void:
	if recording == null or _recording_done:
		return
	_recording_done = true
	recording.result = result
	recording.end_snapshot = _snapshot()


func _replay_input(event: InputEvent) -> void:
	var handled := true
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and camera.freecam:
		camera.freecam_look(event.relative)
	elif event is InputEventMouseMotion and camera.free_mode:
		camera.free_rotate(event.relative)
	elif event.is_action_pressed("replay_freecam"):
		camera.set_freecam(not camera.freecam)
	elif event.is_action_pressed("replay_tech") and tech:
		tech.set_mode((tech.mode + 1) % 3)
	elif event.is_action_pressed("replay_pause"):
		replay_paused = not replay_paused
	elif event.is_action_pressed("replay_faster"):
		pass  # held: fast-forward (_replay_process reads the key, 2026-12-08)
	elif event.is_action_pressed("replay_slower"):
		pass  # held: rewind (_replay_process reads the key, 2026-12-08)
	elif event.is_action_pressed("replay_focus"):
		# Switch the point of view: camera, HUD and telescope all follow the next ship.
		var i := ships.find(view())
		view_ship = ships[(i + 1) % ships.size()]
		camera.set_view_ship(view_ship)
	elif event.is_action_pressed("camera_mode"):
		camera.set_free_mode(not camera.free_mode)
	elif event.is_action_pressed("zoom_in"):
		if camera.freecam and Input.is_action_pressed("marker_mode"):
			camera.freecam_zoom_fov(0.88)  # Alt + wheel: field of view (2026-12-09, user)
		elif camera.freecam:
			camera.freecam_zoom(1.0 / 1.25)
		elif camera.free_mode:
			camera.zoom_fov(0.88)
		else:
			camera.zoom(0.88)
	elif event.is_action_pressed("zoom_out"):
		if camera.freecam and Input.is_action_pressed("marker_mode"):
			camera.freecam_zoom_fov(1.0 / 0.88)
		elif camera.freecam:
			camera.freecam_zoom(1.25)
		elif camera.free_mode:
			camera.zoom_fov(1.0 / 0.88)
		else:
			camera.zoom(1.0 / 0.88)
	elif event.is_action_pressed("replay_restart"):
		replay_requested.emit(replay)
	elif event.is_action_pressed("pause") or event.is_action_pressed("confirm"):
		if not _left:
			_left = true
			finished.emit("replay")
	elif event.is_action_pressed("help"):
		hud.show_help = not hud.show_help
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ setup

func _build_environment() -> void:
	var env := Environment.new()
	world_env = env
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
	# Sharp shadows (2026-12-09, user): Godot's default soft filtering (hard / very-low filtering
	# showed shimmering acne the bias didn't cure, so the softening is back), an 8192 shadow map, a point-like sun, and four splits fitted
	# around the ship being watched every frame (_fit_shadow_splits; these are only the start).
	sun.light_angular_distance = 0.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.05
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.5
	sun.directional_shadow_blend_splits = false
	# Bias up from the defaults (0.1 / 1.0): with hard filtering the hull shadowed itself in fine
	# dot bands that shimmered as the ship moved (shadow acne, user 2026-12-09).
	sun.shadow_bias = 0.3
	sun.shadow_normal_bias = 2.0
	add_child(sun)


## Shadow detail where the watched ship is (2026-12-09, user: shadows flickered): the lock camera
## looks through a 6.5° lens from 250-2,500 m, so a split starting at the camera put the ship in a
## coarse band (texels ~0.2-0.4 m: shadow acne that shimmered). Split 1 runs up to just before the
## ship, split 2 is a 300 m slab around it (nearly all the detail), 3 and 4 a little beyond. The
## distance is rounded to 25 m so the splits don't move every frame (that shimmers too).
const SHADOW_SLAB := 150.0
func _fit_shadow_splits() -> void:
	if sun == null or camera == null:
		return
	var v := view()
	var d := 650.0
	if v != null and is_instance_valid(v):
		d = camera.global_position.distance_to(v.global_position)
	d = maxf(snappedf(d, 25.0), SHADOW_SLAB + 25.0)
	var far := d + SHADOW_SLAB * 4.0
	sun.directional_shadow_max_distance = far
	sun.directional_shadow_split_1 = (d - SHADOW_SLAB) / far
	sun.directional_shadow_split_2 = (d + SHADOW_SLAB) / far
	sun.directional_shadow_split_3 = (d + SHADOW_SLAB * 2.0) / far


func _spawn_player() -> void:
	var hull := GameDB.get_hull(String(config.get("hull", "harrow")))
	player = Ship.new()
	player.name = "Player"
	player.is_player = true
	player.setup(self, hull, config.get("loadout", hull.default_loadout), config.get("pd_modes", {}), PLAYER_TEAM, hull.display_name, Ship.module_list(hull, config.get("modules", {})))
	add_child(player)
	player.auto_fire = true
	player.abilities = Ability.list_for(hull, config.get("abilities", {}))
	player.global_position = Vector3.ZERO
	player.desired_basis = player.global_basis
	ships.append(player)
	if replay:
		pass  # controls come from the recording
	elif debug_autopilot:
		# The "average pilot" profile stands in for a player in tests (docs/duels.md).
		ai_controllers.append(AIController.new(self, player, load("res://data/pilots/average.tres") as PilotProfile))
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
			# Own RNG for the kit roll (EnemyDef.roll_kit): same seed, same kit in a replay.
			var kit_rng := RandomNumberGenerator.new()
			kit_rng.seed = hash([seed_value, "kit", n])
			var kit := def.roll_kit(kit_rng)
			var label := "%s-%d" % [def.display_name.to_upper(), n]
			s.setup(self, def.hull, kit["loadout"], kit["pd_modes"], ENEMY_TEAM, label, Ship.module_list(def.hull, kit["modules"]))
			s.abilities = Ability.list_for(def.hull, kit["abilities"])
			if def.randomized:
				print("[Battle] %s kit: %s | PD %s | abilities %s | modules %s" % [label, str(kit["loadout"]), str(kit["pd_modes"]), str(kit["abilities"]), str(kit["modules"])])
			add_child(s)
			var reach := maxf(_engage_range(player), _engage_range(s))
			var dist := maxf(reach + SPAWN_MARGIN, reach * 1.06) if reach > 0.0 else ENEMY_SPAWN_DISTANCE
			var dir := Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.1, 0.1), -1.0).normalized()
			s.global_position = player.global_position + dir * dist
			s.global_basis = FireControl.look_basis(player.global_position - s.global_position, Vector3.UP)
			s.desired_basis = s.global_basis
			ships.append(s)
			ai_controllers.append(AIController.new(self, s, def.pilot))
	player.target = nearest_enemy(player)


# ------------------------------------------------------------------ queries

## Longest range at which this ship's weapons open fire on their own.
func _engage_range(ship: Ship) -> float:
	var r := 0.0
	for m in ship.mounts:
		r = maxf(r, m.engage_range())
	return r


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
	var best_score := INF
	var cands := pd_candidates(ship, mount)
	# Unique targets are a preference: with every missile in reach taken, a gun helps on one
	# instead of sitting idle (it was idle ~a quarter of the time with missiles in reach).
	if cands.is_empty() and mount.def.kind != WeaponDef.Kind.MISSILE:
		cands = pd_candidates(ship, mount, false)
	for c: Array in cands:
		if float(c[1]) < best_score:
			best_score = float(c[1])
			best = c[0]
	return best


## Every missile `mount` may engage as [projectile, score] (lower score = more urgent: distance,
## doubled for the other side's gap units). Used by find_pd_target.
## PD guns (the autocannon) open up on a missile this long after it is launched, at any range.
const PD_GUN_REACT := 0.5


func pd_candidates(ship: Ship, mount: WeaponMount, skip_taken := true) -> Array:
	var out: Array = []
	for p in missiles:
		if not p.alive or not p.is_missile or p.missed or p.team == ship.team:
			continue
		# Check alive, not just validity: a removed projectile is freed at the end of the
		# rendered frame, and a full-speed replay runs several steps per frame (replay.md).
		if not is_instance_valid(p.target) or (p.target is Projectile and not (p.target as Projectile).alive):
			continue
		# Strike units: hostile missiles homing on our side's ships. Guns also take on the
		# other side's gap units (interceptors hunting our missiles), at lower priority
		# (docs/frontline.md). (PD missile launchers, with claims and a launch reaction, are gone:
		# Missiles have no PD mode, interceptors are an ability; 2026-12-09.)
		var strike := p.target is Ship and (p.target as Ship).team == ship.team
		if not strike and not (p.target is Projectile):
			continue
		# Unique targets (2026-12-07): skip missiles another PD system of this ship has.
		if skip_taken and pd_taken(ship, p, mount):
			continue
		# PD guns (2026-12-08, user): every incoming missile from PD_GUN_REACT s after its
		# launch, at any range.
		if p.age < PD_GUN_REACT:
			continue
		var d := p.global_position.distance_to(ship.global_position)
		out.append([p, d if strike else d * 2.0])
	return out


## Point-defense target distribution (2026-12-07, user: "distribute unique targets to each PD
## system"): a missile is taken for `ship` if an interceptor already claims it (pd_claims) or
## another of its PD guns (autocannon) is engaging it. Every PD choice
## (gun picks, the Interceptors ability) prefers untaken missiles; guns fall back
## to taken ones rather than idle (find_pd_target).
func pd_taken(ship: Ship, p: Projectile, except: WeaponMount = null) -> bool:
	if p.pd_claims >= 1:
		return true
	for m in ship.mounts:
		if m != except and m.pd_mode and m.engaged_target == p and m.def.kind != WeaponDef.Kind.MISSILE:
			return true
	return false


func missiles_targeting(ship: Ship) -> int:
	var n := 0
	for p in missiles:
		if p.alive and p.is_missile and not p.missed and p.target == ship:
			n += 1
	return n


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
	_end_time = elapsed
	# Same state changes live and in a replay (the step fingerprint must match).
	for s in ships:
		if s.is_player:
			s.main_drive = false
			s.manual_fire = false
	if replay:
		print("[Battle] replay reached the result: %s at %.1fs" % [r, elapsed])
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("[Battle] ended: %s after %.1fs" % [r, elapsed])
	print_summary()


# ------------------------------------------------------------------ spawning & events

func spawn_projectile(def: WeaponDef, source: Ship, pos: Vector3, vel: Vector3, target: Object) -> Projectile:
	var p := Projectile.new()
	p.uid = _next_uid
	_next_uid += 1
	p.setup(self, def, source, vel, target)
	_proj_root.add_child(p)
	p.global_position = pos
	p.prev_position = pos
	p.orient_now()
	projectiles.append(p)
	if p.is_missile:
		missiles.append(p)
	return p


## Interceptors ability: the nearest hostile missile homing on `ship` that no interceptor has
## claimed yet (decoyed and missed missiles don't count), or null.
func interceptor_target(ship: Ship) -> Projectile:
	var best: Projectile = null
	var best_d := INF
	for p in missiles:
		# Only an interceptor's claim blocks another (2026-12-08): a missile the guns are shooting
		# at still gets one, so a salvo covers every incoming missile at once.
		if not p.alive or not p.is_missile or p.missed or p.team == ship.team or p.target != ship or p.pd_claims >= 1:
			continue
		var d := p.global_position.distance_to(ship.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


## Interceptors ability: one interceptor out of the ship toward `threat` (it claims it).
func launch_interceptor(ship: Ship, threat: Projectile) -> void:
	var def := GameDB.get_weapon("interceptor_missile")
	var dir := ((threat.global_position - ship.global_position).normalized() + FireControl.random_unit() * 0.3).normalized()
	var pos := ship.global_position + dir * ship.radius() * 0.6
	spawn_projectile(def, ship, pos, ship.velocity + dir * def.missile_launch_speed, threat)
	threat.pd_claims += 1
	if audio:
		audio.ability_used(ship, "interceptors")
	var st := _team_stats(ship.team)
	st["shots"][def.id] = int(st["shots"].get(def.id, 0)) + 1
	spawn_flash(pos, Color(1.0, 0.95, 0.85), maxf(0.4, Fx.pixel_world(pos) * 1.5), 0.08, 3.0, ship.velocity)


## Missile Swarm ability: `n` swarm missiles out of the ship's cells at its target, thrown in
## random directions first (they turn onto the target themselves).
func launch_swarm(ship: Ship, n: int) -> void:
	var t := ship.target
	if t == null or not t.alive:
		return
	if audio:
		audio.ability_used(ship, "swarm")
	var def := GameDB.get_weapon("swarm_missile")
	var st := _team_stats(ship.team)
	for i in n:
		var dir := (ship.global_basis.y * 0.6 + FireControl.random_unit()).normalized()
		var pos := ship.global_position + dir * ship.radius() * 0.5
		spawn_projectile(def, ship, pos, ship.velocity + dir * def.missile_launch_speed, t)
		st["shots"][def.id] = int(st["shots"].get(def.id, 0)) + 1
		spawn_flash(pos, Color(1.0, 0.95, 0.85), maxf(0.4, Fx.pixel_world(pos) * 1.2), 0.06, 3.0, ship.velocity)


## Flares ability: throws out decoys and pulls homing missiles onto them (docs/abilities.md).
## Gameplay randomness (directions, which missiles bite) uses the global RNG.
func deploy_flares(ship: Ship) -> void:
	var made := eject_flares(ship, Ability.FLARE_COUNT)
	if audio:
		audio.ability_used(ship, "flares")
	add_flare(ship.global_position, Decoy.COLOR.lerp(Color.WHITE, 0.3), 0.8, 0.4, ship.velocity)
	for p in missiles:
		if p.alive and p.is_missile and not p.missed and p.target == ship:
			if rng.randf() < Ability.FLARE_DECOY_CHANCE:
				p.target = made[rng.randi() % made.size()]


## Throws `n` flares out of the ship's dispensers: fanned mostly backward and to the sides,
## 120-300 m/s, each with a slight curl so the trails bend apart (gameplay RNG: decoys steer
## missiles, so they are part of the simulation).
func eject_flares(ship: Ship, n: int) -> Array[Decoy]:
	var made: Array[Decoy] = []
	var back := -ship.forward()
	for i in n:
		var dir := (back * rng.randf_range(0.2, 0.9) + FireControl.random_unit()).normalized()
		var pos := ship.global_position + dir * ship.radius() * 0.5
		var d := Decoy.new()
		d.setup(self, pos, ship.velocity + dir * rng.randf_range(120.0, 300.0), ship.velocity, FireControl.random_unit() * rng.randf_range(10.0, 40.0))
		_fx_root.add_child(d)
		d.global_position = pos
		decoys.append(d)
		made.append(d)
	return made


## Muzzle fire: a pinpoint flash and a few short warm sparks thrown out along the shot.
func _team_stats(team: int) -> Dictionary:
	if not stats.has(team):
		stats[team] = {"shots": {}, "hits": {}, "damage": {}, "pd_kills": 0, "pd_by": {}, "front": [0, 0, 0, 0, 0], "missed": {}, "abilities": {}}
	return stats[team]


## A hit by `team`'s weapon `wid` for `amount` damage (`count` = false keeps a report out of the
## hit count).
func record_damage(team: int, wid: String, amount: float, count := true) -> void:
	var st := _team_stats(team)
	st["damage"][wid] = float(st["damage"].get(wid, 0.0)) + amount
	if count:
		st["hits"][wid] = int(st["hits"].get(wid, 0)) + 1


## A missile shot down by `team`: counted, and binned by where in the gap it died (fifths of the
## distance from `team`'s ship to the opponent: where the front is, docs/frontline.md).
func record_pd_kill(team: int, pos: Vector3, by := "") -> void:
	var st := _team_stats(team)
	st["pd_kills"] += 1
	if by != "":
		st["pd_by"][by] = int(st["pd_by"].get(by, 0)) + 1
	var own: Ship = null
	var other: Ship = null
	for s in ships:
		if s.alive and s.team == team and own == null:
			own = s
		elif s.alive and s.team != team and other == null:
			other = s
	if own == null or other == null:
		return
	var gap := own.global_position.distance_to(other.global_position)
	var f := pos.distance_to(own.global_position) / maxf(gap, 1.0)
	st["front"][clampi(int(f * 5.0), 0, 4)] += 1


## End-of-fight summary for duel tuning (--duel, docs/duels.md): duration, result, and per side
## the shots, hits and damage of each weapon plus point-defense kills.
func print_summary() -> void:
	print("[Summary] result=%s duration=%.1fs" % [result if result != "" else "none", elapsed])
	for s in ships:
		var st := _team_stats(s.team)
		var side := "PLAYER" if s.team == PLAYER_TEAM else s.display_name
		var parts: Array[String] = []
		for wid: String in st["shots"]:
			parts.append("%s %d/%d %.0fdmg" % [wid, int(st["hits"].get(wid, 0)), int(st["shots"][wid]), float(st["damage"].get(wid, 0.0))])
		for wid: String in st["damage"]:
			if not st["shots"].has(wid):
				parts.append("%s %.0fdmg" % [wid, float(st["damage"][wid])])
		print("[Summary] %s %s I%.0f/%.0f | %s | pd kills %d %s, front %s, missed %s, abilities %s" % [side, "alive" if s.alive else "dead", s.integrity, s.hull.max_integrity, ", ".join(parts), int(st["pd_kills"]), str(st["pd_by"]), str(st["front"]), str(st["missed"]), str(st["abilities"])])
		if s.team == PLAYER_TEAM:
			continue
		break


func on_weapon_fired(mount: WeaponMount) -> void:
	if audio:
		audio.weapon_fired(mount)
	var st := _team_stats(mount.ship.team)
	st["shots"][mount.def.id] = int(st["shots"].get(mount.def.id, 0)) + 1
	var m := mount.muzzle()
	var v := mount.ship.velocity
	var px := Fx.pixel_world(m)
	match mount.def.kind:
		WeaponDef.Kind.MISSILE:
			spawn_flash(m, Color(1.0, 0.95, 0.85), maxf(0.4, px * 1.5), 0.08, 3.0, v)
		_:
			if mount.def.charge_time > 0.0:
				# Railgun: a hard white flash and a spray of hot fragments off the rails.
				spawn_flash(m, mount.def.tracer_color, maxf(0.8, px * 2.0), 0.06, 6.0, v)
				spawn_debris(m, v, mount.aim_dir, 14, Vector2(60, 160), 18.0, Vector2(0.15, 0.4), Color(1.0, 0.75, 0.45), 4.0, 0.12, false)
				add_flare(m, mount.def.tracer_color, 0.9, 0.2, v)
				if mount.ship == view():
					camera.add_shake(0.35)
			else:
				spawn_flash(m, Color(1.0, 0.7, 0.35), maxf(0.25, px * 1.2), 0.04, 4.0, v)
				spawn_debris(m, v, mount.aim_dir, 3, Vector2(40, 110), 25.0, Vector2(0.08, 0.2), Color(1.0, 0.65, 0.3), 4.0, 0.08, false)


func on_ship_hit(ship: Ship, amount: float, at: Vector3) -> void:
	if audio:
		audio.ship_hit(ship, amount)
	if ship == view():
		camera.add_shake(clampf(amount / 50.0, 0.04, 0.6))
		if hud:
			hud.on_damage(amount)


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
## Orion drive pulse (2026-12-09, docs/modules.md): a charge goes off behind the pusher plate. A
## white-hot flash a few hull lengths aft, a lens flare, the plume burst (Ship.pulse_glow) and a
## boom. Visual RNG only; `k` = the charge size (throttle_cap).
func on_drive_pulse(ship: Ship, k: float) -> void:
	var back := ship.global_basis.z
	var pos := ship.global_position + back * (ship.radius() * 1.1)
	var px := Fx.pixel_world(pos)
	var col := ship.hull.drive_color.lerp(Color.WHITE, 0.6)
	# Sized in screen pixels (a small hot point, visual_style.md): the chase camera sits just
	# behind, where a fixed size in metres filled the screen.
	spawn_flash(pos, col, maxf(0.5, px * 5.0) * (0.5 + 0.5 * k), 0.12, 10.0, ship.velocity)
	spawn_flash(pos + back * 3.0, ship.hull.drive_haze_color, maxf(1.0, px * 9.0) * (0.5 + 0.5 * k), 0.3, 2.0, ship.velocity)
	add_flare(pos, col, 0.9 * (0.5 + 0.5 * k), 0.25, ship.velocity)
	if audio:
		audio.drive_pulse(ship, k)


func add_flare(pos: Vector3, color: Color, strength: float, life: float, vel := Vector3.ZERO) -> void:
	if flares:
		flares.add_transient(pos, color, strength, life, vel)


## Lens flare where a round or missile is shot down (PD fire, interceptors). Bright enough to
## read as a kill at any range (the earlier 0.2-0.3 flares went unnoticed; 2026-12-06).
func add_kill_flare(pos: Vector3, vel: Vector3, missile: bool, color := Color(1.0, 0.9, 0.75)) -> void:
	add_flare(pos, color, 1.0 if missile else 0.65, 0.4 if missile else 0.3, vel)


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
		var d := pos.distance_to(view().global_position)
		camera.add_shake(clampf(1.0 - d / 30000.0, 0.15, 0.7))


## A smaller blast on a wreck chunk (fuel/ammo cooking off) a moment after the kill.
func spawn_secondary(pos: Vector3, vel: Vector3, radius: float) -> void:
	add_flare(pos, Color(1.0, 0.75, 0.5), clampf(radius / 20.0, 0.5, 1.2), 0.5, vel)
	spawn_flash(pos, Color(1.0, 0.85, 0.6), radius, 0.25, 10.0, vel)
	spawn_flash(pos, Color(1.0, 0.45, 0.15), radius * 0.6, 0.7, 4.0, vel)
	spawn_debris(pos, vel, Vector3.ZERO, 50, Vector2(60, 220), 180.0, Vector2(0.4, 1.1), Color(1.0, 0.6, 0.25), 5.0, 0.25, false)
	if camera and pos.distance_to(view().global_position) < 15000.0:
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
		var extra := ""
		for ai in ai_controllers:
			if ai.ship == s and s.alive:
				extra += " %s v%.0f" % [ai.intent, (s.velocity - player.velocity).length()]
		parts.append("%s[%s] I%.0f d%.0f%s" % [s.display_name, "ok" if s.alive else "X", s.integrity, s.global_position.distance_to(player.global_position), extra])
	print("[t=%.0f] proj=%d  %s" % [elapsed, projectiles.size(), " | ".join(parts)])


func _perf_frame(delta: float, sim_ms: float) -> void:
	var f := _perf
	f["t"] += delta
	f["n"] += 1
	f["sum"] += delta * 1000.0
	f["max"] = maxf(f["max"], delta * 1000.0)
	f["sim"] += sim_ms
	f["simmax"] = maxf(f["simmax"], sim_ms)
	f["peakp"] = maxi(f["peakp"], projectiles.size())
	f["peakd"] = maxi(f["peakd"], decoys.size())
	if f["t"] < 2.0:
		return
	var n: int = f["n"]
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	print("[Perf]   render cpu %.1f gpu %.1f ms" % [RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp)])
	print("[Perf] t=%.0fs fps %.0f  frame avg %.1f max %.1f ms  sim avg %.2f max %.2f ms  process %.1f ms  draws %d  objs %d  nodes %d  proj %d (peak %d)  flares %d (peak %d)" % [
		elapsed, n / f["t"], f["sum"] / n, f["max"], f["sim"] / n, f["simmax"],
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		projectiles.size(), f["peakp"], decoys.size(), f["peakd"]])
	_perf = {"t": 0.0, "n": 0, "sum": 0.0, "max": 0.0, "sim": 0.0, "simmax": 0.0, "peakp": 0, "peakd": 0}
