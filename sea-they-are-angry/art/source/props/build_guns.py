"""Builds the fast game's guns in Blender: one GLB each in art/props/guns/.

    blender -b -P art/source/props/build_guns.py -- <out_dir> [name ...] [--preview <png_dir>]

Each gun is modelled at life size, faceted (flat shaded) to sit with the characters,
with its grip at the origin and its barrel along -Y in Blender (which is -Z, forward,
in the game). Three empties say where it is held and where it fires from; the game
reads them by name (scenes/horde/horde_arms.gd):

    Grip  the trigger hand: at the origin
    Fore  the other hand (long guns only)
    Tip   the muzzle

Blender axes: Z up, the gun points along -Y, its left side is +X.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = None
if "--preview" in ARGV:
    i = ARGV.index("--preview")
    PREVIEW = ARGV[i + 1]
    del ARGV[i:i + 2]
OUT = ARGV[0] if ARGV else os.path.join(os.path.dirname(__file__), "..", "..", "props", "guns")
ONLY = ARGV[1:]


def lin(c):
    return tuple(pow(v, 2.2) for v in c[:3]) + (1.0,)


MATS = {}


def mat(name, colour, rough=0.6, metal=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = lin(colour)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    MATS[name] = m
    return m


def materials():
    MATS.clear()
    mat("walnut", (0.33, 0.19, 0.10), 0.55)
    mat("walnut_dark", (0.22, 0.12, 0.07), 0.6)
    mat("blued", (0.13, 0.14, 0.17), 0.32, 0.85)
    mat("steel", (0.36, 0.37, 0.40), 0.38, 0.8)
    mat("worn", (0.55, 0.56, 0.58), 0.3, 0.85)
    mat("brass", (0.78, 0.60, 0.26), 0.3, 0.9)
    mat("black", (0.06, 0.06, 0.07), 0.7)
    mat("rubber", (0.09, 0.08, 0.08), 0.85)
    mat("red", (0.62, 0.14, 0.10), 0.5)
    mat("rope", (0.62, 0.55, 0.38), 0.9)
    mat("soot", (0.10, 0.09, 0.08), 0.75)


class Gun:
    """Collects the parts of one gun into a single bmesh, a material to each part."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.slots = []
        self.marks = {}

    def _slot(self, m):
        if m not in self.slots:
            self.slots.append(m)
        return self.slots.index(m)

    def _add(self, bm2, m):
        idx = self._slot(m)
        for f in bm2.faces:
            f.material_index = idx
        me = bpy.data.meshes.new("part")
        bm2.to_mesh(me)
        bm2.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        # from_mesh keeps material indices of the source mesh's faces.

    def box(self, size, at, m, rot=(0, 0, 0), bevel=0.0):
        bm2 = bmesh.new()
        bmesh.ops.create_cube(bm2, size=1.0)
        bmesh.ops.scale(bm2, vec=Vector(size), verts=bm2.verts)
        if bevel > 0.0:
            bmesh.ops.bevel(bm2, geom=bm2.edges[:], offset=bevel, segments=1, affect='EDGES')
        self._place(bm2, at, rot)
        self._add(bm2, m)

    def tube(self, a, b, r1, m, r2=None, sides=10, caps=True):
        """A cylinder (or cone) from a to b."""
        a = Vector(a)
        b = Vector(b)
        d = b - a
        bm2 = bmesh.new()
        bmesh.ops.create_cone(bm2, cap_ends=caps, cap_tris=False, segments=sides, radius1=r1, radius2=r1 if r2 is None else r2, depth=d.length)
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        bmesh.ops.rotate(bm2, cent=(0, 0, 0), matrix=q.to_matrix(), verts=bm2.verts)
        bmesh.ops.translate(bm2, vec=(a + b) * 0.5, verts=bm2.verts)
        self._add(bm2, m)

    def slab(self, outline, thick, m, bevel=0.0, taper=None, x=0.0):
        """A side profile (points as (y, z)) given thickness across X. `taper`: a function
        of y giving the half-thickness there (for a butt that swells)."""
        bm2 = bmesh.new()
        n = len(outline)
        left = []
        right = []
        for (y, z) in outline:
            h = (taper(y) if taper else thick * 0.5)
            left.append(bm2.verts.new((h, y, z)))
            right.append(bm2.verts.new((-h, y, z)))
        bm2.faces.new(left)
        bm2.faces.new(list(reversed(right)))
        for i in range(n):
            j = (i + 1) % n
            bm2.faces.new((left[j], left[i], right[i], right[j]))
        bmesh.ops.recalc_face_normals(bm2, faces=bm2.faces[:])
        if bevel > 0.0:
            bmesh.ops.bevel(bm2, geom=bm2.edges[:], offset=bevel, segments=1, affect='EDGES')
        bmesh.ops.triangulate(bm2, faces=[f for f in bm2.faces if len(f.verts) > 4])
        if x != 0.0:
            bmesh.ops.translate(bm2, vec=Vector((x, 0, 0)), verts=bm2.verts)
        self._add(bm2, m)

    def ring(self, centre, r_major, r_minor, m, axis="x", segs=12, squash=1.0):
        bm2 = bmesh.new()
        vs = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            row = []
            for j in range(5):
                bb = 2 * math.pi * j / 5
                rr = r_major + r_minor * math.cos(bb)
                row.append(bm2.verts.new((r_minor * math.sin(bb), rr * math.cos(a) * squash, rr * math.sin(a))))
            vs.append(row)
        for i in range(segs):
            for j in range(5):
                bm2.faces.new((vs[i][j], vs[(i + 1) % segs][j], vs[(i + 1) % segs][(j + 1) % 5], vs[i][(j + 1) % 5]))
        bmesh.ops.recalc_face_normals(bm2, faces=bm2.faces[:])
        if axis == "y":
            bmesh.ops.rotate(bm2, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, 'Z'), verts=bm2.verts)
        elif axis == "z":
            bmesh.ops.rotate(bm2, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, 'Y'), verts=bm2.verts)
        bmesh.ops.translate(bm2, vec=Vector(centre), verts=bm2.verts)
        self._add(bm2, m)

    def _place(self, bm2, at, rot):
        if rot != (0, 0, 0):
            e = Matrix.Rotation(rot[2], 3, 'Z') @ Matrix.Rotation(rot[1], 3, 'Y') @ Matrix.Rotation(rot[0], 3, 'X')
            bmesh.ops.rotate(bm2, cent=(0, 0, 0), matrix=e, verts=bm2.verts)
        bmesh.ops.translate(bm2, vec=Vector(at), verts=bm2.verts)

    def mark(self, key, at, rot=(0, 0, 0)):
        self.marks[key] = (Vector(at), rot)

    def finish(self):
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        for m in self.slots:
            me.materials.append(MATS[m])
        for p in me.polygons:
            p.use_smooth = False
        ob["tris"] = sum(len(p.vertices) - 2 for p in me.polygons)
        empties = []
        for key, (at, rot) in self.marks.items():
            e = bpy.data.objects.new(key, None)
            e.empty_display_size = 0.03
            e.location = at
            e.rotation_euler = rot
            e.parent = ob
            bpy.context.scene.collection.objects.link(e)
            empties.append(e)
        return ob, empties


