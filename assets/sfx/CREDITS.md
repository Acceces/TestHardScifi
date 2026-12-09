# Sound credits

All recorded sources are from [freesound.org](https://freesound.org), licensed **CC0 1.0**
(public domain dedication: no attribution required; credited anyway). The game uses the
high-quality preview of each (`source/fs_<id>.ogg`), cut, filtered and normalised by
`tools/sfx_build.py`. Sounds not listed here are synthesised in that script.

| Freesound ID | Title | Author | Used for |
|---|---|---|---|
| [162260](https://freesound.org/s/162260/) | Railgun - Extremely LOUD Cannon | qubodup | `railgun_shot` |
| [785400](https://freesound.org/s/785400/) | Railgun_ChargeLoop | BaggoNotes | `railgun_charge` |
| [163119](https://freesound.org/s/163119/) | Navy MK 15 Phalanx CIWS Anti-Air Fast Burst | qubodup | `autocannon_loop`, `autocannon_tail` |
| [398213](https://freesound.org/s/398213/) | CAS Missile Launching | morganpurkis | `missile_launch`, `interceptor_launch`, `swarm_launch` |
| [803852](https://freesound.org/s/803852/) | Rocket launch | Sanderboah | `drive_ignite`, `drive_loop`, `drive_shutdown` (user's pick, 2026-12-08) |
| [131302](https://freesound.org/s/131302/) | release_air_pffft | reg7783 | `rcs_puff` |
| [209772](https://freesound.org/s/209772/) | Metal Boom | Johnnyfarmer | `hit_metal`, `hit_metal_short` (hits on our own hull; user's pick, 2026-12-09) |
| [155576](https://freesound.org/s/155576/) | Impact on a mast recorded by a contact microphone | felix.blume | `hull_stress` (heavy damage at once; user's pick, 2026-12-09) |
| [71274](https://freesound.org/s/71274/) | Dull Decompression Punch Impact Explodes | qubodup | all four hits |
| [394128](https://freesound.org/s/394128/) | Space Explosion | morganpurkis | `hit_heavy` |
| [855245](https://freesound.org/s/855245/) | Explosion and Shockwave 1 | qubodup | `hit_railgun` |
| [149966](https://freesound.org/s/149966/) | Muffled Distant Explosion | NenadSimic | `pd_pop` |
| [675635](https://freesound.org/s/675635/) | S31-25 Flare gun fires | craigsmith | `flares_launch` |
| [854478](https://freesound.org/s/854478/) | 120mm Mortar Shell Shot 2 | qubodup | `orion_pulse` (2026-12-09; was the APS sound) |
| [882940](https://freesound.org/s/882940/) | Missile Lock Warning | Qvantor | `missile_beep` |
| [832414](https://freesound.org/s/832414/) | Factory Warning Buzzer | qubodup | `rail_warning` (2026-12-09) |
| [238995](https://freesound.org/s/238995/) | Beep Ping | qubodup | `ability_ready` |
| [140773](https://freesound.org/s/140773/) | Computer Beep SFX for Videogames | qubodup | `blip`, `blip_heavy` |

`ship_explosion`: `source/user_ship_explosion.wav`, supplied by the user (2026-12-08); its source
and licence are the user's.

Downloaded but not used yet (alternates): 187767 Cannon Shot (qubodup; the flak shot, removed with flak 2026-12-08), 855899 Signal Jammer Sound Interference, 881270 Weapon Overheat Vent, (832414 Factory Warning Buzzer is now `rail_warning`) (the jammer, coolant and overheat sounds, removed with those features 2026-12-08), 399853 Warship Main Battery Opening Fire (morganpurkis;
the first flak shot), 189630 Spark (elliott.klein; the first APS sound), 881261 Railgun Shot (Qvantor), 155790
shipboard_railgun (deleted user), 577604 Starship rail gun charge (LPHypeR), 854636 Looped 51
Shot Machine Gun Burst (qubodup), 146770 Rocket Boost Engine Loop (qubodup), 171106 Rocket Flight
Loop (qubodup), and the first drive picks 858707 Sci-Fi Engine Seamless Loop and 854469 M142 HIMARS
Rocket Launch 1 (qubodup), and 883849 Reactor Core Hum Loop (Qvantor; the ambience, removed
2026-12-08). All CC0.

Synthesised in `tools/sfx_build.py`: `hit_light` (struck-plate ping), the sub-bass layer of the
railgun shot / hits / own explosion, `denied`, `charge_tick`,
`ui_click`, and the thump / crunch / saturation layers of the hits.
