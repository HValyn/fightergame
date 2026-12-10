"""Pose a rigged model and toon-render it to sprite frames for Godot (Blender script, Phase 2R).

    blender -b -P tools/model_art/render_sprites.py -- hamza            # all clips -> godot/assets/sprites/<id>/
    blender -b -P tools/model_art/render_sprites.py -- hamza --poses    # contact sheet of every pose (tuning)
    blender -b -P tools/model_art/render_sprites.py -- hamza --clip jab # one clip only (manifest keeps the others)

Reads tools/model_art/models/<id>/<id>_rig.blend (rig_model.py) and tools/model_art/clips/<id>.json.

clips/<id>.json:
  "poses": {name: {"base": other_pose, bone: [x, y, z] degrees, "root": [dx, dy, dz]}}
     Rotations are about the MODEL axes at rest, applied z, then y, then x, relative to the parent bone:
       x (his left-right axis): + tips a bone's tail toward -Y (forward) when the bone points up (spine: lean in),
         and toward +Y (back) when it points down (thigh +x = leg back, shin +x = knee bends, forearm -x = elbow bends).
       y (front-back axis): + turns +X toward -Z (left arm +y = toward the body, right arm -y). Arms are measured
         from hanging straight down (the A-pose is undone first), so y=0 is an arm at his side.
       z (vertical): + turns his front toward his left (+X).
     "root" moves the hips (model units, 1.0 = his height); vertical root is automatic unless the clip is "air".
  "clips": {anim: {"keys": [[t, pose], ...], "frames": n, "fps": f, "loop": bool}}
     or attacks: {"startup": {...}, "active": {...}, "recovery": {...}} each with keys/frames; the anim key is the
     sprite_set.gd key ("idle", "walk", "punch", "kick", "hit", "knockdown", "attack:<move id>", ...).

The camera looks at his right side, turned CAM_YAW toward his front, so frames face RIGHT as sprite_set.gd wants.
Toon look: 3-band cel ramp times the baked texture, inverted-hull ink outline, transparent background, rendered at
2x and downscaled (the old pipeline's `scale` rule: 0.5 texture px per world px).
"""
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Quaternion, Vector

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent.parent
argv = sys.argv[sys.argv.index("--") + 1:]
FIGHTER = argv[0]
OUT = REPO / "godot" / "assets" / "sprites" / FIGHTER

HEIGHT_PX = 110.0            # world px for his 1.0-unit height (= the character JSON "height"; the cutouts match)
CANVAS = (300, 180)          # frame size in world px
ANCHOR = (0.5, 0.96)         # feet point as a fraction of the frame
SCALE = 0.5                  # texture px per world px (sprite_set.gd "scale")
SUPERSAMPLE = 2
CAM_YAW = float(argv[argv.index("--yaw") + 1]) if "--yaw" in argv else 20.0   # from pure side toward his front
OUTLINE = 0.0035             # ink width, model units
GROUND_Z = -0.5              # his soles at rest
HAIR_TOP_Z = 0.46            # above this rest height, bright texels are a TRELLIS glitch: paint them hair-dark


