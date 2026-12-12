"""Krokhi studio. Parametric closed surfaces in design sheet coordinates."""
import os,sys,math,bpy,bmesh,numpy as np
from math import *
from mathutils import Vector as V, Matrix
import toylib as T
from functools import lru_cache
U=.00625
def clamp(v,a=0.,b=1.):return max(a,min(b,v))
def ss(a,b,z):
 t=clamp((z-a)/(b-a));return t*t*(3-2*t)
def sp(x,e):return copysign(pow(abs(x),e),x)
def mix(a,b,t):return a+(b-a)*t
def side(s): return '.L' if s>0 else '.R'
def wt(a,b,t):
 if a==b:return {a:1.0}
 t=clamp(t); return {k:v for k,v in ((a,1-t),(b,t)) if v>1e-6}
def chain(t,keys):
 for (u,a),(v,b) in zip(keys,keys[1:]):
  if t<=v:return wt(a,b,ss(u,v,t))
 return {keys[-1][1]:1}
PAL={}
def pal(k,*values):PAL[k]=['#'+v for v in values]
pal('skin','d76258','f59172','ffb18a','ffbf97','ffca9f')
pal('rose','dc666b','fa9587','ffb29e','ffc0a8','ffceac')
pal('inner','b33b3b','eb7457','ffa47d','ffc193')
pal('peach','e7705b','ff906e','ffa984')
pal('ivory','c49599','f1ccd1','fff0e3','fff7ea')
pal('white','d3bbd5','fff3ef','fffaf4','ffffff')
pal('milk','a8a6d6','d2d9f5','ecf6ff','ffffff')
pal('ink','1e0d23','29101b','341016')
pal('maroon','7a2334','4e132c','2e0f21','1f0d1e')
pal('indigo','51337f','2a1949','18112e','110d24')
pal('cherry','993450','53162f','330d21','220e20')
pal('pupil','200f20','190b19','150916')
pal('mouth','b63446','741c31','440f24','320d1b')
pal('lip','b93c48','d85d52','f18b72')
pal('tongue','fc5665','ff7881','ffa598')
pal('red','890f27','bb1828','e92824','fa3922','ff5d23','ffaf3e')
pal('red2','871325','c31924','e93124','ff5027','ff9029')
pal('horn','351124','5c1c24','8b3929','ac5131')
pal('brown','371329','542026','76332a','994a2c')
pal('boot','36162a','592026','792e24','8d3f2b')
pal('leather','42192a','6e2825','964029','af5b2f')
pal('gold','bd4922','ec8419','ffb42c','ffce42','ffe689')
pal('scarf','831025','b81024','de1e20','f53d24')
pal('cream','c46748','f59d70','ffd198','ffe4b5')
pal('blue','111857','162697','233cc3','284ff2','3c71ff','62acff')
pal('denim','0e174b','182885','2348ca','3866ef','5085ff')
pal('navy','14112f','202048','2a2d63','404780')
pal('deep','0d0d28','161433','22224f','32376a')
pal('cyan','1558b9','2898fd','58cfff','a8fbff')
pal('glass','1757b2','2eabec','60dbff','c0ffff')
pal('aqua','5dcfff','8bf0ff','e4ffff')
pal('sapphire','12348f','1f6de5','3e9bff','67c7ff')
pal('hair','321427','4b182a','662333','832e3a','a04a4c')
pal('curl','351327','551c30','702636','903543','ae535a')
pal('pink','972044','c93660','e95379','ff7c95','ffa6ad')
pal('candy','b13462','ed597e','ff7895','ffa2af','ffc2bd')
pal('lightpink','d06786','ec95a6','ffbac3','ffded7')
pal('blush','c8677e','f69d9d','ffc0b7')
pal('wine','751c3a','9e2248','bd3454','dc4f70')
pal('skirt','8b1b3f','bd3053','dc4c6b','e9617c')
pal('sole','231427','35162b','4c222c')
pal('stitch','cc697e','f5a29e','ffcdb1')
pal('spark','ffffff','ffffff')
def grad(c,t):
 g=PAL[c]; x=clamp(t)*(len(g)-1); j=min(len(g)-2,int(x))
 return T.mix_hex(g[j],g[j+1],x-j)
def atlas():
 n=64;m=256
 im=bpy.data.images.new('Krokhi • gradients',width=m,height=n*8,alpha=False)
 colors=np.ones((n*8,m,4),dtype=np.float32)
 for i,c in enumerate(PAL):
  colors[i*8:(i+1)*8,:,:3]=np.array([grad(c,x/(m-1)) for x in range(m)])
 colors=np.where(colors<=.0031308,12.92*colors,1.055*colors**(1/2.4)-.055)
 im.pixels.foreach_set(colors.flatten());im.update();im.pack()
 return im
