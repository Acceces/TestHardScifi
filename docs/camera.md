# Camera and space visuals

## Long-lens camera (`scripts/battle/battle_camera.gd`)
Goal: the look of The Expanse's ship shots, as if a camera very far away is zoomed in on the ship.

- **FOV 6.5°** (vertical), **650 m** behind the player by default; mouse wheel zooms the
  distance between 250 m and 2500 m (the framing scales with it).
- The camera sits on the line from the **target through the player**, so the target is always
  in front and the camera stays locked onto it (decision 4). With no target it looks along the
  ship's nose.
- Offsets (fractions of distance): `offset_up` 0.045, `offset_right` 0.05, `look_ahead` 1.2.
  This puts the player in the lower-left third with the target near the centre and not hidden
  behind the player.
- **Operator lag:** the camera tracks the ship's velocity with a delay, so hard burns make the
  ship surge or fall back in frame before the camera catches up (capped at 5% of distance).
- **Handheld drift** (slow sine wobble) and **shake** (hits, railgun shots,
  nearby explosions), both scaled with distance.
- **Tracking:** while locked, the camera follows the line of sight tightly (`TRACK_RATE` 30/s)
  and aims slightly ahead of it using the relative velocity (`rel + rel_v / rate`), which cancels
  the smoothing lag. During high-speed flybys the target stays in frame (measured lag ~0.02°,
  versus ~2° and seconds of lost lock with the old fixed 5/s smoothing; user report 2026-12-06).
- **Kills:** when the locked target is destroyed it stays locked for 0.5 s
  (`PlayerController.DEATH_HOLD`, user request 2026-12-06), so the camera watches the wreck break
  up; then the nearest enemy is locked and the camera pans over (below). `Ship.death_time` marks
  when a ship died.
- **Target switches** still pan smoothly: for `SWITCH_TIME` (0.6 s) after the target changes the
  rate eases from 5/s back up to 30/s.

Telephoto compression makes the distant enemy look big relative to the player, and makes
background stars sweep quickly when the camera pans.

## Speed cues
- **Starfield** (`shaders/starfield.gdshader`): procedural, computed per pixel from view
  direction, so stars stay pin-sharp at a 6° FOV. Three density layers, colour temperature
  variation, faint galactic band for large-scale orientation.
- **Dust** (`scripts/battle/dust_field.gd`): 700 world-fixed billboard motes in a 320 m box
  that wraps around the player. They don't move, so your own motion streams them past.

## Camera modes: LOCK and FREE (C toggles, 2026-12-06)
Replaced the earlier hold-C free look. `BattleCamera.free_mode`, switched by `PlayerController`.
Each battle starts in LOCK; the mode is kept when the battle ends.

**LOCK** (default) is everything above: telephoto 6.5° chase camera on the locked target, mouse
steers the nose (middle mouse nose tracking), wheel = distance.

**FREE**:
- Mouse motion moves the camera freely around the ship (`free_rotate`, 0.003 rad/px, kept off the
  poles).
- **Mouse-aim:** every frame the ship's desired heading is the camera's aim direction
  (`aim_direction`), so the nose swings after the camera at the hull's turn rate (tested: a 73°
  aim change is caught in ~1.5 s). Not while nose tracking or the velocity-match autopilot is
  steering, and not while **Alt** is held: Alt = look around without steering; releasing it
  returns the view to the aim the ship was following.
- Framing: closer (190 m) with the ship below the screen centre; 40° view that the **wheel**
  zooms between 15° and 60° (`free_fov`). Distance, offsets and FOV blend smoothly on switching
  (`_mode_k`), and switching back to LOCK pans to the target over the usual 0.6 s.
- Weapons are unchanged: fire control keeps engaging the locked target.
- The stop hold (R, `controls.md`) overrides mouse-aim while held, so you can brake without
  swinging the camera round.
- HUD: flight aids instead of LOCK's steering markers (`hud.md`). No mode tag.

## Lens flares (`scripts/battle/lens_flares.gd`, added 2026-12-05)
Screen-space flares for the telephoto look, drawn additively in a CanvasLayer above the 3D view
and below the HUD. `LensFlares.style`:
- `"spikes"` (default, matches `visual_style.md`): soft core glow + four-point diffraction spikes
  (faint diagonals for strong sources), no ghosts.
- `"anamorphic"`: core glow, a long thin blue horizontal streak, and ghost discs/rings mirrored
  through the screen centre for strong sources.

Over everything 3D (still under the HUD), `CameraGrade` adds optional colour fringing from the post-processing preset (its film grain and vignette were removed 2026-12-09, user: "remove the on screen CRT effects").

| Source | Strength | Ghosts |
|---|---|---|
| Sun (from the battle's DirectionalLight3D) | strong; fades toward the frame edge and when a ship hull covers it (0.12 s) | yes |
| Drive plumes (every burning nozzle) | throttle × how directly the plume points at the camera (cubed) × apparent size, so distant ships flare little and your own drive burning toward the camera flares hard | when facing the camera |
| Missile motors (while burning) | small | no |
| Rounds with `WeaponDef.tracer_flare` > 0 (railgun slugs) | that value (railgun 0.6), in the round's colour | no |
| Explosions (`Battle.spawn_explosion`) | by blast size, 0.9 s fade | when large |
| Railgun discharges | 0.25 s | yes |
| Impacts on ships (`Battle.spawn_impact`) | damage / 70, 0.25–0.8, 0.25 s, rides with the target | no |
| Flak bursts | 0.35, 0.2 s | no |
| Rounds and missiles shot down (PD fire, flak, interceptors; `Battle.add_kill_flare`) | missiles 1.0 for 0.4 s, rounds 0.65 for 0.3 s; PD/flak kills warm; rides with the fragments. Raised from 0.2–0.3 on 2026-12-06 so kills read | missiles only |

`Battle.add_flare(pos, color, strength, life)` adds a transient source. `LensFlares.strength`
scales everything (0 disables). Flares are not occluded except the sun.

## Sun
The sky shader draws a sun disc (angular radius ~0.12°, roughly the asteroid belt) in the
direction of the scene's DirectionalLight3D (`LIGHT0_DIRECTION`), bright enough to bloom.
With the narrow FOV it is only in frame when the camera faces it; then ships between the camera
and the sun are backlit silhouettes. `--sun-ahead` puts the sun just up-right of the starting
view for checking flares.

## Lighting
One directional "sun" with shadows, low ambient, ACES tonemapping, glow. Drive plumes,
tracers, beams and flashes are additive unshaded meshes bright enough to bloom.
