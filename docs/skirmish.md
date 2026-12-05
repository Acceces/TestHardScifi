# Skirmish test bench

`scripts/ui/skirmish_menu.gd` (`SkirmishMenu`). A temporary front end while only the combat
layer exists (decision N). It will be replaced by the map layer's station refits and encounters.

- **Loadout:** one dropdown per hardpoint of the player hull, listing every weapon whose
  `slot_type` matches the hardpoint type, plus "(empty)". The fire key for each hardpoint is shown.
- **PD mode:** checkbox enabled only for `pd_capable` weapons; it resets to the weapon's
  `pd_default` when you change the weapon.
- **Opposition:** a 0–5 count per enemy archetype. LAUNCH is disabled while the total is 0.
- After a battle, the menu reopens with the previous configuration.

Default config (`SkirmishMenu.default_config()`): Harrow with its default loadout vs 1 Kite +
1 Mauler.
