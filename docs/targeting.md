# Targeting computer and telescope window

The player never aims a weapon directly. They choose the **target** (Space), the **aim point**
on it (telescope window), the **ship orientation** (which weapons bear) and **when** each group
fires. The targeting computer does the ballistics.

## Lead solution (`FireControl.lead`)
For unguided rounds: solve `|rp + rv·t| = s·t` for the smallest positive `t`, where `rp` is the
target position relative to the muzzle, `rv` the target velocity relative to the **shooter**
(rounds inherit ship velocity) and `s` the muzzle speed. The aim direction is `rp + rv·t`.
Assumes the target keeps a constant velocity, so **jinking and dodges defeat it**: that is
the intended counterplay and the reason range matters.

Then `FireControl.spread` adds a random cone of `spread_deg`. Lasers aim straight at the point
(light speed) with a small pointing jitter; missiles just launch and steer themselves.

Each `WeaponMount` publishes `engaged_target`, `aim_dir`, `lead_time`, `in_arc`, `in_range`,
`has_solution` every frame for the HUD and AI.

## Aim point
`Ship.aim_local` is a point in the **target's local space**. All of the player's weapons that
engage the locked target aim at `target.global_transform * aim_local`. Because it's stored
locally, it stays on the same part of the hull as the target rotates. Cycling targets resets
it to the centre. When the target is destroyed it stays locked for 0.5 s before the nearest
enemy is picked automatically. AI ships always aim at the centre.

There are no armour zones or subsystems yet (decision G). Today the aim point only changes
where shots go: aiming at the edge of a hull makes more rounds miss. Subsystem damage will
make it matter (`roadmap.md`).

## Telescope panel (`scripts/ui/targeting_window.gd`)
A Field Console panel (420 px, bottom-right) holding a 400×240 picture-in-picture. It renders
the same world through a second camera placed on the player→target line of sight, slid toward
the target so the hull fills the view (same viewing angle as from the player's ship, just
magnified). Up is the player ship's up.

- Header: TELESCOPE, target name in accent text on the right (NO LOCK when there is none).
- **Hold Alt** — mouse movement moves the aim crosshair instead of steering the ship, 1:1 in
  view pixels ("as if it is the mouse"). The crosshair turns accent while Alt is held. Clamped
  to 1.25× the hull box.
- **1–5** — snap to the target hull's `aim_points` presets (small numbered dots in the view).
- Below the view: the target's APS and Integrity bars, then `AIM` (preset name or Manual) and
  `RANGE`, with `ALT Drag  1-5 Presets` hints on the right.
