# Debugging and testing

## Command-line flags
Pass after `--` (parsed in `scripts/main.gd`):

| Flag | Effect |
|---|---|
| `--autostart` | Skip the menu and launch the test config (default loadout and abilities in a duel against the Rival) |
| `--autopilot` | The player ship is flown by the AI (no input needed) |
| `--seed=N` | Fixed battle seed; with `--fixed-fps 30` a windowed run plays exactly the same battle as a headless one (screenshot a moment found headless) |
| `--flee` | With `--autopilot`: the player ship burns straight away from its target at full thrust (missile pursuit test; pair with `--pd=cells` and no PD weapons) |
| `--log` | Print one line of every ship's state every 2 s (I=integrity, H=heat, d=distance to player, then the AI intent and relative speed) |
| `--enemies=rival:2` | Override the enemy group for `--autostart` (more than one only for testing) |
| `--screenshot=PATH` | Save a PNG of the window after `--shot-delay` seconds (default 5), then quit. Needs a real window, not `--headless` |
| `--shot-delay=SEC` | See above |
| `--quit-after=SEC` | Quit after SEC seconds |
| `--duel=ID` | Start a duel against opponent ID right away (default loadout); prints `[Summary]` lines at the end |
| `--replay-test` | With `--exit-on-end`: after the battle, replay it at full speed and report `MATCH` / `MISMATCH` (`replay.md`) |
- `--rewind-test` (with `--replay-test`): after the replay ends, restore the middle rewind snapshot and replay to the end again; both ends must MATCH (`docs/replay.md`, Rewind).
| `--skirmish` | Open the skirmish setup instead of the main menu (`--loadout` implies it) |
| `--exit-on-end` | Quit as soon as the battle has a result |
| `--max-time=SEC` | With `--exit-on-end`: quit after SEC battle seconds even without a result (stalled soaks) |
| `--kill-at=SEC` | Destroy the player's target after SEC seconds (wreck / break-apart screenshots) |
| `--show-help` | Open the F1 controls drawer at battle start (UI screenshots) |
| `--pause-at=SEC` | Pause the battle after SEC seconds (UI screenshots of the pause panel) |
| `--loadout=dorsal:autocannon,cells:guided_missile` | Override hardpoint weapons for `--autostart` |
| `--pd=dorsal,ventral` | Switch PD mode on for these hardpoints (with `--autostart`) |
| `--sun-ahead` | Aim the sun just up-right of the starting camera view (lens flare checks) |

## Recipes
```bash
# Unattended soak test, fast-forwarded: --fixed-fps 30 --disable-vsync runs the simulation as
# fast as the CPU allows (~240 battle-seconds in ~30 s). Prints the result line.
godot --headless --fixed-fps 30 --disable-vsync --path . -- --autostart --autopilot --log --exit-on-end --max-time=240

# Duel balance: one opponent vs the average-pilot autopilot, ends with [Summary] lines
godot --headless --fixed-fps 30 --disable-vsync --path . -- --duel=rival --autopilot --exit-on-end --max-time=240

# Wreck check: kill the target at 6 s, screenshot 0.5 s later
godot --path . -- --autostart --enemies=rival:1 --kill-at=6 --screenshot=/tmp/wreck.png --shot-delay=6.5

# Visual check: opens a window for ~8 s and writes a screenshot
godot --path . -- --autostart --autopilot --screenshot=/tmp/shot.png --shot-delay=8

# Rebuild the class cache after adding class_name scripts
godot --headless --path . --import
```

UI check: `godot --path . -- --autostart --autopilot --show-help --pause-at=5 --screenshot=/tmp/hud.png --shot-delay=7`

## Known quirks
- `--screenshot` captures the main viewport, including the HUD.
- In `--headless` mode nothing renders, but the full simulation (AI, weapons, point defense, damage) runs.
