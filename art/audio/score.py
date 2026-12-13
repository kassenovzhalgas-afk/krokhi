"""КРОХИ · Ночь в детской. Original score in D, with a bent minor reflection for Glitch.
The pickup A–D–F#–E is shared by the menu, room, title and last repair.
"""
from studio import *

# The low voice is independent of the upper chord (slash chords retain a walkable bass).
chords={
'D':(38,57,62,66,76),'F':(42,57,62,66,73),'G':(43,59,62,66,69),
'B':(35,54,62,69,74),'A':(33,57,61,64,71),'S':(33,55,62,64,69),
'E':(40,55,62,66,71),'C':(37,57,64,69,73),'M':(42,57,61,64,69),
'X':(40,56,62,64,71),'T':(46,57,61,66,70),'L':(43,58,62,64,69),
'H':(35,57,63,66,72),'J':(38,55,59,62,69),'P':(42,58,61,64,70),
}
# Each bar contains eight eighth-note positions. Held notes last until the next
# attack or breath mark (0). Negative numbers are ghosted ornaments.
theme=[
[69,0,74,None,78,76,74,0], [73,None,69,None,None,0,64,69],
[71,None,74,78,None,76,74,None], [69,None,None,None,0,66,69,73],
[71,0,74,None,78,81,None,78], [76,None,None,74,73,None,69,0],
[66,None,69,71,None,None,0,66], [64,None,None,None,0,0,66,68],
]
bridge=[
[79,None,78,76,71,0,74,None], [73,None,69,None,64,0,76,78],
[81,None,None,78,76,None,73,0], [75,None,78,None,None,75,71,None],
[76,None,79,78,76,0,74,None], [73,0,69,None,73,0,78,None],
[79,None,None,74,76,None,71,0], [73,None,None,None,0,69,73,76],
]
bench=[
[62,None,66,69,None,0,0,0],[0,0,64,None,61,None,57,0],
[0,59,62,66,69,None,66,0],[64,None,None,None,0,0,66,69],
[71,None,69,0,66,None,62,0],[64,68,None,71,None,None,0,0],
[62,None,None,64,None,69,0,64],[61,None,None,None,0,0,0,0],
]
shadow=[
[69,0,74,None,77,None,76,0],[70,None,69,None,0,0,0,0],
[66,0,70,0,73,None,76,0],[70,None,None,None,0,0,0,0],
[71,0,74,None,78,None,76,74],[69,None,None,None,0,0,0,0],
[73,0,70,0,66,0,64,0],[61,None,None,None,0,0,0,0],
]
def kit(rng):
    t=grid(.42)
    kick=(pulse(68+106*np.exp(-t/.020),t)+.18*pulse(136,t)+.18*air(rng,t,520,1900)*np.exp(-t/.016))*env(t,.002,.11)*np.exp(-t/.088)
    sn=(air(rng,t,970,5400)*.44+air(rng,t,275,600)*.51+np.sin(tau*253*t))*np.exp(-t/.053)*env(t,.002,.08)
    egg=air(rng,t,4000,9800)*env(t,.019,.27)*np.exp(-t/.038)
    rim=(pulse(870,t)+.49*pulse(1341,t)+.62*air(rng,t,500,7300))*env(t,.001,.18)*np.exp(-t/.019)
    return kick,sn,egg,rim

