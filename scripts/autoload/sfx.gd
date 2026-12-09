extends Node
## Sound playback (docs/audio.md): one-shots from a voice pool and keyed loops, on four buses.
## Sounds are built by tools/sfx_build.py into res://assets/sfx/<name>.wav.
##
## Buses (created here):
## - Ship: what the listening ship hears through its own hull (own guns, drive, hits, abilities).
## - External: everything outside the hull (other ships' guns, distant kills and explosions):
##   heavily low-passed and quieter, like vibration and sensor feedback rather than open air.
## - Explosion: ships blowing up, kept clear (light low-pass, no distance fade) while the other
##   buses duck under it (duck(); user 2026-12-08: "cannot hear the ship explosion clearly").
## - Ui: HUD tones, warnings, menu clicks.
## - Ambience: kept for future background beds (the reactor hum was removed 2026-12-08, user).
## Purely presentation: never touches gameplay state or the gameplay RNG (own RNG for pitch).

const DIR := "res://assets/sfx/"
const VOICES := 24
const BUSES := ["Game", "Ship", "External", "Explosion", "Ui", "Ambience"]
## Buses that belong to a scene (battle sound), routed through "Game" so a scene change can fade
## them all at once (fade_scene); Ui (menu clicks, warnings) goes straight to Master.
const GAME_BUSES := ["Ship", "External", "Explosion", "Ambience"]
## Names that loop. Looping is set in each file's .import (edit/loop_mode=2, forward): setting it
## at runtime did nothing on the QOA-compressed import, so loops played once and stopped
## (the autocannon "cut out" after ~2 s, fixed 2026-12-08). New loop sounds need it too.
const LOOPS := ["railgun_charge", "autocannon_loop", "drive_loop", "rcs_loop"]
## Bus treatment (2026-12-08, user: "muffle, reverb, and bass boost the sounds"): EQ6 band gains
## (32 / 100 / 320 / 1000 / 3200 / 10000 Hz), low-pass cutoff, reverb [room, damping, wet].
## Crackle fix (2026-12-08): the 32 Hz band was +7 dB (inaudible sub energy that drove the
## limiter hard), now +3; each bus also gets PRE_GAIN of headroom before the chain.
const SHIP_EQ := [3.0, 6.0, 2.0, 0.0, -4.0, -10.0]
const SHIP_LOWPASS := 2800.0
const SHIP_REVERB := [0.45, 0.6, 0.22]
const EXT_EQ := [3.0, 5.0, 1.0, -2.0, -8.0, -18.0]
const PRE_GAIN := -4.0
const EXT_LOWPASS := 1200.0
const EXT_REVERB := [0.75, 0.5, 0.38]
const BOOM_EQ := [2.0, 3.0, 1.0, 0.0, 0.0, -3.0]
const BOOM_LOWPASS := 7000.0
const BOOM_REVERB := [0.6, 0.5, 0.25]
## Ducking under a ship explosion: Ship and External drop this much, hold, then recover.
const DUCK_DB := -8.0
const DUCK_HOLD := 2.5
const DUCK_RELEASE := 1.0
const EXT_DB := -4.0
## Overall level (Master bus). -5 dB since 2026-12-08 (user: "a bit quieter").
const MASTER_DB := -5.0

