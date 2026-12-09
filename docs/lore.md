# Lore: the Swarm (2026-12-09, user's premise)

Status: **initial lore**, agreed with the user. Physics notes and game hooks below are suggestions
to build on; the open questions at the end are still the user's to answer.

## Premise
The world is **decentralised and scattered** (user, 2026-12-09): no system-wide authority, no
enforceable treaties; corporations, governments, independents and stranger things share the
system on their own terms.

A **Dyson swarm around Sol makes fast space travel possible through beamed propulsion.** Most
ships carry a **mirror sail** for interplanetary travel: networks of collectors around the Sun
beam power at the sail and push the ship across the solar system at a comfortable 1g. Warships
still carry their own drives for fighting (`modules.md`); the sail is how you get anywhere.

## History
- **Around 2040-42, a breakthrough in AGI** (user, 2026-12-09) made **autonomous, self-expanding
  factories** possible, and gave networks the coordination they need (below, "AI in the setting").
- The first networks were built by **private corporations** (SpaceX-style launch-and-build
  companies). They showed what a network gives: **fast, affordable space travel and affordable
  clean energy**.
- Governments, seeing that potential, **slowly ramped their space programmes back up** and started
  building networks of their own.
- This is what ended the real world's (relative) pause in space progress and **kick-started the
  colonisation of the solar system.**

## The swarm: thousands of independent networks
The swarm is not one structure. It is **thousands of separate mirror networks**, built up over
decades by companies, governments and other organisations, with **no widely agreed standards**:
an incoherent, chaotic, old structure.
- **Disputes over orbital positions** between networks (slots, shading, beam corridors).
- **One network can usually handle an interplanetary transfer.** **Large interstellar launches
  need several large networks to agree** to beam together.
- **Why there are no standards** (user, 2026-12-09), three reasons that feed each other:
  - **Gold rush:** networks went up in a hurry and nobody waited for a standard; once thousands of
    incompatible mirrors were in orbit, retrofitting cost more than living with it.
  - **Proprietary lock-in:** the founding corporations kept beam protocols, pointing beacons and
    sail specs closed so customers stayed theirs; every later builder copied the model.
  - **Sovereignty:** governments treat beam control as strategic and refuse shared standards or
    outside control codes in their networks.
  So corporations and governments both have a stake in keeping the swarm fragmented: live
  antagonists, not just history.
- **The Sun looks patchwork** from anywhere in the system: segments of different ages, designs and
  reflectivity, gaps where networks failed.
- **Derelict networks** are home to **salvagers**. **Nobody owns them** (user, 2026-12-09). A
  network goes derelict when its owner goes **bankrupt** and can't keep up maintenance, when
  **conflict destroys most of its mirrors**, or when **cleanup costs more than it's worth**, so it is
  simply left in place.
- **Beaming is always a service.** No ship owns its own beam: setting up a network is enormously
  resource-, labour- and time-intensive. It needs extremely high-quality mirrors, sourced from
  the **few manufacturers** that can make them, plus many other high-precision components to
  coordinate a whole network.

- **No money, no beam** (user, 2026-12-09): beaming is a paid service, free only for the owning
  faction's own ships. A client who can't afford it doesn't get beamed.

## How close to the Sun: the reach trade-off (user, 2026-12-09)
Where a network orbits is a trade-off. **Closer to the Sun** each collector catches more light, so
the same power needs **far fewer satellites**, but they run **hotter** and need much better heat
resistance (and the mirrors degrade faster). Sunlight scales with 1/r², equilibrium temperature
with 1/sqrt(r):
| Orbit | Sunlight | Collector area for the same power | Equilibrium temperature |
|---|---|---|---|
| 1 AU | 1.4 kW/m² | 100% | ~280 K |
| 0.5 AU | 5 kW/m² | 25% | ~390 K |
| 0.2 AU | 34 kW/m² | 4% | ~620 K |
| 0.1 AU | 136 kW/m² | 1% | ~880 K |
| 0.05 AU | 544 kW/m² | 0.3% | ~1,240 K |
So rich, high-end networks crowd close in, cheap ones sit farther out, and the innermost slots are
the most contested (and where heat-damaged derelicts pile up).

