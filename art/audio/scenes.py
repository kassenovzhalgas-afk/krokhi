"""Picture-synced stingers plus loopable stereo room and miniature power-supply beds."""
from studio import *
from cinema import hit, rush, whirr, ring, scatter, finish
R=np.random.default_rng(3299)

def beds():
    for name,d in [('ambience_room',24),('ambience_pcb',14),('villain_drone',8)]:
        b=new(d)
        t=grid(d)
        for i,p in enumerate([-.72,.72]):
            if name=='ambience_room':
                x=air(R,t,109,481)+.22*air(R,t,710,3100)
                x*=.14+.052*pulse((2+i)/d,t)+.055*np.sin(tau*6*t/d+.45*i)
                for j in [0,1.17,7.7,8.72,17.3,17.84,18.63]:
                    for k in range(3):
                        u=grid(.113)
                        y=pulse((3130+323*i)*(1+.025*np.sin(tau*9*u)),u)
                        mix(b,j+k*.114+i*.26,y*env(u,.034,.064),.014,p)
                # Window past the train set, distant clockwork.
                for j in range(12):
                    ring(b,j*2+.03*i,731+116*i,.038,p,.11)
                x+=.042*pulse(110+i/d,t)
            elif name=='ambience_pcb':
                x=.16*pulse(147+2*i/d,t)+.072*pulse(294+3*i/d,t)+.035*pulse(440+i/d,t)
                x+=.087*air(R,t,220,1600)*(.9+.14*pulse(9/d,t))
                for j in range(9):
                    whirr(b,j*1.57+.04*i,.078,440,588,.027,p,.1)
            else:
                x=.42*pulse(61.75+i/d,t)+.23*pulse(123.5+3*i/d,t)+.14*pulse(185+i/d,t)
                x+=.11*air(R,t,140,800)
                x*=.76+.14*pulse(6/d,t)+.08*pulse(17/d,t)
                scatter(b,.04+i*4,3,33,.048)
            # Circular equal power overlap only for the unpitched bed, away from the seam.
            n=round(.30*SR)
            u=np.linspace(0,np.pi/2,n)
            x[-n:]*=np.cos(u)
            x[:n]*=np.sin(u)
            # Bridge the joint with a continuous strip of the same texture.
            joint=x[len(x)//2:len(x)//2+2*n]*np.sin(np.linspace(0,np.pi,2*n))
            x[-n:]+=joint[:n]
            x[:n]+=joint[n:]
            mix(b,d*.38*i,x,1,p)
        export(name,space(b,1.2,.18,True),-21.5,loop=True,ogg=True)

def score_hits():
    # A new downbeat is triggered with each camera shot, so repaired objects can
    # be omitted without a fixed-time soundtrack drifting out of sync.
    for i,m in enumerate([35,38,42,46,47,50,54,58,59]):
        b=new(.83)
        note(b,.001,'bass',m,.36,.48)
        note(b,.14,'pizz',m+12,.34,.52,.17)
        note(b,.34,'wood',m+19,.13,.25,-.28)
        hit(b,.003,.67,64+i*3)
        export('score_cut_'+str(i),space(b,.9,.22),-17)
    for key,seconds,melody,lower in [
        ('title',3.18,[(0,69),(.23,74),(.45,78),(.69,76),(.98,81),(1.49,86)],[(0,[38,57,62,66]),(.96,[43,59,62,66]),(1.47,[38,57,62,66,76])]),
        ('finale',8.3,[(0,69),(.24,74),(.51,78),(.76,76),(1,74),(1.5,81),(2,78),(2.51,76),(2.79,74),(3,71),(3.53,74),(3.8,78),(4,81),(4.51,83),(4.81,81),(5.10,76),(5.35,73),(5.8,74),(6.01,86)],
        [(0,[38,57,62,66]),(1,[37,57,61,64]),(2,[35,54,62,69]),(3,[43,59,62,66]),(4,[40,55,62,66]),(5,[33,55,61,64]),(5.79,[38,57,62,66,76])])]:
        b=new(seconds)
        for at,m in melody:
            note(b,at,'piano',m,.76,.5,.12)
            ring(b,at+.01,hz(m+12),.24,.32,.92)
        for at,ch in lower:
            note(b,at,'bass',ch[0],.82,.49)
            hit(b,at,.45,74)
            for i,m in enumerate(ch[1:]):
                note(b,at+.031*i,'bow',m,1.17,.128,.28*(i-1))
                note(b,at+.05*i,'piano',m,1.04,.295,-.3)
        export('score_'+key,space(b,1.94,.24),-17)
    # Responses of the repaired objects in the room.
    for name,notes in {'lamp':[62,69,78],'garland':[74,76,78,81,83,86],
      'nightlight':[78,76,74,81],'clock':[74,81,74,81],
      'console':[62,66,69,74,69,78],'flashlight':[69,81],
      'speaker':[62,66,69,66,62,69,74],'rc':[50,57,62]}.items():
        b=new(2.19)
        for i,m in enumerate(notes):
            at=.14+i*(.20 if name in ('speaker','clock','nightlight') else .133)
            if name=='console': whirr(b,at,.13,hz(m),hz(m),.48,(-1)**i*.22,1.1)
            elif name=='clock':
                ring(b,at,hz(m)*1.5,.62,.26,.42)
                ring(b,at,hz(m)*1.61,.46,-.26,.37)
            else:
                note(b,at,'wood' if name=='speaker' else 'bell',m,.68,.37,(-1)**i*.23)
        if name=='rc':
            for j in [1,2,4]:
                whirr(b,.05,.66,83*j,192*j,.43,.2,.85,.12)
                whirr(b,.68,.63,192*j,51*j,.36,-.24,.85,.43)
        if name in ('lamp','nightlight','flashlight'): rush(b,0,.47,.37)
        finish('revive_'+name,b,-18.5,.21)

if __name__=='__main__':
    beds()
    score_hits()
