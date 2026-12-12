import os,sys
HERE=os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0,HERE)
from form import *
from face import head,face
from hair import hair
import rig
def clean():
 bpy.ops.wm.read_factory_settings(use_empty=True)
 sc=bpy.context.scene;sc.render.fps=30;sc.frame_start=1;sc.frame_end=73
 sc.view_settings.view_transform='Standard';sc.view_settings.look='None';sc.view_settings.exposure=0
 return sc
def light(sc):
 w=bpy.data.worlds.new('Midnight');w.use_nodes=True;sc.world=w;nt=w.node_tree
 bg=nt.nodes.get('Background');bg.inputs[0].default_value=(.59,.57,.68,1);bg.inputs[1].default_value=.61
 path=nt.nodes.new('ShaderNodeLightPath');mix=nt.nodes.new('ShaderNodeMixShader');night=nt.nodes.new('ShaderNodeBackground')
 night.inputs[0].default_value=(.018,.014,.026,1)
 nt.links.new(path.outputs[0],mix.inputs[0]);nt.links.new(bg.outputs[0],mix.inputs[1]);nt.links.new(night.outputs[0],mix.inputs[2]);nt.links.new(mix.outputs[0],nt.nodes.get('World Output').inputs[0])
 def lamp(name,p,power,col,r):
  d=bpy.data.lights.new(name,'AREA');d.energy=power;d.shape='DISK';d.size=r;d.color=col
  ob=bpy.data.objects.new(name,d);sc.collection.objects.link(ob);ob.location=p;ob.rotation_euler=(V((0,0,1.35))-V(p)).to_track_quat('-Z','Y').to_euler();ob.hide_set(True)
 lamp('Pearl key',(-3.5,-5,6.7),485,(1,.89,.83),4.8)
 lamp('Sky fill',(4,-4,3.4),254,(.69,.8,1),5)
 lamp('Sunset rim',(-1,2.7,5.5),550,(1,.57,.36),3)
 lamp('Lilac edge',(4,2,4.1),280,(.57,.61,1),3)
 lamp('Bounce',(0,-4,.1),76,(1,.68,.57),3)
 sc.render.engine='CYCLES';sc.cycles.device='CPU';sc.cycles.samples=12;sc.cycles.use_denoising=True;sc.cycles.max_bounces=3;sc.cycles.diffuse_bounces=1;sc.cycles.glossy_bounces=1;sc.cycles.sample_clamp_indirect=2
def camera(sc,w=1800,h=1000,width=5.65,z=1.43,pitch=.08,az=0):
 d=bpy.data.cameras.new('Portrait');d.type='ORTHO';d.ortho_scale=width
 cam=bpy.data.objects.new('Portrait',d);sc.collection.objects.link(cam);cam.location=(sin(az)*12,-cos(az)*12,z+12*tan(pitch));cam.rotation_euler=(V((0,0,z))-cam.location).to_track_quat('-Z','Y').to_euler();sc.camera=cam;cam.hide_set(True)
 sc.render.resolution_x=w;sc.render.resolution_y=h;sc.render.resolution_percentage=100
 return cam
def render(sc,path,samples=10):
 sc.render.filepath=os.path.join(HERE,path+'.png');sc.cycles.samples=samples;sc.render.image_settings.file_format='PNG';sc.render.image_settings.color_mode='RGBA'
 bpy.ops.render.render(write_still=True)
def materials():
 im=atlas()
 return [material('Krokhi • Cotton',im,.72,.17),material('Krokhi • Satin',im,.46,.23)]
def make(hero,mats,faces=False,skin=True,keys=True,ao=False):
 arm=rig.create(hero) if skin else None
 m=Model(hero)
 head(m);hair(m)
 if not faces:
  from garments import dress
  dress(m)
 body=m.bake(mats,arm,ao=ao)
 fm=face(hero);fs={k:face(hero,k) for k in ['Blink','Happy','Sad','Angry','Surprise']} if keys else None
 mask=fm.bake(mats[:1],arm,fs)
 return arm,body,mask
heroes=['Stella','Iskra','Volt']
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]
 sc=clean();light(sc);mats=materials()
 faces='faces' in args
 for j,h in enumerate(heroes):
  a,b,f=make(h,mats,faces,False,False,'ao' in args)
  for p in (b,f):
   p.location.x=(j-1)*1.83;p.rotation_euler.z=[.23,-.13,-.29][j]
 camera(sc,1080,335 if faces else 620,5.6,2.115 if faces else 1.405,.045 if faces else .075)
 render(sc,'heads' if faces else 'dress',8)