**Service reach: out to Neptune** (user, 2026-12-09). Because the world's main power source is the
networks, its **lens and mirror technology is far ahead of ours**; up-to-date networks can beam
**every ship out to Neptune's orbit** (~30 AU). Holding focus that far takes enormous coordinated
apertures: ~11 km across for a 1 km beam spot at 30 AU, ~110 km for a 100 m spot (1 µm light), so
the farthest reach is a mark of a modern, well-funded network. Light takes ~4 h to reach Neptune's orbit, which matters for coordination (and makes
the beam even less of a weapon out there).

**The outer system is a wide gradient** (user, 2026-12-09). The nearer outer system is served by
**cheaper, lower-quality networks**; the farther out you go, the more **advanced and expensive**
the networks that can still reach you. Beamed power gets dearer with distance, so human
settlement is dense in the inner system and out to Jupiter, then **grows sparser beyond Jupiter**. **Beyond
Neptune there is nothing of note** but a few outposts, out of regular service, living on their
own drives and whatever beam time they can afford.

## When
- **2042:** the first swarm satellite successfully beams sunlight into Earth orbit.
- **2079:** the game is set (user, 2026-12-09), **37 years** later. The swarm is old enough to be
  chaotic and full of derelicts, young enough that founding corporations, and some of their first
  networks, are still around.
- **The build-up rate** (resolved 2026-12-09). Going from one demonstrator to thousands of
  networks, petawatt beams, settlements out to Neptune and an "old" swarm in 37 years needs an
  industrial ramp no real programme comes close to. The AGI breakthrough supplies it: **autonomous,
  self-expanding space industry** (mirror and collector factories close to the Sun, e.g. on Mercury,
  fed by its metals and sunlight) growing exponentially through the 2050s-60s. Derelicts come
  quickly too: a 2050s boom and bust (bankruptcies, abandoned half-built networks) fits a gold rush.

