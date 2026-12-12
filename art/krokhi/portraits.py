import os,sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from contact import *
def shot(j,h):
 sc=clean();light(sc);sc.render.film_transparent=True
 a=pose(h,'Idle',[24,10,28][j],None,[24,-19,-23][j],0,0,0)
 cam=camera(sc,1120,1480,[3.02,3.18,3.20][j],[1.32,1.40,1.42][j],.092)
 for l in bpy.data.lights:
  if l.name=='Bounce':l.energy=115
  elif l.name=='Sunset rim':l.energy=418
 path=os.path.join(HERE,'build','Portraits')
 os.makedirs(path,exist_ok=True)
 render(sc,os.path.join(path,h),26)
for j,h in enumerate(heroes):shot(j,h)
