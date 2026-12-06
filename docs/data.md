# Data and content

All content is Godot Resources (`.tres`) loaded at startup by the `GameDB` autoload
(`scripts/autoload/game_db.gd`) from:

| Folder | Class | Accessor |
|---|---|---|
| `data/weapons/` | `WeaponDef` (`scripts/data/weapon_def.gd`) | `GameDB.get_weapon(id)`, `GameDB.weapons_for_slot(type)` |
| `data/hulls/` | `HullDef` (`scripts/data/hull_def.gd`) | `GameDB.get_hull(id)` |
| `data/enemies/` | `EnemyDef` (`scripts/data/enemy_def.gd`) | `GameDB.get_enemy(id)` |

Every resource needs a unique `id` (String). Every field is documented inline in its script
and can be edited in the Godot inspector.

## Adding a weapon
1. Duplicate a `.tres` in `data/weapons/`, change `id`, `display_name`, `kind`, `size` (0 S, 1 M, 2 L, 3 XL; ignored for missiles).
2. Tune its numbers. It appears automatically in the skirmish dropdowns for matching hardpoints.
3. Add it to the roster table in `docs/weapons.md`.

## Adding a hull
1. Duplicate a hull `.tres`. Set `half_extents` to match the model.
2. Define `hardpoints` (ids must be unique per hull), `aim_points` (≤5) and `model_parts`.
3. Player hulls also need `default_loadout`. (The skirmish menu currently always uses "harrow".)

## Adding an enemy
1. Create a hull for it (or reuse one), then an `EnemyDef` pointing at it with `loadout`,
   `pd_modes` and AI tuning (`docs/ai.md`).
2. It appears automatically in the skirmish opposition list.

## Drive colours
`HullDef.drive_color` (plume core / drive light / flare) and `drive_haze_color` (plume haze).

## Model parts (`ShipModelBuilder`)
`{"shape": "box"|"cylinder"|"sphere", "size": Vector3, "pos": Vector3, "rot": Vector3 (deg),
"color": Color, "accent": bool, "emit": float, "tag": "radiator"}`.
Cylinders run along Z: `size.x` = front radius, `size.y` = back radius, `size.z` = length.
`accent` uses the team colour (blue player, red enemy). `tag: radiator` parts glow with heat.

## Note on hand-edited .tres
Files were written by hand without `uid=` entries; Godot adds uids when it re-saves them.
Both forms load fine.