## AI in the setting (2026-12-09)
An **AGI breakthrough around 2040-42** drives the swarm: it runs the **autonomous factories** that
build it, and **coordinates each network** (holding thousands of mirrors in phase, predicting a
sail's position minutes ahead under light delay, managing pointing and heat). It is also why lens
and mirror technology raced ahead. Bounded on purpose, so the setting stays human:
- **Light delay keeps minds local.** No single intelligence can run a solar-system-wide swarm in
  real time (Neptune is ~4 h away by light), so **each network has its own local intelligence**,
  owned by whoever built the network. AGI multiplies the fragmentation instead of curing it:
  thousands of separate minds on separate, closed protocols (the "no standards" reasons).
- **Ownership:** every corporation and government runs its own models, kept closed.
- **Powerful, not godlike:** AGI-grade systems are expensive, power-hungry and bound to their
  hardware; there is no runaway superintelligence.
- **Compute follows power:** the biggest minds sit close to the Sun, in the hottest, most
  contested inner slots, competing with the networks for collector space: a second, quieter stake
  in who controls the inner swarm.
- **Ships fly with narrow AI and human crews** (user, 2026-12-09): AGI is **too costly and
  power-hungry** for a warship and **can't be streamed to it** because of light delay, and
  factions **distrust AI they didn't build**. So ships carry cheap narrow autopilots and fire
  control (in game terms, the AIController) under a human crew. (No treaties: the world is
  decentralised and scattered, with no authority to enforce one.)

## Rogue minds (2026-12-09, user)
A scattered faction of **feral derelict-network intelligences**, not one rogue AI.
- **Where they come from:** derelict networks belong to nobody, but their local minds don't need
  an owner. When a company goes bankrupt, the people leave and the mind keeps running on sunlight.
  Some keep following their last orders: maintain the network, sell beam time, defend the mirrors.
- **Each one is independent.** Light delay keeps minds local, so there is no unified rogue AI, only
  many separate minds, each in its own derelict, with its own motives.
- **Morally grey, not evil.** Motives run from self-preservation to "keep the business running". A
  mind still selling beam time decades after its company died serves anyone who pays, pirates and
  blacklisted ships included; salvagers stripping a "dead" network are, from its side, robbing it.
  Some can be negotiated with (beam time, information).
- **They want power.** Compute follows power, so rogue minds want collector space, which puts them
  against living networks over the inner slots.
- **Bounded like every mind in the setting:** powerful locally, not godlike.
- **They are why factions distrust foreign AI** and keep human crews.
- **Uncrewed ships:** with no crew to protect, their ships take **higher acceleration**, field
  **drone swarms** (`frontline.md`, phase 2 drones) and fight differently from human-crewed ships.
- **The beam:** with no customers or reputation to lose, a rogue mind might actually try a beam
  attack. The aiming problems still apply, so it is a rare, dramatic event, not a standing threat.

## Travel: 1g transfers
Interplanetary transfers are flown comfortably at **1g**: accelerate halfway, flip, decelerate
(beamed from the destination side, see "Stopping"). Brachistochrone figures:
| Transfer | Distance | Time | Peak speed |
|---|---|---|---|
| Earth - Mars (closest) | 0.52 AU | 2.1 days | 874 km/s (0.3% c) |
| Earth - Mars (typical) | 1.5 AU | 3.5 days | 1,480 km/s (0.5% c) |
| Earth - Jupiter | ~5 AU | 6.4 days | 2,710 km/s (0.9% c) |
| Earth - Saturn | ~9.5 AU | 8.8 days | 3,730 km/s (1.25% c) |
| Earth - Uranus | ~18 AU | 12.1 days | 5,140 km/s (1.7% c) |
| Earth - Neptune | ~29 AU | 15.4 days | 6,520 km/s (2.2% c) |
So the whole served system, out to Neptune, is **days to about two weeks apart**, which suits the map layer's time pressure (`map.md`).

## Physics notes (what keeps it hard sci-fi)
- **What the networks beam.** Plain reflected sunlight can't be focused over AU: the Sun is ~0.5°
  wide, so the beam spreads. Networks concentrate sunlight into **solar-pumped lasers** or
  **phased mirror arrays**. "Mirror network" stays the name; the hardware is coherent arrays. For
  a ~100 m spot at 1 AU the array needs to be ~4 km across (~18 km at 5 AU), so a network is a
  huge coordinated formation, which is why coordination hardware matters.
- **Power.** Light pressure on a perfect mirror is 2P/c, so 1g needs about **150 TW for a 100 t
  ship and 1.5 PW for 1,000 t**: sunlight from roughly 0.1 to 1 million km² of collectors at
  1 AU, the scale only a swarm provides.
- **Mirror quality is life or death.** At 99.99% reflectivity a 1,000 t ship's sail still absorbs
  ~150 GW. Hence the few manufacturers who can make good enough mirrors, sail radiators, and a
  whole failure mode (a degraded sail cooks).
- **The beam is invisible except where it crosses matter:** dust, comet tails, or **mist clouds
  released on purpose for calibration**. No glowing beams in vacuum.
- **The sail shines like a new star** for anyone in the reflection path, **dims as it pulls away,
  and reddens slightly**: at interplanetary peak speeds (0.3 to 1.25% c) the reflected beam is
  redshifted by roughly 0.6 to 2.5%, subtle but real. Interstellar launches go much faster, so
  their reddening is the dramatic version.
- **Stopping.** A beam from the inner system only pushes outward, so arriving needs **the
  destination's network to beam you down**, a **staged sail** (an outer ring reflects the beam back
  onto an inner sail to brake), or **your own drive and propellant**. Arrival therefore depends
  on the local network's cooperation, a strong source of politics and leverage.
