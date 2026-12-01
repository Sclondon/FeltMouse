# Checks every closed piece of every mesh in a .blend for faces turned inward: from just off each triangle, along the
# way it faces, a line must cross that piece's own skin an even number of times. Open sheets (walls, floors) are only
# counted: look at those by eye.
#   blender -b tools/cat.blend --python tools/inside_out.py
import bpy, bmesh
from mathutils.bvhtree import BVHTree
from mathutils import Vector

total = bad_total = sheets = 0
for o in bpy.data.objects:
    if o.type != "MESH":
        continue
    whole = bmesh.new()
    whole.from_mesh(o.data)
    bmesh.ops.triangulate(whole, faces=whole.faces)
    left = set(whole.faces)
    while left:
        piece, edge_of = set(), [left.pop()]
        while edge_of:
            f = edge_of.pop()
            piece.add(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in left:
                        left.discard(g)
                        edge_of.append(g)
        if any(len(e.link_faces) != 2 for f in piece for e in f.edges):
            sheets += 1
            continue
        ids, pts, tris = {}, [], []
        faces = list(piece)
        for f in faces:
            tri = []
            for v in f.verts:
                if v not in ids:
                    ids[v] = len(pts)
                    pts.append(v.co.copy())
                tri.append(ids[v])
            tris.append(tri)
        tree = BVHTree.FromPolygons(pts, tris)
        size = max((a - pts[0]).length for a in pts)
        bad = 0
        for f in faces:
            if f.calc_area() < 1e-9:
                continue
            at = f.calc_center_median() + f.normal * size * 1e-4
            way = (f.normal + Vector((0.0131, 0.0071, 0.0117))).normalized()
            hits = 0
            while hits < 40:
                hit = tree.ray_cast(at, way)
                if hit[0] is None:
                    break
                hits += 1
                at = hit[0] + way * size * 1e-5
            bad += hits % 2
        total += 1
        if bad:
            bad_total += 1
            print("INSIDE OUT?", o.name, bad, "of", len(faces), "triangles")
    whole.free()
print("CHECKED", total, "closed pieces,", bad_total, "with faces in doubt,", sheets, "open sheets not checked")
