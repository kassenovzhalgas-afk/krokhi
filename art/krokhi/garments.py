from form import *
from hair import star
def torso(p,i=0):return chain(p[2],[(135,'Hips'),(168,'Spine'),(199,'Chest')])
def legs(m,s):
 girl=m.hero=='Stella';imp=m.hero=='Iskra'
 sd=side(s);hip='Thigh'+sd;knee='Shin'+sd;foot='Foot'+sd
 def leg(p,i):return chain(p[2],[(32,foot),(53,knee),(68,knee),(100,hip),(128,hip),(153,'Hips')])
 def shoe(p,i):return wt(foot,'Toe'+sd,ss(-14,-34,p[1]))
 def lat(name,a,c,b=leg,n=24,**kw):m.lathe(name,[(z,w,d,s*x,y) for z,w,d,x,y in a],c,b,n,**kw)
 lat('Leg',[(27,8,9,34,0),(43,13.3,13.6,34,0),(65,13.4,13.8,31,-3),(77,13.3,13.4,30,-4),(84,14,14.6,29,-5),(97,14.4,15,27,-4.2),(116,15.4,16.8,24,-2),(133,17,17,21,0),(142,14,14,20,0),(146,0,0,20,0)],m.skin if not imp else 'boot',div=2,t=lambda p,i:.34+.36*ss(42,73,p[2])-.34*ss(92,129,p[2]))
 if not girl:
  shorts='brown' if imp else 'navy';bt=91 if imp else 79
  lat('Shorts',[(bt,19,18.7,29,-4),(bt+1.3,24.4,24.1,29,-4),(bt+5,26.3,24.6,29,-4),(bt+15,25.8,24,27,-3),(118,23.7,24.8,24,-1),(137,20,22,20,0),(149,14,18,18,0),(153,12,18,18,0)],shorts,e=.82,div=2)
  if not imp:
   m.cuff('Shorts hem',(s*28,-4,85),(s*.1,0,-1),27,25,11,2.2,'navy',leg,24,e=.84,t=lambda p,i:.29+.24*ss(80,91,p[2]))
   for j,c in enumerate(['sapphire','deep']):
    m.badge('Pocket',[(32,111),(48,111),(44,140),(28,140)] if not j else [(37,117),(47,117),(44,139),(34,139)],lambda x,z,h:(x*s,-24-h-j*1.45+.1*(x-37),z),c,leg,3,1.1,.16)
 if girl:
  lat('Scrunched sock',[(38,15,15,34,0),(49,20.5,19,34,0),(56,21,18,33,-1),(60,19,18,33,-1),(65,22,20,32,-2),(70,21,19,31,-3),(73,19,18.6,31,-3),(82,20.3,19.1,30,-5),(86,18,17,30,-5)],'ivory',div=2,warp=lambda x,y,z,t:(x,y,z+1.7*sin(t+z*.114)),t=lambda p,i:.36+.37*ss(43,85,p[2])+.09*sin(p[2]*.38))
 # high-top boot or multi-panel sneaker
 sole='sole' if imp else 'lightpink' if girl else 'milk'
 col='boot' if imp else 'pink' if girl else 'denim';ed='gold' if imp else 'candy' if girl else 'sapphire'
 h=7.6 if imp else 13.3
 lat('Outsole',[(0,26.7,30.5,37,-13),(1,30,34,37,-13),(3.5,31.6,36,37,-13),(h-2,31.8,36.3,37,-13),(h,30.7,35.2,37,-13),(h+.5,29,33,37,-13)],sole,shoe,n=32,e=.66,t=lambda p,i:.19+.6*ss(0,h,p[2]))
 lat('Vamp',[(h-2,28,32,37,-13),(h+2,30,34.7,37,-13),(h+10,29.4,33,37,-12),(h+16,27,30,36,-10),(h+21,23.7,26,35,-7),(h+27,21,21,34,-2),(46,18.9,17,34,0),(51,16.5,15,34,-.7)],col,shoe,32,div=2,e=.78)
 if not imp:
  cap='ivory' if girl else 'milk'
  m.ball('Toe cap',(s*39,-32,15.4),(25.7,17.3,20),cap,shoe,28,14,.78,.89,warp=lambda x,y,z:(x,y,15.4+(z-15.4)*(.25 if z<15.4 else 1)),t=lambda p,i:.28+.57*ss(13,35,p[2]))
  m.ball('Tongue',(s*35,-17,39),(18,8,19.4),ed,shoe,18,10,.74,.52,rot=Matrix.Rotation(-.54,3,'X'))
  for j in range(2):
   m.tube('Velcro',[(s*(36+23*a),-35+8.7*a*a+j*8,34+9*j-5*a*a,4.6,3.45) for a in [-1,-.8,-.56,-.26,0,.26,.56,.8,1]],'lightpink' if girl else 'sapphire' if j==0 else 'denim',shoe,10,1,e=.55)
  m.ball('Heel badge',(s*62,-5,25),(2.85,10,9),ed,shoe,16,9,.62,.64)
 else:
  m.torus('Welt',lambda a:(s*(37+30*sp(cos(a),.73)),-13+34.3*sp(sin(a),.73),9.7),1.45,'leather',shoe,32,7)
  lat('Boot shaft',[(20,19,21,34,-2),(32,20,20.4,34,0),(43,19.1,18,34,-.3),(50,17.6,16.7,34,-.5),(58,15,14.5,34,-1.5)],'boot',foot)
 m.cuff('Ankle band',(s*34,-.5,54 if imp else 51.5),(-s*.09,-.08,1),25 if imp else 24,24 if imp else 22.5,20.5 if imp else 15.5,3.6,'gold' if imp else 'pink' if girl else 'denim',leg,28,e=.8)
 if not imp:
  m.ball('Ankle tab',(s*46,-17,52),(16,6,8),'lightpink' if girl else 'cyan',leg,18,10,.61,.44,rot=Matrix.Rotation(.28*s,3,'Z'))