def material(n,img,r,s):
 m=bpy.data.materials.new(n);m.use_nodes=True;m.use_backface_culling=True
 nt=m.node_tree;b=nt.nodes.get('Principled BSDF');b.inputs['Roughness'].default_value=r;b.inputs['Specular IOR Level'].default_value=s
 tex=nt.nodes.new('ShaderNodeTexImage');tex.image=img;tex.location=(-730,200)
 col=nt.nodes.new('ShaderNodeVertexColor');col.layer_name='Tint';col.location=(-720,-120)
 mul=nt.nodes.new('ShaderNodeMixRGB');mul.blend_type='MULTIPLY';mul.inputs[0].default_value=1;mul.location=(-390,210)
 nt.links.new(tex.outputs[0],mul.inputs[1]);nt.links.new(col.outputs[0],mul.inputs[2]);nt.links.new(mul.outputs[0],b.inputs['Base Color'])
 return m
def sample(data,div=3):
 if div==1:return data
 vals=np.array(data,dtype=float)
 p=np.concatenate(([2*vals[0]-vals[1]],vals,[2*vals[-1]-vals[-2]]))
 out=[]
 for i in range(len(vals)-1):
  a,b,c,d=p[i:i+4]
  for j in range(div):
   t=j/div
   out.append(tuple(.5*(2*b+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t**3)))
 return out+[tuple(vals[-1])]
