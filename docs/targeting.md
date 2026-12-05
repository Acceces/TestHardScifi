# Targeting computer and telescope window

The player never aims a weapon directly. They choose the **target** (Tab), the **aim point**
on it (telescope window), the **ship orientation** (which weapons bear) and **when** each group
fires. The targeting computer does the ballistics.

## Lead solution (`FireControl.lead`)
For unguided rounds: solve `|rp + rv·t| = s·t` for the smallest positive `t`, where `rp` is the
target position relative to the muzzle, `rv` the target velocity relative to the **shooter**
(rounds inherit ship velocity) and `s` the muzzle speed. The aim direction is `rp + rv·t`.
Assumes the target keeps a constant velocity, so **jinking and quick boosts defeat it**: that is
the intended counterplay and the reason range matters.

Then `FireControl.spread` adds a random cone of `spread_deg`. Lasers aim straight at the point
(light speed) with a small pointing jitter; missiles just launch and steer themselves.

Each `WeaponMount` publishes `engaged_target`, `aim_dir`, `lead_time`, `in_arc`, `in_range`,
`has_solution` every frame for the HUD and AI.

## Aim point
`Ship.aim_local` is a point in the **target's local space**. All of the player's weapons that
engage the locked target aim at `target.global_transform * aim_local`. Because it's stored
locally, it stays on the same part of the hull as the target rotates. Cycling targets resets
it to the centre. AI ships always aim at the centre.

There are no armour zones or subsystems yet (decision G). Today the aim point only changes
where shots go: aiming at the edge of a hull makes more rounds miss. Subsystem damage will
make it matter (`roadmap.md`).

## Telescope window (`scripts/ui/targeting_window.gd`)
A 400×260 picture-in-picture in the bottom-right corner. It renders the same world through a
second camera placed on the player→target line of sight, slid toward the target so the hull
fills the view (same viewing angle as from the player's ship, just magnified). Up is the
player ship's up, so rolling your ship rolls the view.

- **Hold Alt** — mouse movement moves the aim crosshair instead of steering the ship, 1:1 in
  window pixels ("as if it is the mouse"). Clamped to 1.25× the hull box.
- **1–5** — snap to the target hull's `aim_points` presets (shown as small numbered dots).
- Header: target name, range, current aim label (preset name or MANUAL).