def setup_scene() -> tuple:
    bpy.ops.wm.open_mainfile(filepath=str(ROOT / "models" / FIGHTER / f"{FIGHTER}_rig.blend"))
    sc = bpy.context.scene
    rig = bpy.data.objects["rig"]
    body = bpy.data.objects["body"]
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"      # keep texture colours as painted
    w_px, h_px = (int(c / SCALE) * SUPERSAMPLE for c in CANVAS)
    sc.render.resolution_x, sc.render.resolution_y = w_px, h_px
    sc.render.resolution_percentage = 100
    sc.eevee.taa_render_samples = 16

    # toon material: diffuse light -> 3 flat bands -> times the texture colour
    mat = body.data.materials[0]
    nt = mat.node_tree
    tex = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    for n in list(nt.nodes):
        if n not in (tex, out):
            nt.nodes.remove(n)
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "CONSTANT"
    els = ramp.color_ramp.elements
    # warm bands: TRELLIS bakes a cool, flat light into the texture (skin comes out olive), so lift and warm it
    els[0].position, els[0].color = 0.0, (0.78, 0.66, 0.66, 1)
    els[1].position, els[1].color = 0.18, (1.08, 0.97, 0.88, 1)
    e = els.new(0.55)
    e.color = (1.25, 1.12, 1.0, 1)
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    emit = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(diff.outputs["BSDF"], s2r.inputs["Shader"])
    nt.links.new(s2r.outputs["Color"], ramp.inputs["Fac"])
    # hair-top fix: rest_z (rig_model.py) above HAIR_TOP_Z and a bright texel -> near black
    rz = nt.nodes.new("ShaderNodeAttribute")
    rz.attribute_name = "rest_z"
    above = nt.nodes.new("ShaderNodeMath")
    above.operation = "GREATER_THAN"
    above.inputs[1].default_value = HAIR_TOP_Z
    bw = nt.nodes.new("ShaderNodeRGBToBW")
    bright = nt.nodes.new("ShaderNodeMath")
    bright.operation = "GREATER_THAN"
    bright.inputs[1].default_value = 0.035     # linear colour: hair is ~0.01, the grey patch ~0.1
    both = nt.nodes.new("ShaderNodeMath")
    both.operation = "MULTIPLY"
    fix = nt.nodes.new("ShaderNodeMix")
    fix.data_type = "RGBA"
    fix.inputs["B"].default_value = (0.035, 0.03, 0.035, 1)
    nt.links.new(rz.outputs["Fac"], above.inputs[0])
    nt.links.new(tex.outputs["Color"], bw.inputs["Color"])
    nt.links.new(bw.outputs["Val"], bright.inputs[0])
    nt.links.new(above.outputs["Value"], both.inputs[0])
    nt.links.new(bright.outputs["Value"], both.inputs[1])
    nt.links.new(both.outputs["Value"], fix.inputs["Factor"])
    nt.links.new(tex.outputs["Color"], fix.inputs["A"])
    nt.links.new(fix.outputs["Result"], mix.inputs["A"])
    nt.links.new(ramp.outputs["Color"], mix.inputs["B"])
    nt.links.new(mix.outputs["Result"], emit.inputs["Color"])
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])

    # ink: inverted hull (solidify with flipped normals, back faces only)
    ink = bpy.data.materials.new("ink")
    ink.use_nodes = True
    ink.use_backface_culling = True
    em = ink.node_tree.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.05, 0.03, 0.04, 1)
    ink.node_tree.links.new(em.outputs["Emission"], ink.node_tree.nodes["Material Output"].inputs["Surface"])
    body.data.materials.append(ink)
    sol = body.modifiers.new("ink", "SOLIDIFY")
    sol.thickness = OUTLINE
    sol.offset = 1.0
    sol.use_flip_normals = True
    sol.use_rim = False
    sol.material_offset = len(body.data.materials) - 1

    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sc.collection.objects.link(sun)
    sun.rotation_euler = Euler((math.radians(50), 0, math.radians(-60)))   # from his front-right, above
    sun.data.energy = 3.0
    world = bpy.data.worlds.new("w")
    sc.world = world
    world.color = (0, 0, 0)

    cd = bpy.data.cameras.new("cam")
    cd.type = "ORTHO"
    cd.ortho_scale = CANVAS[0] / HEIGHT_PX          # ortho scale spans the wider (x) side
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    a = math.radians(CAM_YAW)
    # frame centre: feet at ANCHOR
    cz = GROUND_Z + (ANCHOR[1] - 0.5) * CANVAS[1] / HEIGHT_PX
    side = Vector((-math.cos(a), -math.sin(a), 0))             # from his right, turned toward his front
    right = Vector((math.sin(a), -math.cos(a), 0))             # image right = his facing, seen at the yaw
    cam.location = Vector((0, 0, cz)) + side * 4 - right * (ANCHOR[0] - 0.5) * CANVAS[0] / HEIGHT_PX
    cam.rotation_euler = Euler((math.pi / 2, 0, math.radians(-90 + CAM_YAW)))
    return sc, rig, body


# ----------------------------------------------------------------------------------------------- posing
def resolve(poses: dict, name: str) -> dict:
    p = dict(poses[name])
    base = p.pop("base", None)
    if base:
        merged = resolve(poses, base)
        merged.update(p)
        return merged
    return p


def arm_drop(rig, side: str) -> Quaternion:
    """Rotation that brings the A-pose arm down to hanging straight (about the front-back axis)."""
    b = rig.data.bones["upper_arm." + side]
    v = b.tail_local - b.head_local      # model space (Bone.vector is in the parent bone's space)
    return Quaternion((0, 1, 0), math.atan2(v.x, -v.z))


