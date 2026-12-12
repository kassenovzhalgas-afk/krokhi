import sys,os,bpy,bmesh,numpy as np,json,struct,hashlib,math
from collections import Counter
from pathlib import Path
base=Path(__file__).resolve().parent
sys.path.insert(0,str(base))
from form import PAL,grad
def triangles(ob):
 return sum(len(p.vertices)-2 for p in ob.data.polygons)
def cname(name):return name.rsplit('.',1)[-1]
def bounds(v):return [list(map(float,np.round(u,6))) for u in (v.min(0),v.max(0))]
def mesh_info(ob,source):
 me=ob.data
 bm=bmesh.new();bm.from_mesh(me);bm.normal_update()
 nm=sum(not e.is_manifold for e in bm.edges);nv=sum(not v.is_manifold for v in bm.verts)
 area=min(f.calc_area() for f in bm.faces)
 bm.free()
 assert nm==nv==0,(ob.name,nm,nv,area)
 assert area>0,(ob.name,area)
 assert all(len(v.groups) and len(v.groups)<=4 and min(g.weight for g in v.groups)>0 and abs(sum(g.weight for g in v.groups)-1)<.0001 for v in me.vertices),ob.name
 assert len(me.uv_layers)==1 and len(me.color_attributes)==1 and ob.find_armature()
 if me.shape_keys:
  assert [b.name for b in me.shape_keys.key_blocks][1:]==['Blink','Happy','Sad','Angry','Surprise']
  assert all(b.value==0 for b in me.shape_keys.key_blocks[1:])
  for k in me.shape_keys.key_blocks[1:]:
   assert max((v.co-u.co).length for u,v in zip(k.data,me.shape_keys.key_blocks[0].data))>.005
 return dict(triangles=triangles(ob),vertices=len(me.vertices),nonmanifold_edges=nm,nonmanifold_verts=nv,weights_max=max(len(v.groups) for v in me.vertices),min_area=area)
def assess(h,source):
 sc=bpy.context.scene
 rig=next(o for o in sc.objects if o.type=='ARMATURE')
 meshes=[o for o in sc.objects if o.type=='MESH' and o.find_armature()]
 assert len(meshes)==2
 assert all(n in rig.data.bones for n in ['Root','Head','Hand.L','Hand.R','Grip.L','Grip.R','Toe.L','Toe.R','Foot.R','Foot.L','Eye.R','Brow.L','Forearm.L','Clavicle.R','Thumb.02.L'])
 actions={a.name:a for a in bpy.data.actions}
 assert set(actions)==set(['Idle','Run','Jump','Carry','Solder']),list(actions)
 if source:
  assert rig.animation_data.action.name=='Idle'
  assert len(rig.animation_data.drivers)>=4 and all(v.driver.is_valid for v in rig.animation_data.drivers)
  assert all(rig.pose.bones[n].custom_shape for n in ['IK.Hand.R','IK.Foot.L','Pole.Elbow.L','Curl.R'])
  assert all(a.use_fake_user for a in actions.values())
  assert all(node.image.packed_file for o in meshes for m in o.data.materials for node in m.node_tree.nodes if node.type=='TEX_IMAGE')
 else:
  for image in bpy.data.images:
   if image.size[0]!=256:continue
   pix=np.array(image.pixels[:]).reshape(512,256,4)
   err=[]
   for i,c in enumerate(PAL):
    for j in [0,32,127,190,255]:
     t=np.array(grad(c,j/255))
     expected=np.where(t<=.0031308,12.92*t,1.055*t**(1/2.4)-.055)
     err.append(abs(pix[8*i+4,j,:3]-expected).max())
   assert max(err)<.005,max(err)
   print('Palette max error',max(err))
 assert len(rig.data.bones)=={'Iskra':52,'Stella':51,'Volt':46}[h]+(10 if source else 0)
 result={'bones':len(rig.data.bones),'meshes':{cname(o.name):mesh_info(o,source) for o in meshes},'actions':{}}
 tracks={}
 for key,action in actions.items():
  rig.animation_data_clear() if not source else None
  rig.animation_data_create();rig.animation_data.action=action
  if not rig.animation_data.action_slot:rig.animation_data.action_slot=action.slots[0]
  start,end=map(int,action.frame_range)
  assert end-start=={'Run':24,'Idle':72,'Carry':72,'Solder':36,'Jump':30}[key],(h,key,start,end)
  samples=[];points=[]
  for frame in [start,start+(end-start)//4,(end+start)//2,start+(end-start)*3//4,end]:
   sc.frame_set(frame);bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get()
   sk=rig.evaluated_get(dg)
   pts=np.array([sk.pose.bones[n].head[:] for n in ['Head','Foot.L','Foot.R','Grip.L','Grip.R','Brow.L','Hips']])
   points.append(pts)
   parts=[]
   for m in meshes:
    obj=m.evaluated_get(dg);arr=np.empty(len(obj.data.vertices)*3,dtype=np.float32)
    obj.data.vertices.foreach_get('co',arr);parts.append(arr.reshape(-1,3))
   arr=np.vstack(parts);assert np.isfinite(arr).all()
   samples.append(bounds(arr))
  if key in ('Carry','Idle','Run','Solder'):assert np.max(abs(points[0]-points[-1]))<.0002,(key,points[0],points[-1])
  assert np.ptp(np.array(points),axis=0).max()>.00001,(key,points)
  result['actions'][key]={'frames':end-start,'bounds':samples}
  tracks[key]=np.array(points)
 return result,tracks
report={}
for hero in ['Iskra','Stella','Volt']:
 path=base/'build'/hero
 bpy.ops.wm.open_mainfile(filepath=str(path)+'.blend')
 blend,bt=assess(hero,True)
 bpy.ops.wm.read_factory_settings(use_empty=True)
 bpy.context.scene.render.fps=30
 bpy.ops.import_scene.gltf(filepath=str(path)+'.glb',merge_vertices=True)
 glb,gt=assess(hero,False)
 drift=max(float(np.abs(bt[a]-gt[a]).max()) for a in bt)
 error=max(float(np.abs(np.array(blend['actions'][a]['bounds'])-np.array(glb['actions'][a]['bounds'])).max()) for a in bt)
 print('Roundtrip',hero,drift,error,glb['meshes'],flush=True)
 assert drift<.0005 and error<.0005,(drift,error)
 for key in blend['meshes']:assert blend['meshes'][key]['triangles']==glb['meshes'][key]['triangles']
 report[hero]=dict(blend=blend,glb=glb,joint_drift=drift,bounds_drift=error,sha256={ext:hashlib.sha256(Path(str(path)+'.'+ext).read_bytes()).hexdigest() for ext in ['blend','glb']})
(base/'qa.json').write_text(json.dumps(report,indent=2))
print('PASS')
