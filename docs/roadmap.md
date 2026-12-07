# Roadmap, open questions, known issues

## Missile rebalance (2026-12-07)
Weaker flak / interceptor kills; interceptors became a 5-charge ability; new Missile Swarm
ability. Duels 35-48 s; swarms are now the main missile threat.

## Loadout merge, flak reach (2026-12-07)
Laser removed; one Missiles module (PD toggle = interceptors); flak reaches 16 km with an
acceleration-aware lead and a fragment cloud. Open: missiles now land rarely (APS + interceptors
+ flak); the railgun decides most duels.

## APS back, HUD in the overlay (2026-12-07)
APS returned as a 3-charge refilling shield and replaced the CIWS (`aps.md`); every battle
readout moved into the overlay around the target (`hud.md`). Duels 62-99 s; missiles now land
rarely (0-2 per side): open balance question.

## Player agency (2026-12-07)
Step 1 built (`abilities.md`): auto-fire with a manual railgun, ability slots (flares, coolant,
overclock), hold-and-release salvos, enemy status panel; telescope / aim presets removed. Next:
jamming and a missile swarm module (both built 2026-12-07: Jammer and Missile Swarm abilities).

## Frontline (2026-12-07)
The duel becomes a battle in the gap between the ships (`frontline.md`): phase 1 built (cruising
missiles / interceptors, gap PD, saturation economy), duels 26–86 s. Next: loitering drones,
flak mines, decoys, escort missiles, a gap HUD and AI launch timing.

## Single opponent (2026-12-07)
The three enemy archetypes were replaced by one versatile opponent, the Rival (Harrow hull,
versatile pilot): a mirror match to balance combat on. First sample: 5–5 against the test pilot,
13–68 s. Then (same day) missiles were made perfectly accurate with CIWS as their counter
(`weapons.md`): about half get through one CIWS, duels 13–24 s, decided by missiles. Open: is
that pace right, should the railgun matter more, and flares / jammers as soft-kill counters.

## Glass cannon (2026-12-06)
Phase 1 built (`glass_cannon.md`): APS removed, fragile hulls, stronger weapons, CIWS, slower
missiles, autocannon PD by default, AI intents without APS. Phase 2 (signature + lock) was built and reverted 2026-12-07: no stealth mechanics for now.

## After-battle replay (2026-12-06)
Built (`replay.md`): deterministic re-simulation with pause, speeds, ship focus, camera modes and
restart; `--replay-test` verifies exact matches. Possible next: rewind by keeping periodic state
snapshots, saving replays to disk, a "watch last replay" button in the setup screen.

## One-on-one duels (2026-12-06)
Built (`duels.md`): pilot profiles and opponent data, the duel AI, the `--duel` harness with
`[Summary]` lines and a first balance pass, and the opponent picker. Next: Kite stalemates vs a
kiting player, Mauler railgun accuracy vs jinking targets, playtest win rates; exception
encounters (drones, escorts, missile platforms) with the map layer.

## Done — combat vertical slice (2026-12-05)
- 3D Newtonian ships: nose-only main drive (Shift), no RCS (removed 2026-12-06), bang-bang attitude
  control, nose tracking toggle, heat, propellant
- Integrity and point defense (APS existed until 2026-12-06, removed in the glass-cannon shift)
- Weapons: railgun (charged), autocannon, flak (time + proximity fuse), laser, guided
  missiles, interceptor missiles; PD mode for flak and interceptors
- Targeting computer with lead solve; telescope window with Alt-drag aim point and presets
- Expanse-style long-lens camera, procedural starfield, dust
- AI with range keeping, jinking, dodging; 3 enemy archetypes; 1 player hull
- HUD, skirmish test bench, debug CLI flags

## Done — UI restyle (2026-12-05)
- Field Console style from Riven Meridian: UiStyle tokens/theme, Quantico font, structured
  tooltips with dotted underlines, console panels/cards, wipe and tile-reveal transitions,
  restyled skirmish menu, HUD and telescope panel (`ui_style.md`)

## Done — weapon groups (2026-12-05; removed 2026-12-07, `weapon_groups.md`)
- Customizable fire groups (start with one, add up to six) with multi-membership,
  hold/toggle triggers, fire at will driven by hit odds, salvo/ripple, names, per-group keys
  (unbound by default); editor in the loadout screen and the pause menu (`weapon_groups.md`)

## Done — lens flares (2026-12-05)
- Screen-space lens flares (glow, anamorphic streak, ghosts) for the sun, drive plumes, missile
  motors, explosions and railgun shots; visible sun disc in the sky (`camera.md`)

## Done — visual pass after *The Lunar War* teaser (2026-12-05)
- Grade, grain/vignette, hair-thin tracers, dim red sweeping lasers, muzzle sparks, fragment
  glint clouds for hits/intercepts/flak/wrecks, short engine glows, red radiators, diffraction
  spike flares (`visual_style.md`)

## Next up (combat layer)
- Playtest pass on feel: mouse sensitivity, camera offsets, turn rates, turn rate vs drive balance
  (no flight assist or quick boost any more: check that railgun charges are still dodgeable)
- Balance pass (missile pressure vs PD, railgun lethality)
- Utility slot + first abilities (decoy flares, ECM burst) — as
  mounts, so they slot into fire groups
- Rebinding for the non-group controls
- Modules (radiators, reactors, PD modules, missile barrage modules)
- Railgun charge telegraph visible on the enemy model, not only in the HUD
- More enemy variety; rival duel ships; a capital-ship boss
- Audio (decision 34: silent for now)

## Later
- (System damage dropped 2026-12-07: ships die too fast for it to matter, `abilities.md`)
- Map layer (`map.md`), then meta progression and ascension tiers

## Open questions
- Map: how transfer costs interact with "no run-level fuel" (decision 14)
- Meta currency (decision 30: undecided)

## UI gaps vs the Field Console spec
- Nested tooltip links are not ported (no linkable game terms yet).
- Godot's dropdown popup opens without the 0.18 s drawer animation.
- Changing numbers are not width-locked to their widest digits yet.

## Known issues / limitations
- Balance is a first pass. After the 5x range stretch, autopilot soak tests: Kite + Mauler won in
  ~104 s, three Kites in ~68 s; two Harriers still beat the (dumb) autopilot in ~41 s with
  missile salvos from 25 km — unless the dorsal autocannon is on PD, which held them off for 3
  minutes in every run.
- Propellant is unlimited in battle, permanently (2026-12-07, user decision; unlimited for now
  since 2026-12-06). Before that, long fights (~3 min) burned every ship's tank to zero and they
  drifted apart; with 9x drives it would drain in well under a minute.
- RCS removed (2026-12-06): dodging a railgun now means turning sideways and burning, so
  heavy ships (Mauler 45°/s) barely dodge. Autopilot soaks vs Kite + Mauler: 4/4 victories in
  66–221 s (was ~30 s with RCS). Watch whether fights now drag; shorter `ATTACK_MIN_TIME` or
  more aggressive `preferred_range` values are the first knobs.
- With autocannon PD on, two Harriers were survived in 2 of 4 autopilot runs after the second
  drive tripling (3 of 3 before) — likely noise, worth rechecking in play.
- Wreck chunks have no collision and never despawn (fine for skirmish-sized battles).
- Ships don't collide with each other.
- Turrets have no slew rate (instant traverse within arc).
- `Ship` hit boxes are single oriented boxes.