def to_local(rig, pose: dict) -> dict:
    """pose (model-axis degrees) -> {bone: local quaternion}, plus 'root' vector in hips space.

    Arms are posed as if they hung straight down at rest (the model's A-pose is undone by arm_drop): otherwise an
    elbow bend about the model X axis is a hinge tilted 30 degrees and the forearm folds sideways."""
    q = {}
    for b in rig.data.bones:
        rot = pose.get(b.name, (0, 0, 0))
        x, y, z = (math.radians(v) for v in rot)
        qa = Quaternion((1, 0, 0), x) @ Quaternion((0, 1, 0), y) @ Quaternion((0, 0, 1), z)
        part, _, side = b.name.partition(".")
        if part == "upper_arm":
            qa = qa @ arm_drop(rig, side)
        elif part in ("forearm", "hand"):
            drop = arm_drop(rig, side)
            qa = drop.inverted() @ qa @ drop
        rest = b.matrix_local.to_quaternion()
        q[b.name] = rest.inverted() @ qa @ rest
    root = Vector(pose.get("root", (0, 0, 0)))
    q["__root"] = rig.data.bones["hips"].matrix_local.to_quaternion().inverted() @ root
    return q


def blend(a: dict, b: dict, t: float) -> dict:
    out = {k: a[k].slerp(b[k], t) for k in a if k != "__root"}
    out["__root"] = a["__root"].lerp(b["__root"], t)
    return out


def ease(t: float) -> float:
    return t * t * (3 - 2 * t)


def sample(keys: list, t: float, local: dict, loop: bool) -> dict:
    """keys = [[t, pose_name], ...] with t in 0..1."""
    if loop and keys[-1][0] < 1.0:
        keys = keys + [[1.0, keys[0][1]]]
    if t <= keys[0][0]:
        return local[keys[0][1]]
    for (t0, p0), (t1, p1) in zip(keys, keys[1:]):
        if t <= t1:
            return blend(local[p0], local[p1], ease((t - t0) / max(1e-6, t1 - t0)))
    return local[keys[-1][1]]


def apply(sc, rig, body, q: dict, air: bool) -> None:
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = q[pb.name]
    rig.pose.bones["hips"].location = q["__root"]
    rig.location = (0, 0, 0)
    bpy.context.view_layer.update()
    if not air:   # keep the lowest point on the ground
        dg = bpy.context.evaluated_depsgraph_get()
        ev = body.evaluated_get(dg)
        me = ev.to_mesh()
        mw = ev.matrix_world
        low = min((mw @ v.co).z for v in me.vertices)
        ev.to_mesh_clear()
        rig.location.z = GROUND_Z - low + OUTLINE
        bpy.context.view_layer.update()


# ---------------------------------------------------------------------------------------------- render
def render_png(sc, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(str(path))
    img.scale(sc.render.resolution_x // SUPERSAMPLE, sc.render.resolution_y // SUPERSAMPLE)
    img.save()
    bpy.data.images.remove(img)


def clip_parts(spec: dict) -> list:
    if "keys" in spec:
        return [("frames", spec)]
    return [(p, spec[p]) for p in ("startup", "active", "recovery") if p in spec]


def main() -> None:
    data = json.loads((ROOT / "clips" / f"{FIGHTER}.json").read_text())
    sc, rig, body = setup_scene()
    local = {n: to_local(rig, resolve(data["poses"], n)) for n in data["poses"] if not n.startswith("_")}

    if "--poses" in argv:
        tmp = ROOT / "models" / FIGHTER / "poses"
        names = [n for n in data["poses"] if not n.startswith("_")]
        for n in names:
            apply(sc, rig, body, local[n], False)
            render_png(sc, tmp / f"{n}.png")
        print("POSES", tmp, names)
        return

    only = argv[argv.index("--clip") + 1] if "--clip" in argv else None
    manifest_path = OUT / "manifest.json"
    manifest = json.loads(manifest_path.read_text()) if only and manifest_path.exists() else {}
    manifest.update({"character": FIGHTER, "scale": SCALE, "anchor": list(ANCHOR),
                     "source": "tools/model_art/render_sprites.py (Phase 2R pilot)",
                     "prefer_over_rig": True})
    anims = manifest.setdefault("animations", {})
    for anim, spec in data["clips"].items():
        if only and anim != only:
            continue
        entry = {"fps": spec.get("fps", 12), "loop": spec.get("loop", False)}
        safe = anim.replace(":", "_")
        for part, ps in clip_parts(spec):
            n = ps["frames"]
            files = []
            for i in range(n):
                t = i / n if spec.get("loop") else (i / max(1, n - 1) if n > 1 else 1.0)
                if part != "frames":          # attack phases: sample the end of each slot (lands the hit pose)
                    t = (i + 1) / n
                apply(sc, rig, body, sample(ps["keys"], t, local, spec.get("loop", False)), spec.get("air", False))
                rel = f"{safe}/{part}_{i}.png" if part != "frames" else f"{safe}/{i}.png"
                render_png(sc, OUT / rel)
                files.append(rel)
            entry[part] = files
        anims[anim] = entry
        print("clip", anim, {k: len(v) for k, v in entry.items() if isinstance(v, list)})
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")
    print("wrote", manifest_path)


main()
