"""What the props in art/source/props are modelled with: solids that join into one mesh,
each part of some stuff (STUFF), and a finish that paints them.

The finish is what makes them look handled. Every corner of the mesh carries its own
colour (the glTF's COLOR_0): the stuff's colour, darkened where the shape shades itself
and rubbed through to the lighter colour under it along the edges that get handled (the
bevels). The game lays the fine detail over that, grain or scratches, by the material's
name (scenes/util/look.gd, Look.held), along the texture coordinates laid out here in
metres: u runs along the prop, which is how the grain runs.

Blender axes: Z up; a thing that points, points along -Y (forward, -Z, in the game).
"""

import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

TAU = math.tau

# name: (colour, what it wears to, roughness, metallic), colours in sRGB.
STUFF = {
    "walnut": ((0.36, 0.21, 0.12), (0.55, 0.36, 0.21), 0.46, 0.0),
    "walnut_dark": ((0.26, 0.15, 0.09), (0.44, 0.28, 0.17), 0.5, 0.0),
    "ash": ((0.60, 0.48, 0.32), (0.74, 0.64, 0.47), 0.72, 0.0),
    "bleached": ((0.50, 0.45, 0.38), (0.64, 0.60, 0.52), 0.85, 0.0),
    "ash_dark": ((0.40, 0.30, 0.19), (0.58, 0.47, 0.32), 0.7, 0.0),
    "blued": ((0.17, 0.18, 0.22), (0.50, 0.51, 0.54), 0.42, 0.62),
    "steel": ((0.40, 0.41, 0.44), (0.66, 0.67, 0.69), 0.45, 0.62),
    "worn": ((0.55, 0.55, 0.56), (0.78, 0.78, 0.79), 0.42, 0.6),
    "iron": ((0.25, 0.24, 0.24), (0.56, 0.54, 0.52), 0.6, 0.5),
    "rusty": ((0.36, 0.21, 0.14), (0.52, 0.40, 0.31), 0.85, 0.2),
    "brass": ((0.70, 0.52, 0.22), (0.92, 0.76, 0.42), 0.36, 0.7),
    "tin": ((0.52, 0.54, 0.54), (0.74, 0.75, 0.75), 0.5, 0.55),
    "black": ((0.05, 0.05, 0.055), (0.12, 0.12, 0.13), 0.75, 0.0),
    "soot": ((0.12, 0.11, 0.10), (0.36, 0.33, 0.30), 0.78, 0.3),
    "rubber": ((0.10, 0.095, 0.09), (0.19, 0.18, 0.17), 0.85, 0.0),
    "red": ((0.52, 0.12, 0.08), (0.46, 0.38, 0.34), 0.5, 0.0),
    "red_dark": ((0.42, 0.09, 0.07), (0.50, 0.42, 0.38), 0.55, 0.0),
    "green": ((0.13, 0.23, 0.17), (0.48, 0.47, 0.44), 0.45, 0.0),
    "white": ((0.80, 0.78, 0.72), (0.55, 0.47, 0.36), 0.7, 0.0),
    "rope": ((0.62, 0.54, 0.37), (0.74, 0.67, 0.50), 0.92, 0.0),
    "tarred": ((0.17, 0.14, 0.11), (0.34, 0.29, 0.23), 0.85, 0.0),
    "leather": ((0.34, 0.20, 0.11), (0.52, 0.36, 0.23), 0.7, 0.0),
    "webbing": ((0.42, 0.40, 0.28), (0.58, 0.56, 0.42), 0.95, 0.0),
    "rag": ((0.60, 0.55, 0.44), (0.72, 0.68, 0.58), 0.95, 0.0),
    "feather": ((0.70, 0.69, 0.66), (0.84, 0.83, 0.80), 0.9, 0.0),
    "cork": ((0.60, 0.44, 0.28), (0.72, 0.58, 0.42), 0.95, 0.0),
    "petrol": ((0.52, 0.30, 0.08), (0.52, 0.30, 0.08), 0.2, 0.0),
    "cream": ((0.80, 0.74, 0.60), (0.62, 0.55, 0.42), 0.45, 0.0),
    "stencil": ((0.09, 0.09, 0.10), (0.30, 0.25, 0.19), 0.9, 0.0),
    "straw": ((0.44, 0.35, 0.18), (0.60, 0.50, 0.28), 0.95, 0.0),
    "hessian": ((0.47, 0.41, 0.29), (0.60, 0.54, 0.40), 0.97, 0.0),
    "whinstone": ((0.27, 0.27, 0.28), (0.44, 0.44, 0.44), 0.85, 0.0),
    "enamel": ((0.86, 0.85, 0.80), (0.40, 0.36, 0.32), 0.3, 0.0),
    "straw_loose": ((0.76, 0.65, 0.38), (0.86, 0.77, 0.52), 0.95, 0.0),
    "plaid_red": ((0.60, 0.08, 0.06), (0.60, 0.30, 0.24), 0.42, 0.0),
    "plaid_dark": ((0.07, 0.13, 0.10), (0.30, 0.30, 0.27), 0.42, 0.0),
    "plaid_deep": ((0.27, 0.05, 0.05), (0.40, 0.25, 0.22), 0.42, 0.0),
    "plaid_line": ((0.80, 0.66, 0.24), (0.66, 0.56, 0.36), 0.42, 0.0),
    # (Glass, flame, sea-glass and what glows are the game's own: it gives these names
    # their materials.)
    "seaglass": ((0.42, 0.80, 0.74), (0.8, 0.95, 0.9), 0.35, 0.0),
    "seaglass_green": ((0.40, 0.72, 0.45), (0.8, 0.95, 0.9), 0.35, 0.0),
    "seaglass_blue": ((0.42, 0.66, 0.85), (0.8, 0.95, 0.9), 0.35, 0.0),
    "sac": ((0.35, 0.75, 0.75), (0.6, 0.9, 0.9), 0.15, 0.0),
    "glow": ((0.35, 0.75, 0.75), (0.6, 0.9, 0.9), 0.15, 0.0),
    "slime": ((0.06, 0.10, 0.10), (0.12, 0.2, 0.2), 0.12, 0.0),
    "kelp": ((0.17, 0.16, 0.05), (0.36, 0.30, 0.10), 0.22, 0.0),
    "kelp_pale": ((0.36, 0.29, 0.10), (0.48, 0.40, 0.18), 0.25, 0.0),
    "glass": ((0.9, 0.95, 0.95), (1.0, 1.0, 1.0), 0.08, 0.0),
    "bottle": ((0.20, 0.34, 0.18), (0.3, 0.45, 0.28), 0.1, 0.0),
    "flame": ((1.0, 0.75, 0.35), (1.0, 0.9, 0.6), 0.9, 0.0),
}

