"""KROKHI • pose and animation library in Blender (+Z up, forward -Y).
The armature builder uses the bone_table / make_armature pattern from FoxToy.
Coordinates are authored in reference pixels, converted only when binding.
"""
import bpy
from mathutils import Vector as V, Quaternion as Q, Matrix
from math import tau, pi, sin, cos, radians, sqrt, atan2

U = .00625
SIDES = ((1, '.L'), (-1, '.R'))
FINGERS = ('Thumb', 'Index', 'Middle', 'Pinky')
DURATIONS = dict(Idle=72, Run=24, Jump=30, Carry=72, Solder=36)

def bone_table(hero):
    assert hero in {'Iskra','Volt','Stella'}
    rows = []
    def row(name, par, a, b, deform=True, normal=None):
        rows.append((name,par,V(a),V(b),deform,normal))
    def chain(root,names,pts):
        for name,p,q in zip(names,pts,pts[1:]):
            row(name,root,p,q)
            root = name
    row('Root',None,(0,0,0),(0,0,27),False)
    chain('Root',('Hips','Spine','Chest','Neck','Head'),
          [(0,0,z) for z in (127,148,184,210,230,345)])
    row('Hair.Front','Head',(0,-64,355),(0,-74,294))
    if hero=='Iskra':
        chain('Hips',['Tail.%02d'%j for j in range(1,6)],
              ((0,17,133),(0,50,108),(9,87,95),(26,118,99),(51,139,120),(87,149,143)))
    if hero=='Volt':
        row('Hood','Chest',(0,25,208),(0,44,175))
    for s,u in SIDES:
        def p(x,y,z):
            return V((s*x,y,z))
        def link(n,par,a,b,deform=True,normal=None):
            row(n+u,par,a,b,deform,normal)
        def hinge(n1,n2,par,a,b,c):
            # Align local X with the bend plane pole. Blender's IK then
            # evaluates with zero pole offset even on the mirrored limbs.
            normal=(b-a).cross(c-a).normalized()
            link(n1,par,a,b,True,normal)
            link(n2,n1+u,b,c,True,normal)
        link('Brow','Head',p(32,-58,302),p(32,-58,314))
        link('Eye','Head',p(30,-55,271),p(30,-77,271))
        if hero=='Stella':
            link('Hair','Head',p(52,36,289),p(69,48,218))
            link('HairTip','Hair'+u,p(69,48,218),p(79,46,160))
            link('Skirt','Hips',p(18,0,178),p(32,0,130))
        if hero=='Iskra':
            link('Earring','Head',p(69,-13,242),p(69,-13,220))
        link('Clavicle','Chest',p(8,0,203),p(32,0,200))
        hinge('UpperArm','Forearm','Clavicle'+u,p(32,0,200),p(54,-1,168),p(69,-10,139))
        link('Hand','Forearm'+u,p(69,-10,139),p(75,-15,113))
        link('Grip','Hand'+u,p(69,-16,124),p(69,-16,114),False)
        for dig,(x,y,z),b,c in (
                ('Thumb',(64,-16,130),(61,-22,121),(61,-23,114)),
                ('Index',(69,-19,121),(69,-20,113),(69,-22,106)),
                ('Middle',(76,-18,121),(76,-19,113),(76,-21,106)),
                ('Pinky',(83,-15,122),(83,-16,113),(83,-18,106))):
            link(dig+'.01','Hand'+u,p(x,y,z),p(*b))
            link(dig+'.02',dig+'.01'+u,p(*b),p(*c))
        hinge('Thigh','Shin','Hips',p(21,0,132),p(29,-5,83),p(34,0,39))
        link('Foot','Shin'+u,p(34,0,39),p(34,-21,15))
        link('Toe','Foot'+u,p(34,-21,15),p(34,-42,15))
    return rows

def _activate(arm,mode):
    if bpy.context.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode=mode)

def create(hero):
    data=bpy.data.armatures.new(hero+' · Character')
    arm=bpy.data.objects.new(hero+' Rig',data)
    bpy.context.collection.objects.link(arm)
    _activate(arm,'EDIT')
    made={}
    for name,par,a,b,deform,normal in bone_table(hero):
        eb=data.edit_bones.new(name)
        eb.head=a*U
        eb.tail=b*U
        eb.use_deform=deform
        if par:
            eb.parent=made[par]
            eb.use_connect=(eb.head-eb.parent.tail).length<1e-6 and name not in {'Head','Neck'}
        if normal is not None:
            eb.align_roll(normal)
        made[name]=eb
    bpy.ops.object.mode_set(mode='OBJECT')
    data.display_type='OCTAHEDRAL'
    for pb in arm.pose.bones:
        pb.rotation_mode='QUATERNION'
    return arm

