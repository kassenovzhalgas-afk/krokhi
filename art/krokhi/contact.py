import os,sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from studio import *
def load(h,blend=False):
 prev=set(bpy.data.objects);acts=set(bpy.data.actions)
 if blend:
  with bpy.data.libraries.load(os.path.join(HERE,'build',h+'.blend'),link=False) as (src,dst):
   dst.objects=[n for n in src.objects if h in n and ('Rig' in n or '.' in n)];dst.actions=list(src.actions)
  for ob in dst.objects:bpy.context.scene.collection.objects.link(ob)
 else:bpy.ops.import_scene.gltf(filepath=os.path.join(HERE,'build',h+'.glb'),merge_vertices=True)
 obs=list(set(bpy.data.objects)-prev);a=next(x for x in obs if x.type=='ARMATURE');f=next(x for x in obs if x.type=='MESH' and x.data.shape_keys)
 return a,f,sorted((act.name,act) for act in set(bpy.data.actions)-acts),obs
def pose(h,anim,frame,expr,theta,x,y,z,blend=False):
 a,f,acts,obs=load(h,blend)
 act=next(v for n,v in acts if anim in n)
 a.animation_data_clear()
 for ob in obs:
  ob.animation_data_clear()
  if ob.type=='MESH' and ob.data.shape_keys:ob.data.shape_keys.animation_data_clear()
 a.animation_data_create();a.animation_data.action=act
 if a.animation_data.action_slot is None:a.animation_data.action_slot=act.slots[0]
 # freeze selected action sample into pose channels to allow different instants
 for p in a.pose.bones:p.matrix_basis.identity()
 sc=bpy.context.scene;sc.frame_set(frame);bpy.context.view_layer.update()
 matrices={p.name:p.matrix_basis.copy() for p in a.pose.bones}
 a.animation_data_clear()
 for p in a.pose.bones:p.matrix_basis=matrices[p.name]
 if expr:f.data.shape_keys.key_blocks[expr].value=1
 root=a
 while root.parent:root=root.parent
 root.rotation_mode='XYZ';root.rotation_euler.z+=radians(theta);root.location+=V((x,y,z))
 print('POSE',h,anim,frame,expr,theta,'chest',tuple(round(k,2) for k in a.pose.bones['Chest'].rotation_quaternion),flush=True)
 return a
if __name__=='__main__':
 sc=clean();light(sc)
 for j,h in enumerate(heroes):
  x=(j-1)*1.94
  pose(h,'Run',[7,9,4][j],['Happy','Angry','Surprise'][j],[39,54,-35][j],x,0,1.46)
  pose(h,['Solder','Carry','Jump'][j],[19,22,15][j],[None,'Blink',None][j],[-105,153,-151][j],x,0,-1.46)
 camera(sc,1000,995,6.03,1.44,.042)
 render(sc,'review',7)
