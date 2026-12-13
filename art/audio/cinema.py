"""Hand-scored character gestures, picture cuts, electrical failures, UI & Foley."""
from studio import *

R=np.random.default_rng(930)
def finish(key,buf,vol=-18,wet=.18):
    export(key,space(buf,.96,wet),vol)

def whirr(b,at,d,f0,f1,v,p=0,metal=.3,fall=.04):
    t=grid(d)
    phase=tau*np.cumsum(f0*(f1/f0)**(t/d))/SR
    x=np.sin(phase+metal*np.sin(2.07*phase))+.23*np.sin(2*phase)+.08*np.sin(5*phase)
    mix(b,at,x*env(t,.009,fall),v,p)

def hit(b,at,v,low=59,p=0):
    t=grid(.48)
    x=(pulse(low+174*np.exp(-t/.021),t)+.35*pulse(2*low+320*np.exp(-t/.019),t))*np.exp(-t/.106)
    x+=air(R,t,160,3500)*.39*np.exp(-t/.017)
    mix(b,at,x*env(t,.001,.21),v,p)

def ring(b,at,f,v,p=0,d=.31):
    t=grid(d)
    x=(pulse(f,t)+.41*pulse(f*2.73,t)*np.exp(-7*t/d)+.23*pulse(f*4.2,t)*np.exp(-17*t/d))
    mix(b,at,x*np.exp(-4*t/d)*env(t,.001,.034),v,p)

def rush(b,at,d,v,down=False):
    t=grid(d)
    for p in [-.6,.6]:
        y=(air(R,t,220,980)+.37*air(R,t,1100,6200))*env(t,.83*d,.17*d)
        mix(b,at,y[::-1] if down else y,v/2,p)

def scatter(b,at,d,count,level,register=650):
    for j in range(count):
        z=R.uniform()
        f=register*R.choice([1,1.5,2,3,4])
        t=grid(R.uniform(.016,.054))
        x=(air(R,t,1300,7600)+np.sin(tau*f*t+.9*np.sin(2.1*tau*f*t)))*env(t,.001,t[-1]*.8)
        mix(b,at+z*d,x,level*(1-.84*z),R.uniform(-.72,.72))

# Wordless synthetic actors. The Glitch voice has two detuned glottal pulse trains,
# morphing vowel resonators, a low octave and little data gaps between syllables.
def voice(b,at,d,base,end,vowel,v,p=0,crush=True):
    t=grid(d)
    f=base*(end/base)**(t/d)*(1+.035*np.sin(tau*7*t)+.11*np.sin(np.pi*t/d))
    ph=np.cumsum(f)/SR
    carrier=signal.sawtooth(tau*ph,width=.15)+.52*signal.sawtooth(tau*.501*ph,width=.31)
    carrier+=.23*air(R,t,500,4200)*np.exp(-t/.05)
    out=np.zeros_like(t)
    formants={'a':[760,1170,2570],'u':[366,742,2200],'i':[330,2110,2870],'e':[522,1770,2480],'o':[545,910,2430]}
    for freq,weight in zip(formants[vowel],[1,.65,.26]):
        out+=norm(bp(carrier,freq*.86,freq*1.14))*weight
    if crush:
        out=np.tanh(out*.8)*(.78+.22*np.sin(62*ph))+.23*np.sin(np.pi*ph)
    else: out=.59*out+.5*np.sin(tau*ph)
    out+=.14*air(R,t,730,3100)*np.exp(-t/.029)
    mix(b,at,out*env(t,.023,d*.49),v,p)

def laugh(b,at,d,idx,pitch):
    # A breath launches each syllable before the glottal closure. Modulate the
    # vowel itself instead of pitch-shifting a recording (fixed-size vocal tract).
    t=grid(d)
    phase=tau*np.cumsum(pitch*np.interp(t/d,[0,.19,.27,.52,1],[.76,1,1.042,.82,.48]))/SR
    raw=np.zeros_like(t)
    for j in range(1,15):
        raw+=np.sin(j*phase-.74)/j**.72
    voice_env=np.interp(t/d,[0,.198,.32,.46,.67,1],[0,0,.84,1,.37,0])
    breath_env=np.interp(t/d,[0,.066,.16,.24,.42,.8,1],[0,.9,1,.52,.12,.18,0])
    throat=raw*voice_env+air(R,t,225,4000)*breath_env*1.02
    throat=bp(throat,160,4200)
    x=.73*throat
    for lo,hi,gain in [(560,820,1.95),(1050,1290,1.46),(2360,2840,.44)]:
        x+=bp(throat,lo,hi)*gain
    x=np.tanh(.79*x + air(R,t,1450,5340)*breath_env*.21)*env(t,.009,.045)+.18*np.sin(.5*phase)*voice_env
    robot=x*(.84+.16*np.sin(phase*.51))
    mix(b,at,robot,1.18,(-.15,.18,.02)[idx])
    mix(b,at+.056,x,.3,.56)
    mix(b,at+.146,x,.19,-.54)