#: Metres of the prop to one repeat of its texture.
TILE = 0.25
#: How far the shading looks for what overhangs a point (m).
SHADE = 0.05


def lin(c):
    return Vector([pow(v, 2.2) for v in c[:3]])


def material(name):
    m = bpy.data.materials.get(name)
    if m is not None:
        return m
    colour, _, rough, metal = STUFF[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    # In the previews, and so the corner colours are exported: the colour is the mesh's.
    a = m.node_tree.nodes.new("ShaderNodeVertexColor")
    a.layer_name = "Col"
    m.node_tree.links.new(a.outputs["Color"], b.inputs["Base Color"])
    return m


def catmull(points, steps):
    """A smooth line through these points (tuples of any length), `steps` to a span."""
    pts = [Vector(p) if len(p) <= 4 else p for p in points]
    n = len(pts)
    out = []
    for i in range(n - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, n - 1)]
        for k in range(steps):
            t = k / steps
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
                             for a, b, c, d in zip(p0, p1, p2, p3)))
    out.append(tuple(pts[-1]))
    return out


class Thing:
    """Collects the parts of one prop; finish() joins and paints them."""

    def __init__(self, name):
        self.name = name
        self.parts = []
        self.marks = {}
        # Paint, rust or damp laid over the finish: a function (point, normal, stuff) ->
        # (colour, how much), or None.
        self.stain = None
        # Stuffs drawn with another's material once they're painted ({"rope": "cork"}): one
        # draw call instead of two, for things there are a lot of.
        self.merge = {}

    # ---- parts ----

    def _part(self, bm, stuff):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        me = bpy.data.meshes.new("part")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("part", me)
        me.materials.append(material(stuff))
        bpy.context.scene.collection.objects.link(ob)
        self.parts.append(ob)
        return ob

    @staticmethod
    def _new():
        bm = bmesh.new()
        bm.faces.layers.int.new("worn")
        bm.loops.layers.uv.new("UVMap")
        return bm

    @staticmethod
    def _layout(bm, about=None):
        """Texture coordinates from the side each face looks to, u along the prop."""
        uv = bm.loops.layers.uv[0]
        off = Vector((random.random(), random.random()))
        bm.normal_update()
        for f in bm.faces:
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            for lp in f.loops:
                c = lp.vert.co
                w = {0: (-c.y, c.z), 1: (c.x, c.z), 2: (-c.y, c.x)}[ax]
                lp[uv].uv = Vector((w[0] / TILE, w[1] / TILE)) + off

    @staticmethod
    def _bevel(bm, width, segs=2, angle=0.5):
        if width <= 0.0:
            return
        edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > angle]
        worn = bm.faces.layers.int["worn"]
        res = bmesh.ops.bevel(bm, geom=edges, offset=width, segments=segs, profile=0.5, affect='EDGES', clamp_overlap=True)
        for f in res["faces"]:
            f[worn] = 1

    @staticmethod
    def _place(bm, at, rot):
        if tuple(rot) != (0, 0, 0):
            e = Matrix.Rotation(rot[2], 3, 'Z') @ Matrix.Rotation(rot[1], 3, 'Y') @ Matrix.Rotation(rot[0], 3, 'X')
            bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=e, verts=bm.verts)
        bmesh.ops.translate(bm, vec=Vector(at), verts=bm.verts)

    def box(self, size, at, stuff, rot=(0, 0, 0), bevel=0.002, segs=2):
        bm = self._new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
        self._bevel(bm, min(bevel, min(size) * 0.45), segs)
        self._place(bm, at, rot)
        self._layout(bm)
        return self._part(bm, stuff)

    def slab(self, outline, thick, stuff, bevel=0.002, taper=None, x=0.0, segs=2):
        """A side view (points as (y, z)) given thickness across X; `taper(y)` is the
        half-thickness there instead."""
        bm = self._new()
        left = [bm.verts.new((taper(y) if taper else thick * 0.5, y, z)) for y, z in outline]
        right = [bm.verts.new((-(taper(y) if taper else thick * 0.5), y, z)) for y, z in outline]
        bm.faces.new(left)
        bm.faces.new(list(reversed(right)))
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((left[j], left[i], right[i], right[j]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        self._bevel(bm, bevel, segs)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        if x:
            bmesh.ops.translate(bm, vec=Vector((x, 0, 0)), verts=bm.verts)
        self._layout(bm)
        return self._part(bm, stuff)

    def rings(self, rows, stuff, caps=True, worn=(), closed=False):
        """A skin over rows of points (each a closed ring of the same count). `worn`: the
        spans (by index) that are rubbed."""
        bm = self._new()
        uv = bm.loops.layers.uv[0]
        w = bm.faces.layers.int["worn"]
        off = Vector((random.random(), random.random()))
        k = len(rows[0])
        vs = [[bm.verts.new(p) for p in r] for r in rows]
        run = [0.0]
        for a, b in zip(rows, rows[1:]):
            run.append(run[-1] + (sum((Vector(p) for p in b), Vector()) / k - sum((Vector(p) for p in a), Vector()) / k).length)
        girth = max(sum((Vector(r[j]) - Vector(r[(j + 1) % k])).length for j in range(k)) for r in rows)
        spans = len(rows) if closed else len(rows) - 1
        for i in range(spans):
            i2 = (i + 1) % len(rows)
            for j in range(k):
                j2 = (j + 1) % k
                f = bm.faces.new((vs[i][j], vs[i2][j], vs[i2][j2], vs[i][j2]))
                f[w] = 1 if i in worn else 0
                end = run[i2] if i2 > i else run[i] + run[1]
                for lp, (s, t) in zip(f.loops, ((run[i], j), (end, j), (end, j + 1), (run[i], j + 1))):
                    lp[uv].uv = Vector((s / TILE, t / k * girth / TILE)) + off
        if caps and not closed:
            for r in (vs[0], vs[-1]):
                f = bm.faces.new(r)
                for lp in f.loops:
                    lp[uv].uv = Vector((lp.vert.co.x / TILE, lp.vert.co.z / TILE)) + off
        return self._part(bm, stuff)

    def lathe(self, profile, stuff, at=(0, 0, 0), along=(0, 0, 1), sides=24, worn=(), wave=None, caps=True):
        """Turned on an axis: `profile` is (radius, distance along) points. `wave(angle, i)`
        multiplies the radius (flutes, a faceted nut)."""
        q = Vector((0, 0, 1)).rotation_difference(Vector(along).normalized())
        rows = []
        for i, (r, h) in enumerate(profile):
            row = []
            for j in range(sides):
                a = TAU * j / sides
                rr = max(r, 0.0002) * (wave(a, i) if wave else 1.0)
                row.append(tuple(Vector(at) + q @ Vector((rr * math.cos(a), rr * math.sin(a), h))))
            rows.append(row)
        return self.rings(rows, stuff, caps=caps, worn=worn)

    def tube(self, a, b, r1, stuff, r2=None, sides=18, bevel=None, caps=True):
        """A bar or cone from a to b, its ends' edges taken off."""
        a, b = Vector(a), Vector(b)
        r2 = r1 if r2 is None else r2
        ln = (b - a).length
        c = min(min(r1, r2) * 0.22 if bevel is None else bevel, ln * 0.3)
        if c <= 0.0 or not caps:
            return self.lathe([(r1, 0.0), (r2, ln)], stuff, a, b - a, sides, caps=caps)
        return self.lathe([(r1 - c, 0.0), (r1, c), (r2, ln - c), (r2 - c, ln)], stuff, a, b - a, sides, worn=(0, 2))

    def loft(self, stations, stuff, sides=22, power=2.5, steps=4, caps=True):
        """A shaped length of wood: `stations` are (y, middle z, half height, half width[,
        middle x]) and each section is a square with its corners rounded off."""
        rows = []
        for st in catmull([tuple(s) + (0.0,) * (5 - len(s)) for s in stations], steps):
            y, zc, hh, hw, xc = st
            row = []
            for j in range(sides):
                a = TAU * j / sides
                c, s = math.cos(a), math.sin(a)
                row.append((xc + hw * math.copysign(abs(c) ** (2.0 / power), c), y, zc + hh * math.copysign(abs(s) ** (2.0 / power), s)))
            rows.append(row)
        return self.rings(rows, stuff, caps=caps)

    def handle(self, stations, stuff, sides=20, power=2.4, steps=4):
        """A pistol grip or a carrying handle: `stations` are (y, z, half depth, half width)
        down its middle line, each section square to the line."""
        line = catmull(stations, steps)
        rows = []
        for i, (y, z, hd, hw) in enumerate(line):
            a, b = line[max(i - 1, 0)], line[min(i + 1, len(line) - 1)]
            t = Vector((0, b[0] - a[0], b[1] - a[1])).normalized()
            across = Vector((0, -t.z, t.y))
            row = []
            for j in range(sides):
                g = TAU * j / sides
                c, s = math.cos(g), math.sin(g)
                row.append((hw * math.copysign(abs(c) ** (2.0 / power), c),) + tuple((Vector((0, y, z)) + across * hd * math.copysign(abs(s) ** (2.0 / power), s)).yz))
            rows.append(row)
        return self.rings(rows, stuff)

    def pipe(self, points, r, stuff, sides=8, steps=5, flat=None, closed=False, r2=None, caps=True):
        """A wire, a rope or a strap along a smooth line. `flat` (width, thickness) makes it a
        strap lying across `flat[2]` (its wide way)."""
        line = [Vector(p) for p in (catmull(list(points) + ([points[0]] if closed else []), steps) if steps > 1 else points)]
        if closed and steps > 1:
            line = line[:-1]
        n = len(line)
        rows = []
        up = Vector((0.31, 0.17, 0.93))
        for i, p in enumerate(line):
            a = line[(i - 1) % n] if closed or i > 0 else p
            b = line[(i + 1) % n] if closed or i < n - 1 else p
            t = (b - a).normalized()
            side = Vector(flat[2]) if flat else up
            side = (side - t * side.dot(t))
            side = side.normalized() if side.length > 1e-5 else t.orthogonal().normalized()
            up = side
            other = t.cross(side)
            rr = r if r2 is None else r + (r2 - r) * i / max(n - 1, 1)
            row = []
            for j in range(sides):
                g = TAU * (j + 0.5) / sides
                if flat:
                    c, s = math.cos(g), math.sin(g)
                    row.append(tuple(p + side * flat[0] * 0.5 * math.copysign(abs(c) ** 0.45, c) + other * flat[1] * 0.5 * math.copysign(abs(s) ** 0.45, s)))
                else:
                    row.append(tuple(p + side * rr * math.cos(g) + other * rr * math.sin(g)))
            rows.append(row)
        return self.rings(rows, stuff, caps=caps, closed=closed)

    def hoop(self, centre, radius, r, stuff, axis=(1, 0, 0), squash=1.0, segs=20, sides=8):
        """A ring about `axis` (squash: how much longer along Y, for a trigger guard)."""
        ax = Vector(axis).normalized()
        u = ax.orthogonal().normalized() if abs(ax.x) < 0.9 else Vector((0, 1, 0))
        v = ax.cross(u)
        pts = [tuple(Vector(centre) + u * radius * squash * math.cos(TAU * i / segs) + v * radius * math.sin(TAU * i / segs)) for i in range(segs)]
        return self.pipe(pts, r, stuff, sides=sides, steps=1, closed=True)

    def wrap(self, a, b, r, cord, stuff, turns=None, r2=None):
        """Cord whipped tight round a bar from a to b, turn against turn."""
        a, b = Vector(a), Vector(b)
        d = b - a
        ln = d.length
        turns = turns or max(3, int(ln / (cord * 1.9)))
        profile = []
        for i in range(turns * 2 + 1):
            t = i / (turns * 2)
            rr = r + ((r2 or r) - r) * t
            profile.append((rr + (cord if i % 2 else cord * 0.25), ln * t))
        return self.lathe(profile, stuff, a, d, sides=16)

    def lump(self, at, size, stuff, rough=0.1, scale=1.0, seed=0, detail=3, rot=(0, 0, 0)):
        """A round thing that nobody turned: an egg pushed about by noise (`rough`: how far, of
        its size; `scale`: how many times across it)."""
        bm = self._new()
        bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=1.0)
        off = Vector((seed * 3.7, seed * 1.3, seed * 7.9))
        for v in bm.verts:
            v.co = v.co * (1.0 + rough * noise.noise(v.co * scale + off) * 2.0)
        bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
        self._place(bm, at, rot)
        self._layout(bm)
        return self._part(bm, stuff)

    def screw(self, at, out, r=0.004, stuff="steel"):
        """A slotted screw's head standing a hair proud, facing `out`."""
        o = Vector(out).normalized()
        self.lathe([(r, -0.0004), (r, 0.0006), (r * 0.7, 0.0012)], stuff, at, o, sides=12, worn=(1,))
        side = o.orthogonal().normalized()
        c = Vector(at) + o * 0.00125
        self.pipe([tuple(c - side * r * 0.7), tuple(c + side * r * 0.7)], r * 0.12, "black", sides=4, steps=1)

    def mark(self, key, at, rot=(0, 0, 0)):
        """A point the game looks for by name."""
        self.marks[key] = (Vector(at), rot)

    # ---- the finish ----

    def finish(self, sharp=40.0):
        for o in bpy.context.selected_objects:
            o.select_set(False)
        for o in self.parts:
            o.select_set(True)
        ob = self.parts[0]
        bpy.context.view_layer.objects.active = ob
        if len(self.parts) > 1:
            bpy.ops.object.join()
        ob.name = ob.data.name = self.name
        me = ob.data
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(sharp))
        paint(me, stain=self.stain)
        if self.merge:
            names = [mm.name for mm in me.materials]
            for to in set(self.merge.values()):
                if to not in names:
                    me.materials.append(material(to))
                    names.append(to)
            for p in me.polygons:
                p.material_index = names.index(self.merge.get(names[p.material_index], names[p.material_index]))
        m = ob.modifiers.new("wn", 'WEIGHTED_NORMAL')
        m.keep_sharp = True
        empties = []
        for key, (at, rot) in self.marks.items():
            e = bpy.data.objects.new(key, None)
            e.empty_display_size = 0.03
            e.location = at
            e.rotation_euler = rot
            e.parent = ob
            bpy.context.scene.collection.objects.link(e)
            empties.append(e)
        ob["tris"] = sum(len(p.vertices) - 2 for p in me.polygons)
        return ob, empties


