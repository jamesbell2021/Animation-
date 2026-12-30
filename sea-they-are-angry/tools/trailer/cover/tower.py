# The lighthouse (scenes/structures/lighthouse.gd's own measurements), on a rock of its own.
BACK_THINGS = []
TOWER = Vector(TOWER_AT)
RADIUS, TOP_R, BASE, TOP = 1.6, 1.15, 0.6, 8.2


def r_at(y):
    return RADIUS + (TOP_R - RADIUS) * (y - BASE) / (TOP - BASE)


def painted(name, colour, rough=0.55, metal=0.0, tex="harl", tile=1.2, bump=0.5):
    m = Nodes(name)
    co = m.n("TexCoord").outputs["Object"]
    v = m.n("VectorMath", {0: co, 1: (1 / tile,) * 3}, operation="MULTIPLY").outputs[0]
    t = m.image(kr.TEX + tex + "_albedo.png", vector=v, projection="BOX", projection_blend=0.3)
    n = m.image(kr.TEX + tex + "_normal.png", linear=True, vector=v, projection="BOX", projection_blend=0.3)
    h = m.n("SeparateColor", {"Color": n.outputs[0]}).outputs[1]
    c = m.mix(1.0, t.outputs[0], colour, "MULTIPLY")
    # Weather: streaks of rust and salt down from the gallery.
    s = m.n("TexNoise", {"Vector": m.n("VectorMath", {0: co, 1: (3.0, 3.0, 0.25)}, operation="MULTIPLY").outputs[0], "Scale": 1.6, "Detail": 5.0}).outputs[0]
    k = m.n("MapRange", {"Value": s, "From Min": 0.55, "From Max": 0.8, "To Min": 0.0, "To Max": 0.45}).outputs[0]
    c = m.mix(k, c, (0.22, 0.12, 0.06))
    b = m.n("BsdfPrincipled", {"Base Color": c, "Roughness": rough, "Metallic": metal, "Coat Weight": 0.15,
        "Normal": m.n("Bump", {"Height": h, "Strength": bump, "Distance": 0.03}).outputs[0]})
    return m.surface(b.outputs[0])


def plain(name, colour, rough=0.5, metal=0.0, glow=0.0):
    m = Nodes(name)
    b = m.n("BsdfPrincipled", {"Base Color": (*colour, 1), "Roughness": rough, "Metallic": metal,
        "Emission Color": (*colour, 1), "Emission Strength": glow})
    return m.surface(b.outputs[0])


def lathe(name, rings, mat, n=56, at=TOWER):
    v, f = [], []
    for r, z in rings:
        for k in range(n):
            a = 2 * math.pi * k / n
            v.append((math.cos(a) * r, math.sin(a) * r, z))
    for i in range(len(rings) - 1):
        for k in range(n):
            f.append((i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k))
    o = mesh(name, v, f)
    o.location = at
    o.data.materials.append(mat)
    BACK_THINGS.append(o)
    return o


WHITE = painted("tower_white", (1.25, 1.22, 1.14))
RED = painted("tower_red", (1.05, 0.085, 0.05), 0.45)
IRONM = plain("iron", (0.045, 0.05, 0.055), 0.45, 0.6)
bands = [(0.6, 2.7, WHITE), (2.7, 3.95, RED), (3.95, 5.4, WHITE), (5.4, 6.65, RED), (6.65, 8.2, WHITE)]
for i, (a, b, mt) in enumerate(bands):
    pad = 0.02 if mt is RED else 0.0
    lathe("band%d" % i, [(r_at(a) + pad, a), (r_at((a + b) / 2) + pad, (a + b) / 2), (r_at(b) + pad, b)], mt)
lathe("plinth", [(2.25, -0.6), (2.15, 0.0), (1.98, 0.66), (2.2, 0.68), (2.18, 0.78), (1.6, 0.78)], painted("stone", (1.0, 0.98, 0.92), 0.8, tex="rubble", tile=1.4, bump=0.9))
lathe("deck", [(1.2, 8.0), (1.5, 8.18), (1.66, 8.2), (1.66, 8.36), (0.9, 8.36)], IRONM)
for z in (8.62, 8.88):
    lathe("rail", [(1.53 + math.cos(a) * 0.028, z + math.sin(a) * 0.028) for a in np.linspace(0, 2 * math.pi, 9)], IRONM)