def actors():
    b=new(1.38)
    rush(b,0,.28,.56)
    for i,m in enumerate([42,54,61,69,72,74,77,81]):
        t=i*.079
        whirr(b,t,.24,hz(m)/2,hz(m),.51-.041*i,(-1)**i*.39,1.2,.09)
    scatter(b,.01,.89,48,.26)
    hit(b,.31,.91)
    ring(b,.32,932,.29,.34,.76)
    finish('glitch',b)
    b=new(.67)
    for i in (0,1):
        whirr(b,i*.073,.115,355,1210,.46,.42*(-1)**i,.9)
        ring(b,.11+i*.075,1046+i*350,.4,i*.4,.39)
    scatter(b,0,.16,9,.1)
    finish('eye_lock',b)
    b=new(1.21)
    rush(b,.03,.61,.36)
    whirr(b,0,.61,300,75,.89,.1,1.1,.08)
    ring(b,.57,224,.56,-.22,.34)
    hit(b,.6,.83)
    scatter(b,.59,.19,9,.14)
    finish('point',b)
    for name,syllables in {
      'system':[(0,.075,154,140,'i'),(.098,.075,154,140,'i'),(.22,.15,154,140,'i'),(.39,.22,147,110,'e'),(.63,.14,107,93,'a'),(.99,.075,104,120,'o'),(1.09,.25,137,104,'o'),(1.36,.24,98,76,'a')],
      'target':[(0,.16,109,159,'a'),(.19,.16,147,131,'o'),(.41,.16,123,90,'i'),(.81,.074,115,120,'u'),(.919,.068,115,120,'u'),(1.04,.25,121,94,'o'),(1.32,.21,105,77,'i')],
      'villain_laugh':[(0,.29,96,154,'o'),(.30,.228,178,103,'a'),(.54,.226,182,119,'a'),(.8,.56,155,71,'a')],
      'taunt':[(0,.2,133,104,'o'),(.24,.14,123,156,'i'),(.41,.22,173,110,'e'),(.72,.16,118,91,'u'),(.975,.22,163,109,'a'),(1.225,.23,171,98,'a'),(1.505,.50,160,64,'a')]
    }.items():
        b=new(syllables[-1][0]+syllables[-1][1]+.46)
        for j,(at,d,f,g,w) in enumerate(syllables):
            if name in ('villain_laugh','taunt') and w=='a':
                idx=j-len(syllables)+3
                laugh(b,at,d+.042,idx,([241,272,175] if name=='taunt' else [207,251,156])[idx])
            else:
                voice(b,at,d,f,g,w,1)
                scatter(b,at,.05,3,.13)
        finish(name,b,-17.6,.32)
    for name,seq in {'Iskra':(74,81,78),'Stella':(78,81,86),'Volt':(66,62,69)}.items():
        for retort in [False,True]:
            b=new(.95)
            for i,m in enumerate(seq[::-1] if retort else seq):
                voice(b,i*.144,.125 if i<2 else .29,hz(m)*.69,hz(m)*(.74 if i<2 or not retort else .58),
                      ('e','u','a' if retort else 'i')[i],.54,crush=False)
                note(b,i*.144,'wood',m,.15,.23,.19)
            finish(('resolve_' if retort else 'ask_')+name,b,-19)
    b=new(1.69)
    for i in range(36):
        t=i/36
        ring(b,.02+t**1.36,hz(int(R.choice([71,73,74,78,81,86,93,97]))),.19*(1-t*.72),R.uniform(-.88,.88),.39)
    rush(b,.03,.95,.35,True)
    whirr(b,0,.96,1260,61,.63,-.23,2,.56)
    scatter(b,.01,1,48,.27)
    finish('evaporate',b,-18,.34)
    b=new(.52)
    for i in range(4):
        whirr(b,.012*i,.42,92*(1+.51*i),390*(1+i),.54,i*.36-.54,1.14)
    rush(b,0,.443,.52)
    finish('surge',b)
    b=new(1.49)
    hit(b,0,1.3,53)
    rush(b,.013,.76,.59,True)
    scatter(b,.002,.55,36,.28)
    for i in range(3):
        whirr(b,0,.76,305+i*102,41+i*24,.48,(i-1)*.6,.9,.53)
    finish('shock',b,-16,.28)
    b=new(.26)
    whirr(b,0,.113,1010,251,.49,0,1.8)
    scatter(b,0,.095,7,.38)
    finish('glitch_short',b,-20,.075)
    b=new(.79)
    for i,f in enumerate([390,570,310]):
        whirr(b,.06*i,.31,f,88,.39,i*.35-.35,1.31,.12)
    scatter(b,0,.22,15,.44)
    finish('zap',b)
    b=new(.88)
    for i in range(3):
        voice(b,.068*i,.38,[204,241,304][i],[365,396,473][i],'o',.54,.35*(i-1),False)
    finish('gasp',b,-20)

