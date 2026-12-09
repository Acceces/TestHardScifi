# Visual style reference — "The Lunar War" teaser

Adopted 2026-12-05 by user request: match the look of *The Lunar War – Setting Teaser*
(YouTube `LEpm1_j1dYM`), especially the weapon effects at 1:02–1:25. Frames were captured and
studied at 1:02, 1:04–1:25 in 1–2 s steps, plus 0:12, 0:30, 0:45, 0:56.

## What the reference looks like

**Grade and light**
- Near-monochrome: white/light-grey hulls, grey lunar surface, black space. Colour appears only
  as small accents (red radiators and lasers, warm orange gunfire, a green beacon).
- One hard key light (the sun), almost no fill: shadow sides go fully black.
- High contrast, slightly soft/filmic highlights (the reference also has grain and darkened frame edges; the game dropped those 2026-12-09, user).
- Stars are sparse and dim; at range, ships read as small bright specks.

**Weapons (1:02–1:25)**
- **Lasers:** very thin, *dim* dark-red lines — not glowing beams. As the emitter sweeps they
  leave faint red arcs that fade within a fraction of a second.
- **Point-defense / autocannon fire:** long, hair-thin pale (white to salmon) tracer lines; at
  high rates of fire they read as dashed lines crossing the frame. No glow halos.
- **Muzzle fire:** tiny warm orange-yellow flashes and a few short orange spark streaks thrown
  out at the gun, gone almost immediately.
- **Hits / intercepts:** no fireballs. A brief pinpoint flash, then a **cloud of tiny white glints
  streaming forward along the incoming round's direction** (a cone of fragments), twinkling as
  they tumble, slowly dispersing.
- **Railgun-class shots:** a single bright, thin white line.

**Ships**
- Engines: no long exhaust plume in the teaser. **Overridden 2026-12-06 by user request** (see
  "Drive plumes" below).
- Radiator panels glow a constant deep red.
- Bright point lights get a soft bloom and short four-point diffraction spikes — not anamorphic
  streaks.