def arms(m,s):
 girl=m.hero=='Stella';imp=m.hero=='Iskra';sd=side(s)
 A='UpperArm'+sd;F='Forearm'+sd;H='Hand'+sd
 def arm(p,i):return chain(p[2]-.28*(abs(p[0])-54),[(120,H),(128,F),(152,F),(186,A)])
 def tube(name,a,c,w=arm,n=18,div=2,**kw):m.tube(name,[(s*x,*rest) for x,*rest in a],c,w,n,div,**kw)
 tube('Arm',[(30,0,204,10),(38,.2,192,13.7),(47,.1,181,12.7),(52,-.4,172,12.2),(55,-1.4,166,12),(58,-3,160,12),(63,-6,150,11.7),(68,-9,139,10.4),(71,-11,131,10),(72,-12,126,7.5)],m.skin,t=lambda p,i:.36+.35*ss(138,158,p[2])-.37*ss(162,186,p[2]))
 sh='cream' if imp else 'lightpink' if girl else 'denim'
 tube('Sleeve',[(24,.3,207,6),(29,0,202,13),(36,0,195,15.5),(41,0,186,16),(46,-.5,179,18.2),(48.5,-.7,175,18.2),(50,-.7,173,16)],sh,A,n=22,div=2)
 m.cuff('Sleeve trim',(s*49.5,-.66,173.1),(s*22,-1,-32),20.55,20.55,7.2 if imp or girl else 12.4,1.6,('cream' if imp else 'ivory' if girl else 'milk'),A,n=24,t=lambda p,i:.23+.37*ss(159,181,p[2]))
 m.cuff('Wristband',(s*66,-8,145.5),(s*15,-9,-29),17.5 if imp else 19.1,16.2 if imp else 17.5,16 if imp else 19.7,4.3,'gold' if imp else 'lightpink' if girl else 'deep',F,24)
 if girl:
  m.cuff('Bracelet binding',(s*69.5,-10,139.5),(s*15,-9,-29),19.35,17.8,5.3,1.8,'candy',F,24)
 glove=not (girl or imp)
 hc='navy' if glove else m.skin
 m.ball('Palm',(s*74,-14.4,125.4),(15.6,12.6,17),hc,H,22,14,.9,.84,rot=Matrix.Rotation(s*.24,3,'Y'),t=lambda p,i:.28+.41*ss(108,129,p[2]))
 if glove:
  m.ball('Mitts',(s*75,-15,125.6),(17,14,15),'deep',H,22,12,.81,.67,rot=Matrix.Rotation(s*.24,3,'Y'))
  m.ball('Grip light',(s*87,-22,127),(5,8,9.6),'sapphire',H,16,10,.64,.53,rot=Matrix.Rotation(-s*.52,3,'Z'))
  m.ball('Inset',(s*89.5,-24,127),(3.6,6,6.6),'cyan',H,14,8,.54,.57,rot=Matrix.Rotation(-s*.52,3,'Z'))
 for j,(name,x,y) in enumerate([('Index',68.6,-19),('Middle',76,-18),('Pinky',83,-15)]):
  def finger(p,i):return chain(p[2],[(110,name+'.02'+sd),(116,name+'.01'+sd),(119,name+'.01'+sd),(124,H)])
  h=1.6 if j==2 else -.85 if j==1 else 0
  tube(name,[(x,y+3,125,3.5),(x,y+1,119,5),(x,y-.2,114+h,4.94),(x-.8,y-.65,109+h,4.6),(x-1.45,y+.25,106+h,3.25),(x-2,y+1,104.8+h,0)],m.skin,finger,12,2,t=lambda p,i:.32+.29*ss(106,119,p[2]))
 def thumb(p,i):return chain(p[2],[(117,'Thumb.02'+sd),(125,'Thumb.01'+sd),(132,H)])
 tube('Thumb',[(68,-16,132,3),(64,-20,128,6.65),(61.5,-23,123,6.4),(61,-24,118.5,5.8),(62,-24,115,4.8),(63,-24,112.6,0)],m.skin,thumb,14,2,t=lambda p,i:.38+.28*ss(113,127,p[2]))