# ---------------------------------------------------------------- the guns
# The gun points along -Y. Profiles are (y, z): y negative is toward the muzzle.

def build_revolver():
    """A Webley Mk VI: a heavy break-top service revolver, six-inch barrel."""
    g = Gun("revolver")
    # The frame and the grip: one profile, bird's-head butt with a lanyard ring.
    g.slab([(0.012, 0.012), (-0.012, 0.016), (-0.05, 0.016), (-0.05, -0.012), (-0.022, -0.018), (-0.012, -0.03),
            (-0.006, -0.085), (0.012, -0.098), (0.034, -0.09), (0.036, -0.06), (0.026, -0.02)], 0.03, "blued", bevel=0.003)
    # Grip plates.
    for sx in (-1, 1):
        g.slab([(-0.002, -0.03), (0.0, -0.082), (0.014, -0.092), (0.03, -0.086), (0.031, -0.062), (0.022, -0.028)], 0.006, "walnut", bevel=0.0015, x=sx * 0.016)
    # The cylinder, fluted.
    g.tube((0, -0.064, 0.03), (0, -0.02, 0.03), 0.024, "steel", sides=12)
    for i in range(6):
        a = math.pi / 6 + i * math.pi / 3
        g.tube((0.019 * math.cos(a), -0.06, 0.03 + 0.019 * math.sin(a)), (0.019 * math.cos(a), -0.034, 0.03 + 0.019 * math.sin(a)), 0.006, "black", sides=6)
    # Top strap and the hinge under the barrel.
    g.box((0.014, 0.07, 0.008), (0, -0.04, 0.055), "blued", bevel=0.002)
    g.box((0.02, 0.03, 0.022), (0, -0.075, 0.012), "blued", bevel=0.003)
    g.tube((-0.012, -0.078, 0.008), (0.012, -0.078, 0.008), 0.006, "steel", sides=8)
    # The barrel: octagonal at the breech, with a rib and a foresight.
    g.tube((0, -0.068, 0.034), (0, -0.215, 0.034), 0.0105, "blued", r2=0.009, sides=8)
    g.box((0.006, 0.14, 0.006), (0, -0.14, 0.046), "blued", bevel=0.001)
    g.slab([(-0.196, 0.049), (-0.205, 0.058), (-0.212, 0.049)], 0.003, "steel")
    g.tube((0, -0.2155, 0.034), (0, -0.2165, 0.034), 0.0055, "black", sides=8)
    # Hammer, trigger and guard.
    g.slab([(0.002, 0.012), (0.02, 0.042), (0.03, 0.036), (0.02, 0.008)], 0.008, "steel", bevel=0.001)
    g.ring((0, -0.028, -0.034), 0.02, 0.003, "blued", segs=10, squash=1.15)
    g.slab([(-0.03, -0.02), (-0.026, -0.042), (-0.022, -0.04), (-0.024, -0.02)], 0.005, "steel")
    g.ring((0, 0.016, -0.103), 0.008, 0.002, "steel", segs=8)
    g.mark("Grip", (0, 0.012, -0.058))
    g.mark("Tip", (0, -0.218, 0.034))
    return g


