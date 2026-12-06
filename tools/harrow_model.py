"""Generates the Harrow's model_parts (data/hulls/harrow.tres). Run: python3 tools/harrow_model.py
Forward is -Z, up +Y, metres. Hardpoints (unchanged): spinal (0,-0.8,-30), dorsal turret (0,4.6,-7),
ventral turret (0,-4,3), cells (0,4,6); drive nozzle (0,0,26). See docs/ships.md "Harrow model"."""
import re

LIGHT = (0.64, 0.65, 0.66)
PLATE = (0.5, 0.51, 0.53)
MID = (0.4, 0.41, 0.43)
DARK = (0.24, 0.245, 0.26)
BELL = (0.3, 0.31, 0.33)
ORANGE = (0.95, 0.42, 0.1)
parts = []

def v(x): return "Vector3(%g, %g, %g)" % tuple(x)
def c(x): return "Color(%g, %g, %g, 1)" % tuple(x)

def add(shape, size, pos, color=None, **kw):
    d = {"shape": shape, "size": size, "pos": pos}
    if color is not None: d["color"] = color
    d.update(kw); parts.append(d)

def octo(front, back, length, pos, color, scale=None, **kw):
    if scale: kw["scale"] = scale
    add("cylinder", (front, back, length), pos, color, segments=8, rot=(0, 0, 22.5), **kw)

def mirror(fn, *a, **kw):
    """Call fn twice, the second time with x (pos/rot z/y) mirrored."""
    fn(*a, **kw)
    a2 = list(a)
    for i, x in enumerate(a2):
        if isinstance(x, tuple) and len(x) == 3 and i == 1:  # pos
            a2[i] = (-x[0], x[1], x[2])
    kw2 = dict(kw)
    if "rot" in kw2: kw2["rot"] = (kw2["rot"][0], -kw2["rot"][1], -kw2["rot"][2])
    fn(*a2, **kw2)

def box(size, pos, color, **kw): add("box", size, pos, color, **kw)
def mbox(size, pos, color, **kw):
    box(size, pos, color, **kw)
    k2 = dict(kw)
    if "rot" in k2: k2["rot"] = (k2["rot"][0], -k2["rot"][1], -k2["rot"][2])
    box(size, (-pos[0], pos[1], pos[2]), color, **k2)

# --- core: a long octagonal spine everything bolts onto
octo(2.9, 2.9, 40, (0, 0, -4), MID)  # z -24 .. 16, ends inside the reactor collar

# --- nose: tapered faceted cone, cap and sensor masts
octo(1.5, 3.6, 7.5, (0, 0.2, -28.2), LIGHT, scale=(1.12, 0.92, 1))
octo(1.1, 1.5, 0.8, (0, 0.2, -32.3), DARK)
add("cylinder", (0.07, 0.07, 6.5), (1.3, 2.4, -31.5), MID, segments=6, metal=True)
add("cylinder", (0.05, 0.05, 4.5), (-1.1, 2.6, -30.5), MID, segments=6, metal=True)
add("cylinder", (0.05, 0.05, 3.5), (1.7, -1.6, -31.0), MID, segments=6, metal=True)
add("sphere", (0.35, 0.35, 0.35), (1.3, 2.4, -34.8), LIGHT)
box((0.6, 0.6, 1.2), (-1.1, 2.6, -28.0), DARK)

# --- forward hull: chamfered section with an armoured step on top
octo(3.6, 3.6, 13.5, (0, 0.2, -17.8), LIGHT, scale=(1.12, 0.92, 1))
box((5.2, 0.55, 8.5), (0, 3.45, -18.5), PLATE)                  # dorsal armour step
box((3.2, 0.4, 3.0), (0, 3.85, -20.5), MID)                     # sensor housing
mbox((0.5, 2.6, 9.5), (4.0, 0.0, -18.2), PLATE, rot=(0, 0, 6))  # side cheek armour
mbox((0.45, 1.6, 6.5), (3.35, -2.5, -17.5), MID, rot=(0, 0, 32))  # lower chamfer plates
box((2.6, 0.16, 0.5), (0, 3.73, -22.6), (0.5, 0.9, 1.0), emit=2.0)  # bridge window strip
mbox((0.12, 0.32, 1.8), (4.26, 1.0, -23.0), (0.5, 0.9, 1.0), emit=1.6)  # side windows

# --- team-colour band between forward hull and midsection
octo(4.05, 4.05, 1.4, (0, 0.3, -11.0), (1, 1, 1), scale=(1.1, 0.9, 1), accent=True)

# --- midsection: the tallest block, layered side armour, hatches on top
octo(4.0, 4.0, 14.5, (0, 0.55, -3.6), LIGHT, scale=(1.08, 0.84, 1))
mbox((0.6, 4.2, 11.5), (4.55, 0.4, -4.0), PLATE)                # outer side slabs
mbox((0.35, 1.2, 6.0), (4.95, 1.2, -1.5), MID)                  # slab doublers
mbox((0.06, 0.95, 3.4), (4.88, 1.55, -8.0), ORANGE, hazard=True)  # hazard stripes
mbox((0.06, 0.45, 1.6), (5.15, -1.05, -1.5), ORANGE)            # orange tabs
box((1.7, 0.25, 2.4), (2.1, 3.72, -1.0), MID)                   # hatches
box((1.7, 0.25, 2.4), (-2.1, 3.72, -1.0), MID)
box((2.8, 0.3, 1.5), (-1.6, 3.74, -10.2), MID)
box((1.2, 0.5, 1.2), (2.4, 3.8, -10.4), DARK)
box((2.6, 1.3, 15.0), (0, -3.15, -8.5), PLATE)                  # ventral keel
box((1.6, 0.35, 4.0), (0, -3.9, -12.0), MID)