var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
## Start time (msec) of each pool voice's current sound.
var _started: Array[int] = []
## key -> {"player": AudioStreamPlayer, "tween": Tween}
var _loops: Dictionary = {}
var _rng := RandomNumberGenerator.new()
## Headless runs (tests) play nothing: the dummy audio driver never mixes, so stopped playbacks
## were never released and showed up as leaked streams at exit.
var _silent := false
var _duck_tween: Tween
var _scene_tween: Tween
## True from a scene change's start to its midpoint (the old BattleAudio stays quiet meanwhile).
var leaving := false
## Players a scene fade is taking down: stop_loops leaves them to it (the closing battle would
## otherwise cut its loops in 0.15 s).
var _fade_old: Array = []


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _silent = DisplayServer.get_name() == "headless"
    AudioServer.set_bus_volume_db(0, MASTER_DB)
    # Safety limiter on the sum (many sounds at once could clip the output).
    var master_lim := AudioEffectHardLimiter.new()
    master_lim.ceiling_db = -0.5
    AudioServer.add_bus_effect(0, master_lim)
    for b: String in BUSES:
        if AudioServer.get_bus_index(b) < 0:
            AudioServer.add_bus()
            var i := AudioServer.bus_count - 1
            AudioServer.set_bus_name(i, b)
            AudioServer.set_bus_send(i, "Master")
    for b: String in GAME_BUSES:
        AudioServer.set_bus_send(AudioServer.get_bus_index(b), "Game")
    _treat_bus("Ship", SHIP_EQ, SHIP_LOWPASS, SHIP_REVERB)
    var ext := _treat_bus("External", EXT_EQ, EXT_LOWPASS, EXT_REVERB)
    AudioServer.set_bus_volume_db(ext, EXT_DB)
    var boom := _treat_bus("Explosion", BOOM_EQ, BOOM_LOWPASS, BOOM_REVERB)
    AudioServer.set_bus_volume_db(boom, 3.0)
    AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambience"), -14.0)
    for i in VOICES:
        var p := AudioStreamPlayer.new()
        add_child(p)
        _voices.append(p)
        _started.append(0)
    # Menu clicks: every button, wherever it is created.
    get_tree().node_added.connect(_on_node_added)


## Muffled, bass-heavy, reverberant: EQ (bass up, treble down) -> low-pass -> reverb -> limiter
## (the bass boost would clip otherwise). Returns the bus index.
func _treat_bus(name: String, eq_db: Array, lowpass_hz: float, rev: Array) -> int:
    var i := AudioServer.get_bus_index(name)
    var pre := AudioEffectAmplify.new()
    pre.volume_db = PRE_GAIN
    AudioServer.add_bus_effect(i, pre)
    var eq := AudioEffectEQ6.new()
    for b in eq_db.size():
        eq.set_band_gain_db(b, eq_db[b])
    AudioServer.add_bus_effect(i, eq)
    var lp := AudioEffectLowPassFilter.new()
    lp.cutoff_hz = lowpass_hz
    AudioServer.add_bus_effect(i, lp)
    var r := AudioEffectReverb.new()
    r.room_size = rev[0]
    r.damping = rev[1]
    r.wet = rev[2]
    r.dry = 1.0
    r.spread = 0.6
    AudioServer.add_bus_effect(i, r)
    var lim := AudioEffectHardLimiter.new()
    lim.ceiling_db = -1.0
    AudioServer.add_bus_effect(i, lim)
    return i


func _exit_tree() -> void:
    # Every player this node owns (voices, loops, loops mid-fade): drop its stream.
    for c in get_children():
        if c is AudioStreamPlayer:
            (c as AudioStreamPlayer).stop()
            (c as AudioStreamPlayer).stream = null
    for key: String in _loops.keys():
        var e: Dictionary = _loops[key]
        if e["tween"] != null:
            (e["tween"] as Tween).kill()
        var pl: AudioStreamPlayer = e["player"]
        pl.stop()
        pl.stream = null
    _loops.clear()
    _streams.clear()
    # Bus effects are resources held by the AudioServer: release them so none leak at exit.
    for bus: String in ["Master"] + BUSES:
        var i := AudioServer.get_bus_index(bus)
        while i >= 0 and AudioServer.get_bus_effect_count(i) > 0:
            AudioServer.remove_bus_effect(i, 0)


func stream(name: String) -> AudioStream:
    if _streams.has(name):
        return _streams[name]
    var path := DIR + name + ".wav"
    var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
    _streams[name] = s
    return s


