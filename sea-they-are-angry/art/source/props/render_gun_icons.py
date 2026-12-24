# Side-on white silhouettes with a little shading, for the HUD: art/ui/guns/<name>.png
import bpy, sys, os, math
src, out = sys.argv[sys.argv.index("--")+1:]
os.makedirs(out, exist_ok=True)
for name in ("revolver","shotgun","sten","harpoon","flamer"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(src,name+".glb"))
    m=bpy.data.materials.new("w"); m.use_nodes=True; nt=m.node_tree; nt.nodes.clear()
    o=nt.nodes.new("ShaderNodeOutputMaterial"); e=nt.nodes.new("ShaderNodeEmission"); n=nt.nodes.new("ShaderNodeNewGeometry"); sep=nt.nodes.new("ShaderNodeSeparateXYZ"); mp=nt.nodes.new("ShaderNodeMapRange")
    nt.links.new(n.outputs["Normal"],sep.inputs[0]); nt.links.new(sep.outputs["Z"],mp.inputs[0]); mp.inputs[1].default_value=-1; mp.inputs[2].default_value=1; mp.inputs[3].default_value=.45; mp.inputs[4].default_value=1.0
    nt.links.new(mp.outputs[0],e.inputs["Color"]); nt.links.new(e.outputs[0],o.inputs["Surface"])
    lo=[9]*3; hi=[-9]*3
    for ob in bpy.data.objects:
        if ob.type=="MESH":
            ob.data.materials.clear(); ob.data.materials.append(m)
            for p in ob.data.polygons: p.material_index=0
            for v in ob.bound_box:
                w=ob.matrix_world@__import__("mathutils").Vector(v)
                for k in range(3): lo[k]=min(lo[k],w[k]); hi[k]=max(hi[k],w[k])
    sc=bpy.context.scene; cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam
    cam.data.type='ORTHO'; L=hi[1]-lo[1]; H=hi[2]-lo[2]
    sc.render.resolution_x=360; sc.render.resolution_y=120
    cam.data.ortho_scale=max(L,H*3)*1.04
    cam.location=(-5,(lo[1]+hi[1])/2,(lo[2]+hi[2])/2); cam.rotation_euler=(math.radians(90),0,math.radians(-90))
    sc.render.engine='CYCLES'; sc.cycles.samples=16; sc.render.film_transparent=True; sc.view_settings.view_transform='Standard'
    sc.render.filepath=os.path.join(out,name+".png"); bpy.ops.render.render(write_still=True)
