# Builds the felt cat and the star cookie he collects.
#   blender -b --factory-startup --python tools/build_cat.py
# Saves tools/cat.blend and tools/cookie.blend (editable), models/cat.glb and models/cookie.glb.
# Blender: Z up, the cat faces -Y and stands on z = 0. One unit is the cocoa mug's width, as everywhere.
# The cat is a stuffed toy made as the mouse is: felt pieces hung on pivots, which scripts/cat.gd turns. Its stripes are
# painted into one picture (felt_cat); the game wears it on the mouse's own felt shader.
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
bpy.ops.wm.read_factory_settings(use_empty=True)
SCENE = bpy.context.scene
sys.path.insert(0, HERE)
from shapes import *  # mat, finish, ellipsoid, lathe, torus, spline, tube, prism, COL, ROUGH

COL.update({"felt_cat_red": (0.80, 0.04, 0.05), "felt_cat_pink": (0.90, 0.42, 0.40), "bead_eye": (0.42, 0.66, 0.16),
            "bead_black": (0.01, 0.01, 0.01), "bead_gold": (0.80, 0.52, 0.12), "thread_dark": (0.10, 0.05, 0.03),
            "thread_white": (0.90, 0.88, 0.84)})


def painted(name, pixels, rough=1.0):
    h, w = pixels.shape[:2]
    img = bpy.data.images.new(name, w, h)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[:, :, :3] = np.clip(pixels, 0, 1)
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


# ---------------------------------------------------------------- the coat: four squares of one picture
# Each square is a skin unrolled: across is the way round (0 and 1 the back or front, 0.5 underneath), up is along it.
GINGER, STRIPE, CREAM = np.array([0.86, 0.52, 0.24]), np.array([0.58, 0.27, 0.10]), np.array([0.96, 0.89, 0.76])
N = 256
CELLS = {"body": (0, 0), "head": (1, 0), "leg": (0, 1), "tail": (1, 1)}


def blend(pix, colour, how_much):
    k = np.clip(how_much, 0, 1)[:, :, None]
    return pix * (1 - k) + colour[None, None, :] * k


def coat_picture():
    rng = np.random.default_rng(5)
    sheet = np.zeros((N * 2, N * 2, 3), dtype=np.float32)
    v, u = np.mgrid[0:N, 0:N] / (N - 1.0)
    down = np.minimum(u, 1 - u) * 2  # 0 along the back .. 1 underneath
    side = np.where(u < 0.5, 0.0, 1.7)  # the two sides do not match exactly
    wave = 0.35 * np.sin(down * 7.0 + side) + 0.2 * np.sin(v * 19.0 + side * 2)

    def edge(x, soft=0.10):
        return np.clip(x / soft + 0.5, 0, 1)

    def plain():
        return np.ones((N, N, 3), dtype=np.float32) * GINGER * (0.96 + 0.08 * rng.random((N, N, 1)))

    body = plain()
    body = blend(body, STRIPE, edge(np.sin(v * 2 * math.pi * 6.5 + wave) - 0.35 - 0.55 * down) * edge(0.72 - down))
    body = blend(body, STRIPE, edge(0.07 - down, 0.04))  # the line down its back
    body = blend(body, CREAM, edge(down - 0.80 - 0.05 * np.sin(v * 23.0), 0.06))
    head = plain()  # v 0 the back of the head .. 1 the nose
    for at in (0.0, 0.17, 0.34):  # the M on its forehead
        head = blend(head, STRIPE, edge(0.045 - np.abs(down - at), 0.03) * edge(0.62 - v - at * 0.25) * edge(v - 0.12))
    for at in (0.44, 0.58):  # the lines across its cheeks
        head = blend(head, STRIPE, edge(0.035 - np.abs(down - at - 0.08 * (v - 0.5)), 0.03) * edge(0.68 - v) * edge(v - 0.25))
    head = blend(head, CREAM, np.maximum(edge(v - 0.80 - 0.06 * np.cos(down * 9.0), 0.06), edge(down - 0.74, 0.08)))
    leg = plain()  # v 0 the foot .. 1 the hip
    leg = blend(leg, STRIPE, edge(np.sin(v * 2 * math.pi * 4.5 + wave) - 0.45) * edge(v - 0.33))
    leg = blend(leg, CREAM, edge(0.27 + 0.03 * np.sin(u * 4 * math.pi) - v, 0.05))
    tail = plain()
    tail = blend(tail, STRIPE, edge(np.sin(v * 2 * math.pi * 3.0) - 0.25))
    for nm, pix in (("body", body), ("head", head), ("leg", leg), ("tail", tail)):
        cx, cy = CELLS[nm]
        sheet[cy * N:(cy + 1) * N, cx * N:(cx + 1) * N] = pix
    return sheet


COAT = painted("felt_cat", coat_picture())