## One-shot. `pitch_var` randomises pitch by up to that fraction (presentation RNG only).
## `dedicated`: its own player outside the pool, freed when done. For long, important sounds
## (the ship explosion, 12.7 s): in the pool a fight's hits and pops took its voice over within
## a second, so it was never heard (fixed 2026-12-08).
func play(name: String, bus := "Ship", db := 0.0, pitch := 1.0, pitch_var := 0.04, dedicated := false) -> AudioStreamPlayer:
    if _silent:
        return null
    var s := stream(name)
    if s == null:
        return null
    var p: AudioStreamPlayer
    if dedicated:
        p = AudioStreamPlayer.new()
        add_child(p)
        p.finished.connect(p.queue_free)
    else:
        p = _free_voice()
    p.stream = s
    p.bus = bus
    p.volume_db = db
    p.pitch_scale = maxf(pitch * (1.0 + _rng.randf_range(-pitch_var, pitch_var)), 0.05)
    p.play()
    return p


## A pool voice: an idle one if any, else the one that started earliest (round-robin used to
## cut sounds off while other voices sat idle).
func _free_voice() -> AudioStreamPlayer:
    for i in VOICES:
        var k := (_next + i) % VOICES
        if not _voices[k].playing:
            _next = (k + 1) % VOICES
            _started[k] = Time.get_ticks_msec()
            return _voices[k]
    var oldest := 0
    for k in VOICES:
        if _started[k] < _started[oldest]:
            oldest = k
    _started[oldest] = Time.get_ticks_msec()
    return _voices[oldest]


## Dips the Ship and External buses under something that must read clearly (a ship exploding).
func duck() -> void:
    if _silent:
        return
    if _duck_tween:
        _duck_tween.kill()
    var ship := AudioServer.get_bus_index("Ship")
    var ext := AudioServer.get_bus_index("External")
    var set_db := func(k: float) -> void:
        AudioServer.set_bus_volume_db(ship, DUCK_DB * k)
        AudioServer.set_bus_volume_db(ext, EXT_DB + DUCK_DB * k)
    _duck_tween = create_tween()
    _duck_tween.tween_method(set_db, 0.0, 1.0, 0.05)
    _duck_tween.tween_interval(DUCK_HOLD)
    _duck_tween.tween_method(set_db, 1.0, 0.0, DUCK_RELEASE)


## Scene change (main.gd _swap, 2026-12-09, user): fade the game buses out over SCENE_FADE s
## (longer than the transition's 0.15 s switch-off so it is heard as a fade), then stop whatever
## the old scene left playing on them and bring the Game bus back. Sounds the new scene starts
## meanwhile are only quieter, not stopped.
const SCENE_FADE := 0.4


func fade_scene() -> void:
    if _silent:
        return
    leaving = true
    var old := _fade_old
    for c in get_children():
        if c is AudioStreamPlayer and (c as AudioStreamPlayer).playing and GAME_BUSES.has(String((c as AudioStreamPlayer).bus)):
            if not old.has(c):
                old.append(c)
    if _scene_tween:
        _scene_tween.kill()
    var game := AudioServer.get_bus_index("Game")
    var from := db_to_linear(AudioServer.get_bus_volume_db(game))
    _scene_tween = create_tween()
    _scene_tween.tween_method(func(k: float) -> void: AudioServer.set_bus_volume_db(game, linear_to_db(maxf(k, 0.001))), from, 0.0, SCENE_FADE)
    _scene_tween.tween_callback(func() -> void:
        # Untyped: a player may have freed itself meanwhile (dedicated one-shots free on finish), and
        # assigning a freed object to a typed variable is an error (froze the game on leaving a replay
        # from the editor, 2026-12-09).
        for o: Variant in old:
            if not is_instance_valid(o):
                continue
            var p := o as AudioStreamPlayer
            p.stop()
            if not _voices.has(p):
                for key: String in _loops.keys():
                    if _loops[key]["player"] == p:
                        if _loops[key]["tween"] != null:
                            (_loops[key]["tween"] as Tween).kill()
                        _loops.erase(key)
                p.queue_free()
        _fade_old.clear())
    _scene_tween.tween_interval(0.15)  # let reverb tails die before the bus comes back
    # Back up over 0.2 s: the new scene may already be playing (a battle's first sounds).
    _scene_tween.tween_method(func(k: float) -> void: AudioServer.set_bus_volume_db(game, linear_to_db(maxf(k, 0.001))), 0.0, 1.0, 0.2)


