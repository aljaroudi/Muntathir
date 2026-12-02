"""Blender --background --python build_prototype.py [-- --lesson for the web and Apple lesson assets]."""
import gzip
import json
import math
import sys
from collections import defaultdict
from pathlib import Path

import bpy
from mathutils import Matrix, Vector, Quaternion

OUT = Path(__file__).resolve().parent
sys.path.insert(0, str(OUT))
from human_mesh import read_obj

assets = OUT / "human"
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 24
verts, _, groups = read_obj(assets / "body.obj.gz")
with gzip.open(assets / "default.mhskel.gz") as source:
    skeleton = json.load(source)
with gzip.open(assets / "default.mhw.gz") as source:
    weights = defaultdict(dict)
    for name, entries in json.load(source)["weights"].items():
        for index, value in entries:
            weights[index][name] = value

def joint(key):
    ids = skeleton["joints"][key]
    return sum((verts[i] for i in ids), Vector()) * (.1 / len(ids))

arm = bpy.data.armatures.new("MakeHuman default")
rig = bpy.data.objects.new(arm.name, arm)
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name, data in skeleton["bones"].items():
    bone = arm.edit_bones.new(name)
    bone.head, bone.tail = joint(data["head"]), joint(data["tail"])
for name, data in skeleton["bones"].items():
    if data["parent"]:
        arm.edit_bones[name].parent = arm.edit_bones[data["parent"]]
bpy.ops.object.mode_set(mode="OBJECT")

def mesh(name, vertices, faces, influences, color):
    ids = sorted({i for face in faces for i, _ in face})
    remap = {i: j for j, i in enumerate(ids)}
    data = bpy.data.meshes.new(name)
    data.from_pydata([vertices[i]*.1 for i in ids], [],
                     [[remap[i] for i, _ in face] for face in faces])
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    obj.parent = rig
    obj.modifiers.new("MakeHuman rig", "ARMATURE").object = rig
    for i in ids:
        strongest = sorted(influences[i].items(), key=lambda item: -item[1])[:4]
        total = sum(w for _, w in strongest)
        assert total > 0, (name, i)
        for group, w in strongest:
            vg = obj.vertex_groups.get(group) or obj.vertex_groups.new(name=group)
            vg.add([remap[i]], w/total, "REPLACE")
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.roughness = .95
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = .95
    data.materials.append(mat)
    for poly in data.polygons:
        poly.use_smooth = True
    return obj

skin_faces = [f for f in groups["body"] if any(verts[i].z > 5.12 or abs(verts[i].x) > 3.83 or verts[i].z < -6.85 for i,_ in f)]
skin = mesh("Skin", verts, skin_faces, weights, (.52,.32,.22))
clothes, _, garment = read_obj(assets / "outfit.obj.gz")
mapped = []
with gzip.open(assets / "outfit.mhclo.gz", "rt") as source:
    for line in source:
        if line.startswith("verts "):
            break
    for line in source:
        row = line.split()
        if not row or not row[0].isdigit():
            break
        influence = defaultdict(float)
        for i, factor in zip(row[:3], row[3:6]):
            for name, w in weights[int(i)].items():
                influence[name] += max(0, float(factor))*w
        mapped.append(influence)
assert len(mapped) == len(clothes)
suit = mesh("Matte linen", clothes, sum(garment.values(), []), mapped, (.18,.28,.26))
eyes, _, eye_faces = read_obj(assets / "eyes.obj.gz")
mesh("Eyes", eyes, sum(eye_faces.values(), []), [{"head": 1}]*len(eyes), (.18,.12,.09))

bones = rig.pose.bones
def point(name):
    return arm.bones[name].head_local
def basis(axis, across):
    y = axis.normalized()
    x = (across - y*across.dot(y)).normalized()
    return Matrix((x,y,x.cross(y))).transposed()

def aim(name, end, direction, across=None, target_across=None):
    bone = bones[name]
    rest = arm.bones[name].matrix_local.to_quaternion()
    axis = point(end)-point(name)
    rot = axis.rotation_difference(Vector(direction)) if across is None else (
        basis(Vector(direction),Vector(target_across)) @ basis(axis,across).transposed()).to_quaternion()
    parent = bone.parent
    inherited = parent.matrix.to_quaternion() @ parent.bone.matrix_local.to_quaternion().inverted()
    bone.rotation_quaternion = rest.inverted() @ inherited.inverted() @ rot @ rest
    bpy.context.view_layer.update()