def in_cell(cell, u, v):
    cx, cy = CELLS[cell]
    return ((cx + 0.02 + 0.96 * u) / 2, (cy + 0.02 + 0.96 * v) / 2)


def loft(name, rings, cell, along="Y", segs=24, flat=None, rot=None):
    """A closed skin over rings of (middle, half width, half height), the first and last closed to a point. It wears
    one square of the coat, unrolled; flat: (u, v) a single place in the square instead."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    loops = []
    for (c, rx, rz) in rings:
        ring = []
        for i in range(segs):
            a = math.tau * i / segs
            off = Vector((rx * math.sin(a), 0, rz * math.cos(a))) if along == "Y" else Vector((rx * math.sin(a), rz * math.cos(a), 0))
            p = Vector(c) + off
            ring.append(bm.verts.new(rot @ p if rot else p))
        loops.append(ring)
    tips = []
    for end, nxt in ((0, 1), (-1, -2)):
        c0, c1 = Vector(rings[end][0]), Vector(rings[nxt][0])
        p = c0 + (c0 - c1).normalized() * min(rings[end][1], rings[end][2]) * 0.35
        tips.append(bm.verts.new(rot @ p if rot else p))
    run = [0.0]
    for i in range(1, len(rings)):
        run.append(run[-1] + (Vector(rings[i][0]) - Vector(rings[i - 1][0])).length)

    def wear(face, spots):
        for loop, (uu, vv) in zip(face.loops, spots):
            loop[uv].uv = in_cell(cell, *(flat if flat else (uu, vv)))

    for r in range(len(rings) - 1):
        v0, v1 = run[r] / run[-1], run[r + 1] / run[-1]
        for i in range(segs):
            j = (i + 1) % segs
            u0, u1 = i / segs, (i + 1) / segs
            wear(bm.faces.new((loops[r][i], loops[r][j], loops[r + 1][j], loops[r + 1][i])), ((u0, v0), (u1, v0), (u1, v1), (u0, v1)))
    for i in range(segs):
        j = (i + 1) % segs
        u0, u1 = i / segs, (i + 1) / segs
        wear(bm.faces.new((tips[0], loops[0][j], loops[0][i])), (((u0 + u1) / 2, 0), (u1, 0), (u0, 0)))
        wear(bm.faces.new((tips[1], loops[-1][i], loops[-1][j])), (((u0 + u1) / 2, 1), (u0, 1), (u1, 1)))
    return finish(name, bm, "felt_cat")


def merge(name, parts):
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    parts[0].name = name
    return parts[0]


def smooth_rings(rings, per=3):
    """More rings between the ones given, on a smooth curve."""
    line = spline([Vector((c[0], c[1], c[2])) for c, _, _ in rings], per=per)
    size = spline([Vector((rx, rz, 0)) for _, rx, rz in rings], per=per)
    return [(p, s.x, s.y) for p, s in zip(line, size)]


# ---------------------------------------------------------------- the body, from its rump to its chest
loft("Body", smooth_rings([((0, 2.15, 2.5), 0.42, 0.45), ((0, 1.9, 2.45), 0.82, 0.86), ((0, 1.2, 2.4), 1.10, 1.10), ((0, 0.3, 2.38), 1.08, 1.06),
                           ((0, -0.7, 2.45), 1.02, 1.06), ((0, -1.5, 2.6), 0.94, 1.02), ((0, -2.05, 2.85), 0.66, 0.76), ((0, -2.3, 3.0), 0.40, 0.45)]),
     "body", segs=28)
torus("Collar", 0.80, 0.11, "felt_cat_red", Matrix.Translation((0, -1.93, 2.98)) @ Matrix.Rotation(math.radians(58), 4, "X"), segs_R=32, segs_r=8)
ellipsoid("Bell", (0, -2.42, 2.12), (0.2, 0.2, 0.2), "bead_gold", subsurf=0)

# ---------------------------------------------------------------- the head
head = loft("HeadSkin", smooth_rings([((0, -1.85, 3.72), 0.5, 0.46), ((0, -2.1, 3.75), 0.92, 0.84), ((0, -2.65, 3.78), 1.22, 1.05),
                                      ((0, -3.2, 3.73), 1.10, 0.92), ((0, -3.6, 3.62), 0.76, 0.64), ((0, -3.86, 3.54), 0.42, 0.36)]), "head", segs=28)
probe = bmesh.new()
probe.from_mesh(head.data)
SKIN = BVHTree.FromBMesh(probe)


def on_face(x, z):
    """The place on the front of its head at x, z."""
    return SKIN.ray_cast(Vector((x, -8.0, z)), Vector((0, 1, 0)))[0]


parts = [head]
for sx in (-1, 1):
    tilt = Matrix.Translation((sx * 0.70, -2.55, 4.42)) @ Matrix.Rotation(math.radians(sx * 16), 4, "Y") @ Matrix.Rotation(math.radians(8), 4, "X")
    parts.append(loft("Ear", [((0, 0, 0), 0.48, 0.20), ((0, 0, 0.35), 0.39, 0.16), ((0, 0, 0.7), 0.22, 0.12), ((0, 0, 0.98), 0.07, 0.06)],
                      "leg", along="Z", segs=16, flat=(0.25, 0.60), rot=tilt))
    inner = tilt @ Matrix.Translation((0, -0.13, 0.36))
    o = ellipsoid("EarInner%d" % sx, (0, 0, 0), (0.25, 0.06, 0.34), "felt_cat_pink", subsurf=0)
    o.data.transform(inner)
    parts.append(loft("Muzzle", [((sx * 0.2, -3.72, 3.42), 0.18, 0.15), ((sx * 0.2, -3.85, 3.42), 0.29, 0.23), ((sx * 0.2, -4.0, 3.42), 0.22, 0.18)],
                      "leg", segs=14, flat=(0.25, 0.08)))
merge("HeadSkin", parts)
ellipsoid("Nose", (0, -4.10, 3.60), (0.14, 0.10, 0.10), "felt_cat_pink", subsurf=0)
tube("MouthLine", [(0, -4.14, 3.52), (0, -4.08, 3.36)], 0.018, "thread_dark", segs=6)
for sx in (-1, 1):
    at = on_face(sx * 0.46, 3.98)
    ellipsoid("EyeOpen%d" % sx, at, (0.20, 0.13, 0.21), "bead_eye", subsurf=0)
    ellipsoid("EyeOpenSlit%d" % sx, at + Vector((0, -0.10, 0)), (0.065, 0.05, 0.16), "bead_black", subsurf=0)
    lid = []
    for k in range(9):
        t = k / 8 * 2 - 1
        p = on_face(sx * 0.46 + t * 0.21, 3.93 - 0.09 * (1 - t * t))
        lid.append(p + Vector((0, -0.02, 0)))
    tube("EyeShut%d" % sx, lid, 0.03, "thread_dark", segs=6)
    for k, (dz, spread) in enumerate(((0.10, 0.20), (0.0, 0.02), (-0.10, -0.16))):
        root = Vector((sx * 0.36, -3.92, 3.42 + dz * 0.7))
        tube("CatWhisker%d%d" % (sx, k), [root, root + Vector((sx * 0.55, -0.06, spread * 0.6)), root + Vector((sx * 1.05, 0.04, spread))],
             0.014, "thread_white", segs=5)

# ---------------------------------------------------------------- the legs and the tail
HIPS = {"FL": (-0.60, -1.35), "FR": (0.60, -1.35), "BL": (-0.66, 1.35), "BR": (0.66, 1.35)}
HIP_Z = 2.2
for nm, (x, y) in HIPS.items():
    thick = 1.0 if nm[0] == "F" else 1.22
    skin = loft("Leg" + nm, smooth_rings([((x, y, 0.22), 0.33, 0.36), ((x, y, 0.7), 0.31, 0.34), ((x, y, 1.4), 0.36 * thick, 0.40 * thick),
                                          ((x, y, 2.1), 0.44 * thick, 0.54 * thick), ((x, y, 2.55), 0.28 * thick, 0.36 * thick)]), "leg", along="Z", segs=18)
    paw = loft("Paw", [((x, y + 0.22, 0.25), 0.26, 0.17), ((x, y, 0.26), 0.39, 0.25), ((x, y - 0.3, 0.25), 0.41, 0.24), ((x, y - 0.55, 0.22), 0.27, 0.17)],
               "leg", segs=16, flat=(0.25, 0.08))
    merge("Leg" + nm, [skin, paw])
TAIL_AT, TAIL_LONG, TAILS = Vector((0, 2.1, 2.75)), 1.05, 4
for k in range(TAILS):
    y0 = TAIL_AT.y + TAIL_LONG * k
    r0, r1 = 0.27 - 0.02 * k, 0.25 - 0.02 * k
    loft("Tail%d" % k, [((0, y0 - 0.10, TAIL_AT.z), r0 * 0.8, r0 * 0.8), ((0, y0 + 0.08, TAIL_AT.z), r0, r0),
                        ((0, y0 + TAIL_LONG * 0.6, TAIL_AT.z), r0, r0), ((0, y0 + TAIL_LONG, TAIL_AT.z), r1, r1),
                        ((0, y0 + TAIL_LONG + 0.12, TAIL_AT.z), r1 * 0.8, r1 * 0.8)], "tail", segs=14)


# ---------------------------------------------------------------- the pivots
def pivot(name, at, parent=None):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.2
    SCENE.collection.objects.link(e)
    if parent:
        e.parent = parent
        e.location = Vector(at) - Vector(parent["at"])
    else:
        e.location = at
    e["at"] = Vector(at)
    return e


def hang(starts, parent):
    for o in [o for o in SCENE.objects if o.type == "MESH" and o.parent is None and o.name.startswith(starts)]:
        o.parent = parent
        o.location = -Vector(parent["at"])


root = pivot("CatRoot", (0, 0, 0))
body = pivot("CatBody", (0, 0, HIP_Z), root)
head_at = pivot("CatHead", (0, -1.95, 3.35), body)
for nm, (x, y) in HIPS.items():
    hang(("Leg" + nm,), pivot("CatLeg" + nm, (x, y, HIP_Z), body))
last = body
for k in range(TAILS):
    last = pivot("CatTail%d" % k, TAIL_AT + Vector((0, TAIL_LONG * k, 0)), last)
    hang(("Tail%d" % k,), last)
hang(("HeadSkin", "EarInner", "Nose", "MouthLine", "Eye", "CatWhisker"), head_at)
hang(("Body", "Collar", "Bell"), body)
# small parts of one material on one pivot become one draw
for prefix in ("EarInner", "EyeOpenSlit", "EyeShut", "CatWhisker"):
    merge(prefix, sorted([o for o in SCENE.objects if o.type == "MESH" and o.name.startswith(prefix)], key=lambda o: o.name))
merge("EyeOpen", [o for o in SCENE.objects if o.type == "MESH" and o.name.startswith("EyeOpen") and not o.name.startswith("EyeOpenSlit")])
assert not [o.name for o in SCENE.objects if o.type == "MESH" and o.parent is None], "parts left off the cat"


def save(name):
    for o in SCENE.objects:
        for key in list(o.keys()):
            del o[key]
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in SCENE.objects if o.type == "MESH")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, name + ".blend"))
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "models", name + ".glb"), export_format="GLB", export_apply=True, export_yup=True)
    print("BUILT", name, len([o for o in SCENE.objects if o.type == "MESH"]), "meshes,", tris, "triangles (before modifiers)")


save("cat")

# ---------------------------------------------------------------- the cookie: a gingerbread star, iced, with a gumdrop
bpy.ops.wm.read_factory_settings(use_empty=True)
SCENE = bpy.context.scene
R_OUT, R_IN = 0.50, 0.29


def star(a):
    """How far out the star's edge is, at an angle."""
    k = 0.5 + 0.5 * math.cos(5 * a)
    return R_IN + (R_OUT - R_IN) * k ** 1.3


