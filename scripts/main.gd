extends Node
## Top-level flow: main menu -> skirmish setup <-> battle. The campaign (map layer) will
## plug in behind the main menu's NEW GAME / LOAD GAME.
##
## Debug command-line flags (after `--`), see docs/debugging.md:
##   --autostart          launch the default skirmish immediately
##   --skirmish           open the skirmish setup instead of the main menu
##   --duel=ID            --autostart against exactly one opponent ID (prints a fight summary)
##   --replay-test        after the battle, replay it at full speed and report MATCH / MISMATCH
##   --rewind-test        with --replay-test: then rewind to the middle snapshot and replay to
##                        the end again (both ends must MATCH; docs/replay.md "Rewind")
##   --autopilot          the player ship is flown by the AI (unattended tests)
##   --post=N             start with post-processing preset N (0 Baseline, 1 Jupiter; F2 cycles)
##   --cells=a,b          fit these cell abilities (e.g. swarm,swarm; docs/abilities.md)
##   --engine=ID          fit this engine module (torch / vector / coldgas; docs/modules.md)
##   --seed=N             fixed battle seed (with --fixed-fps: the same battle every run)
##   --flee               with --autopilot: the player burns away from its target (missile pursuit test)
##   --log                print a ship-state line every 2 s
##   --perf               print frame-time / draw-call stats every 2 s
##   --enemies=a:1,b:2    override the enemy group for --autostart
##   --screenshot=PATH    save a PNG after --shot-delay seconds (default 5), then quit
##   --quit-after=SEC     quit after SEC seconds
##   --exit-on-end        quit when the battle ends
##   --show-help          open the controls drawer at battle start (UI checks)
##   --pause-at=SEC       pause the battle after SEC seconds (UI checks)
##   --sun-ahead          put the sun near the starting view direction (lens flare checks)
##   --loadout=hp:w,...   override hardpoint weapons for --autostart (e.g. dorsal:autocannon)
##   --pd=hp,...          switch point-defense mode on for these hardpoints (e.g. dorsal)

var config: Dictionary = {}
var _current: Node
## The view actually in the tree (differs from _current while a transition is playing).
var _shown: Node
var _args: Dictionary = {}
var _shot_timer := -1.0
var _transition: ScreenTransition


func _ready() -> void:
	_parse_args()
	var theme := UiStyle.theme()
	get_tree().root.theme = theme
	var tooltips := TooltipView.new()
	tooltips.setup(theme)
	add_child(tooltips)
	_transition = ScreenTransition.new()
	add_child(_transition)
	# The menu starts blank; --autostart uses a filled test configuration.
	config = SkirmishMenu.test_config() if (_args.has("autostart") or _args.has("duel")) else SkirmishMenu.default_config()
	if _args.has("seed"):
		config["seed"] = int(_args["seed"])
	if _args.has("post"):
		PostFx.index = clampi(int(_args["post"]), 0, PostFx.PRESETS.size() - 1)
	if _args.has("cells"):
		var ab: Dictionary = config.get("abilities", {}).duplicate()
		ab["cells"] = Array(String(_args["cells"]).split(","))
		config["abilities"] = ab
	if _args.has("engine"):
		config["modules"] = {"engine": [String(_args["engine"])]}
	if _args.has("duel"):
		config["enemies"] = {String(_args["duel"]): 1}
		_args["autostart"] = ""
	if _args.has("enemies"):
		var e := {}
		for pair: String in String(_args["enemies"]).split(","):
			var kv := pair.split(":")
			e[kv[0]] = int(kv[1]) if kv.size() > 1 else 1
		config["enemies"] = e
	if _args.has("loadout"):
		var lo: Dictionary = (config.get("loadout", {}) as Dictionary).duplicate()
		for pair: String in String(_args["loadout"]).split(","):
			var kv := pair.split(":")
			if kv.size() == 2:
				lo[kv[0]] = kv[1]
		config["loadout"] = lo
		config["pd_modes"] = SkirmishMenu.default_pd(GameDB.get_hull(String(config.get("hull", "harrow"))), lo)
	if _args.has("pd"):
		var pd: Dictionary = (config.get("pd_modes", {}) as Dictionary).duplicate()
		for hp: String in String(_args["pd"]).split(","):
			pd[hp] = true
		config["pd_modes"] = pd
	if _args.has("screenshot"):
		_shot_timer = float(_args.get("shot-delay", "5"))
	if _args.has("quit-after"):
		get_tree().create_timer(float(_args["quit-after"])).timeout.connect(get_tree().quit)
	if _args.has("autostart"):
		start_battle(config)
	elif _args.has("skirmish") or _args.has("loadout"):
		show_skirmish()
	else:
		show_main_menu()
	_transition.reveal()