class Model:
 def __init__(self,hero,face=False):
  self.hero=hero;self.face=face;self.v=[];self.f=[];self.w=[];self.cols=[];self.tint=[];self.parts=[];self.indices=[]
  self.skin='rose' if hero=='Stella' else 'skin'
 def put(self,name,vs,fs,c,b,t=None,shade=None,mat=None):
  off=len(self.v)
  if mat is None:mat=1 if c in ['red','red2','blue','curl','hair','horn','gold','glass','sapphire','cyan','aqua'] else 0
  if t is None:
   l=min(p[2] for p in vs);h=max(p[2] for p in vs);t=lambda p,i:.16+.75*(p[2]-l)/max(h-l,.001)
  ci=list(PAL).index(c)
  for i,p in enumerate(vs):
   self.v.append(tuple(p))
   k=t(p,i) if callable(t) else t
   self.cols.append(((.5+255*clamp(k))/256,(ci+.5)/64))
   self.tint.append(shade(p,i) if shade else (1.,1.,1.))
   w=b(p,i) if callable(b) else b
   self.w.append({w:1} if isinstance(w,str) else w)
  self.parts.append((name,off,len(vs)))
  self.f.extend([tuple(x+off for x in f) for f in fs]);self.indices.extend([mat]*len(fs))
 def rings(self,name,rings,c,b,t=None,shade=None,mat=None,loop=False):
  vs=[];fs=[];rows=[]
  for l in rings:
   rows.append(list(range(len(vs),len(vs)+len(l))));vs+=l
  if loop:rows.append(rows[0])
  for a,d in zip(rows,rows[1:]):
   n=max(len(a),len(d))
   for j in range(n):
    k=(j+1)%n
    if len(a)==1:fs.append((a[0],d[k],d[j]))
    elif len(d)==1:fs.append((a[j],a[k],d[0]))
    else:fs.append((a[j],a[k],d[k],d[j]))
  if not loop:
   if len(rows[0])>1:fs.append(tuple(reversed(rows[0])))
   if len(rows[-1])>1:fs.append(tuple(rows[-1]))
  self.put(name,vs,fs,c,b,t,shade,mat)
 def lathe(self,name,a,c,b,n=28,div=1,e=1,warp=None,**kw):
  rings=[]
  for j,row in enumerate(sample(a,div)):
   z,rx,ry,*rest=row; x,y=(rest+[0,0])[:2]
   def p(th):
    q=(x+rx*sp(cos(th),e),y+ry*sp(sin(th),e),z)
    return warp(*q,th) if warp else q
   rings.append([p(t*tau/n) for t in range(1 if rx<=0 or ry<=0 else n)])
  self.rings(name,rings,c,b,**kw)
 def ball(self,name,p,r,c,b,n=20,m=12,e=1,f=1,rot=None,warp=None,**kw):
  x,y,z=p;rx,ry,rz=r; rings=[]
  for j in range(m+1):
   a=pi*(j/m-.5);rad=sp(cos(a),f) if j not in (0,m) else 0
   def q(t):
    v=V((rx*rad*sp(cos(t),e),ry*rad*sp(sin(t),e),rz*sp(sin(a),f)))
    if rot is not None:v=rot@v
    v=(x+v.x,y+v.y,z+v.z)
    return warp(*v) if warp else v
   rings.append([q(t*tau/n) for t in range(n if rad else 1)])
  self.rings(name,rings,c,b,**kw)
 def tube(self,name,a,c,b,n=14,div=3,axis=(0,-1,0),e=1,ridge=0,**kw):
  pts=sample(a,div);rings=[];u=V(axis);prev=None
  for j,k in enumerate(pts):
   p=V(k[:3]);r=k[3];d=k[4] if len(k)>4 else r
   if r<=.0001 or d<=.0001:rings.append([p]);continue
   v=(V(pts[min(j+1,len(pts)-1)][:3])-V(pts[max(0,j-1)][:3])).normalized()
   if prev is None:
    if abs(v.dot(u))>.98:u=V((0,0,1)) if abs(v.z)<.9 else V((1,0,0))
    q=v.cross(u).normalized()
   else:q=(prev-v*prev.dot(v)).normalized()
   prev=q;f=q.cross(v).normalized()
   def coord(th):
    x=sp(cos(th),e);y=sp(sin(th),e)
    return p+q*(x*r)+f*(y*d*(1+ridge*(1-abs(x))**3))
   rings.append([coord(t*tau/n) for t in range(n)])
  self.rings(name,rings,c,b,**kw)
 def cuff(self,name,p,axis,r,d,h,bevel,c,b,n=24,**kw):
  v=V(axis).normalized();a=[]
  for side_,dz,dr in [(-1,0,1),(-1,.29,.29),(-1,1,0),(1,1,0),(1,.29,.29),(1,0,1)]:
   a.append((*tuple(V(p)+side_*(h*.5-bevel*dz)*v),r-bevel*dr,d-bevel*dr))
  self.tube(name,a,c,b,n,1,**kw)
 def torus(self,name,pt,rad,c,b,n=24,m=8,**kw):
  pts=[V(pt(i*tau/n)) for i in range(n)]
  rows=[]
  for j,p in enumerate(pts):
   v=(pts[(j+1)%n]-pts[j-1]).normalized()
   u=(p-sum(pts,V((0,0,0)))/n).normalized();q=v.cross(u).normalized();u=q.cross(v).normalized()
   rows.append([p+rad*(cos(a*tau/m)*u+sin(a*tau/m)*q) for a in range(m)])
  self.rings(name,rows,c,b,loop=True,**kw)
 def badge(self,name,outline,pos,c,b,depth=2,bevel=1,rounding=0,**kw):
  # Bevelled clockwise or ccw planar emblem with an optional curved support
  pts=[V(p) for p in outline]
  if rounding:
   arr=[]
   for j,p in enumerate(pts):
    a=p.lerp(pts[j-1],rounding);d=p.lerp(pts[(j+1)%len(pts)],rounding)
    arr.extend([a,.25*a+.5*p+.25*d,d])
   pts=arr
  cen=sum(pts,V((0,0)))/len(pts);R=max((p-cen).length for p in pts)
  rings=[]
  for k,y in [(1-bevel/R,0),(1,bevel*.6),(1,depth-bevel*.6),(1-bevel/R,depth)]:
   rings.append([pos(*(cen+(p-cen)*k),y) for p in pts])
  self.rings(name,rings,c,b,**kw)
 def bake(self,mats,arm=None,morphs=None,ao=False):
  nm=self.hero+('.Face' if self.face else '.Body')
  ob=T.new_mesh(nm,self.v,self.f,mats,bpy.context.scene.collection,scale=U)
  me=ob.data; assert len(me.polygons)==len(self.indices),nm
  bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
  non=sum(not e.is_manifold for e in bm.edges); assert not non,(nm,non)
  bm.to_mesh(me);bm.free();me.update()
  assert len(me.vertices)==len(self.v)
  for p,i in zip(me.polygons,self.indices):p.material_index=i;p.use_smooth=True
  uv=me.uv_layers.new(name='Palette')
  ids=np.empty(len(me.loops),dtype=np.int32);me.loops.foreach_get('vertex_index',ids)
  uv.data.foreach_set('uv',np.array(self.cols,dtype='f')[ids].flatten())
  colors=me.color_attributes.new(name='Tint',type='FLOAT_COLOR',domain='POINT')
  tint=np.array(self.tint,dtype='f')
  if ao:
   from lighting import ambient
   tint*=ambient(me,self.parts)[:,None]
  colors.data.foreach_set('color',np.column_stack((tint,np.ones(len(tint),dtype='f'))).flatten())
  if morphs:
   ob.shape_key_add(name='Basis')
   for k,m in morphs.items():
    assert len(m.v)==len(self.v) and len(m.f)==len(self.f)
    bl=ob.shape_key_add(name=k,from_mix=False);bl.value=0.;bl.data.foreach_set('co',(np.array(m.v,dtype='f')*U).flatten())
  if arm:
   groups={}
   for i,w in enumerate(self.w):
    assert 0<len(w)<=4 and abs(sum(w.values())-1)<.0001,(nm,i,w)
    for k,x in w.items():
     assert k in arm.data.bones,(k,i)
     if k not in groups:groups[k]=ob.vertex_groups.new(name=k)
     groups[k].add([i],x,'REPLACE')
   ob.parent=arm;ob.modifiers.new('Skin','ARMATURE').object=arm
  print(nm,'vertices',len(me.vertices),'triangles',sum(len(p.vertices)-2 for p in me.polygons),'parts',len(self.parts),flush=True)
  return ob