def rod(a, b, r, mat, n=8, at=TOWER):
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    x = d.orthogonal().normalized(); y = d.cross(x)
    v = [tuple(p + (x * math.cos(2 * math.pi * k / n) + y * math.sin(2 * math.pi * k / n)) * r) for p in (a, b) for k in range(n)]
    f = [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)]
    o = mesh("rod", v, f)
    o.location = at
    o.data.materials.append(mat)
    BACK_THINGS.append(o)
    return o


for i in range(16):
    a = 2 * math.pi * i / 16
    rod((math.cos(a) * 1.53, math.sin(a) * 1.53, 8.3), (math.cos(a) * 1.53, math.sin(a) * 1.53, 8.9), 0.026, IRONM)
# The lantern, lit.
g = Nodes("lamp")
fr = g.n("LayerWeight", {"Blend": 0.35}).outputs["Facing"]
e = g.n("Emission", {"Color": g.mix(fr, (1.0, 0.93, 0.70), (1.0, 0.62, 0.22)), "Strength": 9.0})
LAMP = g.surface(e.outputs[0])
lathe("glass", [(0.86, 8.4), (0.86, 9.36)], LAMP)
for i in range(8):
    a = 2 * math.pi * i / 8 + 0.2
    rod((math.cos(a) * 0.88, math.sin(a) * 0.88, 8.36), (math.cos(a) * 0.88, math.sin(a) * 0.88, 9.4), 0.03, IRONM)
lathe("sill", [(0.95, 8.36), (0.92, 8.48)], IRONM)
lathe("dome", [(1.06, 9.34), (1.04, 9.40), (0.92, 9.62), (0.62, 9.86), (0.3, 10.0), (0.16, 10.02), (0.16, 10.2), (0.0, 10.28)], RED)
rod((0, 0, 10.2), (0, 0, 11.0), 0.02, IRONM)
pl = bpy.data.lights.new("lamp", "POINT")
pl.color, pl.energy, pl.shadow_soft_size = (1.0, 0.78, 0.42), 2600.0, 0.9
po = link(bpy.data.objects.new("lamp", pl)); po.location = TOWER + Vector((0, 0, 8.9))
# Windows on our side.
GLASSM = plain("pane", (1.0, 0.62, 0.20), 0.3, 0.0, 2.6)
FRAME = plain("frame", (0.75, 0.72, 0.66), 0.7)
for y, b in ((4.7, 0.10), (7.35, -0.25), (2.2, -0.35)):
    r = r_at(y)
    m4 = Matrix.Translation(TOWER) @ Matrix.Rotation(b, 4, "Z")
    for sz, at, mt in (((0.34, 0.08, 0.52), (0, r - 0.01, y), GLASSM), ((0.09, 0.14, 0.62), (0.21, r + 0.01, y), FRAME), ((0.09, 0.14, 0.62), (-0.21, r + 0.01, y), FRAME),
            ((0.60, 0.18, 0.10), (0, r + 0.02, y + 0.33), FRAME), ((0.64, 0.24, 0.09), (0, r + 0.03, y - 0.31), FRAME), ((0.03, 0.12, 0.5), (0, r + 0.02, y), FRAME), ((0.32, 0.12, 0.03), (0, r + 0.02, y), FRAME)):
        bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.object
        o.scale = sz
        o.location = at
        o.matrix_world = m4 @ Matrix.Translation(Vector(at)) @ Matrix.Diagonal((*sz, 1.0))
        o.data.materials.append(mt)
        BACK_THINGS.append(o)

# ---- rock: under the tower, and under our own feet


def rock(name, at, size, seed, sub=6, rough=0.34, flat=None):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=1.0)
    o = bpy.context.object
    o.name = name
    n = len(o.data.vertices)
    v = np.empty(n * 3, np.float64)
    o.data.vertices.foreach_get("co", v)
    v = v.reshape(-1, 3)
    from mathutils import noise as mn
    out = np.empty_like(v)
    for i, p in enumerate(v):
        q = Vector(p)
        # Cracked into blocks, then worn.
        c = mn.voronoi(q * 2.1 + Vector((seed, seed * 2.0, 0)))[0]
        h = mn.fractal(q * 1.6 + Vector((seed * 3.1, 0, seed)), 1.0, 2.0, 5)
        out[i] = p * (1.0 + rough * h * 0.55 + rough * 0.9 * (c[1] - c[0]) - rough * 0.3)
    out *= np.array(size)
    if flat is not None:
        z = out[:, 2]
        out[:, 2] = np.where(z > flat, flat + (z - flat) * 0.22, z)
    o.data.vertices.foreach_set("co", out.ravel())
    o.data.update()
    for p in o.data.polygons:
        p.use_smooth = True
    o.location = at
    return o