def _e(x=0,y=0,z=0):
    return Q((0,0,1), radians(z)) @ Q((0,1,0), radians(y)) @ Q((1,0,0), radians(x))

def _path(t, keys):
    """Centripetal-time Hermite interpolation through authored poses."""
    i=0
    while i+1<len(keys)-1 and keys[i+1][0]<t:
        i+=1
    a,b=keys[i:i+2]
    p=keys[max(i-1,0)]
    c=keys[min(i+2,len(keys)-1)]
    dt=b[0]-a[0]
    u=min(1,max(0,(t-a[0])/dt))
    k=u*u*(3-2*u)
    return tuple(A*(1-k)+B*k + (B-P)*dt/(b[0]-p[0])*u*(u-1)**2 +
                 (C-A)*dt/(c[0]-a[0])*u*u*(u-1)
                 for P,A,B,C in zip(p[1:],a[1:],b[1:],c[1:]))

def _bend(a,b,c,start,end,pole):
    # Cosine-rule solve strictly preserves both rest lengths, no stretch.
    l1,l2=(b-a).length,(c-b).length
    d=end-start
    n=max(abs(l1-l2)+.001,min(d.length,l1+l2-.03))
    d.normalize()
    x=(l1*l1-l2*l2+n*n)/(2*n)
    y=sqrt(max(0,l1*l1-x*x))
    p=(pole-d*pole.dot(d)).normalized()
    inner=x*d+y*p
    outer=n*d-inner
    return (b-a).rotation_difference(inner),(c-b).rotation_difference(outer)

class Pose:
    def __init__(self,arm):
        self.bind={b.name:b.head_local/U for b in arm.data.bones}
        self.ref={b.name:b.matrix_local.to_quaternion().normalized() for b in arm.data.bones}
        self.parent={b.name:b.parent.name if b.parent else None for b in arm.data.bones}
    def start(self):
        self.keys={}
        self.shift={}
        self.pos={}
        self.abs={}
        self.set('Root')
    def set(self,name,q=None,delta=None):
        par=self.parent[name]
        if par is None:
            rot=Q()
            at=self.bind[name]
        else:
            rot=self.abs[par]
            at=self.pos[par]+rot@(self.bind[name]-self.bind[par])
        ref=self.ref[name]
        if q is not None:
            self.keys[name]=(ref.inverted()@rot.inverted()@q@ref).normalized()
        if delta is not None:
            at=at+delta
            self.shift[name]=ref.inverted()@rot.inverted()@(delta*U)
        self.abs[name]=rot if q is None else q
        self.pos[name]=at
    def at(self,name):
        par=self.parent[name]
        return self.pos[par]+self.abs[par]@(self.bind[name]-self.bind[par])
    def ik(self,n1,n2,n3,suffix,target,pole):
        a,b,c=(n+suffix for n in (n1,n2,n3))
        qa,qb=_bend(self.bind[a],self.bind[b],self.bind[c],self.at(a),target,V(pole))
        self.set(a,qa)
        self.set(b,qb)

_RUN=(
    (-.06,-39,5,-6), (0,-30,0,0), (.13,-6,0,0), (.245,16,0,0),
    (.30,27,0,5), (.375,42,1,21), (.46,51,4,37), (.535,45,7,40),
    (.63,24,11,28), (.735,-9,14,11), (.82,-34,14,-4),
    (.89,-42,10,-9), (.94,-39,5,-6), (1,-30,0,0), (1.13,-6,0,0))
_JUMP=(
    (0,0,0,0, 0,0,0, 0,0,0),
    (.034,-1.8,3,-4, 0,0,0, 0,0,0),
    (.13,-16,12,-12, 0,0,0, 0,0,0),
    (.225,-7,7,14, -8,4,3, 13,3,8),
    (.335,0,0,25, -22,22,-9, 26,18,22),
    (.49,-2,-2,29, -27,31,-11, 34,28,29),
    (.62,-1,1,26, -20,25,-6, 28,19,22),
    (.78,-1,5,14, -8,3,2, 12,5,6),
    (.825,-5,9,-3, -2,0,0, 1,0,0),
    (.884,-15,13,-12, 0,0,0, 0,0,0),
    (.933,-7,6,-7, 0,0,0, 0,0,0),
    (.966,-1.6,2,-3, 0,0,0, 0,0,0),
    (1,0,0,0, 0,0,0, 0,0,0))

