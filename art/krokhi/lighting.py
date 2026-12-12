import bpy,numpy as np
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree
from math import *
def ambient(me,parts):
 # Diffuse contact tint stored in COLOR_0. Short rays only, limited falloff
 # so small details remain legible in shadow at game camera distance.
 pts=[v.co.copy() for v in me.vertices];fs=[p.vertices[:] for p in me.polygons]
 tree=BVHTree.FromPolygons(pts,fs)
 dirs=[V((cos(2.399963*i)*sqrt(1-z*z),sin(2.399963*i)*sqrt(1-z*z),z)) for i in range(48) for z in [2*(i+.5)/48-1]]
 o=[]
 for p,v in zip(pts,me.vertices):
  n=v.normal;s=p+n*.0033;oc=0;w=0
  for d in dirs:
   k=n.dot(d)
   if k<.06:continue
   w+=k
   dist=tree.ray_cast(s,d,.124)[3]
   if dist is not None:oc+=k*(1-dist/.124)**1.2
  o.append(oc/max(w,.1))
 vals=np.array(o)
 ed=np.array([e.vertices[:] for e in me.edges])
 a,b=np.concatenate([ed,ed[:,::-1]]).T
 for _ in range(2):vals=.55*vals+.45*np.bincount(a,weights=vals[b])/np.bincount(a)
 return np.maximum(.62,1.-vals*.55)