## How the game matches it
| Reference trait | Implementation |
|---|---|
| Monochrome grade, hard light | `Battle._build_environment`: low neutral ambient, stronger sun, AgX tonemap, contrast/saturation adjustment; whiter default hull colour |
| Screen overlay | `scripts/battle/camera_grade.gd` (`CameraGrade`): optional colour fringing (PostFx preset). Grain and vignette **removed 2026-12-09** (user: "remove the on screen CRT effects"; the grain's hash also drew diagonal hatching across the whole screen) |
| Dim sparse stars | `shaders/starfield.gdshader` star brightness / density lowered, neutral galactic band |
| Rounds | `Projectile`: a soft glowing dot (`Fx.dot_material`) sized in screen pixels, plus a faint short tail capped in pixels. (The reference shows long thin tracer lines; the user prefers dots.) |
| Dim red lasers + sweep arcs | `WeaponMount._update_beam`: thin dark-red beam, plus faint fading copies (every other frame) that draw the sweep trail |
| Muzzle sparks | `Battle.on_weapon_fired` → `Fx.Debris` warm spark burst + tiny flash |
| Fragment glint clouds | `Fx.Debris` (MultiMesh of twinkling glints) for impacts, intercepts, flak bursts and ship deaths, streaming along the incoming round's velocity |
| Drive plumes (revised 2026-12-06, see below) | `Ship._build_drive` + `shaders/drive_plume.gdshader`: bright core at the nozzle and a long soft widening plume in each hull's drive colours |
| Red radiators | radiator emission is deep red, faintly lit at all times, brighter with heat |
| Diffraction spikes | `LensFlares` draws soft glow + four-point spikes (main + faint diagonals); anamorphic streaks and ghosts are off by default (`LensFlares.style`) |
| Dim dust | Dust motes are small soft dots at low alpha, so they never read as squares |

## Post-processing grades (2026-12-09, user)
F2 cycles (Shift+F2 back) while playing or watching a replay; the choice lasts the session;
`--post=N` starts with one. `scripts/battle/post_fx.gd` (`PostFx.PRESETS`) sets the battle
`Environment`: tonemapper, exposure, contrast, saturation, glow (intensity / bloom / threshold /
levels) and an optional colour grade, `adjustment_color_correction` built from per-channel curves
at 0 / mid / 1 (no extra screen pass). `CameraGrade` now only shows the preset name.
| # | Grade | Look |
|---|---|---|
| 0 | Baseline | empty space: AgX 1.1, contrast 1.12, saturation 0.85, glow 0.6 (threshold 1.2) |
| 1 | Jupiter | warm orange cast (curves mid 0.6 / 0.46 / 0.3, top 1.0 / 0.9 / 0.76), contrast 1.15, soft amber bloom (glow 0.8, bloom 0.04, threshold 1.05) |
The experimental presets (Clean, Film, Long lens, Mono, Hot glow) and the colour-fringing pass were
removed the same day (user).

**Decision (user, 2026-12-09):** skirmish battles in empty space use **Baseline** (preset 0, the
default). Planned: **location-dependent post-processing** once there are more places to fight
(`map.md`): each environment gets its own grade, e.g. near the Sun (hot, bright, bleached), around
Jupiter (orange), around Earth (blue). Likely shape: an environment definition that carries its
preset (tonemap, exposure, contrast, saturation, colour tint, glow) along with its sky and sun, applied
by `PostFx.apply` at battle start; the F2 presets are the starting point for those grades. (Switching presets in the technical replay's schematic mode turns glow back on.)

## Shadows: sharper, still softened (2026-12-09, user: "make shadows as sharp as possible")
The sun's shadows were soft and washed out: one 4096 shadow map stretched over 4 km, softened by
PCF filtering. **Softening kept** (user, 2026-12-09): fully hard filtering and then "very low"
both left shimmering shadow acne on faces the sun skims, which no shadow bias cured, so the
default soft filter (quality 2) and blur are back. Sharper edges now come from detail instead: an 8192 directional shadow map, a point-like sun
(`light_angular_distance` 0), and 4 splits **fitted around the watched ship every frame**
(`Battle._fit_shadow_splits`: the lock camera looks through a 6.5° lens from 250-2,500 m, so splits
starting at the camera left the ship in a coarse band, texels ~0.2-0.4 m, and the acne still
shimmered, user 2026-12-09. Split 1 runs to 150 m before the ship, split 2 is a 300 m slab around
it, 3 and 4 a little beyond; the distance is rounded to 25 m so they don't move every frame. Ships
beyond the last split cast no shadows. First version: fixed 5% / 20% / 50% of 4 km), and shadow bias 0.3 / normal bias
2.0 (the defaults 0.1 / 1.0 showed shadow acne: fine shimmering dot bands across the hull once
filtering was off; compared at 0.1/1.0, 0.3/2.0, 0.6/3.0). Edges are crisp, with visible
texel stair-steps up close. Cost: ~107-116 fps at the busiest moment of the seed-3 duel
(`--perf`).

## Rules for new effects
- **Rounds are dots, not lines** (user feedback 2026-12-06, twice). Each gun round is a soft
  glowing dot (`WeaponDef.tracer_dot_px`: autocannon 3.5, flak 4.5, railgun 6 px at 1080p) with
  only a faint short tail showing direction (`tracer_max_px`: autocannon 6, flak 4, railgun
  14 px). (The APS intercept dash went with APS, 2026-12-06.)
- **Effects ride with their source.** Muzzle flashes, impact flashes and transient flares carry
  the velocity of the ship that made them (`FxFade.velocity`, flare `vel`); at km/s a static
  flash was left behind and looked like a second, stale projectile (user report 2026-12-06).
  Tracer tails point along motion relative to the player (`Fx.observer_velocity`), i.e. how
  rounds actually move on screen.
- **Railgun slugs glow blue** (user request 2026-12-06): `tracer_color` (0.3, 0.6, 1.0) with
  `tracer_glow` 6 (blooms; other rounds use 2.5). Its muzzle flash and lens flare use the same blue,
  and every slug carries its own blue lens flare in flight (`WeaponDef.tracer_flare` 0.6, drawn by
  `LensFlares`; any weapon can set it).
- Prefer **thin lines and tiny points** over glowing volumes. Size them with `Fx.screen_width` /
  `Fx.pixel_world` so they stay ~1–3 px on screen at any distance.
- Hits make **fragments, not fireballs**: a 0.05–0.1 s pinpoint flash plus `Battle.spawn_debris`.
- Keep glow energies low (tracers 1.6, lasers 1.3); only drives, the sun and flashes should bloom.
- Colour only for accents: red (heat, lasers, hostile), warm orange (gunfire, sparks).
- Effects that lie along the player→target line (beams, the player's own tracers) go on
  `Fx.LAYER_NO_TELESCOPE`, because the telescope camera sits on that line.

## Tuning numbers
| Effect | Where | Key values |
|---|---|---|
| Grade | `Battle._build_environment` | ambient 0.3, sun 3.2, AgX exposure 1.1, contrast 1.12, saturation 0.85, glow threshold 1.2 |
| ~~Grain / vignette~~ | removed 2026-12-09 | |
| Impact glints | `Battle.spawn_impact` | damage x 0.5 glints (6–40), 15–60 m/s, 35° cone along the round, 1–2.5 s |
| Ship death | `Battle.spawn_explosion` | flare + three flashes (white, orange, deep orange, up to 1.8 s), 120 fragments 150–450 m/s, 80 sparks, 220 glints 10–110 m/s for 3–7 s, 24-energy light; camera shake 0.15–0.7 by distance. All move with the dying ship |
| Wreck chunks | `Wreck` (`ships.md` Destruction) | 4–6 tumbling hull chunks, hot glow + spark trails, 0–2 secondary blasts (`Battle.spawn_secondary`) |
| Drive plume | `Ship`, `drive_plume.gdshader` | 70 m x drive scale long (35% at idle-off fade), radius 2 -> 7.5 m x drive scale, lights in 0.12 s, dies in 0.45 s |
| Radiators | `Ship._update_visuals` | emission 0.25 + 3 x heat^2, deep red |


## Drive plumes (2026-12-06)
By user request the drives no longer follow the teaser's "no plume" look. They follow a second
reference image: a row of engines firing downward, each with a **small, intense, saturated core
at the nozzle** (cyan, blue or orange) that turns into a **long, soft, widening plume** of
lavender-blue glow fading out with distance. There are no hard edges: the plume reads as
glowing gas.

Implementation: `shaders/drive_plume.gdshader` on an open cone (`CylinderMesh` without caps).
- **Edge softness:** brightness falls off with view angle (`|N·V|^2`).
- **Core:** a hot term near the nozzle (`exp(-9·along)`).
- **Haze:** fades down the length (`(1-along)^1.6`).
- **Colour:** blends from the core colour to the haze colour over the first third.
- **Throat:** a bright sphere in the core colour covers the end-on view, when you look straight
  down your own burning drive.
- **Front view** (added 2026-12-06): seen from in front of the ship, the plume points away from
  the camera and the whole cone is edge-on, so the edge softness made it vanish (user report:
  reverse burns in FREE mode were barely visible). A front-view term keeps the gas glowing there:
  softness becomes `max(|N·V|^2, 0.75 · smoothstep(0.35, 0.95, front))`, where `front` is how
  directly the plume axis points away from the camera. It is not applied from behind, so the
  usual chase view (looking along the plume toward the ship) is unchanged and the haze can't wash
  over the hull.

Colours are per hull (`HullDef.drive_color`, `drive_haze_color`):

| Hull | Core | Haze |
|---|---|---|
| Harrow | cyan-blue | lavender |

The drive light and lens flares use the core colour.

## Attitude-thruster (RCS) puffs (2026-12-06)
Ships have no translation RCS, but their attitude thrusters are shown. `Ship._update_rcs` takes the
ship's **angular acceleration** from the attitude controller (`_update_rotation`) and fires every
nozzle whose torque helps it: each thruster block (`HullDef.rcs_ports`; empty = eight default
blocks at the hull corners) has nozzles up, down, outward, forward and aft, and a nozzle fires
when `torque · angular_accel > 0.35` (torque = `port × −exhaust`). Strength scales with
angular acceleration / `turn_accel`, so puffs appear as turns **start and stop** and vanish while
the ship coasts at its max turn rate, like the real thing. Jets snap on fast and fade over ~0.12 s.

Translation thrust (W/A/S/D/E/Q) fires them too: every nozzle whose exhaust points against the
commanded thrust (`-exhaust · thrust > 0.6`) puffs, at the input's strength.

Look: a cone (`rcs_jet_length`, Harrow 6.5 m) with `shaders/rcs_jet.gdshader`: an
**alpha-blended** white wisp, densest at the nozzle, fading along the jet and toward its edges,
and dimmed when seen end-on, plus a short denser core. Additive jets were tried first and bloomed
into white blobs over the sunlit hull (bloom starts at 1.2). The Harrow's ports are its eight
modelled thruster quads (`tools/harrow_model.py`; keep the two in sync).