## The new scene is in (the transition's midpoint): its sound may play again.
func scene_changed() -> void:
    leaving = false


## Fades out a one-shot started by play() (e.g. the drive ignition cut short), if it is still
## playing that stream.
func fade_out(p: AudioStreamPlayer, time := 0.08) -> void:
    if p == null or not p.playing:
        return
    var s := p.stream
    var tw := create_tween()
    tw.tween_property(p, "volume_db", -60.0, time)
    tw.tween_callback(func() -> void:
        if p.stream == s:
            p.stop())


## Keyed loop: on starts it (or retunes it; a new one ramps up over `fade_in` s), off fades it
## out over `fade_out` s.
func loop(key: String, name: String, on: bool, bus := "Ship", db := 0.0, pitch := 1.0, fade_in := 0.0, fade_out := 0.15) -> void:
    if _silent:
        return
    var e: Dictionary = _loops.get(key, {})
    if on:
        if not e.is_empty() and e["tween"] != null:
            # Was fading out (a short pause): carry on with the same player, no restart.
            (e["tween"] as Tween).kill()
            e["tween"] = null
        if e.is_empty():
            var p := AudioStreamPlayer.new()
            add_child(p)
            p.stream = stream(name)
            p.bus = bus
            e = {"player": p, "tween": null, "t0": Time.get_ticks_msec(), "fin": fade_in}
            _loops[key] = e
        var pl: AudioStreamPlayer = e["player"]
        var ramp := 1.0
        if float(e["fin"]) > 0.0:
            ramp = clampf(float(Time.get_ticks_msec() - int(e["t0"])) / (float(e["fin"]) * 1000.0), 0.001, 1.0)
        pl.volume_db = db + linear_to_db(ramp)
        pl.pitch_scale = maxf(pitch, 0.05)
        if not pl.playing:
            pl.play()
    elif not e.is_empty() and e["tween"] == null:
        var pl: AudioStreamPlayer = e["player"]
        var tw := create_tween()
        tw.tween_property(pl, "volume_db", -60.0, fade_out)
        tw.tween_callback(func() -> void:
            pl.queue_free()
            _loops.erase(key))
        e["tween"] = tw


## Stops every loop (leaving a battle).
func stop_loops() -> void:
    for key: String in _loops.keys():
        if not _fade_old.has(_loops[key]["player"]):
            loop(key, "", false)


## UI sounds for everything clickable: buttons, dropdowns, and custom controls that show the
## pointing-hand cursor (e.g. the opponent cards). Hover plays the same click, quieter
## (user, 2026-12-08).
const CLICK_DB := -6.0
const HOVER_DB := -13.0


func _on_node_added(n: Node) -> void:
    if n is BaseButton:
        var b := n as BaseButton
        if not b.is_connected("pressed", _click):
            b.pressed.connect(_click)
            b.mouse_entered.connect(func() -> void:
                if not b.disabled:
                    _hover())
        if n is OptionButton:
            (n as OptionButton).item_selected.connect(func(_i: int) -> void: _click())
    elif n is Control and (n as Control).mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
        var c := n as Control
        c.mouse_entered.connect(_hover)
        c.gui_input.connect(func(ev: InputEvent) -> void:
            if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
                _click())


func _click() -> void:
    play("ui_click", "Ui", CLICK_DB, 1.0, 0.02)


func _hover() -> void:
    play("ui_click", "Ui", HOVER_DB, 1.0, 0.02)
