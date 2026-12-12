import os,sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from contact import *
def floor(sc):
 # Seamless dark studio, falloff from softbox pool to horizon
 bpy.ops.mesh.primitive_plane_add(size=500,location=(0,0,-.004))
 ground=bpy.context.object;ground.name='Graphite';m=bpy.data.materials.new('Plum backdrop');m.use_nodes=True
 b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Base Color'].default_value=(.022,.015,.031,1);b.inputs['Roughness'].default_value=.88;b.inputs['Specular IOR Level'].default_value=.06
 ground.data.materials.append(m)
def portrait(save,scale,samples):
 sc=clean();light(sc);floor(sc)
 for l in bpy.data.lights:
  if l.name=='Sky fill':l.energy=207
  elif l.name=='Pearl key':l.energy=446
  elif l.name=='Sunset rim':l.energy=445
  elif l.name=='Lilac edge':l.energy=374
  elif l.name=='Bounce':l.energy=106
 for j,h in enumerate(heroes):
  a=pose(h,'Idle',[29,15,24][j],None,[14,-4,-18][j],(j-1)*1.79,[-.02,-.38,0.04][j],0)
  bpy.context.view_layer.update()
  def rotate(n,x=0,y=0,z=0):
   p=a.pose.bones[n]
   m=p.matrix.copy();tr=m.translation.copy()
   m=Matrix.Rotation(radians(x),4,'X')@Matrix.Rotation(radians(y),4,'Y')@Matrix.Rotation(radians(z),4,'Z')@m
   m.translation=tr;p.matrix=m;bpy.context.view_layer.update()
  if j==0:
   rotate('Head',-3,-7,1.5);rotate('Forearm.L',-16,-6,5);rotate('Hand.L',-4,-6,4);rotate('UpperArm.R',-7,4,2)
  if j==1:
   rotate('Head',.7,2.2,-4.3);rotate('UpperArm.L',-4,-4,6);rotate('UpperArm.R',-9,6,-3)
   rotate('Forearm.R',-14,3,-6);rotate('Forearm.L',-13,3,4)
   rotate('Tail.01',-5,3,-20)
  if j==2:
   rotate('Head',-2,4,6);rotate('UpperArm.L',10,-1,2);rotate('UpperArm.R',0,4,-14)
   rotate('Forearm.L',-26,0,6);rotate('Forearm.R',-8,5,-4)
 bpy.context.view_layer.update()
 cam=camera(sc,1920*scale//100,1100*scale//100,5.84,1.395,.099)
 sc.render.image_settings.color_depth='8';sc.render.use_file_extension=True
 render(sc,save,samples)
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]
 portrait(*([args[0]]+list(map(int,args[1:]))))