def cookie_picture():
    n = 256
    rng = np.random.default_rng(9)
    yy, xx = np.mgrid[0:n, 0:n]
    px, py = ((xx + 0.5) / n * 2 - 1) * 0.56, ((yy + 0.5) / n * 2 - 1) * 0.56
    rr, aa = np.sqrt(px * px + py * py), np.arctan2(px, py)
    rim = R_IN + (R_OUT - R_IN) * (0.5 + 0.5 * np.cos(5 * aa)) ** 1.3
    baked = np.array([0.70, 0.40, 0.17])
    pix = np.ones((n, n, 3), dtype=np.float32) * baked * (0.90 + 0.16 * rng.random((n, n, 1)))
    k = rr / rim
    icing = (np.abs(k - 0.80 - 0.02 * np.sin(aa * 20)) < 0.075) | (np.abs(rr - 0.15) < 0.022)
    pix[icing] = (0.99, 0.97, 0.92)
    pix[rr < 0.11] = (0.88, 0.09, 0.10)
    pix[k > 0.95] *= 0.78
    return pix


painted("cookie_star", cookie_picture(), rough=0.8)
bm = bmesh.new()
uv = bm.loops.layers.uv.new("UVMap")
SEGS = 40
layers = []
for scale, y in ((0.90, 0.10), (1.0, 0.04), (1.0, -0.04), (0.90, -0.10)):  # front to back; it stands up, facing -Y
    layers.append([bm.verts.new((star(math.tau * i / SEGS) * scale * math.sin(math.tau * i / SEGS), -y,
                                 star(math.tau * i / SEGS) * scale * math.cos(math.tau * i / SEGS))) for i in range(SEGS)])
front, back = bm.verts.new((0, -0.15, 0)), bm.verts.new((0, 0.15, 0))
for i in range(SEGS):
    j = (i + 1) % SEGS
    for a, b in zip(layers, layers[1:]):
        bm.faces.new((a[i], b[i], b[j], a[j]))
    bm.faces.new((front, layers[0][i], layers[0][j]))
    bm.faces.new((back, layers[-1][j], layers[-1][i]))
for f in bm.faces:
    for loop in f.loops:
        loop[uv].uv = (0.5 + loop.vert.co.x / 1.12, 0.5 + loop.vert.co.z / 1.12)
finish("Cookie", bm, "cookie_star")
save("cookie")
