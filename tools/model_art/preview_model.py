"""Render a model from four angles for review (Blender script, Phase 2R).

    blender -b -P tools/model_art/preview_model.py -- tools/model_art/models/hamza/hamza_raw.glb OUT_DIR

Writes OUT_DIR/{front,three_quarter,side,back}.png (orthographic, flat lighting, grey background).
Workbench engine with texture colours: fast, works headless, shows the texture as baked (no toon shading yet).
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
glb, out_dir = Path(argv[0]), Path(argv[1])
out_dir.mkdir(parents=True, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(glb))
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]

corners = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
lo = Vector([min(c[i] for c in corners) for i in range(3)])
hi = Vector([max(c[i] for c in corners) for i in range(3)])
center, size = (lo + hi) / 2, hi - lo
height = max(size)

scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "TEXTURE"
scene.display.shading.show_cavity = False
scene.render.resolution_x, scene.render.resolution_y = 768, 1024
scene.render.film_transparent = False
world = bpy.data.worlds.new("bg")
scene.world = world
world.color = (0.82, 0.83, 0.86)

cam_data = bpy.data.cameras.new("cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = height * 1.1
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

# glTF is Y-up, Blender imports it Z-up with the model facing -Y (towards a camera at -Y).
for name, angle in (("front", 0), ("three_quarter", 45), ("side", 90), ("back", 180)):
    a = math.radians(angle)
    dist = height * 3
    cam.location = center + Vector((math.sin(a) * dist, -math.cos(a) * dist, 0))
    cam.rotation_euler = (math.radians(90), 0, a)
    scene.render.filepath = str(out_dir / f"{name}.png")
    bpy.ops.render.render(write_still=True)
print("size (m):", tuple(round(v, 3) for v in size))
