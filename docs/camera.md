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
- **Handheld drift** (slow sine wobble) and **shake** (hits, railgun shots, quick boosts,
  nearby explosions), both scaled with distance.
- The forward direction is smoothed (slerp) so target switches pan instead of cutting.

Telephoto compression makes the distant enemy look big relative to the player, and makes
background stars sweep quickly when the camera pans.

## Speed cues
- **Starfield** (`shaders/starfield.gdshader`): procedural, computed per pixel from view
  direction, so stars stay pin-sharp at a 6° FOV. Three density layers, colour temperature
  variation, faint galactic band for large-scale orientation.
- **Dust** (`scripts/battle/dust_field.gd`): 700 world-fixed billboard motes in a 320 m box
  that wraps around the player. They don't move, so your own motion streams them past.

## Lighting
One directional "sun" with shadows, low ambient, ACES tonemapping, glow. Drive plumes,
tracers, beams and flashes are additive unshaded meshes bright enough to bloom.