def _stock(g, comb_drop=0.03, length=0.36, m="walnut"):
    """A shoulder stock running back (+Y) from a wrist at the origin."""
    def half(y):
        return 0.014 + 0.012 * min(1.0, max(0.0, (y - 0.02) / 0.2))
    g.slab([(-0.03, 0.022), (0.05, 0.016), (0.12, 0.006), (length, -comb_drop + 0.02), (length + 0.004, -comb_drop - 0.105),
            (length - 0.07, -comb_drop - 0.088), (0.14, -0.05), (0.07, -0.034), (0.03, -0.03), (-0.03, -0.024)], 0.04, m, taper=half)
    g.box((0.044, 0.012, 0.122), (0, length + 0.007, -comb_drop - 0.042), "rubber", rot=(-0.045, 0, 0), bevel=0.003)


def build_shotgun():
    """A side-by-side twelve-bore with outside hammers: a keeper's gun."""
    g = Gun("shotgun")
    _stock(g, comb_drop=0.045, length=0.36)
    # The action, with its side plates, hammers and top lever.
    g.box((0.05, 0.115, 0.056), (0, -0.075, 0.004), "worn", bevel=0.006)
    for sx in (-1, 1):
        g.slab([(-0.03, 0.022), (-0.012, 0.03), (0.022, 0.052), (0.03, 0.046), (0.006, 0.022)], 0.008, "steel", bevel=0.001, x=sx * 0.019)
    g.box((0.012, 0.05, 0.006), (0, -0.045, 0.035), "steel", rot=(0, 0, 0.25), bevel=0.001)
    # Two barrels, a rib between them, the bead.
    for sx in (-1, 1):
        g.tube((sx * 0.0125, -0.13, 0.018), (sx * 0.0125, -0.86, 0.018), 0.0125, "blued", r2=0.0112, sides=10)
        g.tube((sx * 0.0125, -0.8605, 0.018), (sx * 0.0125, -0.8615, 0.018), 0.0092, "black", sides=10)
    g.box((0.007, 0.73, 0.005), (0, -0.495, 0.031), "blued")
    g.box((0.007, 0.73, 0.005), (0, -0.495, 0.006), "blued")
    g.tube((0, -0.852, 0.034), (0, -0.852, 0.04), 0.003, "brass", sides=6)
    # The fore-end, with its iron tip.
    g.slab([(-0.14, -0.006), (-0.4, 0.0), (-0.41, -0.012), (-0.39, -0.03), (-0.16, -0.036), (-0.135, -0.026)], 0.046, "walnut", bevel=0.004)
    g.box((0.03, 0.02, 0.016), (0, -0.412, -0.01), "steel", bevel=0.002)
    # Triggers and guard.
    g.ring((0, -0.045, -0.046), 0.026, 0.003, "blued", segs=10, squash=1.5)
    for dy in (-0.05, -0.03):
        g.slab([(dy, -0.026), (dy + 0.006, -0.05), (dy + 0.011, -0.048), (dy + 0.008, -0.026)], 0.005, "steel")
    g.mark("Grip", (0, 0.03, -0.012))
    g.mark("Fore", (0, -0.29, -0.03))
    g.mark("Tip", (0, -0.865, 0.018))
    return g