def sample(p,hero,clip,t):
    p.start()
    phase=t*tau
    run=clip=='Run'
    jump=clip=='Jump'
    carry=clip=='Carry'
    solder=clip=='Solder'
    breath=sin(phase)
    dx=1.35*breath
    dz=-1+breath
    yaw,bank,twist=0,.55*breath,2.2*breath
    lean=1+.8*cos(phase)
    glance=3.4*sin(phase-.5)
    air=0
    if run:
        w=sin(phase*2)
        dx=3*sin(phase+.6)
        dz=-9-9.1*w
        yaw=-6*cos(phase+.6)
        twist=8*cos(phase+.6)
        bank=2*sin(phase-.35)
        lean=10+1.6*w
        glance=twist*.14
    if jump:
        dz,lean,air,*step=_path(t,_JUMP)
        yaw=-5.0*breath
        twist=3*breath
        glance=0
    if carry:
        lean=11+.45*breath
        twist,glance=0,1.1*breath
        bank=0
        dz=-5+breath
    if solder:
        lean=18+1.8*breath
        dz=-15+1.7*breath
        twist=6+1.45*breath
        bank=-4
        dx=-5
        glance=-7
    p.set('Hips',_e(0,0,yaw),V((dx,0,dz)))
    p.set('Spine',_e(lean*.54,bank*.5,twist*.25))
    p.set('Chest',_e(lean,bank,twist))
    lookdown=3+lean*.15 if carry else 10+lean*.1 if solder else lean*.29-5*breath if jump else lean*.28
    p.set('Neck',_e(.55*(lean+lookdown),bank*.6,glance))
    p.set('Head',_e(lookdown,-bank*.77,glance))
    motion=sin(2*phase-.78) if run else sin(phase-.4)
    p.set('Hair.Front',p.abs['Head']@_e(-.38+.62*motion,0,.32*breath))
    if hero=='Volt':
        p.set('Hood',p.abs['Chest']@_e((4+3*motion) if run else 1.7*motion))
    if hero=='Iskra':
        for j in range(1,6):
            nm='Tail.%02d'%j
            wave=sin(phase-j*.49)
            lift=(3.9*sin(2*phase-j*.30) if run else 2.6*wave)+air*.14
            p.set(nm,p.abs[p.parent[nm]]@_e(lift,0,(-5 if run else -4.5)*wave))

    for s,u in SIDES:
        sy,lift,pitch=0,0,0
        if run:
            sy,lift,pitch=_path((t+(.5 if s<0 else 0))%1.0,_RUN)
            if .001<(t+(.5 if s<0 else 0))%1.0<.245:
                pitch,lift=0,0
        if jump:
            sy,lift,pitch=step[:3] if s>0 else step[3:]
        # Exact support height for the full sole envelope.
        ang=radians(pitch)
        ankle=39*cos(ang)+(50 if pitch>0 else -23)*sin(ang)+max(0,lift)
        goal=V((s*34,sy,ankle))
        p.ik('Thigh','Shin','Foot',u,goal,(.23*s,-1,0))
        p.set('Foot'+u,_e(pitch))
        p.set('Toe'+u,_e(pitch))
        if hero=='Stella':
            # Some motion transfers to the pleats, the rest flares at the hem.
            h=p.abs['Hips']
            skirt=h.slerp(p.abs['Thigh'+u],.27)
            p.set('Skirt'+u,skirt@_e(0,-s*(1.4+(.9*motion if run else 0)),0))
            p.set('Hair'+u,p.abs['Head']@_e((4 if run else 1)+motion*1.6,1.6*breath,1.2*breath))
            p.set('HairTip'+u,p.abs['Hair'+u]@_e(1.6*sin(phase-.9),2.2*sin(phase-.72),0))
        if hero=='Iskra':
            p.set('Earring'+u,_e(.5*lean-3*motion,1.2*breath,glance))
        swing=cos(phase+.55)*s
        reach=carry or (solder and s<0)
        clav=(p.abs['Chest']@_e(0,-s*(.55*breath+(air*.35 if jump else 0)),
                -s*(16 if reach else -6*swing if run else 0)))
        p.set('Clavicle'+u,clav)
        if reach:
            if carry:
                wrist=V((s*55,-75,164+breath))
                hand=_e(-69,-s*3,-s*7)
            else:
                wrist=V((-42+4.5*breath,-65-3*motion,137+3.2*cos(phase*2)))
                hand=_e(-33,0,12)
            p.ik('UpperArm','Forearm','Hand',u,wrist,(s*.95,.17,-.63))
        else:
            upper_x=4+1.6*breath
            lower_x=-4+3*breath
            open_y=0
            if run:
                upper_x=13+38*swing
                lower_x=-30+41*swing
                open_y=1
            if jump:
                upper_x=8*breath*s-11
                lower_x=upper_x-9
                open_y=max(0,air)*1.35
            if solder:
                upper_x=8
                lower_x=-25
                open_y=9
            # The flared pleats need room for the wide terry cuffs.
            if hero=='Stella': open_y+=8
            p.set('UpperArm'+u,_e(upper_x,-s*open_y))
            p.set('Forearm'+u,_e(lower_x,-s*open_y))
            hand=_e(lower_x*.87,-s*open_y)
        p.set('Hand'+u,hand)
        grasp=1 if reach else .77 if run else 0 if jump else .24+.09*breath
        for j,dig in enumerate(FINGERS):
            base=dig+'.01'+u
            tip=dig+'.02'+u
            flex=grasp*(9 if not j else 14+j*2)
            p.set(base,hand@_e(-flex,s*(7*grasp if not j else 0),0))
            p.set(tip,p.abs[base]@_e(-flex))