def paint(me, rays=28, stain=None):
    """The corners' colours: the stuff, shaded where the shape shades itself, worn along the
    edges, a little uneven all over."""
    rnd = random.Random(11)
    dirs = []
    for i in range(rays):
        z = 1.0 - (i + 0.5) / rays
        a = i * 2.399963
        s = math.sqrt(1.0 - z * z)
        dirs.append(Vector((s * math.cos(a), s * math.sin(a), z)))
    tree = BVHTree.FromPolygons([v.co for v in me.vertices], [tuple(p.vertices) for p in me.polygons])
    col = me.color_attributes.get("Col") or me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
    worn = me.attributes.get("worn")
    names = [m.name for m in me.materials]
    base = {n: lin(STUFF[n][0]) for n in names}
    under = {n: lin(STUFF[n][1]) for n in names}
    seen = {}
    for p in me.polygons:
        n = names[p.material_index]
        plain = n in ("glass", "bottle", "flame", "sac", "glow") or n.startswith("seaglass")
        q = Vector((0, 0, 1)).rotation_difference(p.normal)
        w = worn.data[p.index].value if worn else 0
        for li, vi in zip(p.loop_indices, p.vertices):
            co = me.vertices[vi].co
            key = (vi, round(p.normal.x, 1), round(p.normal.y, 1), round(p.normal.z, 1))
            if key not in seen:
                shut = 0.0
                if not plain:
                    for d in dirs:
                        hit = tree.ray_cast(co + p.normal * 0.0009, q @ d, SHADE)
                        if hit[0] is not None:
                            shut += (1.0 - hit[3] / SHADE) * 1.0
                seen[key] = 1.0 - shut / rays
            light = seen[key]
            patch = noise.noise(co * 34.0) * 0.5 + noise.noise(co * 110.0) * 0.5
            rub = w * min(1.0, max(0.0, 0.62 + patch * 1.1 + rnd.uniform(-0.08, 0.08))) * (0.25 + 0.75 * light)
            c = base[n].lerp(under[n], rub)
            if stain is not None:
                over = stain(co, p.normal, n)
                if over is not None:
                    c = c.lerp(lin(over[0]), over[1])
            c = c * (0.26 + 0.74 * light ** 1.25) * (1.0 + patch * (0.0 if plain else 0.16))
            col.data[li].color = (min(c.x, 1.0), min(c.y, 1.0), min(c.z, 1.0), 1.0)
    me.color_attributes.active_color = col
    if worn:
        me.attributes.remove(worn)


