"""Run with Blender --background --python build_model.py to regenerate both assets."""
import json
import math
from pathlib import Path

import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 24


def point(x, forward, height):
    return Vector((x, -forward, height))


def material(name, color):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = 0.86
    return mat


clay = material("Natural clay", (.43, .26, .13))
armature = bpy.data.armatures.new("Posture skeleton")
rig = bpy.data.objects.new("Prayer figure", armature)
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
rest = {}


def joint(name, start, end, parent=None):
    bone = armature.edit_bones.new(name)
    bone.head, bone.tail = start, end
    if parent:
        bone.parent = armature.edit_bones[parent]
    rest[name] = (start, end)


# Digit, metacarpal position, knuckle height, finger length, half-width.
fingers = [
    ("Index", .192, .835, .073, .0097),
    ("Middle", .211, .832, .081, .0101),
    ("Ring", .230, .831, .075, .0094),
    ("Little", .247, .839, .061, .0080),
]
hip = point(0, 0, .96)
joint("Torso", hip, hip + point(0, 0, .54))
joint("Head", hip + point(0, 0, .54), hip + point(0, 0, .82), "Torso")
for sign, side in [(-1, ".L"), (1, ".R")]:
    for names, coords, parent in [
        (["Thigh", "Shin", "Foot", "Toes"],
         [( .104, 0, .96), (.104, .046, .5023), (.104, 0, .085),
          (.104, .158, .026), (.104, .207, .026)], "Torso"),
        (["Upper arm", "Forearm", "Hand"],
         [(.196, 0, 1.46), (.216, .012, 1.165), (.22, .033, .912),
          (.22, .038, .738)], "Torso")
    ]:
        coords = [point(sign*x, y, z) for x, y, z in coords]
        for name, a, b in zip(names, coords, coords[1:]):
            joint(name + side, a, b, parent)
            parent = name + side
    for digit,x,knuckle,size,width in fingers:
        chain = [point(sign*x,.036,knuckle-size*t) for t in (0,.46,.76,1)]
        parent = "Hand"+side
        for i,(a,b) in enumerate(zip(chain,chain[1:])):
            name = digit+str(i)+side
            joint(name,a,b,parent)
            parent = name
bpy.ops.object.mode_set(mode="OBJECT")