def jacket(m,imp):
 # Thick curved cardigan with front opening, contrasting piping and hem
 def base(z):
  return 38+4*ss(150,189,z)-12*ss(193,215,z)+5*ss(163,134,z),28+3*ss(154,190,z)-9*ss(193,215,z)
 def point(t,u,off=0):
  z=138+73*u
  front=cos(t)
  h=z+u*4*front+ss(.28,0,u)*3*cos(t*2)
  x,y=base(z);return ((x+off)*sin(t),-(y+off)*cos(t),h)
 opening=lambda u:.38+.28*u+.11*cos(u*pi*2)
 def panel(fn,c,n,v=10):
  rows=[]
  for j in range(v+1):
   u=j/v
   ring=[fn(i/n,u,.0) for i in range(n+1)]+[fn(i/n,u,-2.4) for i in range(n,-1,-1)]
   rows.append(ring)
  m.rings('Jacket',rows,c,torso,t=lambda p,i:.21+.65*ss(135,201,p[2]))
 panel(lambda q,u,d:point(mix(opening(u),tau-opening(u),q),u,d),'brown' if imp else 'denim',44)
 trim='gold' if imp else 'milk'
 panel(lambda q,u,d:point(mix(opening(u*.164)-.23,tau-opening(u*.164)+.23,q),u*.164-.029,3.1+d),trim,48,4)
 for s in (-1,1):
  panel(lambda q,u,d:point(s*(opening(u)-.27+.31*q),u,2.5+d),trim,5)
  if not imp:
   panel(lambda q,u,d:point(s*(.53+.31*q),u*.26,2.8+d),'milk',6,4)
 # rolled collar and fold lines