def export(out, name, ob, empties):
    os.makedirs(out, exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in [ob] + empties:
        o.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(out, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format='GLB', export_apply=True, export_yup=True,
                              export_vertex_color='ACTIVE', export_animations=False, export_skins=False)
    print("PROP %s: %d triangles, %d KB -> %s" % (name, ob["tris"], os.path.getsize(path) // 1024, os.path.relpath(path)))


def picture(path, things, size=(1800, 1100), across=2.2, middle=(0, -0.2, 0), eye=(3.0, -2.4, 1.8), samples=32):
    """The finished things as they are, from one side, to look at."""
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = samples
    sc.cycles.device = 'CPU'
    sc.render.resolution_x, sc.render.resolution_y = size
    if sc.world is None:
        sc.world = bpy.data.worlds.new("w")
        sc.world.use_nodes = True
        sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.50, 0.55, 0.62, 1.0)
        sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
        for energy, rot in ((3.2, (50, 0, 60)), (1.2, (70, 0, -70))):
            sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
            sun.data.energy = energy
            sun.rotation_euler = [math.radians(v) for v in rot]
            sc.collection.objects.link(sun)
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        cam.data.type = 'ORTHO'
    cam = sc.camera
    cam.data.ortho_scale = across
    cam.location = Vector(middle) + Vector(eye)
    cam.rotation_euler = (Vector(middle) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    keep = set(o.name for o in things)
    for o in sc.objects:
        if o.type == 'MESH':
            o.hide_render = o.name not in keep
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