def surface(name, rings, mat, segments=24):
    # Each ring supplies its centre, two radius vectors and skinning weights.
    verts, faces = [], []
    for center, u, v, weights in rings:
        for i in range(segments):
            angle = math.tau*i/segments
            verts.append(center + u*math.cos(angle) + v*math.sin(angle))
    for j in range(len(rings)-1):
        for i in range(segments):
            a = j*segments+i
            b = j*segments+(i+1)%segments
            faces.append((a, b, b+segments, a+segments))
    if name != "Cropped hair":
        faces.append(tuple(reversed(range(segments))))
    if name != "Face":
        faces.append(tuple(range(len(verts)-segments, len(verts))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    # Normalize winding for rings that run down a limb or along a foot.
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    groups = {}
    for j, (_, _, _, weights) in enumerate(rings):
        for bone, weight in weights.items():
            if bone not in groups:
                groups[bone] = obj.vertex_groups.new(name=bone)
            groups[bone].add(list(range(j*segments, (j+1)*segments)), weight, "REPLACE")
    if groups:
        obj.parent = rig
        mod = obj.modifiers.new("Skeleton", "ARMATURE")
        mod.object = rig
    return obj


def contour(name, rows, mat, bone):
    return surface(name, [(point(x,y,z), point(w,0,0), point(0,d,0), {bone: 1} if bone else {})
                          for x,y,z,w,d in rows], mat)


import sys
sys.path.insert(0, str(OUT))
from human_mesh import install
install(OUT/"human", rig, rest, fingers, material)

# (seconds, hip forward, hip height, trunk inclination, foot pitch, wrist forward,
# wrist height, hand inclination). Intermediate keys control balance and floor approach.
poses = [
(0,0,.96,0,0,.054,.922,0),(1,0,.96,0,0,.054,.922,0),
(2.7,-.115,.926,83,0,.08,.56,12),(3.6,-.115,.926,83,0,.08,.56,12),
(5.2,0,.96,0,0,.054,.922,0),(6,0,.96,0,0,.054,.922,0),
(6.9,.01,.65,30,26,.40,.56,20),(7.7,.24,.55,91,55,.70,.025,88),
(8.6,.451,.495,119,71,.79,.025,88),(9.6,.451,.495,119,71,.79,.025,88),
(10.4,.24,.44,70,66,.69,.29,42),(11.3,.14,.185,3,79,.29,.225,68),
(12.3,.14,.185,3,79,.29,.225,68),(13.1,.24,.44,70,66,.69,.29,42),
(14,.451,.495,119,71,.79,.025,88),(15,.451,.495,119,71,.79,.025,88),
(15.8,.24,.44,70,66,.69,.29,42),(16.7,.14,.185,3,79,.29,.225,68),
(17.7,.14,.185,3,79,.29,.225,68),(18.15,.18,.44,85,62,.67,.025,88),(18.5,.22,.54,94,38,.68,.025,88),
(19.2,-.09,.79,26,8,.27,.69,12),(20,0,.96,0,0,.054,.922,0),
(21,0,.96,0,0,.054,.922,0),
(22,0,.96,0,0,.022,1.605,170),(23,0,.96,0,0,.054,.922,0),
(24,0,.96,0,0,.29,1.28,110),(25,0,.96,0,0,.054,.922,0)]

def direction(v):
    return math.atan2(-v.y, v.z)


def planar(angle):
    return point(0, math.sin(angle), math.cos(angle))


def bend(a, end, first, second, side):
    # Sagittal two-link IK. The rest mesh supplies exact segment lengths.
    delta = end-a
    delta.x = 0
    distance = max(abs(first-second)+1e-6, min(delta.length,first+second-1e-6))
    axis = delta.normalized()
    along = (first**2-second**2+distance**2)/(2*distance)
    across = math.sqrt(max(0,first**2-along**2))
    return a + axis*along + point(0,-axis.z,-axis.y)*across*side


from mathutils import Quaternion
last_rot = {}


def orient(name, angle, frame, parent_angle=0):
    bone = rig.pose.bones[name]
    basis = bone.bone.matrix_local.to_quaternion()
    rotation = basis.inverted() @ Quaternion((1,0,0),angle-parent_angle) @ basis
    if name in last_rot:
        rotation.make_compatible(last_rot[name])
    bone.rotation_quaternion = rotation
    last_rot[name] = rotation
    bone.keyframe_insert(data_path="rotation_quaternion",frame=frame)


def length(name):
    a,b = rest[name]
    return math.hypot((b-a).y,(b-a).z)


def rotation_to(name, vector):
    a,b = rest[name]
    return direction(vector)-direction(b-a)


# Axial wrist turn and finger flexion at settled landmarks (degrees).
hand_shapes = [(0,80,3),(1,80,3),(2.7,10,22),(3.6,10,22),(5.2,80,3),(6,80,3),
               (7.7,0,0),(9.6,0,0),(11.3,0,8),(12.3,0,8),(14,0,0),(15,0,0),
               (16.7,0,8),(17.7,0,8),(18.15,0,0),(18.5,0,0),(20,80,3),(21,80,3),
               (22,0,3),(23,80,3),(24,174,16),(25,80,3)]

def hand_shape(frame):
    for a,b in zip(hand_shapes,hand_shapes[1:]):
        end = round(b[0]*24)
        if frame <= end:
            start = round(a[0]*24)
            t = (frame-start)/(end-start)
            t = t*t*(3-2*t)
            return [math.radians(x+(y-x)*t) for x,y in zip(a[1:],b[1:])]

def animate(values,frame):
    y,z,trunk,pitch,wy,wz,hand = values
    trunk,pitch,hand = map(math.radians,(trunk,pitch,hand))
    roll,curl = hand_shape(frame)
    pelvis = point(0,y,z)
    root = rig.pose.bones["Torso"]
    root.location = root.bone.matrix_local.to_quaternion().inverted() @ (pelvis-hip)
    root.keyframe_insert(data_path="location",frame=frame)
    orient("Torso",trunk,frame)
    for side in [".L",".R"]:
        thigh,shin,foot,toes,upper,fore,palm = [n+side for n in
            ["Thigh","Shin","Foot","Toes","Upper arm","Forearm","Hand"]]
        ankle = point(0,.158-.158*math.cos(pitch)+.059*math.sin(pitch),
                      .026+.158*math.sin(pitch)+.059*math.cos(pitch))
        # As the hips settle, unfold the toes and lay the feet across one another.
        seated = max(0, min(1, (.44-z)/(.44-.185)))
        seated = seated*seated*(3-2*seated)
        # The character faces -Y, so positive X is the anatomical left.
        lower_foot = rest[foot][0].x > 0
        ankle.z -= .015
        ankle = ankle.lerp(point(0,.16,.079 if lower_foot else .126),seated)
        foot_angle = pitch + seated*(math.radians(145)-pitch)
        knee = bend(pelvis,ankle,length(thigh),length(shin),1)
        shoulder = pelvis + planar(trunk)*.5
        wrist = point(0,wy,wz + .014*max(0,1-wz/.10)/.75)
        elbow = bend(shoulder,wrist,length(upper),length(fore),-1)
        for first,second,tip,a,b,c,angle in [
            (thigh,shin,foot,pelvis,knee,ankle,foot_angle),
            (upper,fore,palm,shoulder,elbow,wrist,-hand)]:
            r1 = rotation_to(first,b-a)
            r2 = rotation_to(second,c-b)
            orient(first,r1,frame,trunk)
            orient(second,r2,frame,r1)
            orient(tip,angle,frame,r2)
        hand_bone = rig.pose.bones[palm]
        turn = roll if side==".R" else -roll
        hand_bone.rotation_quaternion @= Quaternion((0,1,0),-turn)
        hand_bone.keyframe_insert(data_path="rotation_quaternion",frame=frame)
        for digit,x,knuckle,size,width in fingers:
            for i,factor in enumerate((.60,1,.55)):
                phalanx = rig.pose.bones[digit+str(i)+side]
                basis = phalanx.bone.matrix_local.to_quaternion()
                phalanx.rotation_quaternion = basis.inverted() @ Quaternion((1,0,0),curl*factor) @ basis
                phalanx.keyframe_insert(data_path="rotation_quaternion",frame=frame)
        # Bring the palms inward onto the thighs during the bow and seated hold.
        lean = max(0, 1-abs(z-.926)/.08)*min(1,trunk/1.4) if z>.7 else seated
        # Rest the hands against the outer thighs, bringing them together for qunūt.
        if z == .96:
            lean = .55 + max(0, 1-abs(wy-.29)/.12)*.9
        # Ease the palms out to the trouser surface as the arms settle at the sides.
        standing = max(0, 1 - abs(wz - .922) / .12) * max(0, 1 - abs(wy - .054) / .05)
        lean -= standing * (.058 if side == ".L" else .064) / .16
        upper_bone = rig.pose.bones[upper]
        basis = upper_bone.bone.matrix_local.to_quaternion()
        lateral = Quaternion((0,math.cos(trunk),-math.sin(trunk)), (.16 if side==".R" else -.16)*lean)
        upper_bone.rotation_quaternion = basis.inverted() @ lateral @ basis @ upper_bone.rotation_quaternion
        upper_bone.keyframe_insert(data_path="rotation_quaternion",frame=frame)
        if 21*24 < frame < 23*24:
            lift = (wz - .922) / (1.605 - .922)
            sign = 1 if side == ".R" else -1
            # Move the hands forward around the chest, then fold the forearms toward the ears.
            shoulder = rest[upper][0]
            goal = point(sign*(.20 - .052*lift), wy + .19*math.sin(math.pi*lift), wz)
            axis = (goal-shoulder).normalized()
            pole = point(sign*.12, .58, -1)
            pole = (pole-axis*pole.dot(axis)).normalized()
            distance = (goal-shoulder).length
            a, b = [(rest[n][1]-rest[n][0]).length for n in (upper, fore)]
            along = (a*a-b*b+distance*distance)/(2*distance)
            elbow = shoulder + along*axis + math.sqrt(max(0,a*a-along*along))*pole
            parent = Quaternion()
            for name, vector in [(upper, elbow-shoulder), (fore, goal-elbow), (palm, None)]:
                bone = rig.pose.bones[name]
                basis = bone.bone.matrix_local.to_quaternion()
                if vector is None:
                    rotation = Quaternion((1,0,0), -hand) @ basis @ Quaternion((0,1,0), -turn)
                else:
                    rotation = (rest[name][1]-rest[name][0]).rotation_difference(vector) @ basis
                relative = basis.inverted() @ parent.inverted() @ rotation
                bone.rotation_quaternion = bone.rotation_quaternion.slerp(relative, min(1,lift*5))
                bone.keyframe_insert(data_path="rotation_quaternion",frame=frame)
                parent = rotation @ basis.inverted()
        orient(toes,foot_angle*seated,frame,foot_angle)
        if seated:
            # Swing the backward-pointing feet inward around their planted ankles.
            yaw = math.radians(49 if lower_foot else -49)*seated
            parent_turn = Quaternion((1,0,0),rotation_to(shin,ankle-knee))
            basis = parent_turn @ rig.pose.bones[foot].bone.matrix_local.to_quaternion()
            twist = basis.inverted() @ Quaternion((0,0,1),yaw) @ basis
            foot_bone = rig.pose.bones[foot]
            foot_bone.rotation_quaternion = twist @ foot_bone.rotation_quaternion
            foot_bone.keyframe_insert(data_path="rotation_quaternion",frame=frame)


for index,(start,end) in enumerate(zip(poses,poses[1:])):
    begin,finish = round(start[0]*24),round(end[0]*24)
    for frame in range(begin,finish+1):
        t = (frame-begin)/(finish-begin)
        t = t*t*(3-2*t)
        animate([a+(b-a)*t for a,b in zip(start[1:],end[1:])],frame)

steps = [
    (0,"Stand","Stand upright with your arms resting at your sides."),
    (2.7,"Bow","Bend at the hips and rest your hands on your knees."),
    (5.2,"Stand upright","Return to standing and settle before descending."),
    (8.6,"First prostration","Rest your forehead on the turbah, with palms, knees and big toes grounded."),
    (11.3,"Sit upright","Sit low with your weight on the left thigh and the right foot resting over the left."),
    (14,"Second prostration","Lower yourself into prostration again."),
    (16.7,"Sit after prostration","Sit upright and pause before rising."),
    (20,"Rise to stand","Return to standing for the next rakʿah.")]
timeline = []
for seconds,label,cue in steps:
    frame = round(seconds*24)
    scene.timeline_markers.new(label,frame=frame)
    timeline.append(dict(time=frame/24,label=label,cue=cue))
scene.frame_start = 0
scene.frame_end = round(poses[-1][0]*scene.render.fps)
rig.animation_data.action.name = "One rakʿah"
# Place the clay tablet under the inclined forehead.
contour("Turbah", [(0,1.095,z,r,r) for z,r in [(0,.058),(.004,.062),(.012,.062),(.016,.058)]],clay,None)
scene.frame_set(0)
bpy.context.view_layer.objects.active = rig
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"prayer.blend"))
bpy.ops.export_scene.gltf(filepath=str(OUT/"prayer.glb"),export_format="GLB",
                          export_frame_range=True,export_frame_step=1)
(OUT/"steps.json").write_text(json.dumps(timeline,ensure_ascii=False,indent=2)+"\n")