def _curve(bag,path,i,data):
    fc=bag.fcurves.new(path,index=i)
    fc.keyframe_points.add(len(data))
    fc.keyframe_points.foreach_set('co',[v for j,x in enumerate(data,1) for v in (j,x)])
    for k in fc.keyframe_points:
        k.interpolation='LINEAR'
    fc.update()

def animate(arm,hero):
    scene=bpy.context.scene
    scene.render.fps=30
    scene.render.fps_base=1
    scene.frame_start=1
    scene.frame_end=73
    p=Pose(arm)
    actions={}
    for name,duration in DURATIONS.items():
        a=bpy.data.actions.new(name)
        a.use_fake_user=True
        a.use_cyclic=name!='Jump'
        slot=a.slots.new('OBJECT',arm.name)
        bag=a.layers.new('Animation').strips.new(type='KEYFRAME').channelbag(slot,ensure=True)
        keys={}
        for j in range(duration+1):
            t=0 if (a.use_cyclic and j==duration) else j/duration
            sample(p,hero,name,t)
            for bone,q in p.keys.items():
                track=keys.setdefault((bone,'rotation_quaternion'),[])
                if track and q.dot(track[-1])<0: q.negate()
                track.append(q)
            for bone,v in p.shift.items():
                keys.setdefault((bone,'location'),[]).append(v)
        for (bone,prop),values in keys.items():
            path=arm.pose.bones[bone].path_from_id(prop)
            for i,nums in enumerate(zip(*values)):
                _curve(bag,path,i,nums)
        actions[name]=a
    arm.animation_data_create().action=None
    for pb in arm.pose.bones:
        pb.matrix_basis=Matrix.Identity(4)
    bpy.context.view_layer.update()
    return actions

def _target_bones(arm):
    _activate(arm,'EDIT')
    b=arm.data.edit_bones
    for s,u in SIDES:
        for hi,lo,end,pole in (('UpperArm','Forearm','Hand','Elbow'), ('Thigh','Shin','Foot','Knee')):
            a,m,c=b[hi+u],b[lo+u],b[end+u]
            ik=b.new('IK.'+end+u)
            ik.use_deform=False
            ik.parent=b['Root']
            ik.head=c.head.copy()
            ik.tail=c.tail.copy()
            ik.roll=c.roll
            axis=(c.head-a.head).normalized()
            bend=m.head-a.head
            n=(bend-axis*bend.dot(axis)).normalized()
            pt=b.new('Pole.'+pole+u)
            pt.use_deform=False
            pt.parent=b['Root']
            pt.head=m.head+n*(89*U)
            pt.tail=pt.head+V((0,0,14*U))
        curl=b.new('Curl'+u)
        curl.use_deform=False
        curl.parent=b['Hand'+u]
        curl.head=V((s*99,-15,118))*U
        curl.tail=curl.head+V((0,0,-17*U))
    bpy.ops.object.mode_set(mode='OBJECT')