def pose(kind, frame):
    for bone in bones:
        bone.rotation_quaternion = Quaternion()
    rig.location.z = 0
    bpy.context.view_layer.update()
    for sign, side in [(1,".L"),(-1,".R")]:
        def limb(a,b,d,across=None,target=None):
            aim(a+side,b+side,(d[0]*sign,d[1],d[2]),across,target)
        sit = kind == "sit"
        lift = kind == "lift"
        limb("upperleg01","lowerleg01",(.20,-.97,-.17) if sit else (.03,0,-1))
        limb("lowerleg01","foot",(-.30,.95,.07 if sign==1 else .15) if sit else (0,.05,-1))
        foot_width = point("toe5-1"+side)-point("toe1-1"+side)
        limb("foot","toe1-1",(-.82,.56,-.12) if sit else (.08,-1,-.3), foot_width,
             (sign*.56,.82,0) if sit else (sign,0,0))
        limb("upperarm01","lowerarm01",(.65,-.48,-.29) if lift else ((.21,-.03,-.98) if sit else (.17,.08,-.98)))
        limb("lowerarm01","wrist",(-.78,-.02,.63) if lift else ((-.26,-.73,-.65) if sit else (.04,-.20,-.98)))
        thumb = point("finger1-1"+side)-point("finger5-1"+side)
        limb("wrist","finger3-1",(-.22,.12,.97) if lift else ((-.09,-.95,-.29) if sit else (-.08,-.06,-1)),thumb,
             (-sign,0,0) if lift or sit else (0,-1,0))
    key_pose(frame, ground=True)


def lowest(obj, indices=None):
    vertices = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices
    return min((vertices[i].co for i in indices), key=lambda p: p.z).copy() if indices else min(
        (v.co for v in vertices), key=lambda p: p.z).copy()


def key_pose(frame, ground=False):
    if ground:
        rig.location.z = -min(lowest(skin).z, lowest(suit).z)
    # RealityKit samples skeletal tracks, so bake travel into the skeleton root.
    root = bones["root"]
    root.location = root.bone.matrix_local.to_quaternion().inverted() @ rig.location
    root.keyframe_insert(data_path="location",frame=frame)
    rig.location = (0,0,0)
    for bone in bones:
        bone.rotation_quaternion.make_compatible(previous.get(bone.name,Quaternion()))
        previous[bone.name] = bone.rotation_quaternion.copy()
        bone.keyframe_insert(data_path="rotation_quaternion",frame=frame)


def weighted_indices(obj, prefixes):
    names = {g.index for g in obj.vertex_groups if g.name.startswith(prefixes)}
    return [v.index for v in obj.data.vertices if max(v.groups,key=lambda g:g.weight).group in names]


def reach(side, target, pole):
    upper, fore, hand = [name+side for name in ("upperarm01","lowerarm01","wrist")]
    delta = target-bones[upper].head
    axis = delta.normalized()
    a, b = (point(fore)-point(upper)).length, (point(hand)-point(fore)).length
    distance = min(a+b-.0001, max(abs(a-b)+.0001,delta.length))
    along = (a*a-b*b+distance*distance)/(2*distance)
    outward = (pole-axis*pole.dot(axis)).normalized()
    elbow = axis*along + outward*math.sqrt(max(0,a*a-along*along))
    aim(upper,fore,elbow)
    aim(fore,hand,delta-elbow)


