# Map layer — direction (not built)

**Decision (2026-12-05): option 3, hybrid orbital chart, locked in for now.**

## Concept
Each sector is a 2D chart of a real system (for example the asteroid belt → Jovian moons →
Saturn system). Locations sit on it: stations, derelicts, anomalies, enemy patrols, quest
givers, the sector boss. The player can fly to **any** location, but every transfer costs
**time** and **propellant/delta-v** based on the orbital distance, and a **clock** advances:
a pursuing fleet, an advancing war front, or a deadline. That gives sandbox freedom
(routes, detours, quests spanning several locations) while the clock keeps runs short and
makes every refit or resupply detour a real cost.

## Already decided pieces that live here
- Refits only at stations (decision 16).
- Integrity is repaired at stations/events (decision 10; APS and its reserve were removed 2026-12-06).
- Battles: mix of squads, rival duels, capital-ship bosses (decision 19).
- Location types to start with: combat, elite/rival, event, station (shop + repair),
  derelict (salvage), anomaly, boss (decision 25).
- Text events with choices, some gated by equipment (decision 27).
- Autosave at locations; no reloading after death (decision 29).
- No run-level fuel resource for now (decision 14) — note this conflicts slightly with
  "transfers cost propellant"; resolve when designing the map (open question in `roadmap.md`).

## Open questions
- Exactly what the clock is, and what happens when it runs out.
- Whether transfer cost uses real orbital mechanics (Hohmann-ish windows) or a simplified distance cost.
- Run length target (was deferred until the map style was chosen).

## Battle environments (idea, user 2026-12-09)
Locations will put fights in different surroundings: close to the Sun, around Jupiter, around
Earth, empty space, and so on. Each environment brings its own **post-processing grade**, so the
place reads at a glance: Jupiter orange, Earth blue, near the Sun hot and bleached; empty space
keeps the Baseline grade (`visual_style.md`, "Post-processing presets").

Setting for the map (`lore.md`): travel runs on beamed transfers from the Swarm's networks (a
service, paid per transfer; 1g, the system days apart), with beam corridors, network hubs,
derelict networks and mirror manufacturers as candidate locations and factions.

