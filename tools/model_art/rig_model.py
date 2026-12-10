"""Rig a TRELLIS model with a plain FK skeleton (Blender script, Phase 2R).

    blender -b -P tools/model_art/rig_model.py -- hamza

Reads  tools/model_art/models/<id>/<id>_raw.glb and tools/model_art/joints/<id>.json
Writes tools/model_art/models/<id>/<id>_rig.blend  (mesh + armature "rig", weights done, no animation)

Joints are hand-placed per fighter from grid renders (`--grid` writes front/side views with a 0.05 grid to
models/<id>/grid/). Model space: Blender Z up, model facing -Y, height 1.0 centred at the origin, ".L" = +X
(the fighter's own left).

TRELLIS meshes are a soup of ~200 separate fragments, so Blender's automatic (bone heat) weights fail, even on a
voxel-remeshed copy. Weights are computed here instead: distance to each bone segment divided by that body part's
thickness (RADIUS), limbs only on their own side of the body, then smoothed along mesh edges.
"""
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parent
argv = sys.argv[sys.argv.index("--") + 1:]
FIGHTER = argv[0]
MODEL_DIR = ROOT / "models" / FIGHTER

# bone -> parent; head/tail come from joints/<id>.json
HIERARCHY = {
    "hips": None, "spine": "hips", "chest": "spine", "neck": "chest", "head": "neck",
    "upper_arm.L": "chest", "forearm.L": "upper_arm.L", "hand.L": "forearm.L",
    "upper_arm.R": "chest", "forearm.R": "upper_arm.R", "hand.R": "forearm.R",
    "thigh.L": "hips", "shin.L": "thigh.L", "foot.L": "shin.L",
    "thigh.R": "hips", "shin.R": "thigh.R", "foot.R": "shin.R",
}
# rough thickness of the body around each bone (model units): a vertex 1 radius from two bones splits evenly
RADIUS = {"hips": 0.08, "spine": 0.085, "chest": 0.09, "neck": 0.04, "head": 0.09,
          "upper_arm": 0.035, "forearm": 0.03, "hand": 0.03, "thigh": 0.06, "shin": 0.045, "foot": 0.04}
FALLOFF = 6          # weight ~ (distance / radius) ** -FALLOFF
SMOOTH_PASSES = 4
CONNECTED = {"spine", "chest", "neck", "head", "forearm.L", "hand.L", "forearm.R", "hand.R",
             "shin.L", "foot.L", "shin.R", "foot.R"}


def load_mesh() -> bpy.types.Object:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(MODEL_DIR / f"{FIGHTER}_raw.glb"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    obj.name = "body"
    # TRELLIS writes split normals that shade every triangle separately; merge and smooth
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0005)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth()
    return obj


def grid_renders(obj: bpy.types.Object) -> None:
    out = MODEL_DIR / "grid"
    out.mkdir(exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = sc.render.resolution_y = 1024
    world = bpy.data.worlds.new("bg")
    sc.world = world
    world.color = (0.8, 0.8, 0.8)
    cd = bpy.data.cameras.new("cam")
    cd.type = "ORTHO"
    cd.ortho_scale = 1.1
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, a in (("front", 0), ("side", 90)):
        a = math.radians(a)
        cam.location = Vector((math.sin(a) * 3, -math.cos(a) * 3, 0))
        cam.rotation_euler = (math.pi / 2, 0, a)
        sc.render.filepath = str(out / f"{name}.png")
        bpy.ops.render.render(write_still=True)
    print("grid renders in", out, "(pixel -> model: (px-512)/1024*1.1, (512-py)/1024*1.1)")


def build_armature(joints: dict) -> bpy.types.Object:
    arm = bpy.data.armatures.new("rig")
    rig = bpy.data.objects.new("rig", arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent in HIERARCHY.items():
        b = arm.edit_bones.new(name)
        b.head = Vector(joints[name][0])
        b.tail = Vector(joints[name][1])
        if parent:
            b.parent = arm.edit_bones[parent]
            b.use_connect = name in CONNECTED and (b.parent.tail - b.head).length < 1e-4
        # roll: keep every bone's local X pointing at the fighter's left, so poses read the same on both sides
        b.align_roll(Vector((0, -1, 0)) if abs(b.vector.normalized().y) < 0.9 else Vector((0, 0, 1)))
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def bind(obj: bpy.types.Object, rig: bpy.types.Object) -> None:
    import numpy as np
    me = obj.data
    co = np.array([v.co[:] for v in me.vertices])                       # object = model space
    bones = list(rig.data.bones)
    w = np.zeros((len(co), len(bones)))
    for j, b in enumerate(bones):
        h, t = np.array(b.head_local[:]), np.array(b.tail_local[:])
        seg = t - h
        u = np.clip(((co - h) @ seg) / (seg @ seg), 0.0, 1.0)
        d = np.linalg.norm(co - (h + u[:, None] * seg), axis=1)
        w[:, j] = (np.maximum(d, 1e-4) / RADIUS[b.name.split(".")[0]]) ** -FALLOFF
        # a limb never moves vertices on the other side of the body
        if b.name.endswith(".L"):
            w[co[:, 0] < -0.005, j] = 0.0
        elif b.name.endswith(".R"):
            w[co[:, 0] > 0.005, j] = 0.0
    w /= w.sum(axis=1, keepdims=True)
    # smooth along edges (inside each fragment) so joints bend instead of creasing
    ed = np.array([e.vertices[:] for e in me.edges])
    for _ in range(SMOOTH_PASSES):
        acc = w.copy()
        cnt = np.ones(len(co))
        np.add.at(acc, ed[:, 0], w[ed[:, 1]])
        np.add.at(acc, ed[:, 1], w[ed[:, 0]])
        np.add.at(cnt, ed[:, 0], 1)
        np.add.at(cnt, ed[:, 1], 1)
        w = acc / cnt[:, None]
    w[w < 0.02] = 0.0
    w /= w.sum(axis=1, keepdims=True)
    for j, b in enumerate(bones):
        g = obj.vertex_groups.new(name=b.name)
        for i in np.nonzero(w[:, j])[0]:
            g.add([int(i)], float(w[i, j]), "REPLACE")
    # rest-pose height per vertex, for shader fixes keyed to body regions (render_sprites.py: hair top patch)
    attr = me.attributes.new("rest_z", "FLOAT", "POINT")
    attr.data.foreach_set("value", co[:, 2].astype(np.float32))
    obj.parent = rig
    am = obj.modifiers.new("armature", "ARMATURE")
    am.object = rig


def main() -> None:
    obj = load_mesh()
    if "--grid" in argv:
        grid_renders(obj)
        return
    joints = {k: v for k, v in json.loads((ROOT / "joints" / f"{FIGHTER}.json").read_text()).items() if k[0] != "_"}
    for name in list(joints):                         # joints file lists .L only; .R is the mirror
        if name.endswith(".L"):
            joints[name[:-1] + "R"] = [[-p[0], p[1], p[2]] for p in joints[name]]
    rig = build_armature(joints)
    bind(obj, rig)
    out = MODEL_DIR / f"{FIGHTER}_rig.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(out))
    print("wrote", out)


main()