def _control_constraints(arm):
    bones=arm.pose.bones
    for s,u in SIDES:
        for lo,end,pole in (('Forearm','Hand','Elbow'),('Shin','Foot','Knee')):
            goal=bones['IK.'+end+u]
            goal['IK']=0.0
            goal.id_properties_ui('IK').update(min=0.,max=1.,soft_min=0.,soft_max=1.,
                default=0.,description='0 = FK • 1 = IK. Animate this value to blend between modes.')
            c=bones[lo+u].constraints.new('IK')
            c.name='Two-link IK • '+end+u
            c.target=arm
            c.subtarget=goal.name
            c.pole_target=arm
            c.pole_subtarget='Pole.'+pole+u
            c.chain_count=2
            c.use_stretch=False
            c.iterations=128
            c.pole_angle=0
            r=bones[end+u].constraints.new('COPY_ROTATION')
            r.name='Orient • '+end+u
            r.target=arm
            r.subtarget=goal.name
            r.owner_space=r.target_space='POSE'
            for link in (c,r):
                link.influence=0.
                drv=link.driver_add('influence').driver
                drv.type='AVERAGE'
                var=drv.variables.new()
                var.type='SINGLE_PROP'
                var.name='ik_blend'
                var.targets[0].id=arm
                var.targets[0].data_path=goal.path_from_id()+'["IK"]'
        curl=bones['Curl'+u]
        curl.rotation_mode='XYZ'
        curl.lock_rotation=(False,True,True)
        for dig in FINGERS:
            for seg in ('01','02'):
                p=bones[dig+'.'+seg+u]
                r=p.constraints.new('COPY_ROTATION')
                r.name='Curl • additive'
                r.target=arm
                r.subtarget=curl.name
                r.owner_space=r.target_space='LOCAL'
                r.use_y=r.use_z=False
                r.mix_mode='AFTER'
                r.influence=.38 if dig=='Thumb' else (.78 if seg=='01' else 1)
        c=curl.constraints.new('LIMIT_ROTATION')
        c.owner_space='LOCAL'
        c.use_limit_x=True
        c.min_x=radians(-53)
        c.max_x=radians(12)
        c.use_transform_limit=True

def _widget(arm,pb):
    """Wireframe widgets generated in character coordinates then stored in bone space."""
    name=pb.name
    n=name.split('.')[0]
    side=-1 if name.endswith('.R') else 1
    L=pb.bone.length/U
    inv=pb.bone.matrix_local.to_3x3().inverted()
    verts,edges=[],[]
    def path(points,closed=True,local=False):
        start=len(verts)
        for i,pos in enumerate(points):
            pos=V(pos) if local else inv@V(pos)
            verts.append(pos*U)
            if i: edges.append((len(verts)-2,len(verts)-1))
        if closed: edges.append((len(verts)-1,start))
    def ring(rx,ry,z=0,k=32):
        path([(rx*cos(tau*j/k),ry*sin(tau*j/k),z) for j in range(k)])
    def oval(rx,rz,z=0,y=0,k=24):
        path([(rx*cos(tau*j/k),y,z+rz*sin(tau*j/k)) for j in range(k)])
    def limb(w):
        for axis in [(1,0,0),(0,0,1)]:
            pts=[(-.72*w,.08*L),(-w,.2*L),(-.74*w,.76*L),
                 (-.50*w,.88*L),(.50*w,.88*L),(.74*w,.76*L),(w,.2*L),(.72*w,.08*L)]
            path([(x*axis[0],y,x*axis[2]) for x,y in pts],local=True)
    def box(hw,fwd,bwd,lo,hi,r=4):
        pts=[(-hw+r,fwd),(hw-r,fwd),(hw,fwd+r),(hw,bwd-r),
             (hw-r,bwd),(-hw+r,bwd),(-hw,bwd-r),(-hw,fwd+r)]
        for z in (lo,hi): path([(x,y,z) for x,y in pts])
        for i in (0,1,4,5):
            x,y=pts[i]
            path([(x,y,lo),(x,y,hi)],False)
    if n=='Root':
        ring(102,85)
        path([(-17,-82,0),(0,-105,0),(17,-82,0),(0,-89,0)])
        for d in [-1,1]: path([(d*101,-7,0),(d*114,0,0),(d*101,7,0)],False)
    elif n in {'Hips','Spine','Chest','Neck'}:
        rx,ry,z={'Hips':(50,39,3),'Spine':(46,34,8),'Chest':(48,34,5),'Neck':(26,21,8)}[n]
        ring(rx,ry,z)
        path([(-6,-ry,z),(0,-ry-7,z),(6,-ry,z)],False)
    elif n=='Head':
        ring(105,96,86)
        path([(-80,-62,111),(0,-82,179),(80,-62,111)],False)
    elif n=='Brow':
        path([(-13,-14,-1),(-7,-14,5),(9,-14,5),(13,-14,-1)])
    elif n=='Eye':
        oval(18,22,y=-21)
    elif n=='IK':
        if name.startswith('IK.Hand'):
            box(23,-28,16,-32,5)
        else:
            box(36,-54,27,-39,-26,7)
            path([(-10,-54,-39),(0,-62,-39),(10,-54,-39)],False)
    elif n=='Pole':
        oval(11,11,k=4)
        ring(11,11,k=4)
        path([(0,10,0),(0,0,10),(0,-10,0),(0,0,-10)])
    elif n=='Curl':
        oval(8,10)
        path([(0,-8,1),(0,-12,-5),(0,-5,-4)],False)
        path([(0,8,-5),(0,7,2),(0,0,6),(0,-6,3),(0,-8,0)],False)
    elif n=='Foot':
        ring(28,25,-19)
    elif n=='Toe':
        path([(-24,-3,-4),(-17,-24,-4),(17,-24,-4),(24,-3,-4)])
    elif n=='Tail':
        for y in [.15*L]:
            path([(9*cos(tau*i/16),y,9*sin(tau*i/16)) for i in range(16)],local=True)
        path([(0,.15*L,0),(0,.9*L,0)],False,True)
    elif n=='Hand':
        oval(14,14,-11,-6)
        ring(14,13,-11)
    elif n in FINGERS:
        limb(2.8)
    elif n=='Skirt':
        limb(19)
    else:
        limb(min(12,L*.23))
    mesh=bpy.data.meshes.new('WGT.'+name)
    mesh.from_pydata(verts,edges,[])
    mesh.update()
    obj=bpy.data.objects.new('WGT.'+name,mesh)
    obj.hide_render=True
    pb.custom_shape=obj
    pb.use_custom_shape_bone_size=False
    pb.custom_shape_wire_width=1.5 if n in {'IK','Root','Head'} else 1.1