def build_sten():
    """A Sten Mk II: a tube, a side magazine, a skeleton butt. War surplus."""
    g = Gun("sten")
    # Receiver tube and the perforated barrel jacket.
    g.tube((0, 0.2, 0.02), (0, -0.2, 0.02), 0.02, "blued", sides=10)
    g.tube((0, -0.2, 0.02), (0, -0.33, 0.02), 0.0185, "soot", sides=10)
    for i in range(5):
        for a in (0.9, 2.25, 4.0, 5.4):
            y = -0.218 - i * 0.022
            g.tube((0.0185 * math.cos(a), y, 0.02 + 0.0185 * math.sin(a)), (0.0195 * math.cos(a), y, 0.02 + 0.0195 * math.sin(a)), 0.005, "black", sides=6)
    g.tube((0, -0.33, 0.02), (0, -0.4, 0.02), 0.0085, "blued", sides=8)
    g.tube((0, -0.4005, 0.02), (0, -0.4015, 0.02), 0.005, "black", sides=8)
    # Barrel nut, cocking slot and handle.
    g.tube((0, -0.185, 0.02), (0, -0.21, 0.02), 0.0225, "steel", sides=10)
    g.box((0.004, 0.2, 0.01), (-0.02, 0.02, 0.026), "black")
    g.tube((-0.02, -0.03, 0.026), (-0.05, -0.03, 0.03), 0.006, "steel", sides=6)
    # Magazine housing and the magazine, out to the left.
    g.box((0.05, 0.05, 0.034), (0.035, -0.15, 0.02), "blued", bevel=0.003)
    g.box((0.2, 0.034, 0.022), (0.155, -0.15, 0.02), "soot", bevel=0.002)
    # Trigger housing, trigger, and the tee butt.
    g.box((0.022, 0.12, 0.03), (0, 0.03, -0.012), "blued", bevel=0.003)
    g.slab([(0.0, -0.026), (0.004, -0.052), (0.009, -0.05), (0.007, -0.026)], 0.005, "steel")
    g.ring((0, 0.004, -0.045), 0.02, 0.0028, "blued", segs=10, squash=1.3)
    g.tube((0, 0.2, 0.02), (0, 0.43, 0.004), 0.008, "blued", sides=8)
    g.box((0.012, 0.012, 0.13), (0, 0.432, -0.04), "blued", bevel=0.002)
    g.box((0.03, 0.02, 0.04), (0, 0.432, 0.016), "blued", bevel=0.002)
    # A wooden grip behind the trigger (the Mk II's was bare tube; ours gets a hand's worth).
    g.slab([(0.05, -0.026), (0.07, -0.09), (0.094, -0.086), (0.09, -0.026)], 0.024, "walnut_dark", bevel=0.003)
    # Sights and sling loop.
    g.box((0.01, 0.012, 0.014), (0, 0.17, 0.045), "blued")
    g.slab([(-0.19, 0.04), (-0.196, 0.056), (-0.202, 0.04)], 0.003, "steel")
    g.mark("Grip", (0, 0.074, -0.056))
    g.mark("Fore", (0.045, -0.15, 0.0))
    g.mark("Tip", (0, -0.405, 0.02))
    return g