def lesson_pose(kind, frame):
    bones["root"].location = (0,0,0)
    if kind in ("stand","lift","sit"):
        pose(kind,frame)
        return
    for bone in bones:
        bone.rotation_quaternion = Quaternion()
    root = bones["root"]
    basis_root = root.bone.matrix_local.to_quaternion()
    bow = kind == "bow"
    down = kind == "down"
    support = kind == "support"
    crouch = kind == "crouch"
    kneel = down or support
    pitch = 82 if bow else 116 if down else 100 if support else 40 if crouch else 0
    def tilt(angle):
        root.rotation_quaternion = basis_root.inverted() @ Quaternion((1,0,0),math.radians(angle)) @ basis_root
        bpy.context.view_layer.update()
    tilt(pitch)
    for sign,side in [(1,".L"),(-1,".R")]:
        thigh = (.08,-.70,-.71) if support else (.08,-.32,-.95) if down else (.07,-.80,-.60) if crouch else (.03,-.49,-.87) if bow else (.03,0,-1)
        shin = (0,.96,.28) if down else (0,.98,.21) if support else (0,.50,-.87) if crouch else (0,.10,-1)
        aim("upperleg01"+side,"lowerleg01"+side,(sign*thigh[0],*thigh[1:]))
        aim("lowerleg01"+side,"foot"+side,shin)
        spread = point("toe5-1"+side)-point("toe1-1"+side)
        aim("foot"+side,"toe1-1"+side,(0,.72,-.70) if down else (0,.10,-1) if support else (.05*sign,-1,-.3),
            spread,(sign,0,0))
    floor = min(lowest(suit, knees).z, lowest(skin, feet).z)
    if down:
        # Flex the trunk about the hips while preserving the leg directions.
        for _ in range(3):
            head = lowest(skin, head_indices)
            pivot = bones["spine05"].head
            correction = (floor+.016-head.z)/(head.y-pivot.y)
            bone = bones["spine05"]
            world_basis = bone.matrix.to_quaternion()
            bone.rotation_quaternion @= world_basis.inverted() @ Quaternion((1,0,0),correction) @ world_basis
            bpy.context.view_layer.update()
    for sign,side in [(1,".L"),(-1,".R")]:
        knee = bones["lowerleg01"+side].head
        shoulder = bones["upperarm01"+side].head
        if kneel:
            wrist = Vector((sign*.21,shoulder.y-.10,floor+.041))
            fingers,thumb = (0,-1,-.07),(-sign,0,0)
        elif bow or crouch:
            wrist = knee + Vector((sign*.028,-.035,.095))
            fingers,thumb = (0,-.45,-.9),(-sign,0,0)
        else:
            wrist = Vector((sign*.096,shoulder.y-.23,shoulder.z-.14))
            fingers,thumb = (sign*.14,-.64,.75),(sign,0,0)
        reach(side,wrist,Vector((sign*.5,.45,-1)))
        aim("wrist"+side,"finger3-1"+side,fingers,
            point("finger1-1"+side)-point("finger5-1"+side),thumb)
    rig.location = (0,-.21 if down else -.12 if support else .08 if bow else 0,-floor)
    if down:
        global tablet_y
        tablet_y = lowest(skin,head_indices).y + rig.location.y
    key_pose(frame)


previous = {}
if "--lesson" in sys.argv:
    knees = weighted_indices(suit,("upperleg","lowerleg"))
    feet = weighted_indices(skin,("foot","toe"))
    head_indices = weighted_indices(skin,("head","oris","jaw","special","eye","oculi","temporalis"))
    timeline = [(0,"stand"),(1,"stand"),(2.7,"bow"),(3.6,"bow"),(5.2,"stand"),(6,"stand"),
                (6.9,"crouch"),(7.7,"support"),(8.6,"down"),(9.6,"down"),(11.3,"sit"),(12.3,"sit"),
                (14,"down"),(15,"down"),(16.7,"sit"),(17.7,"sit"),(18.5,"support"),(19.2,"crouch"),
                (20,"stand"),(21,"stand"),(22,"lift"),(23,"stand"),(24,"qunut"),(25,"stand")]
    for seconds,kind in timeline:
        lesson_pose(kind,round(seconds*24))
    bpy.ops.mesh.primitive_cylinder_add(vertices=48,radius=.056,depth=.016,location=(0,tablet_y,.008))
    tablet = bpy.context.object
    tablet.name = "Turbah"
    mat = bpy.data.materials.new("Clay")
    mat.use_nodes = True
    mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (.42,.25,.12,1)
    tablet.data.materials.append(mat)
    scene.frame_start,scene.frame_end = 0,600
    scene.frame_set(0)
    rig.animation_data.action.name = "One rakʿah"
    # Verify both repeated contacts after evaluating the animation that ships.
    for seconds in (8.6,14):
        scene.frame_set(round(seconds*24))
        forehead = lowest(skin,head_indices)
        assert abs(forehead.z-.016) < .003 and abs(forehead.y-tablet_y) < .01
        for side in (".L",".R"):
            for obj, prefixes, tolerance in [(skin,("finger","toe1"),.006),(suit,("lowerleg01",),.018)]:
                for prefix in prefixes:
                    indices = [i for i in weighted_indices(obj,prefix) if
                               obj.vertex_groups[max(obj.data.vertices[i].groups,key=lambda g:g.weight).group].name.endswith(side)]
                    assert abs(lowest(obj,indices).z) < tolerance, (seconds,prefix,side)
    scene.frame_set(0)
    output = "prayer-native.glb"
else:
    for kind, frame in [("sit",1),("sit",25),("stand",73),("stand",97),("lift",125),("lift",149),("stand",177)]:
        bones["root"].location = (0,0,0)
        pose(kind, frame)
    scene.frame_end = 177
    scene.frame_set(1)
    rig.animation_data.action.name = "Pose review"
    output = "prototype.glb"
bpy.ops.export_scene.gltf(filepath=str(OUT/output), export_format="GLB",
                          export_frame_range=True, export_force_sampling=True)
if "--lesson" in sys.argv:
    import runpy
    runpy.run_path(str(OUT/"export_apple_model.py"))