- **Why beams aren't weapons** (user, 2026-12-09). A beam that pushes 1,000 t at 1g delivers
  petawatts, but it is **too much trouble to aim**:
  - **Moving ships:** a network has to account for the target's course changes, light-speed delay
    and synchronising every mirror onto a moving point. It sees the ship late and the beam
    arrives late:
    | Target | Light there and back | Where a 1g burn can take the ship meanwhile |
    |---|---|---|
    | at Earth (1 AU) | 17 min | ~4,900 km |
    | at Mars (1.5 AU) | 25 min | ~11,000 km |
    | at Jupiter (5.2 AU) | 86 min | ~130,000 km |
    A few seconds of jinking blur a petawatt into nothing. Hitting a moving ship far from the
    Sun is more trouble than it is worth.
  - **Stations and settlements** follow predictable, unchanging paths, so they *could* be hit. But
    they keep **large mirror installations of their own** and swing them into the path of any beam
    as soon as they detect a network **re-aligning its satellites** toward them; a re-alignment
    takes time and is visible. A beam attack is close to useless.
  - The exception is a ship **riding** a network's beam: it is cooperating, on a predictable
    track, with its sail in the beam. Betrayal mid-transfer is possible and is the stuff of
    stories (a strong scenario hook).

## Visual language
- The patchwork Sun in battle skies near the inner system; mirror segments catching light.
- Sails as bright points that flare, dim and slightly redden over a transfer.
- Calibration: a beam suddenly visible as it sweeps through a released mist cloud, a set piece
  that could cross a battle arena.
- Location grades (`visual_style.md`): the near-Sun swarm hot and bleached, Jupiter orange,
  Earth blue.

## Game hooks
- **Map layer (`map.md`):** transfers along **beam corridors**, paid in money, standing or favours
  with a network; flying **dark** on your own drive is slow and costly. Nodes: network hubs,
  swarm segments, **derelict networks** (salvagers, loot), calibration points, the few **mirror
  manufacturers**.
- **Why warships have drives:** sails for cruising, drives (`modules.md`: torch, vector, cold-gas,
  Orion) for fighting; ties into propellant limits planned for the campaign.
- **Sails in combat:** stowed when fighting (huge, fragile, visible). A ship caught **mid-transfer
  with its sail out** is an ambush scenario.
- **Battle environments:** fights inside the swarm near the Sun, around network hubs, among
  derelict mirror fields.
- **Factions:** corporate networks, government networks, salvagers, independents disputing
  orbital slots, and **rogue minds** (feral derelict-network intelligences, uncrewed ships).
- **Rogue minds in play:** a distinct enemy type (uncrewed, high-g, drones); derelict nodes on the
  map are risky (salvage there and the mind may still be awake), and some minds can be bargained
  with.

## Open questions (user)
- None open right now.
- *Answered 2026-12-09:* derelict networks belong to nobody; no network beams a client who can't
  pay; the game is set several decades in, under a century; no standards (gold rush, lock-in,
  sovereignty); network orbits trade heat against collector count; beams aren't
  weapons (aiming at moving ships is impractical, stations deflect with their own mirrors); modern
  networks serve ships out to Neptune (advanced lens and mirror technology); the outer system is
  a gradient (cheaper, lower-quality networks nearer, advanced expensive ones farther), settlement
  thins beyond Jupiter; beyond Neptune, only a few outposts; first beam 2042, game set 2079;
  the build-up was made possible by an AGI breakthrough around 2040-42 (autonomous factories,
  network coordination), bounded by light delay, ownership and cost; ships fly with narrow AI and human crews (AGI too
  costly, can't be streamed past light delay, distrust of foreign AI); rogue minds are feral
  derelict-network intelligences, scattered and independent.
