"""Blender --background --python-exit-code 1 --python verify_model.py"""
import json
from pathlib import Path

import bpy

folder = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(folder / "prayer.glb"))
steps = json.loads((folder / "steps.json").read_text())
scene = bpy.context.scene
rig = next(obj for obj in scene.objects if obj.type == "ARMATURE")
assert rig.animation_data.action is not None
assert len(steps) == 8 and all(a["time"] < b["time"] for a, b in zip(steps, steps[1:]))


def vertices(name, bone=None):
    obj = scene.objects[name].evaluated_get(bpy.context.evaluated_depsgraph_get())
    group = obj.vertex_groups[bone].index if bone else None
    return [obj.matrix_world @ v.co for v in obj.data.vertices
            if group is None or max(v.groups,key=lambda g:g.weight).group == group]


for step in (steps[3], steps[5]):
    scene.frame_set(round(step["time"] * scene.render.fps))
    forehead = min(vertices("body","Head"), key=lambda v: v.z)
    tablet = vertices("Turbah")
    center = sum((v.y for v in tablet)) / len(tablet)
    assert abs(forehead.y - center) < .055
    assert abs(forehead.z - max(v.z for v in tablet)) < .006
    for side in (".L", ".R"):
        for part,bone in [("body","Hand"),("outfit","Shin"),("body","Toes")]:
            assert abs(min(v.z for v in vertices(part,bone + side))) < .012, part
        assert min(v.z for v in vertices("outfit","Forearm" + side)) > -.002
print("Verified animated GLB and seven prostration contact points.")

for step in (steps[4], steps[6]):
    scene.frame_set(round(step["time"] * scene.render.fps))
    assert (rig.matrix_world @ rig.pose.bones["Torso"].head).z < .20
    # Positive X is the figure's left. The big toes pass the midline in opposite directions.
    left_toe = vertices("body","Toes.R")
    right_toe = vertices("body","Toes.L")
    assert sum(v.x for v in left_toe) < 0 < sum(v.x for v in right_toe)
    assert min(v.z for v in right_toe) > max(v.z for v in left_toe)
    for side in (".L", ".R"):
        assert min(v.z for v in vertices("body","Foot" + side)) >= -.003
print("Verified low seated holds and right-over-left foot placement.")

for seconds in (7.7, 18.15, 18.5):
    scene.frame_set(round(seconds * scene.render.fps))
    for side in (".L", ".R"):
        assert abs(min(v.z for v in vertices("body","Hand" + side))) < .006
        assert min(v.z for v in vertices("outfit","Shin" + side)) > .01
for seconds, low, high in [(22, 1.56, 1.62), (24, 1.20, 1.33)]:
    scene.frame_set(round(seconds * scene.render.fps))
    for side in (".L", ".R"):
        assert low < min(v.z for v in vertices("body","Hand" + side)) < high
print("Verified takbīr, qunūt and hand-supported transitions.")

# Follow the innermost thumb vertex from the neutral mesh to the ear at full lift.
scene.frame_set(22 * scene.render.fps)
body = scene.objects["body"]
posed = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
for side, sign in [(".R", 1), (".L", -1)]:
    group = body.vertex_groups["Hand" + side].index
    thumb = min((v for v in body.data.vertices if max(v.groups, key=lambda g:g.weight).group == group),
                key=lambda v:sign*(body.matrix_world @ v.co).x)
    tip = posed.matrix_world @ posed.data.vertices[thumb.index].co
    ear = max((v for v in vertices("body","Head") if 1.58 < v.z < 1.72), key=lambda v:sign*v.x)
    assert (tip-ear).length < .055, (side, tip, ear)
print("Verified bilateral thumb proximity to ears.")

for side in (".L", ".R"):
    for digit in ("Index", "Middle", "Ring", "Little"):
        joint = rig.pose.bones[digit + "1" + side]
        scene.frame_set(round(2.7 * scene.render.fps))
        bent = joint.rotation_quaternion.copy()
        scene.frame_set(round(8.6 * scene.render.fps))
        assert bent.rotation_difference(joint.rotation_quaternion).angle > .25
        assert min(v.z for v in vertices("body",digit+"2"+side)) >= -.003
print("Verified finger flexion in rukūʿ and extension above the floor in sujūd.")

# Cast inward from outside the trousers at each palm/finger vertex below the cuff.
from mathutils import Vector
from mathutils.bvhtree import BVHTree
for seconds in (0, 5.2, 20, 23, 25):
    scene.frame_set(round(seconds * scene.render.fps))
    deps = bpy.context.evaluated_depsgraph_get()
    outfit = scene.objects["outfit"].evaluated_get(deps)
    mesh = outfit.data
    cloth = BVHTree.FromPolygons([outfit.matrix_world @ v.co for v in mesh.vertices],
                                 [p.vertices[:] for p in mesh.polygons])
    for side in (".L", ".R"):
        gaps = []
        for bone in rig.pose.bones:
            if not bone.name.endswith(side) or not bone.name.startswith(("Hand","Middle","Ring","Index","Little")):
                continue
            for x,y,z in vertices("body",bone.name):
                if z > .89:
                    continue
                sign = 1 if x > 0 else -1
                hit = cloth.ray_cast(Vector((sign,y,z)),Vector((-sign,0,0)))[0]
                if hit:
                    gaps.append(sign*(x-hit.x))
        assert -.001 < min(gaps) < .003, (seconds,side,min(gaps))
print("Verified both standing hands touch the trouser surface.")
