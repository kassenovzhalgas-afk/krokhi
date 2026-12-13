"""Original instrument voices and stereo room used by the Krokhi score and cinematics."""
from functools import lru_cache
from pathlib import Path
import numpy as np
import soundfile as sf
from scipy import signal

OUT = Path(__file__).resolve().parents[2] / "game/assets/audio"
OUT.mkdir(exist_ok=True, parents=True)
SR = 44100
tau = 2*np.pi

def grid(d):
    return np.arange(round(SR*d))/SR

def hz(m):
    return 440*2**((m-69)/12)

def amp(db):
    return 10**(db/20)

def pulse(f,t):
    return np.sin(tau*(f*t if np.ndim(f)==0 else np.cumsum(f)/SR))

def env(t,a=0.004,r=0.08):
    return np.sin(np.pi/2*np.clip(t/a,0,1))**2*np.sin(np.pi/2*np.clip((t[-1]-t)/r,0,1))**2

def bp(x,lo,hi):
    return signal.sosfilt(signal.butter(2,[lo,hi],fs=SR,btype="bandpass",output="sos"),x,axis=0)

def rms(x):
    return np.sqrt(np.mean(x*x)+1e-16)

def norm(x):
    return x/rms(x)

def air(rng,t,lo,hi):
    return norm(bp(rng.normal(size=len(t)),lo,hi))

def pan(x,p):
    return x[:,None]*np.sqrt([1-p,1+p])

def mix(buf,at,x,gain=1,where=0):
    if x.ndim==1: x=pan(x,where)
    i=round(at*SR)%len(buf)
    a=min(len(x),len(buf)-i)
    buf[i:i+a]+=x[:a]*gain
    if len(x)>a: buf[:len(x)-a]+=x[a:]*gain

@lru_cache(24)
def hall(length,side):
    t=grid(length)
    rng=np.random.default_rng(1701+side)
    h=air(rng,t,245,6000)*np.exp(-6.9*t/length)*env(t,.043,.04)
    h+=.5*air(rng,t,230,2400)*np.exp(-5.5*t/length)*env(t,.04,.04)
    h[:int(.016*SR)]=0
    h*=.78/np.linalg.norm(h)
    for d,g in [(.021,.36),(.033,.29),(.046,-.24),(.064,.18),(.071,-.12)]:
        h[round(SR*(d+rng.uniform(-.003,.003)))]+=g
    return h.astype('f')

def space(buf,length,wet,loop=False):
    mono=bp(buf.mean(axis=1),180,7500).astype('f')
    for ch in range(2):
        tail=signal.oaconvolve(mono,hall(length,ch))*wet
        buf[:,ch]+=tail[:len(buf)]
        if loop: buf[:len(tail)-len(buf),ch]+=tail[len(buf):]
    return buf

def export(name,x,level=-18,peak=-2.8,loop=False,ogg=False):
    # Use a short-term gate on transient cues. Preserve dynamics within the cue.
    assert np.isfinite(x).all() and np.max(abs(x))>1e-5, name
    if not loop:
        x=bp(x,36,16400)
        n=min(len(x)//4,round(.024*SR))
        x[:42]*=np.linspace(0,1,42)[:,None]
        x[-n:]*=np.linspace(1,0,n)[:,None]
    m=round(.04*SR)
    blocks=x[:len(x)//m*m].reshape(-1,m*2)
    power=np.mean(blocks**2,axis=1)
    ref=rms(x) if loop else np.sqrt(power[power>power.max()*.015].mean())
    x*=amp(level)/ref
    x=amp(peak)*np.tanh(x/amp(peak))
    assert abs(x).max()<.9
    if ogg:
        # Bound libvorbis's internal block allocation, even for a long score.
        path=OUT/(name+'.ogg')
        with sf.SoundFile(path,'w',SR,channels=2,subtype='VORBIS',compression_level=.45) as f:
            for i in range(0,len(x),8192): f.write(x[i:i+8192])
        assert sf.info(path).frames==len(x)
    else:
        sf.write(OUT/(name+'.wav'),x,SR,subtype='PCM_16')

@lru_cache(360)
def tone(kind,m,beats):
    """Modal struck strings, split tines, pizzicato, breath and bowed choir."""
    rng=np.random.default_rng(7711+m*97+len(kind))
    f=hz(m)
    d=beats
    t=grid(d+dict(bell=1.25,piano=.69,bow=.48,reed=.16).get(kind,.22))
    a=tau*t*f
    if kind in ('bell','wood','pizz','piano','bass'):
        modes,decays,att,rel={
            'bell':([1,2.002,3.995,5.43,7.94,11.61],[1,.22,.26,.074,.052,.022],.002,1.23),
            'wood':([1,3.99,9.87,13.9],[1,.32,.048,.025],.0018,.20),
            'pizz':([1,2.003,3.005,4.01,5.02,6.05],[1,.64,.44,.16,.08,.095],.004,.19),
            'bass':([1,2,3.002,4.003,5.005,6.008],[1,.57,.23,.13,.13,.067],.009,.20),
            'piano':([1,2.0004,3.002,4.006,5.012,6.021,7.03,8.045],[1,.54,.24,.13,.092,.054,.03,.018],.004,.66)
        }[kind]
        decay={'piano':1.56,'bell':.91,'wood':.245,'bass':.67,'pizz':.29}[kind]*(330/f)**.32
        x=np.zeros_like(t)
        for j,(k,v) in enumerate(zip(modes,decays)):
            if k*f>15800: continue
            ph=a*k+rng.random()*tau
            ph+=f*k*(.001 if kind in ('piano','bell') else .0038)*(1-np.exp(-t/.017))
            y=np.sin(ph)
            if kind in ('piano','bell'):
                y=.68*y+.32*np.sin(ph+tau*(.41+f*.00029)*k*t)
            x+=v*y*np.exp(-t*(1+.55*j**1.35)/decay)
        x+=air(rng,t,650,3500)*(.056 if kind!='pizz' else .11)*np.exp(-t/.018)
        x*=env(t,att,rel)
    elif kind=='reed':
        ph=a+.085*np.sin(tau*4.9*t)*np.minimum(t/.32,1)+1.4*np.exp(-t/.026)
        x=np.sin(ph)+.23*np.sin(2*ph+.5)+.16*np.sin(3*ph)+.056*np.sin(5*ph)
        x+=air(rng,t,900,4100)*(.026+.15*np.exp(-t/.033))
        x*=env(t,.045,.16)*(.85+.15*np.cos(tau*1.33*t))
    else:
        x=np.zeros_like(t)
        for k in [-.0052,-.0013,.0029,.0054]:
            ph=a*(1+k)+rng.random()*tau+.16*np.sin(tau*rng.uniform(4,5)*t)
            x+=np.sin(ph)+.30*np.sin(2*ph)+.14*np.sin(3*ph)+.08*np.sin(4*ph)
        x*=env(t,min(d/2,.37),.48)
    return (x/rms(x[:round(.19*SR)]) if kind!='bow' else norm(x)).astype('f')

def note(buf,at,kind,m,d,vol,p=0):
    mix(buf,at,tone(kind,m,round(d,2)),vol,p)

def new(d):
    return np.zeros((round(SR*d),2),dtype='f')
