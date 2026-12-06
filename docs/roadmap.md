# Roadmap, open questions, known issues

## Done — combat vertical slice (2026-12-05)
- 3D Newtonian ships: RCS translation + nose-only main drive (Shift), bang-bang attitude
  control, nose tracking toggle, heat, propellant
- APS / APS Reserve / Integrity with real per-round interception and saturation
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

## Done — weapon groups (2026-12-05)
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
- Playtest pass on feel: mouse sensitivity, camera offsets, turn rates, RCS vs drive balance
  (no flight assist or quick boost any more: check that railgun charges are still dodgeable)
- Balance pass (missile pressure vs PD, railgun lethality, autocannon vs APS saturation)
- Utility slot + first abilities (decoy flares, ECM burst, emergency APS recharge) — as
  mounts, so they slot into fire groups
- Rebinding for the non-group controls
- Modules (radiators, armour, reactors, extra propellant, extra APS Reserve)
- Railgun charge telegraph visible on the enemy model, not only in the HUD
- More enemy variety; rival duel ships; a capital-ship boss
- Audio (decision 34: silent for now)

## Later
- System damage (decision 11): subsystems that make the aim point matter
- Map layer (`map.md`), then meta progression and ascension tiers

## Open questions
- Should the player be able to toggle APS regeneration off to save Reserve, or trigger an
  emergency refill? (asked, not answered; currently automatic)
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
- Propellant is unlimited for now (2026-12-06). Before that, long fights (~3 min) burned every
  ship's tank to zero and they drifted apart; with 9x drives it would drain in well under a
  minute. Needs a propellant/AI economy pass before the budget is switched back on.
- After the projectile speed-up (2026-12-06) fights resolve in 30–60 s again. A 15 km/s railgun
  slug arrives in under a second; with RCS still at 18 m/s² there is almost no way to sidestep
  it after the charge warning. Consider scaling RCS up (or a faster dodge) so the railgun stays
  dodgeable.
- With autocannon PD on, two Harriers were survived in 2 of 4 autopilot runs after the second
  drive tripling (3 of 3 before) — likely noise, worth rechecking in play.
- Destroyed ships are hidden but keep drifting; there are no wreck models.
- Ships don't collide with each other.
- Turrets have no slew rate (instant traverse within arc).
- `Ship` hit boxes are single oriented boxes.