def build_harpoon():
    """A shoulder harpoon gun: a short, fat barrel on a stock, the iron standing out of
    the muzzle with its barbs folded, a line coiled in a can under it."""
    g = Gun("harpoon")
    _stock(g, comb_drop=0.04, length=0.33)
    g.box((0.056, 0.14, 0.066), (0, -0.09, 0.006), "steel", bevel=0.007)
    g.box((0.016, 0.06, 0.02), (0, -0.05, 0.046), "worn", rot=(0.5, 0, 0), bevel=0.002)
    # The barrel, banded.
    g.tube((0, -0.16, 0.02), (0, -0.56, 0.02), 0.03, "blued", r2=0.027, sides=10)
    for y in (-0.2, -0.38, -0.545):
        g.tube((0, y, 0.02), (0, y - 0.018, 0.02), 0.0325, "brass", sides=10)
    g.tube((0, -0.5605, 0.02), (0, -0.5615, 0.02), 0.017, "black", sides=10)
    # The iron: shank, head and two barbs.
    g.tube((0, -0.5, 0.02), (0, -0.86, 0.02), 0.009, "worn", sides=6)
    g.tube((0, -0.86, 0.02), (0, -0.96, 0.02), 0.016, "worn", r2=0.001, sides=4)
    g.slab([(-0.88, 0.02), (-0.8, 0.066), (-0.815, 0.02)], 0.006, "worn")
    g.slab([(-0.88, 0.02), (-0.815, 0.02), (-0.8, -0.026)], 0.006, "worn")
    # The line can, and the line running to the iron.
    g.tube((0, -0.3, -0.03), (0, -0.3, -0.11), 0.045, "red", sides=10)
    g.tube((0, -0.3, -0.03), (0, -0.3, -0.026), 0.047, "steel", sides=10)
    g.tube((0, -0.34, -0.03), (0, -0.6, 0.004), 0.004, "rope", sides=5)
    # Fore grip, trigger, guard.
    g.slab([(-0.36, -0.012), (-0.5, -0.01), (-0.5, -0.045), (-0.37, -0.05)], 0.05, "walnut", bevel=0.005)
    g.ring((0, -0.05, -0.05), 0.028, 0.003, "blued", segs=10, squash=1.5)
    g.slab([(-0.05, -0.03), (-0.044, -0.056), (-0.039, -0.054), (-0.042, -0.03)], 0.005, "steel")
    g.mark("Grip", (0, 0.03, -0.012))
    g.mark("Fore", (0, -0.43, -0.04))
    g.mark("Tip", (0, -0.96, 0.02))
    return g