# --- aft hull: cell deck on top, ventral turret below
octo(3.8, 3.8, 11.5, (0, 0, 8.2), LIGHT, scale=(1.05, 0.95, 1))
box((6.4, 0.9, 6.6), (0, 3.55, 6.0), (1, 1, 1), accent=True)    # cell deck (team colour)
mbox((0.55, 3.0, 8.0), (3.95, -0.2, 9.0), PLATE)
mbox((0.06, 0.7, 2.6), (4.25, 0.8, 11.0), ORANGE, hazard=True)
box((2.2, 0.3, 2.4), (0, 3.55, 11.4), MID)

# --- reactor collar, drive section, bell
add("cylinder", (4.3, 4.3, 2.2), (0, 0, 14.9), DARK, segments=16)
mbox((0.06, 1.2, 1.6), (4.32, 0.3, 14.9), ORANGE, hazard=True)
add("cylinder", (3.1, 3.3, 4.4), (0, 0, 18.1), MID, segments=16)
mbox((0.9, 0.9, 3.6), (3.0, 0, 18.0), DARK)                     # drive feed lines
box((0.9, 0.9, 3.6), (0, 3.0, 18.0), DARK)
add("cylinder", (2.1, 3.9, 5.6), (0, 0, 23.0), BELL, segments=32, metal=True, open=True)
add("cylinder", (3.95, 4.05, 0.35), (0, 0, 25.9), DARK, segments=32, metal=True, open=True)
add("cylinder", (2.3, 2.3, 0.12), (0, 0, 20.35), DARK, segments=32, metal=True)       # throat plate
add("cylinder", (1.45, 1.45, 0.1), (0, 0, 20.45), (0.45, 0.75, 1.0), segments=32, emit=0.9)  # hot throat
add("cylinder", (0.6, 0.6, 0.12), (0, 0, 20.5), (0.85, 0.95, 1.0), segments=24, emit=1.6)

# --- radiators (heat glow) on short struts
mbox((2.4, 0.35, 0.7), (5.0, 0, 9.0), DARK)
mbox((8.5, 0.18, 8.5), (10.2, 0, 9.0), (0.32, 0.32, 0.35), rot=(0, 0, 5), tag="radiator")

# --- attitude thruster quads at the four corners, fore and aft (keep in sync with rcs_ports in harrow.tres)
for (x, y, z) in [(3.6, 2.7, -24.5), (3.6, -2.4, -24.5), (3.9, 2.7, 12.0), (3.9, -2.6, 12.0)]:
    mbox((0.9, 0.9, 0.9), (x, y, z), DARK)
    mbox((0.4, 0.4, 0.25), (x + 0.5, y, z), MID)

# --- bulk: layered upper armour blocks break up the tube (chunky, stepped silhouette)
octo(2.6, 2.6, 16.0, (0, 3.2, -6.5), PLATE, scale=(1.55, 0.55, 1), cell=2.4)   # dorsal spine block
mbox((2.4, 2.8, 12.5), (3.7, 2.0, -4.2), LIGHT, rot=(0, 0, -14), cell=2.4)       # shoulder blocks
mbox((2.0, 2.2, 8.0), (3.2, 2.2, -18.0), PLATE, rot=(0, 0, -18))                # forward shoulders
mbox((2.2, 2.6, 7.5), (3.6, 1.6, 8.6), PLATE, rot=(0, 0, -10))                  # aft modules
mbox((1.8, 2.0, 6.0), (3.3, -2.3, 7.5), MID, rot=(0, 0, 12))                    # aft lower modules
mbox((0.06, 0.8, 2.4), (4.86, 2.1, -18.0), ORANGE, hazard=True, rot=(0, 0, -18))
mbox((0.06, 0.4, 1.2), (4.95, 2.6, 8.6), ORANGE, rot=(0, 0, -10))

# --- markings
for sx in (1, -1):
    add("text", (1.7, 0, 0), (4.92 * sx, 0.1, -4.0), ORANGE, text="HR-51",
        rot=(0, 90 * sx, 0))
    add("text", (0.55, 0, 0), (4.92 * sx, -1.2, -4.0), (0.85, 0.85, 0.82), text="HARROW",
        rot=(0, 90 * sx, 0))

def fmt(d):
    out = []
    for k, x in d.items():
        if k in ("size", "pos", "rot", "scale"): s = v(x)
        elif k == "color": s = c(x)
        elif isinstance(x, bool): s = "true" if x else "false"
        elif isinstance(x, str): s = '"%s"' % x
        else: s = repr(float(x)) if isinstance(x, float) else str(x)
        out.append('"%s": %s' % (k, s))
    return "{" + ", ".join(out) + "}"

p = "data/hulls/harrow.tres"
src = open(p).read()
line = "model_parts = [" + ", ".join(fmt(d) for d in parts) + "]"
src = re.sub(r"^model_parts = \[.*\]$", line, src, flags=re.M)
open(p, "w").write(src)
print(len(parts), "parts")
