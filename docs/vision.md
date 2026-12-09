# Vision

A roguelike about hard sci-fi ship combat in our own solar system, near future.
References for tone and physics: The Expanse, SAD: Frontier, Children of a Dead Earth,
Lunar War, Savages, Nebulous: Fleet Command. Reference for **pace and feel**: Armored Core.

## Pillars
1. **Preparation wins fights.** The player outfits the ship before battle; in battle they use
   what they brought. Refits happen at stations, not mid-fight.
2. **You fly, the computer shoots.** The player does not aim weapons. They control the ship's
   position, orientation, *when* each weapon group fires, abilities, and *where on the target*
   the targeting computer aims. The job is to build the perfect firing situation.
3. **Real physics, compressed scale.** Inertia, a nose-only main drive (unlimited propellant in battle since 2026-12-07),
   heat, projectile travel time and missile fuel are all real. Distances and engagement
   times are compressed so fights stay fast.
4. **Glass cannon** (2026-12-06, replaced "two health layers"). Ships are fragile and weapons
   powerful; defense is not being there, not being detected or locked, and not being hit
   (evasion, point defense). APS was removed (`glass_cannon.md`).

## Game layers
1. **Battles** — 3D, real-time. *Built (vertical slice).*
2. **Map** — 2D hybrid orbital chart between battles. *Direction locked, not built* (`map.md`).
3. **Meta progression** — unlock ships, weapons, modifiers, ascension-style difficulty tiers.
   *Not designed in detail yet.*

## Decisions log
Answers from the design discussion of 2026-12-05. Add new rows when decisions are made.

