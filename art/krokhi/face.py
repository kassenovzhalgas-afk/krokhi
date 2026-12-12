from form import *
# Cheek and temple profile; the face layers all use this same curved support.
def skull(z):
 t=clamp((z-296)/68,-1,1)
 r=max(0,1-abs(t)**(2.26 if t<0 else 2.0))**.48
 return r*(74.5+2*t+2*exp(-((z-267)/17)**2)),r*65,1.8+3*t
def fy(x,z):
 a,b,o=skull(z);return o-b*max(.00001,1-abs(x/max(.001,a))**2.35)**.45
def head(m):
 s=m.skin
 def tint(p,i):
  x,y,z=p; g=exp(-((abs(x)-45)/14)**2-((z-255)/9)**2)*ss(-12,-42,y)
  k=exp(-((abs(x)-29)/19)**2-((z-282)/16)**2)*ss(-20,-44,y)
  return 1-.05*k,1-.52*g-.26*k,1-.29*g-.18*k
 rings=[]
 for j in range(37):
  z=296+68*sin(pi*(j/36-.5));rx,ry,cy=skull(z)
  rings.append([(rx*sp(cos(th),.851),cy+ry*sp(sin(th),.9),z) for th in [i*tau/72 for i in range(1 if j in (0,36) else 72)]])
 m.rings('Cheeks',rings,s,'Head',t=lambda p,i:.37+.34*ss(226,268,p[2])-.2*ss(278,341,p[2]),shade=tint)
 imp=m.hero=='Iskra'
 for sign in [-1,1]:
  sd=side(sign)
  if imp:
   # concave shell with raised helix around the ear bowl
   def rim(t):
    a=(1+cos(t))*.5
    return 60+63*a,0,250+52*a+sin(t)*(29-19*a)
   sheets=[]
   for r,d in [(.0,11),(.48,10),(.88,5),(1,-4),(.98,-10),(.90,-14),(.76,-14.5),(.6,-12),(.47,-8),(.3,-5),(0,-4)]:
    rows=[]
    for j in range(32 if r else 1):
     x,y,z=rim(tau*j/32)
     x=84+r*(x-84);z=271+r*(z-271)
     rows.append((sign*x,d*(1-.67*ss(80,125,x))+.02*(x-90),z))
    sheets.append(rows)
   m.rings('Pointed ear',sheets,s,'Head',t=lambda p,i:[.33,.42,.48,.54,.63,.77,.64,.42,.21,.14,.18][0 if i==0 else min(10,1+(i-1)//32)])
   m.torus('Hoop',lambda t:(sign*(70+8*cos(t)),-13+4*cos(t),239+10.6*sin(t)),5.1,'gold','Earring'+sd,28,10)
   m.ball('Stud',(sign*70,-16,248),(5,5,5),'gold','Head',14,8)
  else:
   # paired rounded ears with concha
   rows=[]
   for r,d in [(0,12),(.58,10),(.87,6),(1,0),(.98,-5),(.8,-10),(.65,-11),(.53,-10),(.38,-7),(0,-6)]:
    rows.append([(sign*(73+r*21*cos(t)),d+.2*r*21*cos(t)-3,263+r*19*sin(t)+r*4*cos(t)) for t in [i*tau/24 for i in range(24 if r else 1)]])
   m.rings('Ear',rows,s,'Head',t=lambda p,i:[.4,.4,.46,.5,.6,.65,.52,.31,.18,.21][0 if i==0 else min(9,1+(i-1)//24)])
 if imp:
  m.ball('Button nose',(0,fy(0,256)-.2,256),(6.2,3.55,4.35),'peach','Head',24,12,t=lambda p,i:.24+.66*ss(251,260,p[2]))
  for sign in (-1,1):
   m.badge('Cheek mark',[(-6,-4),(4,-5),(7,3),(-3,5)],lambda x,z,h:(sign*(46+x),fy(sign*(46+x),253+z)+.55-h,253+z),'cream','Head',1.8,.63,.23,t=.26)
def face(hero,expr='Basis'):
 m=Model(hero,True)
 imp=hero=='Iskra';girl=hero=='Stella'
 happy=expr=='Happy';angry=expr=='Angry';sad=expr=='Sad';o=expr=='Surprise';blink=expr=='Blink';closed=happy or blink
 iris='maroon' if imp else 'cherry' if girl else 'indigo'
 for sign in (-1,1):
  sd=side(sign);cx=sign*(29.3 if not girl else 30);cz=274.4 if not girl else 276
  ueye=20.1 if not girl else 21;veye=18.7 if not girl else 19.8
  def curve(x):return (2.3*x if not sad else -3.6*x) + (4.5*x if angry else 0)
  def arc(x):return (4-11.5*x*x) if happy else (-3.5+3.8*x*x)
  def pos(x,v):
   if closed:return cz+arc(x)+v*.048
   if angry and v>0:v*=.56+.32*x
   return cz+curve(x)+v*(1.095 if o else 1.)
  def patch(name,x0,z0,w,h,front,bulb,c,b,da=.15,irispart=False,**kw):
   def shape(x,y,z):
    a=x0+x;f=z0+z;u=a/ueye
    X=cx+sign*a;Z=pos(u,f)
    depth=front+bulb*(-y)+da*(1-u*u-(f/veye)**2)
    if closed:depth=-1.7+depth*.08
    return X,fy(X,Z)-depth,Z
   m.ball(name,(0,0,0),(w,1,h),c,b,28 if w>8 else 12,16 if w>8 else 8,warp=shape,mat=0,**kw)
  patch('Sclera',0,0,ueye,veye,.86,.92,'white','Head',1.1,t=lambda p,i:.85-.8*ss(cz,cz+veye,p[2]))
  r=(.78 if o else 1)
  dx=-4.7 if not o else -4
  patch('Iris',dx,-1.2,10.35*r,15.85*r,2.0,.46,iris,'Eye'+sd,1.14,t=lambda p,i:.04+.92*ss(cz-17,cz+11,p[2]))
  patch('Pupil',dx-.35,.6,6.8*r,11.4*r,2.56,.24,'pupil','Eye'+sd,1.1,t=.84)
  patch('Catchlight',dx-3*sign,6.6*r,3.14*r,3.7*r,2.96,.15,'spark','Eye'+sd,1.1,t=.96)
  patch('Bounce',dx+3.6*sign,-8.65*r,1.42,1.5,2.9,.1,'white','Eye'+sd,1.1,t=.84)
  # Hand-shaped rising upper eyelid and pointed lashes
  rows=[]
  for j in range(29):
   t=j/28;u=-1.017+2.025*t
   val=veye*pow(max(0,1-u*u),.46)
   z=pos(u,val)+(.1 if closed else .4)
   r=(2.8 if closed else 2.15 if girl else 1.93)*(.12+.96*sin(t*pi)**.44+.3*t)
   X=cx+sign*ueye*u;rows.append((X,fy(X,z)-1.55,z,r,r*.76))
  m.tube('Lid',rows,'ink','Head',8,1,t=.5)
  for j in range(2 if girl else 1):
   u=.785+j*.13;X=cx+sign*ueye*u;z=pos(u,veye*pow(1-u*u,.46))
   a=[(X,fy(X,z)-1.5,z,2.9),(X+sign*4,fy(X+sign*4,z)-2,z+.5,2.6),(X+sign*(10-j*3),fy(X+sign*(10-j*3),z+4)-2,z+4-j,0)]
   m.tube('Flick',a,'ink','Head',8,3,t=.36)
  # brows sweep upwards for surprise and tilt inwards for focus
  def brow(x):
   return (cz+(30 if o else 26 if not angry else 21)) + (6 if o or sad else 3.6)*(1-x*x) + (-6*x if sad else 9*x if angry else 4.6*x if imp else 2.1*x)
  pts=[]
  for i,(q,w) in enumerate([(-1,.12),(-.88,.84),(-.52,1),(0,.94),(.56,.81),(.85,.48),(1,.04)]):
   x=sign*(32+16.5*q);z=brow(q);pts.append((x,fy(x,z)-1.75,z,(5.4 if imp else 3.45)*w,2*w))
  m.tube('Brow',pts,('scarf' if imp else 'hair' if girl else 'denim'),'Brow'+sd,10,3,e=.8,t=lambda p,i:.27+.43*ss(289,311,p[2]))
 # smile: volumetric curved inset with contrasting tongue, tooth row and fangs
 wid=(20 if imp else 14.6); h=(13.2 if imp else 3.55 if girl else 3.15); zbase=244 if imp else 249
 if happy:wid=21;h=18;zbase=247
 if angry:wid=15;h=9;zbase=247
 if sad:wid=12;h=3;zbase=247
 if o:wid=9;h=14;zbase=249
 def smile(u):return (-4 if sad or angry else 0 if o else 5.6 if imp or happy else 4.2)*u*u
 def mouth(x,y,z):
  u=x/wid;v=z/h
  X=x;Z=zbase+smile(u)+z+(.0 if o else .16*h*u*u)
  return X,fy(X,Z)+y,Z
 def piece(name,xc,zc,rx,rz,off,th,col,e=1):
  m.ball(name,(xc*wid,-off,zc*h),(rx*wid,th,rz*h),col,'Head',32 if rx>.4 else 16,12 if rx>.4 else 8,e=1,f=e,warp=mouth,t=lambda p,i:ss(zbase-h*.54,zbase+h*.54,p[2]))
 piece('Smile',0,0,1,.54,.88,.57,'mouth',.88)
 piece('Tongue',0,-.245,.636,.237,1.59 if not sad else -2,.18,'tongue')
 teeth=(happy or imp or angry) and not (o or sad)
 piece('Teeth',0,.36,.77,.117,1.63 if teeth else -1.55,.15,'white',.72)
 for s in [-1,1]:
  show=imp and teeth
  def pt(x,z,H):
   X,Y,Z=mouth(s*x*wid,-1.66-H if show else 1.62-H,z*h)
   return X,Y,Z
  m.badge('Fang',[(.49,.41),(.74,.34),(.595,-.11)],pt,'ivory','Head',.42,.13,.1,t=.86)
 return m