def piece(name,bpm,chart):
    rng=np.random.default_rng(841+len(name))
    kick,sn,egg,rim=kit(rng)
    menu=name=='lullaby'
    dark=name=='shadow'
    pcb=name=='bench'
    room=name=='room'
    unit=30/bpm
    size=6 if menu else 8
    buf=new(unit*size*len(chart))
    for bar,key in enumerate(chart):
        section,i=divmod(bar,8)
        root,*top=chords[key]
        body=bar*size
        weight=(.91,1,.88,1.03,.86,1)[section]
        lead=bridge if (room and section in (2,4)) or (pcb and section==2) else theme
        if pcb and section in (0,3): lead=bench
        if dark: lead=shadow
        soft=(pcb and section==1) or (room and section==3)
        arc=1 if not soft else .69
        def when(q):
            return (body+q)*unit+(.022 if q%2==1 and room else 0)+rng.normal(0,.005)
        def play(q,kind,m,length,v,p=0):
            note(buf,when(q),kind,m,unit*length,v*weight*rng.uniform(.92,1.06),p)
        # Flowing broken chords in the left hand; the room answers with muted offbeats.
        if menu:
            for j,k in enumerate([0,1,2,3,2,1] if i%2==0 else [0,1,3,2,1,2]):
                play(j,'piano',top[k]-(12 if k==3 else 0),3.5,[.29,.18,.19,.28,.17,.14][j],-.31)
            play(0,'piano',root+12,5,.45)
            play(3,'pizz',root+19,1.7,.12,.29)
        else:
            play(0,'bass',root,3.72,.47*arc)
            if not dark and not soft:
                play(4 if i%2==0 else 4.5,'bass',root+(12 if i in (2,5) else 7),2.2,.32)
                if i in (1,3,6): play(7,'bass',root+12,.85,.23)
            if room and not soft:
                for k in (0,1,2):
                    for q in ([1.49,4,6.5] if i%2==0 else [2,5.5]):
                        play(q+.047*k,'pizz' if section in (0,2) else 'piano',top[k],1.4,.17 if q<4 else .125,-.29)
            else:
                pattern=[0,1,2,1,3,2,1,2] if i%2==0 else [0,2,1,3,2,1,2,1]
                for j,k in enumerate(pattern):
                    if (j in (3,7) and pcb) or (dark and j not in (0,3,6)) or (soft and j%2==1): continue
                    play(j,'piano' if dark or soft or section==2 else 'wood',top[k]-(12 if dark else 0),2.8,.20 if j%2==0 else .11,-.34)
        if section!=0 or i>=3 or dark:
            for j,m in enumerate(top[:3]):
                play(-.15,'bow',m-(12 if dark else 0),size,.125 if dark else .081,[-.52,.48,.14][j])
        if menu:
            melody=[lead[i][j] for j in (0,2,4,5,6,7)]
            if section==1:
                melody=[[74,None,78,81,None,78],[76,None,None,73,69,None],
                    [71,74,78,81,None,83],[81,None,78,76,None,0],
                    [79,78,74,71,None,74],[73,None,None,0,69,73],
                    [71,None,69,66,None,None],[64,None,None,0,0,0]][i]
        else: melody=lead[i]
        if soft: melody=[None]*size if i%2==0 else [top[2],None,None,top[3],None,None,0,0]
        for j,m in enumerate(melody):
            if not m: continue
            d=next((k-j for k in range(j+1,len(melody)) if melody[k]!=None),size-j)
            instrument=('piano' if dark else ('bell' if section==0 else 'piano') if menu
                        else ('piano' if pcb else ['wood','reed','reed','bell','piano'][section]))
            if pcb and section==2: m-=12
            play(j,instrument,m,d*.93,.49*arc*(1 if d>=2 else .81),.12)
            if (room and section==0 and d>=2) or (menu and d>=2 and section==1) or (pcb and section==3 and j==0):
                play(j+.018,'bell',m+12,1.72,.117,.32)
            if dark and j in (0,4): play(j+.09,'pizz',m-12,2,.27,.29)
        if (room and not soft) or (pcb and section not in (0,1)) or dark:
            for j in range(8):
                v=arc*(.68 if pcb else 1)
                if j in ([0,3,5] if i in (1,6) else [0,4]):
                    mix(buf,when(j),kick,v*(.64 if j==0 else .45))
                if dark: continue
                if j in (2,6):
                    mix(buf,when(j),sn if room else rim,v*.23,-.09)
                    mix(buf,when(j)+.017,rim,v*.14,.26)
                mix(buf,when(j),egg,v*(.18 if j%2 else .083),(.32 if j%2 else -.14))
                if i in (3,7) and j in (5,7): mix(buf,when(j+.54),egg,.15,-.2)
        if i in (1,3,7) and not dark:
            for j,k in enumerate([0,1,2] if i!=3 else [2,1,0]):
                play(size-1.5+j*.5,'bell' if not room else 'pizz',top[k]+12,.72,.102,.34)
    space(buf,2.5 if menu or dark else 1.63,.27 if not dark else .42,True)
    # Sum matched tails cyclically before encoding. No start/end fades in a loop.
    export('music_'+name,buf,-17.4,loop=True,ogg=True)
    print(name,round(len(buf)/SR,2),flush=True)

if __name__=='__main__':
    piece('lullaby',108,'DCBFGMEA'+'DCBFGMES')
    piece('room',105,'DCBFGMES'*2+'EAMHEMSA'+'BGDCEGSA'+'EAMHEGSA')
    piece('bench',88,'DCBFGXSA'+'BGFMEGSA'+'EAMHEMSA'+'DCBFGXSA')
    piece('shadow',90,'BLPTBFPP')