| # | Topic | Decision |
|---|---|---|
| 1 | Project | Godot 4.7, GDScript, repo `Acceces/TestHardScifi` |
| 3 | Dimension | 3D battles, 2D map |
| 4 | Controls | Camera always locked on the target. Final 2026-12-05: Shift = main drive along the nose, Space = next target (moved to T on 2026-12-06; Space = match velocity), middle mouse = nose-tracking toggle. Removed: quick boost, flight assist, roll, Tab Update 2026-12-06: RCS removed, then re-enabled the same day on W/A/S/D/E/Q (E up, Q down) at ~10% of the main drive. |
| A | 3D movement | Full 3D movement, directions relative to the line to the target |
| B | Orientation | Mouse steers the nose freely; middle mouse toggles nose tracking (railgun lead). Facing matters for spinal arcs and turret arcs |
| C | Multi-target | T cycles the single locked target (Space until 2026-12-06); all weapons engage it |
| D | Camera | Expanse-style: distant telephoto camera, stars + dust give speed cues |
| E/F | Targeting window | Telescope PiP of the target. Hold **Alt**: mouse movement moves the aim marker *as if it were the mouse*. Keys 1-5 = aim presets |
| G | Hit locations | For now aim point only changes where shots go; no armour zones or subsystems yet |
| H | Firing | Hold group key to fire; per-group fire-at-will toggle; dispersion grows with range; enemies jink |
| 5 | Physics | Full inertia. No flight assist (removed 2026-12-05) |
| 6 | Scale | Compressed distances, real behaviours |
| 7 | APS meaning | Active Protection System — hard-kill interceptors like modern tanks **Superseded 2026-12-06: APS removed (glass cannon, `glass_cannon.md`).** |
| 8 | APS regen | Regenerates mid-battle by draining **APS Reserve**; when Reserve is empty, no more regen **Superseded 2026-12-06: APS removed (glass cannon, `glass_cannon.md`).** |
| 10 | Persistence | APS refills between battles; **APS Reserve does not** (refill at stations/events, large storage); Integrity persists, repaired at stations/events |
| I | APS model | Hybrid: APS really engages each incoming round with a per-type intercept chance; each attempt costs APS; leaks hit Integrity **Superseded 2026-12-06: APS removed (glass cannon, `glass_cannon.md`).** |
| J | Lasers | Cannot be intercepted; low DPS, falloff, heat |
| L | Enemies | Use the same APS rules **Superseded 2026-12-06: APS removed (glass cannon, `glass_cannon.md`).** |
| 9 | Penetration | Expressed through intercept chance per round type (railgun ~5%) |
| 11 | System damage | Planned, not in the first build |
| 12 | Retreat | ~~Burning out of the fight retreats~~ Removed 2026-12-06 (user request): there is no disengage; a battle ends in victory, defeat or abort |
| 13 | Resources | Heat (propellant unlimited in battle since 2026-12-07), magazines with reload, finite missiles per battle |
| 14 | Map fuel | No run-level propellant for now |
| 15 | Slots | Hardpoints by size S / M / L / XL (2026-12-06): weapons fit their size or larger, missiles fit any and scale with it. Mount type (spinal / turret / launcher) is geometry only. Modules + one utility slot not built |
| 16 | Refit | Only at stations |
| 17 | Roster | Railgun, guided missiles, laser, flak, autocannon (+ interceptor missiles for PD) |
| M | PD | Flak, interceptor missiles and (since 2026-12-06) the autocannon have a PD mode that targets incoming missiles |
| 18 | Aiming | Targeting computer guides weapons; player picks the aim point in the telescope window |
| 19 | Battles | Mix of squads, rival duels, capital bosses |
| 20 | Objectives | Destroy-all first |
| 21 | Arena | Empty, no boundary yet |
| 22/23 | Allies/pause | No wingmen, no tactical pause |
| 24 | Map style | **Option 3 locked**: hybrid orbital chart (`map.md`) |
| 29 | Saves | Autosave at map nodes, no save-scumming |
| 31/32 | Meta | Mostly breadth unlocks; ascension-style difficulty tiers: yes |
| 33-35 | Presentation | Basic primitive models, silent, keyboard + mouse |
| 36 | Data | Godot Resources (`.tres`) |
| 37/O | First milestone | Combat layer only: 1 player hull, 3 enemy types |
| WG | Weapon groups | Customizable groups, mounts in several groups, hold/toggle, fire at will (hit odds), salvo/ripple, names; edited in loadout and pause; utilities will join groups later. Revised: start with ONE group, add up to 6; keys belong to groups and are unbound by default (`weapon_groups.md`) |
| SK | Skirmish menu | Starts as a blank slate: no weapons, one empty unbound group, no enemies. A newly fitted weapon in no group joins the first group |
| PR | Propellant, ammo & thrust | propellant unlimited in battle permanently (2026-12-07; the budget and switch were removed); ammo reserves unlimited for now (`WeaponMount.UNLIMITED_AMMO`, magazines still reload); main drives 9x the original (Harrow 540 m/s²) |
| SP | Projectile speed | 2026-12-06: guns 3x muzzle speed, missiles 9x acceleration (shorter burns), AI speeds 3x, APS envelopes 3x, to match the 9x drives |
| RG | Combat range | Stretched 5x (2026-12-06): fights at ~3–20 km, spawn 25–32 km, railgun 35 km, missiles 45 km; muzzle speeds unchanged so long shots take seconds; AI skips hopeless shots |
| VS | 3D look | Match *The Lunar War* teaser (YouTube LEpm1_j1dYM, weapon effects 1:02–1:25): near-monochrome hard-lit grade, hair-thin tracers, dim red lasers, fragment glint clouds, short engine glows (`visual_style.md`) |
| DU | Encounter format | 2026-12-06: **one-on-one duels** — a gauntlet of duels with occasional exceptions (drones, escort, missile platform); opponents are peer hulls + pilot profiles; duel AI gets RCS dodging, range control, weapon discipline and reads the player; duels last 60–120 s. Plan: `duels.md` |
| GC | Defense model | 2026-12-06: **glass cannon** — fragile hulls (Harrow 160), powerful weapons, APS removed; defense = avoidance, speed, point defense (survivability onion: don't be there / detected / acquired / hit). Next: signature + lock. `glass_cannon.md` |
| UI | Interface style | "Field Console" style from Riven Meridian, Quantico font (`ui_style.md`), adopted 2026-12-05 |
| AC | Ability categories | 2026-12-09 (user): ability slots by category, counted per hull (Harrow: 2 **Cells**: interceptors / swarm, repeats allowed; 1 **Countermeasures**: flares only for now, more planned); future hulls differ and the campaign sells slots; AI cell mix by pilot (`abilities.md`) |
| HT | Hardpoint types | 2026-12-09 (user): the hardpoint type decides what fits (spinal: spinal weapons, turret: turret weapons, cells: missiles), replacing the size rule; labels show the type (`weapons.md`) |
| MG | Magazines and ammo | 2026-12-09 (user): **removed**; weapons are limited only by their fire interval (`weapons.md`). Tooltips trimmed to the decision-relevant gist (no mechanism tails, duplicated numbers or trivia) |
| PP | Post-processing | 2026-12-09 (user): skirmish in empty space uses the **Baseline** preset; later each battle environment (near the Sun, Jupiter, Earth...) gets its own location-dependent grade (Jupiter orange, Earth blue; `visual_style.md`, `map.md`) |
| LO | Lore | 2026-12-09 (user): the Swarm, a Dyson swarm of thousands of independent beaming networks (no shared standards, slot disputes, patchwork Sun, derelict networks with salvagers); started by private corporations, then governments, which kick-started colonisation; beaming is always a service; ships carry mirror sails and transfer at 1g (`lore.md`) |
| AI | AI in the setting | 2026-12-09 (user): an AGI breakthrough around 2040-42 made autonomous self-expanding factories and network coordination possible; bounded by light delay (each network has its own local mind), ownership and cost (`lore.md`) |
| RM | Rogue minds | 2026-12-09 (user): a scattered faction of feral derelict-network intelligences (independent, morally grey, uncrewed high-g ships and drones); ships fly with narrow AI and human crews; the world is decentralised, no treaties (`lore.md`) |