def dress(m):
 girl=m.hero=='Stella';imp=m.hero=='Iskra'
 for s in (-1,1):legs(m,s);arms(m,s)
 m.lathe('Neck',[(198,14,13),(204,15.5,14),(222,14,12.8),(236,15,14),(247,19,18)],m.skin,lambda p,i:chain(p[2],[(206,'Chest'),(218,'Neck'),(232,'Head')]),n=24,div=2)
 m.lathe('Yoke',[(130,0,0),(133,27,19),(141,34,23),(156,28,19)] if girl else [(111,0,0),(116,19,15),(124,32,22),(138,39,25),(150,34,23),(156,29,19)],'brown' if imp else 'wine' if girl else 'navy',torso,32,2)
 m.lathe('Shirt',[(143 if not girl else 183,31,21),(151 if not girl else 186,34,24),(172 if not girl else 194,34.2,25),(190 if not girl else 202,35,26),(204 if not girl else 210,30,23),(214,21,18),(217,13,14)],'leather' if imp else 'lightpink' if girl else 'navy',torso,36,2)
 if girl:
  # A single continuous flared hem with 14 pressed pleats.
  def pleat(p,i):
   x,y,z=p;f=ss(178,135,z);r=ss(-27,27,x)
   return {k:v for k,v in {'Spine':(1-f)*.52,'Hips':(1-f)*.48,'Skirt.L':r*f,'Skirt.R':(1-r)*f}.items() if v>0}
  def pleatwarp(x,y,z,t):
   a=14*t;g=(.7*cos(a)+.24*sin(2*a)+.1*cos(3*a))*(.99-.75*ss(130,187,z))
   return x*(1+.045*g),y*(1+.055*g),z-.78*g
  m.lathe('Pleats',[(135,49,36),(130,52,39),(128,55,40.8),(129,56.5,42),(133,55.8,41.2),(142,51.4,38.6),(156,43,33),(174,33.4,26),(185,30,23.4)],'skirt',pleat,112,1,warp=pleatwarp,t=lambda p,i:.19+.43*ss(124,153,p[2])-.17*ss(151,175,p[2])+.056*cos(i*tau/8))
  m.lathe('Waistband',[(174,32,26),(175,34,27),(184,34,26.4),(186,32,25)],'wine',torso,32)
  m.badge('Belt keeper',[(-7,175),(7,175),(7,184),(-7,184)],lambda x,z,h:(x,-26-h,z),'candy',torso,2.6,.67,.13)
  m.lathe('Blouse',[(184,33.6,25.6),(187,36,26.8),(195,34.9,26.6),(206,32,24.3),(215,21,19),(218,14,18)],'lightpink',torso,36,2)
  star(m,0,-27.8,201,18.1,'pink',torso,.04)
  for s in (-1,1):
   m.badge('Peter Pan collar',[(0,219),(11.2,210),(28,220),(16,226)],lambda x,z,h:(s*x,-23.8-h+.013*x*x+.38*(z-219),z),'ivory','Chest',4.9,1.8,.18)
  m.lathe('Ribbon',[(212,22,18),(218,24,18.8),(226,19,16),(228,14,13.7)],'ivory','Chest',32,2)
 else:
  jacket(m,imp)
  if imp:
   m.lathe('Belt',[(136,35,25.8),(140,37,27.8),(152,37,27.2),(154,36,26)],'boot',torso,36)
   m.badge('Buckle inset',[(0,127),(19,146),(0,165),(-19,146)],lambda x,z,h:(x,-29-h,z),'leather',torso,3.9,1.1,.09)
   m.torus('Gold buckle',lambda t:(16.7*sp(cos(t),.97)*abs(cos(t)),-34,146+16.7*sp(sin(t),.97)*abs(sin(t))),4.3,'gold',torso,32,9)
   m.badge('Enamel',[(0,137),(9,146),(0,155),(-9,146)],lambda x,z,h:(x,-33.3-h,z),'scarf',torso,1.85,.76,.1,t=.96)
   # pointed double-layer scarf, back knot and trailing tails
   m.lathe('Bandana',[(195,34,34),(197,35.6,35.4),(207,36.5,35.7),(218,32,28.5),(223,28,26),(225,25,22)],'scarf','Chest',48,2,warp=lambda x,y,z,t:(x,y,z-19*max(0,1-abs(x)/34)*max(0,-sin(t))*(1-ss(196,222,z))),t=lambda p,i:.23+.53*ss(177,219,p[2]))
   m.lathe('Fold',[(206,34,33.5),(209,37.6,36.8),(215,36,32),(224,31,27),(226,28,24)],'scarf','Chest',48,2,warp=lambda x,y,z,t:(x,y,z+8*max(0,sin(t+.13))),t=lambda p,i:.36+.42*ss(198,226,p[2]))
   m.ball('Knot',(1,32,213),(14,12,12),'scarf','Chest',16,10)
   for s in (-1,1):
    m.tube('Scarf end',[(0,29,216,6,4),(s*7,44,206,10,4.5),(s*9,54,190,8,4),(s*6,66,171 if s<0 else 186,0,0)],'scarf','Chest',12,3)
   tail(m)
  else:
   m.badge('Lightning',[(1,200),(-10,177),(-1,177),(-3.5,162),(12,185),(2,185),(7,200)],lambda x,z,h:(x,-26-h+.009*x*x,z),'sapphire',torso,2.9,.78,.08)
   m.ball('Hood',(0,29,196),(41,27,25),'sapphire','Hood',28,16,.91,.84,warp=lambda x,y,z:(x,y,z-11*(1-x*x/1600)*ss(203,170,z)))
   for s in (-1,1):
    m.tube('Folded collar',[(s*12,-32,193,.14,.14),(s*20,-29,205,8,9),(s*34,-16,214,11,12),(s*39,8,217,13,10),(s*28,33,213,13,12),(s*11,43,208,12,11),(0,44,205,10,10)],'sapphire','Chest',18,3,axis=(0,0,1))
   m.tube('Hood rim',[(42*sin(t),19+25*cos(t),210-8*cos(t),8) for t in [-1.55+3.1*i/20 for i in range(21)]],'cyan','Hood',12,1)
def tail(m):
 centers=[(0,17,133,7.5),(0,50,108,7.2),(9,87,95,6.4),(26,118,99,5.5),(51,139,120,5),(75,147,135,4.8)]
 path=sample(centers,5)
 def tailw(p,i):
  t=i//16/5+.5;j=max(1,min(5,int(t)))
  return 'Tail.05' if j==5 else wt('Tail.%02d'%j,'Tail.%02d'%(j+1),t-j)
 m.tube('Tail',path,'scarf',tailw,16,1,axis=(1,0,0),t=lambda p,i:.17+.67*i/(len(path)*16))
 m.badge('Spade',[(48,146),(98,154),(79,112),(71,130)],lambda x,z,h:(x,151-h+.18*(x-73),z),'red2','Tail.05',10,3.7,.08,t=lambda p,i:.22+.51*ss(116,155,p[2]))
