"""Fit the MakeHuman source meshes to the lesson's existing contact-calibrated rig."""
import gzip
from collections import defaultdict

import bpy
from mathutils import Vector, Matrix


def read_obj(path):
    vertices, uv, groups = [], [], defaultdict(list)
    group = ""
    with gzip.open(path, "rt") as lines:
        for line in lines:
            a = line.split()
            if not a:
                continue
            if a[0] == "v":
                x, y, z = map(float, a[1:4])
                vertices.append(Vector((x, -z, y)))
            elif a[0] == "vt":
                uv.append(tuple(map(float, a[1:3])))
            elif a[0] == "g":
                group = a[1]
            elif a[0] == "f":
                groups[group].append([tuple(int(k)-1 for k in item.split("/")[:2]) for item in a[1:]])
    return vertices, uv, groups


def install(folder, rig, rest, fingers, material):
    body = read_obj(folder / "body.obj.gz")
    def joint(name):
        ids = {i for face in body[2]["joint-l-"+name] for i, _ in face}
        return sum((body[0][i] for i in ids), Vector()) / len(ids)

    bones = []
    def segment(name, a, b, lateral=None):
        start, end = rest[name]
        axis = (b-a).normalized()
        dest = (end-start).normalized()
        if lateral is None:
            rot = axis.rotation_difference(dest).to_matrix()
        else:
            def basis(direction, across):
                across = (across-direction*direction.dot(across)).normalized()
                return Matrix((across, direction.cross(across), direction)).transposed()
            rot = basis(dest, Vector((1,0,0))) @ basis(axis, lateral).transposed()
        bones.append((name,a,b,start,end,rot))
    across = joint("finger-5-1")-joint("finger-2-1")
    for bone, a, b in [('Thigh','upper-leg','knee'),('Shin','knee','ankle'),
                       ('Foot','ankle','foot-1'),('Toes','foot-1','foot-2'),
                       ('Upper arm','shoulder','elbow'),('Forearm','elbow','hand'),
                       ('Hand','hand','finger-3-1')]:
        if bone == 'Hand':
            # The hand animation bone spans the fingertips. Fit only its palm here.
            name = bone+'.R'
            old = rest[name]
            rest[name] = (old[0],rest['Middle0.R'][0])
            segment(name,joint(a),joint(b),across)
            rest[name] = old
        else:
            segment(bone+'.R',joint(a),joint(b))
    for n,(digit,*_) in enumerate(fingers,2):
        for i in range(3):
            segment(digit+str(i)+'.R',joint(f'finger-{n}-{i+1}'),joint(f'finger-{n}-{i+2}'),across)

    def fit(v, head_only):
        sign = -1 if v.x < 0 else 1
        p = Vector((abs(v.x),v.y,v.z))
        torso = Vector((p.x*.103,p.y*.1+.015,.96+(p.z-.486)*.105))
        if head_only or p.z > 5.75:
            torso.y += .015
            torso.x *= sign
            return torso, {"Head":1}
        choices = []
        for name,a,b,start,end,rot in bones:
            ab = b-a
            t = min(1,max(0,(p-a).dot(ab)/ab.length_squared))
            offset = p-(a+t*ab)
            distance = offset.length
            mapped = start.lerp(end,t) + rot @ offset*.101
            choices.append((distance,name,mapped))
        if p.z > .1:
            dx = max(0,p.x-1.05)
            dz = max(0,.7-p.z)
            choices.append(((dx*dx+dz*dz+(p.y*.38)**2)**.5,'Torso',torso))
        choices.sort(key=lambda c:c[0])
        chosen = choices[:4]
        weights = [(d+.09)**-5 for d,_,_ in chosen]
        total = sum(weights)
        co = Vector()
        groups = {}
        for (_,name,mapped),weight in zip(chosen,weights):
            weight /= total
            co += mapped*weight
            groups[name.replace('.R','.L') if sign<0 else name] = weight
        co.x *= sign
        return co,groups

    for part,tex in [('body','skin.jpg'),('outfit','outfit.jpg'),('eyes','eyes.png'),('hair','hair.png')]:
        vs,uv,groups = body if part=='body' else read_obj(folder/(part+'.obj.gz'))
        faces = groups['body'] if part=='body' else [face for group in groups.values() for face in group]
        if part=='body':
            # Omit skin concealed by the long sleeves, shirt and trousers.
            faces = [face for face in faces if any(vs[i].z>5.12 or abs(vs[i].x)>3.83 or vs[i].z< -6.85 for i,_ in face)]
        ids = sorted({i for face in faces for i,_ in face})
        indices = {v:i for i,v in enumerate(ids)}
        fitted = [fit(vs[i],part in ('eyes','hair')) for i in ids]
        mesh = bpy.data.meshes.new(part)
        mesh.from_pydata([co for co,_ in fitted],[],[[indices[i] for i,_ in face] for face in faces])
        layer = mesh.uv_layers.new()
        for polygon,face in zip(mesh.polygons,faces):
            polygon.use_smooth = True
            for idx,(_,u) in zip(polygon.loop_indices,face):
                layer.data[idx].uv = uv[u]
        obj = bpy.data.objects.new(part,mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = rig
        mod = obj.modifiers.new('Prayer skeleton','ARMATURE')
        mod.object = rig
        for i,(_,weights) in enumerate(fitted):
            for name,w in weights.items():
                group = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
                group.add([i],w,'REPLACE')
        mat = material(part,(1,1,1))
        shader = mat.node_tree.nodes.get("Principled BSDF")
        texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
        texture.image = bpy.data.images.load(str(folder/tex))
        texture.image.pack()
        mat.node_tree.links.new(texture.outputs["Color"],shader.inputs["Base Color"])
        if part in ('hair','eyes'):
            mat.node_tree.links.new(texture.outputs["Alpha"],shader.inputs["Alpha"])
        mesh.materials.append(mat)
