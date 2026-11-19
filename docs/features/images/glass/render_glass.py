"""Rain on glass, for the lock-screen card concept (feature 001, style B).

A pane of water drops in focus, city lights far behind thrown into bokeh, one still per rain
intensity. Our own scene; nothing is taken from the reference photo.

Run:  blender -b -P docs/features/images/glass/render_glass.py -- <state> [samples]
      state: pouring | rain | drizzle | mist | dry
Writes glass_<state>.png next to this file at 1110 x 480 (the card at 3x).
"""
import math
import random
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
STATE = args[0] if args else "pouring"
SAMPLES = int(args[1]) if len(args) > 1 else 96

# Per state: drops on the glass, streaks, fog, and the colour of the lights behind.
LOOKS = {
    "pouring": dict(drops=420, rmin=0.01, rmax=0.06, streaks=14, fog=0.0,
                    lights=[(1.0, 0.16, 0.05), (1.0, 0.16, 0.05), (1.0, 0.38, 0.04), (1.0, 0.38, 0.04),
                            (1.0, 0.75, 0.12), (0.1, 0.7, 0.75), (0.85, 0.08, 0.2)], glow=9.0, sky=(0.012, 0.006, 0.01)),
    "rain": dict(drops=330, rmin=0.01, rmax=0.055, streaks=12, fog=0.0,
                 lights=[(0.25, 0.45, 1.0), (0.1, 0.7, 0.9), (1.0, 0.55, 0.15), (0.6, 0.3, 1.0)],
                 glow=8.0, sky=(0.006, 0.008, 0.02)),
    "drizzle": dict(drops=170, rmin=0.006, rmax=0.03, streaks=2, fog=0.0,
                    lights=[(0.45, 0.7, 1.0), (0.3, 0.85, 0.95), (1.0, 0.75, 0.4)],
                    glow=7.0, sky=(0.01, 0.016, 0.03)),
    "mist": dict(drops=60, rmin=0.004, rmax=0.016, streaks=0, fog=0.18,
                 lights=[(0.75, 0.8, 0.9), (0.95, 0.85, 0.7), (0.6, 0.7, 0.85)],
                 glow=6.0, sky=(0.02, 0.022, 0.026)),
    "dry": dict(drops=14, rmin=0.004, rmax=0.012, streaks=0, fog=0.0,
                lights=[(1.0, 0.72, 0.3), (1.0, 0.85, 0.5), (1.0, 0.6, 0.25), (0.95, 0.9, 0.7)],
                glow=8.0, sky=(0.035, 0.022, 0.012)),
}
L = LOOKS[STATE]
rng = random.Random(STATE)

# Fresh scene
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
try:
    prefs.compute_device_type = "METAL"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    scene.cycles.device = "GPU"
except Exception:
    scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = 1110, 480
scene.render.film_transparent = False
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "Medium High Contrast"
scene.view_settings.exposure = -1.1

world = bpy.data.worlds.new("night")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (*L["sky"], 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
scene.world = world

# Camera: looking down -Z at the pane, focused on it, wide open so the city melts.
cam_data = bpy.data.cameras.new("cam")
cam_data.lens = 50
cam_data.dof.use_dof = True
cam_data.dof.focus_distance = 5.0
cam_data.dof.aperture_fstop = 0.12
cam = bpy.data.objects.new("cam", cam_data)
cam.location = (0, 0, 5)
scene.collection.objects.link(cam)
scene.camera = cam
W = 5 * 36 / 50            # pane width in view
H = W * 480 / 1110


def material(name, build):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    build(nt, out)
    return m


def water(nt, out):
    g = nt.nodes.new("ShaderNodeBsdfGlass")
    g.inputs["IOR"].default_value = 1.33
    g.inputs["Roughness"].default_value = 0.0
    nt.links.new(g.outputs[0], out.inputs[0])


WATER = material("water", water)

# One drop mesh, shared by every drop: a flattened sphere.
bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1)
proto = bpy.context.active_object
proto.data.materials.append(WATER)
bpy.ops.object.shade_smooth()
drop_mesh = proto.data
bpy.data.objects.remove(proto)


def drop(x, y, r, stretch=1.0):
    o = bpy.data.objects.new("drop", drop_mesh)
    o.location = (x, y, 0)
    o.scale = (r, r * stretch * rng.uniform(0.95, 1.15), r * 0.22)
    o.rotation_euler = (0, 0, rng.uniform(-0.15, 0.15))
    scene.collection.objects.link(o)


# Drops: many small beads, a few big ones, sized like a real pane (most drops are small).
for _ in range(L["drops"]):
    r = L["rmin"] + (L["rmax"] - L["rmin"]) * rng.random() ** 2.4
    drop(rng.uniform(-W / 2 - 0.1, W / 2 + 0.1), rng.uniform(-H / 2 - 0.1, H / 2 + 0.1), r)

# Streaks: a running drop leaves a trail of beads above it.
for _ in range(L["streaks"]):
    x = rng.uniform(-W / 2, W / 2)
    y = rng.uniform(-H / 2, H / 2)
    r = rng.uniform(L["rmax"] * 0.6, L["rmax"] * 1.1)
    drop(x, y, r, stretch=1.35)
    length = rng.uniform(0.25, 0.8)
    trail = r * rng.uniform(0.22, 0.32)
    for k in range(rng.randint(1, 3)):
        drop(x + rng.uniform(-0.01, 0.01), y + r + rng.uniform(0.1, length), trail * rng.uniform(1.2, 1.8))

# Fogged glass for mist: a faintly frosted pane in front of the drops.
if L["fog"] > 0:
    def frost(nt, out):
        g = nt.nodes.new("ShaderNodeBsdfGlass")
        g.inputs["IOR"].default_value = 1.05
        g.inputs["Roughness"].default_value = L["fog"]
        nt.links.new(g.outputs[0], out.inputs[0])
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0, 0.08))
    pane = bpy.context.active_object
    pane.scale = (W * 1.4, H * 1.6, 1)
    pane.data.materials.append(material("frost", frost))

# The city behind: glowing spheres far away, thrown out of focus.
def emitter(color, strength):
    def build(nt, out):
        e = nt.nodes.new("ShaderNodeEmission")
        e.inputs[0].default_value = (*color, 1)
        e.inputs[1].default_value = strength
        nt.links.new(e.outputs[0], out.inputs[0])
    return material("light", build)


bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1)
light_proto = bpy.context.active_object
light_mesh = light_proto.data
bpy.data.objects.remove(light_proto)
mats = [emitter(c, L["glow"] * 0.35 * rng.uniform(0.4, 1.3)) for c in L["lights"] for _ in range(2)]
for _ in range(80):
    z = -rng.uniform(18, 50)
    span = (5 - z) / 5
    o = bpy.data.objects.new("light", light_mesh.copy())
    o.data.materials.append(rng.choice(mats))
    o.location = (rng.uniform(-W, W) * span * 0.6, rng.uniform(-H * 1.2, H * 0.9) * span * 0.6, z)
    s = rng.uniform(0.25, 0.9)
    o.scale = (s, s, s)
    scene.collection.objects.link(o)

scene.render.filepath = str(HERE / f"glass_{STATE}.png")
bpy.ops.render.render(write_still=True)
print("wrote", scene.render.filepath)
