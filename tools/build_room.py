# Builds the rest of the kitchen round the counter: the floor, walls, stove, fridge, table, chair, the planks that
# join them, the cat's bed and the mouse hole. (The counter itself is tools/build_kitchen.py and is not touched here.)
#   blender -b --factory-startup --python tools/build_room.py
# Saves tools/room.blend (editable), models/room.glb and data/room.json: what is solid, the places only he can fit,
# where the cookies, lights, candles and the cat's places are.
# EVERYTHING HERE IS WRITTEN IN GODOT'S COORDINATES (x right, y up, z toward the viewer; the counter top is y = 0 and
# the floor is y = FLOOR) and turned into Blender's as it is made. Parts are joined by area and material at the end,
# so each area is only a few draws.
import bpy, bmesh, math, os, sys, json
from mathutils import Vector, Matrix
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
bpy.ops.wm.read_factory_settings(use_empty=True)
SCENE = bpy.context.scene
sys.path.insert(0, HERE)
from shapes import *  # mat, finish, ellipsoid, lathe, torus, spline, tube, prism, COL, ROUGH, CLEAR

FLOOR = -12.0
LEFT, RIGHT, FRONT = -9.4, 15.4, 26.0   # the side walls and the front wall
CAB_FRONT = 2.55                        # the face of the lower cabinets
SIDE_FROM = 11.9                        # the counter's model has the side walls as far as this
WALL_TOP = 13.6
GAP = 1.75                              # the space under the stove and the fridge: his height and a bit

COL.update({
    "trim_white": (0.86, 0.84, 0.78), "door_paint": (0.42, 0.50, 0.46), "door_panel": (0.36, 0.44, 0.40),
    "enamel_cream": (0.90, 0.84, 0.70), "enamel_mint": (0.56, 0.74, 0.68), "enamel_red": (0.72, 0.07, 0.07),
    "enamel_black": (0.10, 0.10, 0.11), "steel": (0.62, 0.64, 0.66), "black": (0.04, 0.04, 0.04),
    "oven_glass": (0.10, 0.07, 0.06), "brass": (0.80, 0.60, 0.24), "hole_dark": (0.34, 0.24, 0.17),
    "wood_table": (0.58, 0.38, 0.22), "wood_table_leg": (0.48, 0.30, 0.17), "wood_chair": (0.62, 0.16, 0.12),
    "wood_plank": (0.80, 0.62, 0.40), "cloth_seat": (0.80, 0.72, 0.56), "cloth_bed": (0.20, 0.34, 0.46),
    "cloth_bed_in": (0.86, 0.80, 0.68), "book_red": (0.62, 0.10, 0.10), "book_green": (0.14, 0.36, 0.22),
    "book_pages": (0.90, 0.86, 0.74), "bowl_blue": (0.34, 0.50, 0.66), "gumdrop_red": (0.85, 0.08, 0.10),
    "gumdrop_green": (0.20, 0.70, 0.25), "gumdrop_yellow": (0.95, 0.80, 0.15), "cloth_nest": (0.74, 0.20, 0.18),
})
ROUGH.update({"enamel_cream": 0.3, "enamel_mint": 0.3, "enamel_red": 0.25, "enamel_black": 0.3, "steel": 0.25,
              "oven_glass": 0.1, "brass": 0.3, "bowl_blue": 0.25, "black": 0.4})
for _name in [k for k in COL]:
    COL[_name] = tuple(c ** 2.2 for c in COL[_name])  # (picked as they look on a screen)

AREA = "room"
SOLIDS = []    # [x0, x1, y0, y1, z0, z1, does it stop the camera ("side": a side wall; "camera": only the camera), the area that fades when it hides him (or "")]
ROUNDS = []    # [x, z, radius, y0, y1, the area that fades (or none)]
PLANKS = []    # {"from", "to", "wide", "thick"}: the middle of the plank's TOP at each end
NO_CAT = []    # [x0, x1, z0, z1]: where the cat cannot get its body, and he is safe
NOOKS = []     # {"box": [x0, x1, y0, y1, z0, z1], "yaw"}: hiding places; the camera looks in from "eye", which is on the side "yaw" points to


def B(x, y, z):
    """Godot's coordinates to Blender's."""
    return Vector((x, -z, y))


def tag(o):
    o["area"] = AREA
    return o