def controls(arm,hero):
    """Add the artist-only layer after game export. No scripts or add-ons needed."""
    if arm.pose.bones.get('IK.Foot.L') is not None: return arm
    _target_bones(arm)
    _control_constraints(arm)
    groups={k:arm.data.collections.new(k) for k in
            ('Body','Limbs • FK','Targets • IK','Hands','Fingers','Face','Secondary','Sockets')}
    for pb in arm.pose.bones:
        n=pb.name.split('.')[0]
        group='Secondary'
        if n in {'Root','Hips','Spine','Chest','Neck','Head'}: group='Body'
        if n in {'Clavicle','UpperArm','Forearm','Thigh','Shin','Foot','Toe'}: group='Limbs • FK'
        if n in {'Hand','Curl'}: group='Hands'
        if n in FINGERS: group='Fingers'
        if n in {'Brow','Eye'}: group='Face'
        if n=='Grip': group='Sockets'
        if n in {'IK','Pole'}: group='Targets • IK'
        for c in list(pb.bone.collections): c.unassign(pb.bone)
        groups[group].assign(pb.bone)
        pb.lock_scale=(True,)*3
        if n not in {'Root','Hips','IK','Pole','Eye','Brow'}:
            pb.lock_location=(True,)*3
        if n=='Pole':
            pb.lock_rotation=(True,)*3
            pb.lock_rotation_w=True
        normal=(.98,.69,.17)
        if pb.name.endswith('.R'): normal=(1.0,.31,.25)
        if pb.name.endswith('.L'): normal=(.18,.70,1.)
        if group=='Secondary': normal=(.69,.45,.99)
        if group=='Targets • IK': normal=(.15,.94,.61)
        if n=='Grip':
            pb.bone.hide_select=True
            continue
        pb.bone.color.palette='CUSTOM'
        pb.bone.color.custom.normal=normal
        pb.bone.color.custom.select=(1.,.90,.56)
        pb.bone.color.custom.active=(1.,1.,1.)
        _widget(arm,pb)
    for c in ('Fingers','Sockets','Targets • IK'):
        groups[c].is_visible=False
    arm.show_in_front=True
    arm.data.show_bone_custom_shapes=True
    arm.data.show_bone_colors=True
    arm.data.show_names=False
    arm.data.show_axes=False
    arm['Character']=hero
    arm['Controls']='Targets • IK → IK.Hand or IK.Foot → Custom Properties → IK. Curl → Local X.'
    bpy.context.view_layer.update()
    return arm
