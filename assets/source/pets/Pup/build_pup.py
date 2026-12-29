"""Pup: Quaternius' CC0 Dog (base/, see base/SOURCE.md) recoloured to the house candy look, head enlarged,
scaled to studs and split into the two pieces the client moves (Body, Tail). Headless Blender job:

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        -P assets/source/pets/Pup/build_pup.py -- assets/source/pets/Pup

Reads base/Dog.blend (never written). Writes, under <job>/out/: Pup.glb (both pieces, for the look),
PupBody.glb and PupTail.glb (one mesh each, the upload files), palette.png (the texture), closeup.png (the
render for the owner), and src/shared/Features/Pets/Models/Pup.model.json (the file-backed model the client clones).

Ids slot in as data: after the owner-authorized upload, write <job>/roblox-ids.json as
{"Body": "rbxassetid://<mesh>", "Tail": "rbxassetid://<mesh>", "Texture": "rbxassetid://<image>"} (the MeshIds
read from the inserted MeshParts, not the Model asset ids; the Image id, not a Decal) and rerun this job. Until
then MeshId/TextureID stay empty and the client keeps the primitive placeholder.
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

JOB = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
REPO = os.path.abspath(os.path.join(JOB, "..", "..", "..", ".."))
OUT = os.path.join(JOB, "out")
MODEL_JSON = os.path.join(REPO, "src", "shared", "Features", "Pets", "Models", "Pup.model.json")
IDS_FILE = os.path.join(JOB, "roblox-ids.json")
IDS = json.load(open(IDS_FILE)) if os.path.exists(IDS_FILE) else {}
os.makedirs(OUT, exist_ok=True)
os.makedirs(os.path.dirname(MODEL_JSON), exist_ok=True)

LENGTH = 2.6  # studs, nose to tail tip
HEAD_SCALE = 1.3  # chibi head, scaled around the neck
TAIL = {"Bone.004", "Bone.005", "Bone.006", "Bone.007"}
HEAD = {"Bone.002", "Bone.003"}
PAWS = {"Bone.010", "Bone.013", "Bone.016", "Bone.019"}

# Candy palette (sRGB 0-255), one 16 px cell each in palette.png.
PALETTE = {
    "Body": (255, 164, 84),  # the Pup placeholder's orange, a touch deeper
    "Cream": (255, 236, 204),  # muzzle, chest, belly, paws, tail tip
    "Pink": (255, 128, 170),  # inner ears
    "Dark": (58, 36, 40),  # eyes, nose
}
CELL = 16

bpy.ops.wm.open_mainfile(filepath=os.path.join(JOB, "base", "Dog.blend"), load_ui=False)
arm = bpy.data.objects["DogArmature"]
dog = bpy.data.objects["Dog"]
arm.data.pose_position = "REST"
bpy.context.view_layer.update()

# --- rest-pose geometry in world space ---------------------------------------------------------------
dg = bpy.context.evaluated_depsgraph_get()
evaluated = dog.evaluated_get(dg).to_mesh()
points = [dog.matrix_world @ v.co for v in evaluated.vertices]
groups = {g.index: g.name for g in dog.vertex_groups}
weights = []
for v in dog.data.vertices:
    w = {}
    for g in v.groups:
        w[groups[g.group]] = w.get(groups[g.group], 0) + g.weight
    weights.append(w)
faces = [list(p.vertices) for p in evaluated.polygons]
bone = {b.name: arm.matrix_world @ b.head_local for b in arm.data.bones}


def share(index, names):
    w = weights[index]
    total = sum(w.values()) or 1
    return sum(w.get(n, 0) for n in names) / total


# Reshape: enlarge the head around the neck, blended by the head weight so the neck stays smooth.
neck = bone["Bone.002"]
for i, p in enumerate(points):
    s = share(i, HEAD)
    if s > 0:
        points[i] = neck + (p - neck) * (1 + (HEAD_SCALE - 1) * s)

# Orient (nose from +X to +Y, the canonical frame: glTF/Roblox -Z), centre and scale to studs.
turn = Matrix.Rotation(math.pi / 2, 3, "Z")
points = [turn @ p for p in points]
tail_root = turn @ bone["Bone.004"]
lo = Vector([min(p[k] for p in points) for k in range(3)])
hi = Vector([max(p[k] for p in points) for k in range(3)])
centre = (lo + hi) / 2
scale = LENGTH / (hi.y - lo.y)
points = [(p - centre) * scale for p in points]
tail_root = (tail_root - centre) * scale
lo, hi = (lo - centre) * scale, (hi - centre) * scale


# --- colour regions ----------------------------------------------------------------------------------
def centroid(face):
    return sum((points[i] for i in face), Vector()) / len(face)


def normal(face):
    a, b, c = points[face[0]], points[face[1]], points[face[2]]
    n = (b - a).cross(c - a)
    return n.normalized() if n.length > 0 else Vector((0, 0, 1))


def face_share(face, names):
    return sum(share(i, names) for i in face) / len(face)


head_faces = [f for f in faces if face_share(f, HEAD) > 0.5]
head_lo = Vector([min(points[i][k] for f in head_faces for i in f) for k in range(3)])
head_hi = Vector([max(points[i][k] for f in head_faces for i in f) for k in range(3)])
head_size = head_hi - head_lo


def region(face):
    c, n = centroid(face), normal(face)
    if face_share(face, TAIL) > 0.5 and c.y < tail_root.y + 0.02:  # behind the root joint only
        tail_tip = min(points[i].y for f in faces if face_share(f, TAIL) > 0.5 for i in f)
        return "Tail", ("Cream" if c.y < tail_tip + 0.12 else "Body")
    if face_share(face, PAWS) > 0.5:
        return "Body", "Cream"
    if face_share(face, HEAD) > 0.5:
        # Head-local coordinates: u across (x), v front (y), w up (z), each 0-1 over the head box.
        u = (c.x - head_lo.x) / head_size.x
        v = (c.y - head_lo.y) / head_size.y
        w = (c.z - head_lo.z) / head_size.z
        if (u < 0.25 or u > 0.75) and w > 0.86:
            return "Body", "Pink"  # the floppy ears
        if v > 0.96 and w > 0.79:
            return "Body", "Dark"  # nose tip
        if v > 0.8:
            return "Body", "Cream"  # muzzle
        if 0.64 < v < 0.75 and 0.76 < w < 0.9 and abs(n.x) > 0.75:
            return "Body", "Eye"  # on the sides of the head: inset below, dark centre
        return "Body", "Body"
    if n.z < -0.55 or (c.y > 0.25 and c.z < 0.1 and n.y > 0.4):
        return "Body", "Cream"  # belly and chest
    return "Body", "Body"


# --- palette image -----------------------------------------------------------------------------------
names = list(PALETTE)
image = bpy.data.images.new("PupPalette", CELL * len(names), CELL, alpha=False)
pixels = []
for _y in range(CELL):
    for name in names:
        r, g, b = PALETTE[name]
        pixels += [r / 255, g / 255, b / 255, 1.0] * CELL
image.pixels = pixels
image.filepath_raw = os.path.join(OUT, "palette.png")
image.file_format = "PNG"
image.save()
image.colorspace_settings.name = "sRGB"

material = bpy.data.materials.new("PupCandy")
material.use_nodes = True
nodes = material.node_tree.nodes
bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
texture = nodes.new("ShaderNodeTexImage")
texture.image = image
texture.interpolation = "Closest"
material.node_tree.links.new(texture.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.45


def cell_uv(name):
    return ((names.index(name) + 0.5) / len(names), 0.5)


# --- build the two pieces ----------------------------------------------------------------------------
pieces = {"Body": [], "Tail": []}
for f in faces:
    piece, colour = region(f)
    pieces[piece].append((f, colour))

for obj in list(bpy.data.objects):
    bpy.data.objects.remove(obj, do_unlink=True)

made = {}
for piece, entries in pieces.items():
    used = sorted({i for f, _ in entries for i in f})
    remap = {old: new for new, old in enumerate(used)}
    mesh = bpy.data.meshes.new("Pup" + piece)
    mesh.from_pydata([points[i] for i in used], [], [[remap[i] for i in f] for f, _ in entries])
    uv = mesh.uv_layers.new(name="UVMap")
    for poly, (_, colour) in zip(mesh.polygons, entries):
        for loop in poly.loop_indices:
            uv.data[loop].uv = cell_uv("Body" if colour == "Eye" else colour)
        poly.use_smooth = False
    eyes = [poly.index for poly, (_, colour) in zip(mesh.polygons, entries) if colour == "Eye"]
    if eyes:
        # Light reshape: inset each eye face so only its centre turns dark (a round-ish eye, not a mask).
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.faces.ensure_lookup_table()
        layer = bm.loops.layers.uv["UVMap"]
        targets = [bm.faces[i] for i in eyes]
        thickness = min(math.sqrt(f.calc_area()) for f in targets) * 0.2
        ring = bmesh.ops.inset_individual(bm, faces=targets, thickness=thickness, use_even_offset=True)["faces"]
        for face, colour in [(f, "Body") for f in ring] + [(f, "Dark") for f in targets]:
            for loop in face.loops:
                loop[layer].uv = cell_uv(colour)
        bm.to_mesh(mesh)
        bm.free()
    mesh.materials.append(material)
    mesh.validate()
    obj = bpy.data.objects.new("Pup" + piece, mesh)
    bpy.context.scene.collection.objects.link(obj)
    made[piece] = obj


def bounds(obj):
    vs = [v.co for v in obj.data.vertices]
    a = Vector([min(v[k] for v in vs) for k in range(3)])
    b = Vector([max(v[k] for v in vs) for k in range(3)])
    return a, b


def export(objects, path):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,  # Blender +Y nose -> glTF/Roblox -Z front, +Z up -> +Y up
        export_texcoords=True,
        export_normals=True,
        export_animations=False,
    )


export([made["Body"], made["Tail"]], os.path.join(OUT, "Pup.glb"))
export([made["Body"]], os.path.join(OUT, "PupBody.glb"))
export([made["Tail"]], os.path.join(OUT, "PupTail.glb"))


# --- file-backed model for the client ----------------------------------------------------------------
def roblox(v):  # Blender (x, y, z) -> Roblox (x, z, -y)
    return [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]


def size(a, b):
    d = b - a
    return [round(d.x, 4), round(d.z, 4), round(d.y, 4)]


def mesh_part(name, obj, children):
    a, b = bounds(obj)
    centre = roblox((a + b) / 2)
    # Open Cloud rotates GLB geometry by 180 degrees about Y on import. Face the assembled pet along -Z.
    orientation = [[-1, 0, 0], [0, 1, 0], [0, 0, -1]]
    return {
        "name": name,
        "className": "MeshPart",
        "properties": {
            "MeshId": IDS.get(name, ""),
            "TextureID": IDS.get("Texture", ""),
            "Size": size(a, b),
            "CFrame": {"CFrame": {"position": centre, "orientation": orientation}},
            "Anchored": True,
            "CanCollide": False,
            "CanTouch": False,
            "CanQuery": False,
            "CastShadow": True,
            "InitialSize": size(a, b),
        },
        "children": children,
    }, centre


body, _ = mesh_part("Body", made["Body"], [])
ta, tb = bounds(made["Tail"])
tail_centre = roblox((ta + tb) / 2)
local_delta = [v - c for v, c in zip(roblox(tail_root), tail_centre)]
# The attachment is expressed in the rotated Tail MeshPart frame.
pivot = [round(v * sign, 4) for v, sign in zip(local_delta, (-1, 1, -1))]
tail, _ = mesh_part(
    "Tail",
    made["Tail"],
    [
        {
            "name": "Pivot",
            "className": "Attachment",
            "properties": {
                "CFrame": {"CFrame": {"position": pivot, "orientation": [[1, 0, 0], [0, 1, 0], [0, 0, 1]]}}
            },
        }
    ],
)
model = {
    "className": "Model",
    # Pivot at the centre of the whole pet (the client moves it with PivotTo), front along -Z.
    "properties": {"WorldPivot": {"CFrame": {"position": [0, 0, 0], "orientation": [[1, 0, 0], [0, 1, 0], [0, 0, 1]]}}},
    "attributes": {
        "Source": "Quaternius Animal Pack Vol.2 Dog (CC0), assets/source/pets/Pup",
        "Upload": "Body and Tail MeshIds and the palette Image id come from roblox-ids.json",
    },
    "children": [body, tail],
}
with open(MODEL_JSON, "w") as f:
    json.dump(model, f, indent=2)
    f.write("\n")

# --- close-up render for the owner -------------------------------------------------------------------
scene = bpy.context.scene
for engine in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE", "CYCLES"):
    try:
        scene.render.engine = engine
        break
    except TypeError:
        continue
if scene.render.engine == "CYCLES":
    scene.cycles.samples = 64
scene.render.resolution_x = scene.render.resolution_y = 1024
scene.render.resolution_percentage = 100
scene.render.film_transparent = False
world = bpy.data.worlds.new("Candy")
world.use_nodes = True
background = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
background.inputs["Color"].default_value = (1.0, 0.86, 0.93, 1.0)
background.inputs["Strength"].default_value = 0.9
scene.world = world
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.2
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(150))
scene.collection.objects.link(sun)
camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
camera.data.lens = 85
scene.collection.objects.link(camera)
camera.location = Vector((2.6, 4.6, 1.6))
direction = Vector((0, 0.15, 0.1)) - camera.location
camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
scene.camera = camera
scene.render.filepath = os.path.join(OUT, "closeup.png")
bpy.ops.render.render(write_still=True)

report = {
    "length_studs": LENGTH,
    "pieces": {k: {"verts": len(o.data.vertices), "faces": len(o.data.polygons)} for k, o in made.items()},
    "colours": {c: sum(1 for es in pieces.values() for _, col in es if col == c) for c in [*PALETTE, "Eye"]},
    "tail_pivot": pivot,
}
print("PUP_OK", json.dumps(report))