func _process(delta: float) -> void:
	if _shot_timer > 0.0:
		_shot_timer -= delta
		if _shot_timer <= 0.0:
			var img := get_viewport().get_texture().get_image()
			var path := String(_args["screenshot"])
			img.save_png(path)
			print("[Main] screenshot saved to ", path)
			get_tree().quit()


func show_main_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m := MainMenu.new()
	m.skirmish_requested.connect(show_skirmish)
	_swap(m)


func show_skirmish() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m := SkirmishMenu.new()
	m.config = config.duplicate(true)
	m.launch_requested.connect(start_battle)
	m.back_requested.connect(func(cfg: Dictionary) -> void:
		config = cfg
		show_main_menu())
	_swap(m)


func start_battle(cfg: Dictionary) -> void:
	config = cfg
	var b := Battle.new()
	b.name = "Battle"
	b.config = cfg
	b.debug_autopilot = _args.has("autopilot")
	b.debug_flee = _args.has("flee")
	b.debug_log = _args.has("log")
	b.debug_perf = _args.has("perf")
	b.debug_show_help = _args.has("show-help")
	b.debug_sun_ahead = _args.has("sun-ahead")
	b.debug_record_checks = _args.has("replay-test")
	b.finished.connect(_on_battle_finished)
	b.replay_requested.connect(func(d: ReplayData) -> void: start_replay(d))
	_swap(b)
	if _args.has("kill-at"):
		# Debug: destroy the player's target at T seconds (wreck / break-apart checks).
		get_tree().create_timer(float(_args["kill-at"])).timeout.connect(func() -> void:
			if is_instance_valid(b) and b.player.target and b.player.target.alive:
				b.player.target.take_damage(1e9, b.player.target.global_position))
	if _args.has("pause-at"):
		get_tree().create_timer(float(_args["pause-at"])).timeout.connect(func() -> void:
			if is_instance_valid(b):
				b.paused = true)


## Re-simulate a recorded battle (docs/replay.md). `check` = run it at full speed and quit with a
## MATCH / MISMATCH report (--replay-test).
func start_replay(data: ReplayData, check := false) -> void:
	var b := Battle.new()
	b.name = "Replay"
	b.replay = data
	b.replay_check = check
	b.debug_rewind_test = _args.has("rewind-test")
	b.debug_log = _args.has("log")
	b.debug_perf = _args.has("perf")
	b.finished.connect(_on_battle_finished)
	b.replay_requested.connect(func(d: ReplayData) -> void: start_replay(d))
	_swap(b)


func _on_battle_finished(result: String) -> void:
	print("[Main] battle finished: ", result)
	show_skirmish()


## Swaps the current view behind the full-screen tile transition. Robust to a new swap while
## one is still playing (a double click, Enter pressed twice): the transition keeps only the
## latest midpoint, so the midpoint removes whatever view is actually shown and adds the latest
## one; views superseded before they were shown are freed. (Before 2026-12-07 an overlapping
## swap left the main menu in the tree, drawn over the next battle.)
func _swap(n: Node) -> void:
	if _current != null and _current != _shown and not _current.is_inside_tree():
		_current.free()  # superseded before it was ever shown
	_current = n
	if _shown == null:
		add_child(n)
		_shown = n
		return
	Sfx.fade_scene()
	_transition.play(_apply_swap)


func _apply_swap() -> void:
	if _current == _shown or _current == null:
		return
	if is_instance_valid(_shown):
		_shown.queue_free()
	add_child(_current)
	_shown = _current
	Sfx.scene_changed()


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			continue
		var kv := a.substr(2).split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if _args.has("exit-on-end"):
		# Checked every frame by a tiny watcher so battles end the process in tests.
		var t := Timer.new()
		t.wait_time = 0.5
		t.autostart = true
		t.timeout.connect(func() -> void:
			if not _current is Battle:
				return
			var b := _current as Battle
			# --max-time=N (battle seconds) caps soak runs that stall into a standoff.
			if b.replay != null:
				return
			if _args.has("replay-test"):
				# Original battle done (or cut off): replay it and let the replay report.
				var cut := _args.has("max-time") and b.elapsed >= float(_args["max-time"])
				if (b.result != "" and b._recording_done) or cut:
					b._finish_recording()
					print("[Main] replay test: %d steps recorded, result %s" % [b.recording.dts.size(), b.recording.result])
					start_replay(b.recording, true)
				return
			if b.result == "" and _args.has("max-time") and b.elapsed >= float(_args["max-time"]):
				print("[Battle] stopped: max-time %ss reached" % _args["max-time"])
				b.print_summary()
				get_tree().quit()
			elif b.result != "":
				get_tree().quit())
		add_child(t)
