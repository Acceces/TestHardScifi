# CLAUDE.md — TestHardScifi

Read this first, then the relevant file in `docs/`. **Keep docs current:** any change to
code, data, controls or design decisions must update the matching doc in the same change
(and the Decisions log in `docs/vision.md` when a design call is made).

## What this is
A Godot 4.7 roguelike with hard sci-fi space combat (The Expanse, Children of a Dead Earth,
Nebulous: Fleet Command as references) played at Armored Core pace.
Three layers are planned: **3D battles**, a **2D map** between battles (hybrid orbital chart,
see `docs/map.md`) and **meta progression**. **Only the combat layer exists so far**,
driven by a temporary skirmish test bench.

## Run it
```bash
godot --path .                      # main menu -> skirmish setup -> battle
godot --path . -- --autostart       # straight into the default battle
godot --path . -- --skirmish        # skip the main menu, open the skirmish setup
godot --headless --fixed-fps 30 --disable-vsync --path . -- --autostart --autopilot --log --exit-on-end --max-time=240   # fast unattended soak (~30 s)
```
More flags and the screenshot workflow: `docs/debugging.md`.
After adding/renaming a `class_name` script, run `godot --headless --path . --import` once
so the global class cache is rebuilt (otherwise headless runs fail to resolve classes).

## Layout
| Path | Contents |
|---|---|
| `scenes/main.tscn` | Only scene. Everything else is built in code. |
| `scripts/main.gd` | Top-level flow (skirmish <-> battle), debug CLI flags |
| `scripts/autoload/` | `GameDB` (loads data by id), `Controls` (all input bindings) |
| `scripts/data/` | Resource classes: `WeaponDef`, `HullDef`, `EnemyDef` |
| `scripts/battle/` | `Battle` (manager), `Ship`, `Ability`, `Decoy`, `TechView` (replay technical mode), `WeaponMount`, `Projectile`, `FireControl`, `PlayerController`, `AIController`, `BattleCamera`, `DustField`, `LensFlares`, `CameraGrade`, `ShipModelBuilder`, `Fx` |
| `scripts/ui/` | `UiStyle` (tokens, theme, draw helpers), `Tooltips` + `TooltipView`, `ConsolePanel`/`ConsoleCard`/`ConsoleSection`, `HudPanel`, `ScreenTransition`, `InfoText`, `BattleHUD`, `TargetingWindow`, `SkirmishMenu` |
| `assets/fonts/` | Quantico (SIL OFL), the project font |
| `shaders/starfield.gdshader` | Procedural sky |
| `data/weapons|hulls|enemies/*.tres` | All tunable content |
| `docs/` | Feature documentation (index: `docs/README.md`) |

## Git (user rules)
- **No Claude attribution, ever:** no `Co-Authored-By: Claude ...` trailer and no
  "Generated with Claude Code" line in commit messages or PR descriptions. Commits are the
  user's (`Acceces`). Also enforced by `.claude/settings.json` (`attribution` empty, no session
  link). The history has none (checked 2026-12-09).
- Commit or push only when the user asks ("commit and push").

## Conventions
- Units: metres, seconds, m/s. Ship forward is **-Z**, up **+Y**.
- Content ids are plain `String`s (not StringName) everywhere; dictionaries keyed by String.
- New content = new `.tres` in `data/…`; `GameDB` picks it up automatically. See `docs/data.md`.
- Simulation runs in `Battle._process` with a fixed order (`docs/combat.md`); no Godot
  physics bodies are used — hit tests are custom swept segment-vs-box.
- Input actions are registered in `scripts/autoload/controls.gd`, mirrored in `docs/controls.md`.
- Sound is presentation only (`Sfx` autoload, `BattleAudio`): never touch gameplay state or the gameplay RNG from it (`docs/audio.md`).
- Firing: mounts never read keys. `Ship._resolve_fire` sets each mount's fire level (auto-fire,
  `manual_fire` (LMB) for the railgun, `ai_fire_all`); fire groups were removed 2026-12-07.
- Placeholder art is primitive meshes declared in `HullDef.model_parts`.
- **3D effects follow `docs/visual_style.md`** (thin lines, tiny points, fragments not
  fireballs, colour only as accents).
- **All UI follows the Field Console style in `docs/ui_style.md`** (ported from the user's
  Riven Meridian project). Use `UiStyle` tokens/helpers only, attach tooltips with
  `Tooltips.attach` / `Tooltips.compose`, animate every appearance (< 0.4 s, sharp edges), and
  set `theme = UiStyle.theme()` on each view's root Control.
- Git remote: `https://github.com/Acceces/TestHardScifi.git` (branch `main`; SSH push fails host-key verification on this machine).

## Current state (2026-12-05)
Combat vertical slice: 1 hull (Harrow), one duel opponent (the Rival: a Harrow with a versatile pilot; Kite / Mauler / Harrier removed 2026-12-07),
3 weapons (railgun, autocannon, Missiles; flak removed 2026-12-08), no APS (removed 2026-12-09); engine modules (`docs/modules.md`: Torch / Vector / Cold-gas); ability slots by category (2 Cells: Interceptors (5 charges) / Missile Swarm, repeats allowed; 1 Countermeasures: Flares; `docs/abilities.md`); duels are a frontline battle in the gap between the ships (`docs/frontline.md`),
Integrity (fragile, glass cannon), point defense, no heat (removed 2026-12-08), unlimited propellant in battle, Shift main drive only (no RCS), break-apart wrecks, nose tracking, telescope
auto-fire (railgun included), all battle readouts in the overlay around the target (`docs/hud.md`; telescope removed), Expanse-style long-lens camera, AI, HUD.
UI restyled to the Field Console style with structured tooltips and transitions.
Weapons auto-fire by hit odds; the railgun charges while LMB is held (LMB also faces the target; double-click locks facing); RMB = match velocity (hold or double-click to lock) (fire groups removed 2026-12-07).
Sound effects since 2026-12-08 (`docs/audio.md`: Freesound CC0 + synthesised, built by `tools/sfx_build.py`). Not built yet: system damage, utility slot, map, meta progression, music. See `docs/roadmap.md`.

## Determinism (replays depend on it)
Battles are re-simulated for replays (`docs/replay.md`). Gameplay randomness must use
**`Battle.rng`** (seeded per battle; its state goes into rewind snapshots; since 2026-12-08, was
the global RNG) or an AI's own `rng`; never the global `randf()` / `randi()` in simulation code.
Anything purely visual must use `Fx.vrng` (`Fx.vrandf` / `vrand_range` / `vrand_unit` / `vspread`).
New simulation state must be a script variable on a simulation object (Ship, WeaponMount,
Ability, AIController, Projectile, Decoy) or saved explicitly in `SimSnapshot`, or replay rewind
will drift; key cross-step state by `Projectile.uid`, never by instance id. Run `--replay-test
--rewind-test` after touching simulation code.
Simulation code must test `.alive`, never just `is_instance_valid()`: removed projectiles are freed at
the end of the rendered frame, and a full-speed replay runs several steps per frame.
Presentation code (HUD, `BattleAudio`, effects) reading a simulation reference such as
`engaged_target` or `target` must check `is_instance_valid()` first: the replay tests mute audio,
so they don't catch a freed reference there (a watched replay crashed on one, 2026-12-09; from the
editor the debugger stops the game, which looks like a freeze).
Run `--replay-test` after touching simulation code (several runs: divergences can be intermittent).