def devices():
    # Every spark has a shared short and a mechanical signature, with time left
    # for the next shot (tightest cut is 0.52 s after the fault).
    for i,key in enumerate(['remote','lamp','garland','nightlight','clock','console','flashlight','speaker','rc']):
        b=new(.72)
        hit(b,0,.86,77+i*6)
        scatter(b,0,.125,9,.32,410+i*89)
        if key=='remote':
            for j in range(3): whirr(b,j*.067,.06,1470,1420-j*210,.45,j*.23)
            whirr(b,.19,.23,610,72,.64,.1,1.1,.14)
        elif key=='lamp':
            ring(b,0,314,.97,0,.19)
            for j in range(6): ring(b,.03+j*.024,1410+216*j,.37,.57-.21*j,.38)
        elif key=='garland':
            for j,m in enumerate([95,90,85,81,78,73]):
                ring(b,j*.054,hz(m),.69,-.66+.26*j,.29)
        elif key=='nightlight':
            whirr(b,0,.36,830,246,.68,-.12,.32,.22)
            whirr(b,.07,.32,1265,344,.55,.21,.17,.21)
        elif key=='clock':
            for j in range(3):
                ring(b,j*.10,1101-60*j,.63,(-1)**j*.42,.32)
                ring(b,j*.10,1262-60*j,.35,.05,.32)
        elif key=='console':
            for j,m in enumerate([81,74,69,65,58]):
                whirr(b,j*.066,.075,hz(m),hz(m),.77,(-1)**j*.25,1.43,.013)
        elif key=='flashlight':
            ring(b,.014,604,1.22,-.2,.13)
            for j in range(4): ring(b,.103+j*.071,319+44*j,.79-j*.15,.3,.14)
        elif key=='speaker':
            whirr(b,.01,.39,181,53,1.05,0,3,.19)
            scatter(b,.06,.24,14,.23)
        else:
            for j in range(3):
                whirr(b,.006*j,.35,450*(j+1),68*(j+1),.49,.26*j-.3,.91,.16)
            hit(b,.28,.44,122)
        finish('trip_'+key,b,-18.3,.125)

def hand():
    for key,notes in {'ui_select':[74,81],'ui_back':[69,62],'ui_hover':[78],
        'beep':[81],'star':[74,86],'unlock':[66,69,74,78,81,86],'chime_up':[69,74,78],
        'success':[62,69,74,78],'fail':[64,59],'award':[57,62,66]}.items():
        ui=key.startswith('ui')
        step=.036 if ui else .094 if key!='fail' else .16
        b=new((len(notes)-1)*step+(.225 if ui else .72))
        for i,m in enumerate(notes):
            at=step*i
            if key=='beep':
                whirr(b,0,.127,hz(m)*1.5,hz(m)*1.5,.46,0,.075)
                break
            if ui:
                ring(b,at,hz(m),.64,.08,.18)
                ring(b,at,184,.52,0,.091)
            else:
                note(b,at,'pizz' if key=='fail' else 'wood',m,.24,.48,i*.09-.18)
                if key!='fail':
                    ring(b,at,hz(m+12),.27,.11,.41)
                else: whirr(b,at,.18,hz(m),hz(m-1),.23,0,.08,.13)
        finish(key,b,-19.6 if ui else -18,.105 if ui else .19)
    for name in ('notebook','lid_open'):
        b=new(.78)
        t=grid(.49)
        for p in [-.5,.5]:
            paper=air(R,t,750,4950)*(.7+.19*np.sin(128*t)+.11*np.sin(741*t))
            mix(b,.01,paper*env(t,.21,.275),.48 if name=='notebook' else .15,p)
        if name=='notebook':
            hit(b,.37,.94,104)
            ring(b,.356,441,.35,-.24,.107)
        else:
            ring(b,.01,520,.97,-.27,.09)
            ring(b,.092,335,1,.3,.18)
            whirr(b,.12,.34,214,424,.25,0,1.6,.26)
            hit(b,.54,.55,178)
        finish(name,b,-20)
    for name,d in [('tp_charge',.9),('tp_out',.3),('tp_in',.35),('dive',.7)]:
        b=new(d+1.22)
        rush(b,0,d,.64)
        for j in range(3):
            whirr(b,0,d,hz(47+j*7),hz((85 if name!='dive' else 32)+j*5),.45,.51*(j-1),.49,.049)
        if name=='tp_charge':
            for i,m in enumerate([62,69,74,78,81,86,90,93]):
                ring(b,.103*i,hz(m),.64,-.38+.11*i,.25)
        else:
            hit(b,d,.96)
            rush(b,d,.49,.46,True)
            for i,m in enumerate([86,81,78,74] if name!='tp_in' else [74,78,81,86,90]):
                ring(b,d+.05*i,hz(m),.47,-.42+i*.23,.65)
        finish(name,b,-18.6,.26)

if __name__=='__main__':
    actors()
    devices()
    hand()