def gbox(name, x0, x1, y0, y1, z0, z1, material, solid=False, cam=False, soft=0.06):
    """A box between two corners, its edges softened. solid: he bumps into it; cam: so does the camera."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = B((x0 + x1) / 2 + v.co.x * (x1 - x0), (y0 + y1) / 2 + v.co.z * (y1 - y0), (z0 + z1) / 2 - v.co.y * (z1 - z0))
    soft = min(soft, (x1 - x0) * 0.3, (y1 - y0) * 0.3, (z1 - z0) * 0.3)
    if soft > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=soft, segments=2, profile=0.6, affect="EDGES")
    if solid:
        SOLIDS.append([x0, x1, y0, y1, z0, z1, cam, AREA if AREA in ("chair", "rails") and not cam else ""])
    return tag(finish(name, bm, material, smooth=False))


def gput(o, x, y, z, turn=0.0):
    """A part built at the origin (Blender's way up), put where it goes."""
    o.data.transform(Matrix.Translation(B(x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z"))
    return tag(o)


def gtube(name, points, radius, material, segs=10):
    return tag(tube(name, [B(*p) for p in points], radius, material, segs=segs))


def painted(name, pixels, rough=0.6):
    h, w = pixels.shape[:2]
    img = bpy.data.images.new(name, w, h)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[:, :, :3] = pixels
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    m.node_tree.links.new(tex.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    return m


def gsheet(name, corners, material, per, origin=None):
    """One flat face wearing a repeating picture; corners go anticlockwise seen from the side it faces."""
    pts = [B(*c) for c in corners]
    bm = bmesh.new()
    f = bm.faces.new([bm.verts.new(p) for p in pts])
    uv = bm.loops.layers.uv.new("UVMap")
    eu, ev = (pts[1] - pts[0]).normalized(), (pts[-1] - pts[0]).normalized()
    start = B(*origin) if origin else pts[0]
    for loop in f.loops:
        d = loop.vert.co - start
        loop[uv].uv = (d.dot(eu) * per, d.dot(ev) * per)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    SCENE.collection.objects.link(o)
    me.materials.append(material)
    return tag(o)


# ---------------------------------------------------------------- pictures: floorboards, plaster, the rug
def cloud(rng, n, cy, cx):
    g = rng.random((cy, cx))
    iy, ix = np.arange(n) * cy / n, np.arange(n) * cx / n
    y0, x0 = np.floor(iy).astype(int), np.floor(ix).astype(int)
    fy, fx = iy - y0, ix - x0
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    y1, x1 = (y0 + 1) % cy, (x0 + 1) % cx
    top = g[y0][:, x0] * (1 - fx)[None, :] + g[y0][:, x1] * fx[None, :]
    bot = g[y1][:, x0] * (1 - fx)[None, :] + g[y1][:, x1] * fx[None, :]
    return top * (1 - fy)[:, None] + bot * fy[:, None]


def boards_picture():
    """Wide floorboards, a little worn: four boards to the picture, each its own warm brown."""
    rng = np.random.default_rng(31)
    n = 512
    pix = np.zeros((n, n, 3), dtype=np.float32)
    grain = cloud(rng, n, 128, 4) * 0.6 + cloud(rng, n, 200, 9) * 0.4
    wear = cloud(rng, n, 5, 5)
    wide = n // 4
    for b in range(4):
        rows = slice(b * wide, (b + 1) * wide)
        tone = np.array([0.60, 0.43, 0.28]) * (0.84 + 0.30 * rng.random())
        pix[rows] = tone
        pix[b * wide:b * wide + 5] *= 0.45
        joint = int(rng.integers(40, n - 40))
        pix[rows, joint:joint + 4] *= 0.5
        for dx in (-14, 16):  # a pair of nails either side of the joint
            for dy in (0.25, 0.75):
                yy, xx = int((b + dy) * wide), (joint + dx) % (n - 4)
                pix[yy:yy + 4, xx:xx + 4] *= 0.4
    return np.clip(pix * (0.76 + 0.30 * grain + 0.14 * wear)[:, :, None], 0, 1)


def plaster_picture():
    """The same painted plaster as behind the counter (tools/build_kitchen.py), so the side walls run on unbroken."""
    rng = np.random.default_rng(14)
    n = 512
    wash = cloud(rng, n, 3, 3) * 0.45 + cloud(rng, n, 7, 7) * 0.3 + cloud(rng, n, 18, 18) * 0.25
    sweep = cloud(rng, n, 40, 5) * 0.5 + cloud(rng, n, 6, 48) * 0.5
    grit = cloud(rng, n, 160, 160)
    shade = 0.80 + 0.20 * (wash * 0.55 + sweep * 0.3 + grit * 0.15)
    cream, warm = np.array([0.80, 0.72, 0.58]), np.array([0.74, 0.62, 0.47])
    pix = cream[None, None, :] * wash[:, :, None] + warm[None, None, :] * (1 - wash[:, :, None])
    return np.clip(pix * shade[:, :, None], 0, 1).astype(np.float32)


def rug_picture():
    """A round braided rug: rings of red, cream and green wool, each a plait."""
    n = 512
    yy, xx = np.mgrid[0:n, 0:n]
    px, py = (xx + 0.5) / n * 2 - 1, (yy + 0.5) / n * 2 - 1
    rr, aa = np.sqrt(px * px + py * py), np.arctan2(py, px)
    rings = 13
    ring = np.clip(np.floor(rr * rings), 0, rings - 1).astype(int)
    wool = np.array([[0.70, 0.12, 0.10], [0.86, 0.80, 0.66], [0.70, 0.12, 0.10], [0.20, 0.40, 0.26], [0.86, 0.80, 0.66]])
    pix = wool[ring % 5].astype(np.float32)
    across = rr * rings - ring  # 0..1 across each plait
    plait = 0.5 + 0.5 * np.sin(aa * (6 + ring * 6) + across * 5.0)
    shade = (0.70 + 0.30 * plait) * (0.60 + 0.40 * np.sin(np.clip(across, 0, 1) * math.pi))
    return np.clip(pix * shade[:, :, None], 0, 1)


BOARDS = painted("floor_boards", boards_picture(), 0.7)
PLASTER = painted("room_plaster", plaster_picture(), 0.95)
RUG = painted("rug_wool", rug_picture(), 1.0)

# ---------------------------------------------------------------- floor and walls
# (the floor is in six pieces, so that each is only lit by the lights near it)
AREA = "floor"
xs, zs = [LEFT, -1.0, 7.2, RIGHT], [2.2, 14.0, FRONT]
for i in range(3):
    for k in range(2):
        gsheet("Floor%d%d" % (i, k), [(xs[i], FLOOR, zs[k + 1]), (xs[i + 1], FLOOR, zs[k + 1]), (xs[i + 1], FLOOR, zs[k]), (xs[i], FLOOR, zs[k])],
               BOARDS, 1 / 8.0, origin=(LEFT, FLOOR, FRONT))["area"] = "floor%d%d" % (i, k)
SOLIDS.append([LEFT - 1, RIGHT + 1, FLOOR - 2, FLOOR, 1.0, FRONT + 5, True])

# the mouse hole in the front wall: an arch, and a snug little room behind it
HOLE_X, HOLE_W, HOLE_H = 2.4, 2.7, 2.3
NEST_W, NEST_D, NEST_H = 3.3, 2.8, 2.6
AREA = "walls"
gsheet("SideLeft", [(LEFT, FLOOR, FRONT), (LEFT, FLOOR, SIDE_FROM), (LEFT, WALL_TOP, SIDE_FROM), (LEFT, WALL_TOP, FRONT)],
       PLASTER, 0.16, origin=(LEFT, FLOOR, FRONT))
gsheet("SideRight", [(RIGHT, FLOOR, SIDE_FROM), (RIGHT, FLOOR, FRONT), (RIGHT, WALL_TOP, FRONT), (RIGHT, WALL_TOP, SIDE_FROM)],
       PLASTER, 0.16, origin=(RIGHT, FLOOR, SIDE_FROM))
hl, hr = HOLE_X - HOLE_W / 2, HOLE_X + HOLE_W / 2
gsheet("FrontRight", [(RIGHT, FLOOR, FRONT), (hr, FLOOR, FRONT), (hr, WALL_TOP, FRONT), (RIGHT, WALL_TOP, FRONT)],
       PLASTER, 0.16, origin=(RIGHT, FLOOR, FRONT))
gsheet("FrontLeft", [(hl, FLOOR, FRONT), (LEFT, FLOOR, FRONT), (LEFT, WALL_TOP, FRONT), (hl, WALL_TOP, FRONT)],
       PLASTER, 0.16, origin=(RIGHT, FLOOR, FRONT))
# over the hole: the wall comes down to the top of the arch
spring = FLOOR + HOLE_H - HOLE_W / 2
arch = [(HOLE_X - math.cos(math.pi * i / 16) * HOLE_W / 2, spring + math.sin(math.pi * i / 16) * HOLE_W / 2) for i in range(17)]
for i in range(16):
    (ax, ay), (bx, by) = arch[i], arch[i + 1]
    gsheet("OverHole%d" % i, [(bx, by, FRONT), (ax, ay, FRONT), (ax, WALL_TOP, FRONT), (bx, WALL_TOP, FRONT)], PLASTER, 0.16,
           origin=(RIGHT, FLOOR, FRONT))
for sx in (hl, hr):  # (the straight sides of the arch are the wall's own edge; a wooden frame covers the join)
    pass
gtube("HoleFrame", [(hl, FLOOR, FRONT), (hl, spring, FRONT)] + [(x, y, FRONT) for x, y in arch[1:-1]] + [(hr, spring, FRONT), (hr, FLOOR, FRONT)],
      0.14, "wood_plank", segs=8)
nl, nr = HOLE_X - NEST_W / 2, HOLE_X + NEST_W / 2
AREA = "nest"
zb = FRONT + NEST_D
n_top = FLOOR + NEST_H
HOLE_MAT = mat("hole_dark")
gsheet("NestBack", [(nr, FLOOR, zb), (nl, FLOOR, zb), (nl, n_top, zb), (nr, n_top, zb)], HOLE_MAT, 1.0)
gsheet("NestLeft", [(nl, FLOOR, zb), (nl, FLOOR, FRONT), (nl, n_top, FRONT), (nl, n_top, zb)], HOLE_MAT, 1.0)
gsheet("NestRight", [(nr, FLOOR, FRONT), (nr, FLOOR, zb), (nr, n_top, zb), (nr, n_top, FRONT)], HOLE_MAT, 1.0)
gsheet("NestTop", [(nl, n_top, FRONT), (nr, n_top, FRONT), (nr, n_top, zb), (nl, n_top, zb)], HOLE_MAT, 1.0)
gsheet("NestFloor", [(nl, FLOOR, zb), (nr, FLOOR, zb), (nr, FLOOR, FRONT), (nl, FLOOR, FRONT)], BOARDS, 1 / 8.0)
tag(ellipsoid("NestRug", B(HOLE_X, FLOOR + 0.02, FRONT + 1.5), (1.15, 0.8, 0.05), "cloth_nest", subsurf=0))
# what is solid there: the wall either side of the hole and over it, and the nest's own walls
SOLIDS += [[LEFT - 1, hl, FLOOR, WALL_TOP, FRONT, FRONT + 0.6, True], [hr, RIGHT + 1, FLOOR, WALL_TOP, FRONT, FRONT + 0.6, True],
           [hl, hr, FLOOR + HOLE_H, WALL_TOP, FRONT, FRONT + 0.6, True],
           [nl - 1, nl, FLOOR, n_top, FRONT + 0.6, zb + 1, False], [nr, nr + 1, FLOOR, n_top, FRONT + 0.6, zb + 1, False],
           [nl - 1, nr + 1, FLOOR, n_top, zb, zb + 1, False], [nl - 1, nr + 1, n_top, n_top + 1, FRONT + 0.6, zb + 1, False]]
NOOKS.append({"box": [nl, nr, FLOOR - 0.5, n_top, FRONT - 0.1, zb], "yaw": math.pi, "eye": [HOLE_X, FLOOR + 1.5, FRONT - 6.5]})

# skirting boards (they stop at the hole)
AREA = "trim"
for nm, x0, x1, z0, z1 in (("L", LEFT, LEFT + 0.2, 9.9, 19.4), ("R", RIGHT - 0.2, RIGHT, 2.6, FRONT),
                           ("FL", -3.6, hl - 0.15, FRONT - 0.2, FRONT), ("FR", hr + 0.15, 7.0, FRONT - 0.2, FRONT),
                           ("FR2", 13.6, RIGHT, FRONT - 0.2, FRONT)):
    gbox("Skirting" + nm, x0, x1, FLOOR, FLOOR + 1.1, z0, z1, "trim_white")
# the kitchen door in the front wall
for nm, x0, x1, y0, y1 in (("L", 7.0, 7.6, FLOOR, 7.6), ("R", 13.0, 13.6, FLOOR, 7.6), ("T", 7.0, 13.6, 7.0, 7.6)):
    gbox("DoorFrame" + nm, x0, x1, y0, y1, FRONT - 0.3, FRONT, "trim_white")
gbox("Door", 7.6, 13.0, FLOOR + 0.1, 7.0, FRONT - 0.18, FRONT, "door_paint", soft=0.02)
for i, (x0, x1) in enumerate(((8.1, 10.1), (10.5, 12.5))):
    for k, (y0, y1) in enumerate(((FLOOR + 1.2, -4.6), (-3.6, 5.9))):
        gbox("DoorPanel%d%d" % (i, k), x0, x1, y0, y1, FRONT - 0.28, FRONT - 0.14, "door_panel", soft=0.08)
tag(ellipsoid("DoorKnob", B(8.0, -3.9, FRONT - 0.5), (0.28, 0.28, 0.28), "brass", subsurf=0))

# the lower cabinets' face, the side walls
SOLIDS.append([LEFT - 1, RIGHT + 1, FLOOR, -0.6, -4.0, CAB_FRONT, True])
SOLIDS.append([LEFT - 1, LEFT, FLOOR - 1, 40.0, -5.0, FRONT + 1, "side"])
SOLIDS.append([RIGHT, RIGHT + 1, FLOOR - 1, 40.0, -5.0, FRONT + 1, "side"])

# the round rug, in front of the mouse hole
AREA = "rug"
bm = bmesh.new()
RUG_AT, RUG_R = (3.2, 21.6), 3.4
uv = bm.loops.layers.uv.new("UVMap")
lo = [bm.verts.new((math.cos(math.tau * i / 48) * RUG_R, math.sin(math.tau * i / 48) * RUG_R, 0.0)) for i in range(48)]
hi = [bm.verts.new((v.co.x * 0.985, v.co.y * 0.985, 0.07)) for v in lo]
mid, under = bm.verts.new((0, 0, 0.07)), bm.verts.new((0, 0, 0))
for i in range(48):
    j = (i + 1) % 48
    bm.faces.new((hi[i], hi[j], mid))
    bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bm.faces.new((lo[j], lo[i], under))
for f in bm.faces:
    for loop in f.loops:
        loop[uv].uv = (0.5 + loop.vert.co.x / RUG_R / 2, 0.5 + loop.vert.co.y / RUG_R / 2)
gput(finish("Rug", bm, "rug_wool", smooth=False), RUG_AT[0], FLOOR + 0.01, RUG_AT[1])

# ---------------------------------------------------------------- the stove, on legs, against the left wall by the counter
AREA = "stove"
SX0, SX1, SZ0, SZ1, STOP = LEFT, -3.4, 3.1, 9.9, -1.0
BODY0 = FLOOR + GAP
gbox("StoveBody", SX0, SX1, BODY0, STOP - 0.3, SZ0, SZ1, "enamel_cream", soft=0.25)
gbox("StoveTop", SX0, SX1 + 0.12, STOP - 0.34, STOP, SZ0 - 0.08, SZ1 + 0.08, "enamel_black", soft=0.1)
SOLIDS.append([SX0, SX1 + 0.1, BODY0, STOP, 2.9, SZ1 + 0.08, True])  # (no crack for him between it and the counter)
SOLIDS.append([SX0, SX1 + 0.25, BODY0, STOP - 0.3, SZ0, SZ1, True])  # (out to the oven door)
SOLIDS.append([SX1, SX1 + 0.85, BODY0, STOP, SZ0, SZ1, "camera"])  # (the handle, its lights and the knobs)
for x in (SX0 + 0.5, SX1 - 0.5):
    for z in (SZ0 + 0.5, SZ1 - 0.5):
        gbox("StoveLeg", x - 0.22, x + 0.22, FLOOR, BODY0 + 0.1, z - 0.22, z + 0.22, "enamel_black", solid=True)
zm = (SZ0 + SZ1) / 2
gbox("OvenDoor", SX1 - 0.1, SX1 + 0.18, BODY0 + 0.5, STOP - 2.3, SZ0 + 0.6, SZ1 - 0.6, "enamel_cream", soft=0.1)
gbox("OvenGlass", SX1 + 0.1, SX1 + 0.23, BODY0 + 1.5, STOP - 4.0, SZ0 + 1.5, SZ1 - 1.5, "oven_glass", soft=0.05)
gtube("OvenHandle", [(SX1 + 0.1, STOP - 2.8, SZ0 + 1.2), (SX1 + 0.55, STOP - 2.8, SZ0 + 1.25), (SX1 + 0.55, STOP - 2.8, SZ1 - 1.25),
                     (SX1 + 0.1, STOP - 2.8, SZ1 - 1.2)], 0.11, "steel")
for i in range(4):
    knob = lathe("StoveKnob", [(0, 0), (0.30, 0), (0.30, 0.1), (0.24, 0.3), (0, 0.32)], "enamel_red", segs=20)
    knob.data.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
    gput(knob, SX1 + 0.02, STOP - 1.25, SZ0 + 1.1 + i * 1.53)
for bx in (-7.8, -5.0):
    for bz in (4.9, 8.1):
        gput(lathe("Burner", [(0, 0), (0.95, 0), (1.0, 0.05), (0.95, 0.1), (0.55, 0.1), (0.5, 0.04), (0, 0.04)], "steel", segs=28), bx, STOP, bz)
# a red pot on the back burner
gput(lathe("Pot", [(0, 0.1), (0.85, 0.1), (1.0, 0.22), (1.05, 1.5), (1.12, 1.56), (1.0, 1.6), (0, 1.62)], "enamel_red", segs=32), -7.8, STOP, 8.1)
gput(lathe("PotLid", [(0, 1.6), (1.05, 1.6), (0.9, 1.8), (0.2, 1.95), (0.16, 2.1), (0.26, 2.22), (0, 2.28)], "enamel_red", segs=32), -7.8, STOP, 8.1)
ROUNDS.append([-7.8, 8.1, 1.1, STOP, STOP + 2.2])
NOOKS.append({"box": [SX0, SX1 - 0.1, FLOOR - 0.5, BODY0, SZ0, SZ1], "yaw": math.pi / 2, "eye": [4.0, FLOOR + 1.35, 6.5]})
NO_CAT.append([SX0, SX1 + 0.25, SZ0, SZ1])

# ---------------------------------------------------------------- the fridge, on feet, in the front left corner
AREA = "fridge"
FX0, FX1, FZ0, FZ1, FTOP = LEFT, -3.6, 19.4, FRONT, 9.0
gbox("FridgeBody", FX0, FX1, BODY0, FTOP, FZ0, FZ1 - 0.02, "enamel_mint", soft=0.5)
SOLIDS.append([FX0, FX1 + 0.38, BODY0, FTOP, FZ0, FZ1, True])  # (out to the doors)
SOLIDS.append([FX1, FX1 + 0.95, BODY0, FTOP, FZ0, FZ1, "camera"])  # (the handles and magnets: only the camera keeps off them)
for x in (FX0 + 0.5, FX1 - 0.5):
    for z in (FZ0 + 0.5, FZ1 - 0.5):
        gbox("FridgeFoot", x - 0.24, x + 0.24, FLOOR, BODY0 + 0.1, z - 0.24, z + 0.24, "enamel_black", solid=True)
gbox("FridgeDoor", FX1 - 0.1, FX1 + 0.35, BODY0 + 0.15, 2.4, FZ0 + 0.15, FZ1 - 0.2, "enamel_mint", soft=0.2)
gbox("FreezerDoor", FX1 - 0.1, FX1 + 0.35, 2.65, FTOP - 0.2, FZ0 + 0.15, FZ1 - 0.2, "enamel_mint", soft=0.2)
for nm, y0, y1 in (("A", -3.6, 1.4), ("B", 3.4, 5.6)):
    gtube("FridgeHandle" + nm, [(FX1 + 0.3, y0, FZ0 + 1.0), (FX1 + 0.75, y0 + 0.25, FZ0 + 1.0), (FX1 + 0.75, y1 - 0.25, FZ0 + 1.0),
                                (FX1 + 0.3, y1, FZ0 + 1.0)], 0.12, "steel")
for i, (y, z, c) in enumerate(((-5.2, 22.6, "red"), (-4.4, 23.7, "green"), (-5.9, 24.0, "yellow"), (-3.5, 22.9, "red"))):
    tag(ellipsoid("Magnet%d" % i, B(FX1 + 0.36, y, z), (0.12, 0.24, 0.24), "gumdrop_" + c, subsurf=0))
NOOKS.append({"box": [FX0, FX1 - 0.1, FLOOR - 0.5, BODY0, FZ0, FZ1], "yaw": math.pi / 2, "eye": [4.0, FLOOR + 1.35, 22.6]})
NO_CAT.append([FX0, FX1 + 0.38, FZ0, FZ1])

# ---------------------------------------------------------------- the table, the chair, and the planks between them
AREA = "table"
TX0, TX1, TZ0, TZ1, TTOP = 1.8, 9.0, 10.6, 17.0, -2.6
gbox("TableTop", TX0, TX1, TTOP - 0.5, TTOP, TZ0, TZ1, "wood_table", solid=True, cam=True, soft=0.16)
gbox("TableApron", TX0 + 0.55, TX1 - 0.55, TTOP - 1.3, TTOP - 0.45, TZ0 + 0.55, TZ1 - 0.55, "wood_table_leg", soft=0.04)
for x in (TX0 + 0.85, TX1 - 0.85):
    for z in (TZ0 + 0.85, TZ1 - 0.85):
        AREA = "leg%d%d" % (x > 4, z > 13)  # (each on its own: it fades when it is between him and the camera)
        gput(lathe("TableLeg", [(0, 0), (0.28, 0), (0.32, 0.2), (0.24, 0.6), (0.3, 2.4), (0.44, 5.4), (0.34, 6.0), (0.46, 6.5), (0.46, 8.4), (0, 8.4)],
                   "wood_table_leg", segs=16), x, FLOOR, z)
        ROUNDS.append([x, z, 0.42, FLOOR, TTOP - 0.5, AREA])
AREA = "rails"
# rails between the legs, as on the chair: he runs under them, the cat cannot (and it has no room to turn in there)
for z in (TZ0 + 0.85, TZ1 - 0.85):
    gbox("TableRailX", TX0 + 0.95, TX1 - 0.95, FLOOR + 1.95, FLOOR + 2.3, z - 0.13, z + 0.13, "wood_table_leg", solid=True)
for x in (TX0 + 0.85, TX1 - 0.85):
    gbox("TableRailZ", x - 0.13, x + 0.13, FLOOR + 1.95, FLOOR + 2.3, TZ0 + 0.95, TZ1 - 0.95, "wood_table_leg", solid=True)
NO_CAT.append([TX0 + 0.2, TX1 - 0.2, TZ0 + 0.2, TZ1 - 0.2])
AREA = "table"
# on the table: a bowl, and two cookbooks he can hop up
gput(lathe("Bowl", [(0, 0), (0.7, 0), (0.75, 0.1), (1.2, 0.8), (1.35, 1.35), (1.42, 1.4), (1.3, 1.4), (1.1, 0.85), (0.6, 0.22), (0, 0.2)],
           "bowl_blue", segs=36), 3.3, TTOP, 15.5)
ROUNDS.append([3.3, 15.5, 1.4, TTOP, TTOP + 1.4])
for nm, x0, x1, z0, z1, y, c in (("A", 4.9, 7.6, 14.2, 16.4, 0.0, "book_red"), ("B", 5.2, 7.4, 14.4, 16.1, 0.5, "book_green")):
    gbox("Book%sCover" % nm, x0, x1, TTOP + y, TTOP + y + 0.07, z0, z1, c, soft=0.02)
    gbox("Book%sPages" % nm, x0 + 0.06, x1 - 0.08, TTOP + y + 0.06, TTOP + y + 0.44, z0 + 0.08, z1 - 0.08, "book_pages", soft=0.02)
    gbox("Book%sTop" % nm, x0, x1, TTOP + y + 0.43, TTOP + y + 0.5, z0, z1, c, soft=0.02)
    gbox("Book%sSpine" % nm, x0 - 0.06, x0 + 0.08, TTOP + y, TTOP + y + 0.5, z0, z1, c, soft=0.03)
    SOLIDS.append([x0, x1, TTOP + y, TTOP + y + 0.5, z0, z1, False])

AREA = "chair"
CX0, CX1, CZ0, CZ1, CTOP = 10.1, 14.5, 11.2, 15.8, -5.6
gbox("ChairSeat", CX0, CX1, CTOP - 0.5, CTOP, CZ0, CZ1, "wood_chair", solid=True, cam=True, soft=0.16)
for x in (CX0 + 0.35, CX1 - 0.35):
    for z in (CZ0 + 0.35, CZ1 - 0.35):
        gbox("ChairLeg", x - 0.24, x + 0.24, FLOOR, CTOP - 0.4, z - 0.24, z + 0.24, "wood_chair", solid=True)
# rails between the legs, low enough to keep a cat out and high enough for a mouse to run under
for z in (CZ0 + 0.35, CZ1 - 0.35):
    for y in (FLOOR + 1.95, FLOOR + 3.5):
        gbox("ChairRailX", CX0 + 0.5, CX1 - 0.5, y, y + 0.28, z - 0.12, z + 0.12, "wood_chair", solid=True)
for x in (CX0 + 0.35, CX1 - 0.35):
    for y in (FLOOR + 1.95, FLOOR + 3.5):
        gbox("ChairRailZ", x - 0.12, x + 0.12, y, y + 0.28, CZ0 + 0.5, CZ1 - 0.5, "wood_chair", solid=True)
for z in (CZ0 + 0.35, CZ1 - 0.35):
    gbox("ChairPost", CX1 - 0.5, CX1 - 0.05, CTOP - 0.1, -0.6, z - 0.24, z + 0.24, "wood_chair", solid=True)
for i in range(3):
    z = CZ0 + 1.3 + i * 1.0
    gbox("ChairSpindle", CX1 - 0.38, CX1 - 0.16, CTOP - 0.1, -1.6, z - 0.11, z + 0.11, "wood_chair")
gbox("ChairBack", CX1 - 0.5, CX1 - 0.05, -1.9, -0.3, CZ0 + 0.1, CZ1 - 0.1, "wood_chair", soft=0.15)
SOLIDS.append([CX1 - 0.5, CX1 - 0.05, CTOP, -0.3, CZ0, CZ1, False, "chair"])
NO_CAT.append([CX0, RIGHT, CZ0, CZ1])


def plank(name, a, b, wide, thick=0.2):
    """A board from a to b (the middle of its top at each end), with little cleats across it to climb by."""
    va, vb = B(*a), B(*b)
    along = (vb - va).normalized()
    side = along.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(along).normalized()
    if up.z < 0:
        up = -up
    frame = Matrix((along, side, up)).transposed().to_4x4()
    length = (vb - va).length

    def slab(nm, s0, s1, w, u0, u1, material, soft):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = Vector(((s0 + s1) / 2 + v.co.x * (s1 - s0), v.co.y * w, (u0 + u1) / 2 + v.co.z * (u1 - u0)))
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=soft, segments=2, profile=0.6, affect="EDGES")
        o = finish(nm, bm, material, smooth=False)
        o.data.transform(Matrix.Translation(va) @ frame)
        if o.data.polygons and sum(p.area for p in o.data.polygons) > 0:
            check = bmesh.new()
            check.from_mesh(o.data)
            if check.calc_volume(signed=True) < 0:
                bmesh.ops.reverse_faces(check, faces=check.faces)
                check.to_mesh(o.data)
                print("FLIPPED", nm)
            check.free()
        tag(o)

    slab(name, 0.0, length, wide, -thick, 0.0, "wood_plank", 0.05)
    count = max(2, int(length / 1.1))
    for i in range(1, count):
        s = length * i / count
        slab("%sCleat%d" % (name, i), s - 0.07, s + 0.07, wide * 0.8, -0.02, 0.06, "wood_table_leg", 0.02)
    PLANKS.append({"from": list(a), "to": list(b), "wide": wide, "thick": thick})


AREA = "planks"
plank("PlankCounterTable", (3.2, 0.2, 2.3), (3.2, TTOP + 0.2, 11.2), 2.2)
plank("PlankTableChair", (8.8, TTOP + 0.2, 12.6), (12.25, CTOP + 0.2, 12.6), 1.8)
plank("PlankChairFloor", (11.4, CTOP + 0.2, 15.6), (11.4, FLOOR + 0.12, 23.5), 2.0)
NO_CAT.append([10.3, 12.5, 15.8, 23.8])

# ---------------------------------------------------------------- the cat's bed, between the stove and the fridge
AREA = "bed"
BED = (-5.6, 13.8)  # (out from the wall far enough for it to turn round)
gput(lathe("BedRim", [(0, 0), (2.7, 0), (3.0, 0.2), (3.1, 0.55), (2.95, 0.95), (2.6, 1.05), (2.35, 0.8), (2.3, 0.4), (0, 0.4)],
           "cloth_bed", segs=44), BED[0], FLOOR, BED[1])
gput(lathe("BedCushion", [(0, 0.3), (2.2, 0.3), (2.32, 0.45), (2.1, 0.6), (0, 0.66)], "cloth_bed_in", segs=36), BED[0], FLOOR, BED[1])
ROUNDS.append([BED[0], BED[1], 3.0, FLOOR, FLOOR + 0.95])

# ---------------------------------------------------------------- where things are, for the game
TREE = (12.5, 6.4)
NO_CAT.append([TREE[0] - 2.1, RIGHT, 2.5, TREE[1] + 2.1])


def swag(a, b, sag, n=18):
    return [[round(a[0] + (b[0] - a[0]) * i / n, 3), round(a[1] + (b[1] - a[1]) * i / n - sag * 4 * (i / n) * (1 - i / n), 3),
             round(a[2] + (b[2] - a[2]) * i / n, 3)] for i in range(n + 1)]


F = FLOOR
DATA = {
    "floor": FLOOR, "left": LEFT, "right": RIGHT, "front": FRONT, "back": CAB_FRONT,
    "solids": SOLIDS, "rounds": ROUNDS, "planks": PLANKS, "no_cat": NO_CAT, "nooks": NOOKS,
    "tree": [TREE[0], FLOOR, TREE[1]], "bed": [BED[0], FLOOR, BED[1]],
    # the cat's round: open places it strolls between
    "cat_way": [[1.0, 7.0], [4.5, 7.0], [8.5, 6.9], [1.0, 21.0], [4.5, 21.2], [9.0, 21.0]],  # (with room to turn right round)
    "cat_turn": [1.0, 20.8],  # where it turns to go to bed
    # strings of bulbs: [line, which way is off the wall]
    "strings": [
        [swag((TX0, TTOP - 0.35, TZ1 + 0.06), ((TX0 + TX1) / 2, TTOP - 0.35, TZ1 + 0.06), 0.7), [0, 0, 1]],
        [swag(((TX0 + TX1) / 2, TTOP - 0.35, TZ1 + 0.06), (TX1, TTOP - 0.35, TZ1 + 0.06), 0.7), [0, 0, 1]],
        [swag((TX1, TTOP - 0.35, TZ0 - 0.06), (TX0, TTOP - 0.35, TZ0 - 0.06), 0.8), [0, 0, -1]],
        [swag((SX1 + 0.72, STOP - 2.75, SZ0 + 1.3), (SX1 + 0.72, STOP - 2.75, SZ1 - 1.3), 0.7), [1, 0, 0]],
        [swag((6.6, -5.6, FRONT - 0.15), (1.5, -5.6, FRONT - 0.15), 1.0), [0, 0, -1]],
        [swag((1.5, -5.6, FRONT - 0.15), (-3.4, -5.6, FRONT - 0.15), 1.0), [0, 0, -1]],
        [swag((LEFT + 0.15, -5.0, 19.2), (LEFT + 0.15, -5.0, 10.1), 1.2), [1, 0, 0]],
        [swag((RIGHT - 0.15, -5.4, 16.4), (RIGHT - 0.15, -5.4, 25.6), 1.2), [-1, 0, 0]],
    ],
    # candles: [kind, wax, x, y, z, size against life]
    "candles": [["HOLLY", "RED", 2.5, TTOP, 13.4, 0.9], ["TEALIGHT", "WHITE", HOLE_X + 1.35, FLOOR, FRONT + 2.6, 0.8]],
    # cookies to find: the counter, the planks, the stove, the table, the chair, then round the floor and its hiding places
    "cookies": [[-4.9, 0.0, 1.7], [5.5, 0.0, 1.6], [10.6, 0.0, -0.2],
                [3.2, -1.2, 6.7], [-6.4, STOP, 5.2],
                [6.2, TTOP + 1.0, 15.2], [8.3, TTOP, 15.9], [13.2, CTOP, 15.0],
                [11.4, -8.35, 19.1], [-6.6, F, 6.6], [13.3, F, 8.9], [12.3, F, 13.5],
                [4.8, F, 13.8], [3.2, F, 21.6], [-6.6, F, 22.6], [HOLE_X - 0.5, F, FRONT + 1.7], [14.2, F, 24.2], [4.0, F, 5.0]],
}

# ---------------------------------------------------------------- join by area and material, save, export
groups = {}
for o in [o for o in SCENE.objects if o.type == "MESH"]:
    groups.setdefault((o["area"], o.data.materials[0].name), []).append(o)
for (area, material), parts in groups.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    parts[0].name = "%s_%s" % (area, material)
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in SCENE.objects if o.type == "MESH")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "room.blend"))
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "models", "room.glb"), export_format="GLB", export_apply=True, export_yup=True)
with open(os.path.join(ROOT, "data", "room.json"), "w") as f:
    json.dump(DATA, f, indent=1)
print("BUILT", len(groups), "meshes,", tris, "triangles,", len(SOLIDS), "boxes,", len(DATA["cookies"]), "cookies")
