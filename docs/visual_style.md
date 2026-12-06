# Visual style reference — "The Lunar War" teaser

Adopted 2026-12-05 by user request: match the look of *The Lunar War – Setting Teaser*
(YouTube `LEpm1_j1dYM`), especially the weapon effects at 1:02–1:25. Frames were captured and
studied at 1:02, 1:04–1:25 in 1–2 s steps, plus 0:12, 0:30, 0:45, 0:56.

## What the reference looks like

**Grade and light**
- Near-monochrome: white/light-grey hulls, grey lunar surface, black space. Colour appears only
  as small accents (red radiators and lasers, warm orange gunfire, a green beacon).
- One hard key light (the sun), almost no fill: shadow sides go fully black.
- High contrast, slightly soft/filmic highlights, subtle grain, darkened frame edges.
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
| Grain + vignette | `scripts/battle/camera_grade.gd` (`CameraGrade`): full-screen grain and vignette under the HUD |
| Dim sparse stars | `shaders/starfield.gdshader` star brightness / density lowered, neutral galactic band |
| Rounds | `Projectile`: a soft glowing dot (`Fx.dot_material`) sized in screen pixels, plus a faint short tail capped in pixels. (The reference shows long thin tracer lines; the user prefers dots.) |
| Dim red lasers + sweep arcs | `WeaponMount._update_beam`: thin dark-red beam, plus faint fading copies (every other frame) that draw the sweep trail |
| Muzzle sparks | `Battle.on_weapon_fired` → `Fx.Debris` warm spark burst + tiny flash |
| Fragment glint clouds | `Fx.Debris` (MultiMesh of twinkling glints) for impacts, intercepts, flak bursts and ship deaths, streaming along the incoming round's velocity |
| Drive plumes (revised 2026-12-06, see below) | `Ship._build_drive` + `shaders/drive_plume.gdshader`: bright core at the nozzle and a long soft widening plume in each hull's drive colours |
| Red radiators | radiator emission is deep red, faintly lit at all times, brighter with heat |
| Diffraction spikes | `LensFlares` draws soft glow + four-point spikes (main + faint diagonals); anamorphic streaks and ghosts are off by default (`LensFlares.style`) |
| Dim dust | Dust motes are small soft dots at low alpha, so they never read as squares |

## Rules for new effects
- **Rounds are dots, not lines** (user feedback 2026-12-06, twice). Each gun round is a soft
  glowing dot (`WeaponDef.tracer_dot_px`: autocannon 3.5, flak 4.5, railgun 6 px at 1080p) with
  only a faint short tail showing direction (`tracer_max_px`: autocannon 6, flak 4, railgun
  14 px). The APS intercept is a ~60 px dash ending at the threat, not a line from the ship.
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
| Grain / vignette | `camera_grade.gd` | grain 0.045, vignette 0.55 |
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
| Kite | orange | lavender |
| Mauler | blue | violet |
| Harrier | orange-red | lavender |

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