def build_flamer():
    """The weed burner turned on the sea's own: a lance with a burner bell, a brass
    valve and trigger at the hand, a second grip forward, the hose away to the bottle."""
    g = Gun("flamer")
    g.tube((0, 0.12, 0.0), (0, -0.62, 0.0), 0.014, "steel", sides=8)
    g.tube((0, -0.62, 0.0), (0, -0.66, 0.0), 0.02, "brass", sides=8)
    # The burner bell, sooted, with air holes.
    g.tube((0, -0.66, 0.0), (0, -0.8, 0.0), 0.024, "soot", r2=0.05, sides=10, caps=False)
    g.tube((0, -0.67, 0.0), (0, -0.8, 0.0), 0.02, "black", r2=0.046, sides=10)
    for a in (0.6, 2.2, 3.8, 5.4):
        g.tube((0.025 * math.cos(a), -0.69, 0.025 * math.sin(a)), (0.03 * math.cos(a), -0.69, 0.03 * math.sin(a)), 0.006, "black", sides=6)
    # Pilot tube alongside.
    g.tube((0, -0.3, 0.022), (0, -0.7, 0.03), 0.005, "brass", sides=6)
    # The valve block, its wheel, the trigger lever.
    g.box((0.045, 0.07, 0.05), (0, 0.0, 0.0), "brass", bevel=0.005)
    g.tube((0, 0.0, 0.025), (0, 0.0, 0.05), 0.006, "steel", sides=6)
    g.ring((0, 0.0, 0.052), 0.022, 0.004, "red", axis="z", segs=10)
    g.slab([(-0.03, -0.022), (-0.12, -0.05), (-0.122, -0.056), (-0.03, -0.03)], 0.012, "steel")
    # Hand grips: rear (pistol) and forward (a wrapped sleeve).
    g.slab([(0.01, -0.02), (0.03, -0.1), (0.058, -0.096), (0.05, -0.02)], 0.028, "walnut_dark", bevel=0.004)
    g.tube((0, -0.3, 0.0), (0, -0.42, 0.0), 0.02, "rubber", sides=8)
    # The hose, looping down and back.
    pts = [(0, 0.12, 0.0), (0, 0.2, -0.02), (0, 0.27, -0.09), (0, 0.3, -0.2), (0.02, 0.3, -0.32)]
    for a, b in zip(pts, pts[1:]):
        g.tube(a, b, 0.011, "rubber", sides=6)
    g.mark("Grip", (0, 0.034, -0.062))
    g.mark("Fore", (0, -0.36, 0.0))
    g.mark("Tip", (0, -0.8, 0.0))
    return g


BUILDERS = {"revolver": build_revolver, "shotgun": build_shotgun, "sten": build_sten, "harpoon": build_harpoon, "flamer": build_flamer}


def export(name, ob, empties):
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    for e in empties:
        e.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format='GLB', export_apply=True, export_yup=True)
    print("GUN %s: %d triangles -> %s" % (name, ob["tris"], path))


def preview(names):
    """All the guns laid out side on, and from three-quarters, to look at."""
    os.makedirs(PREVIEW, exist_ok=True)
    sc = bpy.context.scene
    # Cycles on the processor: the one renderer that needs no display.
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 24
    sc.cycles.device = 'CPU'
    sc.render.resolution_x = 1600
    sc.render.resolution_y = 900
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.66, 1.0)
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(60))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 1.9
    for view, loc, rot in (("side", (5, -0.15, 0.6), (math.radians(90), 0, math.radians(90))), ("quarter", (3.5, -3.6, 2.6), (math.radians(64), 0, math.radians(42)))):
        cam.location = loc
        cam.rotation_euler = rot
        sc.render.filepath = os.path.join(PREVIEW, "guns_%s.png" % view)
        bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials()
    built = []
    for i, name in enumerate(BUILDERS):
        if ONLY and name not in ONLY:
            continue
        g = BUILDERS[name]()
        ob, empties = g.finish()
        export(name, ob, empties)
        built.append((name, ob))
    if PREVIEW:
        for i, (name, ob) in enumerate(built):
            ob.location = (0, 0.3, 1.0 - i * 0.42)
        preview([n for n, _ in built])


main()