def rock_material(name, tint=(0.34, 0.36, 0.40), wet=0.6):
    m = Nodes(name)
    co = m.n("NewGeometry").outputs["Position"]
    v = m.n("VectorMath", {0: co, 1: (0.42,) * 3}, operation="MULTIPLY").outputs[0]
    t = m.image(kr.TEX + "rock_albedo.png", vector=v, projection="BOX", projection_blend=0.35)
    n = m.image(kr.TEX + "rock_normal.png", linear=True, vector=v, projection="BOX", projection_blend=0.35)
    h = m.n("SeparateColor", {"Color": n.outputs[0]}).outputs[1]
    big = m.n("TexNoise", {"Vector": co, "Scale": 3.0, "Detail": 8.0, "Roughness": 0.65}).outputs[0]
    hh = m.math("ADD", m.math("MULTIPLY", h, 0.5), big)
    c = m.mix(1.0, t.outputs[0], tint, "MULTIPLY")
    z = m.n("SeparateXYZ", {"Vector": co}).outputs[2]
    # Black and green with weed at the foot, where the sea gets at it.
    k = m.n("MapRange", {"Value": m.math("ADD", z, m.math("MULTIPLY", big, 1.2)), "From Min": 0.9, "From Max": 2.1, "To Min": 0.85, "To Max": 0.0}).outputs[0]
    c = m.mix(k, c, (0.035, 0.05, 0.028))
    b = m.n("BsdfPrincipled", {"Base Color": c, "Roughness": 0.85, "Specular IOR Level": 0.25, "Coat Weight": wet, "Coat Roughness": 0.15,
        "Normal": m.n("Bump", {"Height": hh, "Strength": 0.9, "Distance": 0.10}).outputs[0]})
    return m.surface(b.outputs[0])


ROCK = rock_material("rock")
r1 = rock("crag", TOWER + Vector((-0.4, -0.2, -2.1)), (4.6, 3.6, 2.9), 3.0, 6, 0.32, flat=1.55)
r1.data.materials.append(ROCK)
BACK_THINGS.append(r1)
r2 = rock("ledge", Vector((3.4, 19.9, 1.06)), (2.7, 1.9, 1.75), 8.0, 6, 0.30, flat=1.15)
r2.data.materials.append(rock_material("wet rock", (0.16, 0.18, 0.21), 0.10))
front.objects.link(r2)

# ---- the keeper
bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "keeper.glb"))
KEEPER = link(bpy.data.objects.new("keeper", None))
for o in list(bpy.context.selected_objects):
    if o.parent is None:
        o.parent = KEEPER
    if o.type == "MESH":
        for s in o.material_slots:
            m = s.material
            if m and m.use_nodes and "Principled BSDF" in m.node_tree.nodes:
                b = m.node_tree.nodes["Principled BSDF"]
                col = b.inputs["Base Color"]
                if col.is_linked and "gun" not in o.name:
                    # (Dyed for a night: his oilskins as yellow as they'd be by day.)
                    hs = m.node_tree.nodes.new("ShaderNodeHueSaturation")
                    src = col.links[0].from_socket
                    hs.inputs["Saturation"].default_value = 1.35
                    hs.inputs["Value"].default_value = 1.7
                    m.node_tree.links.new(src, hs.inputs["Color"])
                    m.node_tree.links.new(hs.outputs[0], col)
                b.inputs["Coat Weight"].default_value = 0.35
                b.inputs["Coat Roughness"].default_value = 0.2
from mathutils import geometry
for o in KEEPER.children:
    if o.type != "MESH":
        continue
    n = len(o.data.vertices)
    v = np.empty(n * 3, np.float64); o.data.vertices.foreach_get("co", v); v = v.reshape(-1, 3)
    mw = np.array(o.matrix_local)
    p = v @ mw[:3, :3].T + mw[:3, 3]
    k = np.clip((p[:, 2] - 0.70) / 0.45, 0, 1); k = k * k * (3 - 2 * k)
    an = -math.radians(17) * k
    y, z = p[:, 1], p[:, 2] - 0.86
    q = np.stack([p[:, 0], y * np.cos(an) - z * np.sin(an), y * np.sin(an) + z * np.cos(an) + 0.86], 1)
    inv = np.linalg.inv(mw)
    v = q @ inv[:3, :3].T + inv[:3, 3]
    o.data.vertices.foreach_set("co", v.ravel()); o.data.update()
KEEPER.scale = (1.12,) * 3
# (He aims down -Y, where the kraken is.)
KEEPER.rotation_euler = (0, 0, math.radians(8))
KEEPER.location = (2.60, 20.15, 2.46)
