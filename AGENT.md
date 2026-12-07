# AGENT.md — TestHardScifi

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
| `scripts/battle/` | `Battle` (manager), `Ship`, `FireGroup`, `WeaponMount`, `Projectile`, `FireControl`, `PlayerController`, `AIController`, `BattleCamera`, `DustField`, `LensFlares`, `CameraGrade`, `ShipModelBuilder`, `Fx` |
| `scripts/ui/` | `UiStyle` (tokens, theme, draw helpers), `Tooltips` + `TooltipView`, `ConsolePanel`/`ConsoleCard`/`ConsoleSection`, `HudPanel`, `GroupEditor`, `ScreenTransition`, `InfoText`, `BattleHUD`, `TargetingWindow`, `SkirmishMenu` |
| `assets/fonts/` | Quantico (SIL OFL), the project font |
| `shaders/starfield.gdshader` | Procedural sky |
| `data/weapons|hulls|enemies/*.tres` | All tunable content |
| `docs/` | Feature documentation (index: `docs/README.md`) |

## Conventions
- Units: metres, seconds, m/s. Ship forward is **-Z**, up **+Y**.
- Content ids are plain `String`s (not StringName) everywhere; dictionaries keyed by String.
- New content = new `.tres` in `data/…`; `GameDB` picks it up automatically. See `docs/data.md`.
- Simulation runs in `Battle._process` with a fixed order (`docs/combat.md`); no Godot
  physics bodies are used — hit tests are custom swept segment-vs-box.
- Input actions are registered in `scripts/autoload/controls.gd`, mirrored in `docs/controls.md`.
  Weapon-group keys belong to each FireGroup (unbound by default) and are copied onto slot
  actions by `Controls.apply_groups`.
- Firing goes through fire groups (`docs/weapon_groups.md`): mounts never read keys directly.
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
7 weapons (railgun, autocannon, CIWS, flak, laser, guided missiles that never miss, interceptor missiles); duels are a frontline battle in the gap between the ships (`docs/frontline.md`),
Integrity (fragile, glass cannon; no APS), point defense (CIWS is the missile counter), heat, propellant, Shift main drive only (no RCS), break-apart wrecks, nose tracking, telescope
auto-fire (railgun manual), ability slots (flares / coolant / overclock), hold-and-release missile salvos, enemy status panel (`docs/abilities.md`; telescope removed), Expanse-style long-lens camera, AI, HUD.
UI restyled to the Field Console style with structured tooltips and transitions.
Customizable weapon groups (start with 1, up to 6, unbound keys set per group, fire at will by hit odds, salvo/ripple).
Not built yet: system damage, utility slot, map, meta progression, audio. See `docs/roadmap.md`.

## Determinism (replays depend on it)
Battles are re-simulated for replays (`docs/replay.md`). Gameplay randomness must use the global
RNG (seeded per battle) or an AI's own `rng`; anything purely visual must use `Fx.vrng`
(`Fx.vrandf` / `vrand_range` / `vrand_unit` / `vspread`). Never let visual code call `randf()`.
Simulation code must test `.alive`, never just `is_instance_valid()`: removed projectiles are freed at
the end of the rendered frame, and a full-speed replay runs several steps per frame.
Run `--replay-test` after touching simulation code (several runs: divergences can be intermittent).
