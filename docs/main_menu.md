# Main menu

`scripts/ui/main_menu.gd` (`MainMenu`), added 2026-12-06. The title screen the game opens on
(unless a debug flag such as `--autostart`, `--skirmish` or `--loadout` skips it).
Field Console style (`ui_style.md`).

## Layout
- Left: `HARD SCI-FI SPACE COMBAT` caption, `TESTHARDSCIFI` title (54 px) with a short accent
  rule, then three menu entries (440 x 64): a coloured stripe on the left, title (18 px caps)
  and a one-line caption.
  | Entry | State | Action |
  |---|---|---|
  | NEW GAME | greyed out, `NOT AVAILABLE YET` | none yet (campaign not built); tooltip says so |
  | LOAD GAME | greyed out, `NOT AVAILABLE YET` | none yet (no saves); tooltip says so |
  | SKIRMISH | enabled, focused by default (Enter starts it) | opens the skirmish setup: pick an opponent and duel (`skirmish.md`) |
  The enabled entry's stripe and title turn accent on hover/focus.
- Right: the Harrow with its default loadout turning slowly, drawn by `ShipViewer` in
  `showcase` mode (no frame, callouts or input), over a faint drafting grid.
- Bottom-left: `PROTOTYPE | COMBAT LAYER ONLY`.

## Flow (`Main`)
`show_main_menu()` → SKIRMISH → `show_skirmish()` ⇄ battle. The skirmish screen's
`< MAIN MENU (ESC)` button in the ribbon (or Esc) returns here, keeping the current loadout,
groups and opposition in `Main.config`. When the campaign exists, NEW GAME / LOAD GAME will
start the map layer from here.
