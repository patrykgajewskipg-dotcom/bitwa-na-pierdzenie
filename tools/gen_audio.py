import numpy as np, wave, os
SR=22050; out='game/audio'; os.makedirs(out,exist_ok=True)
rng=np.random.default_rng(3)
def save(name,x,sr=SR):
    x=np.asarray(x,np.float64); m=np.max(np.abs(x))+1e-9; x=x/m*0.89
    w=wave.open(f'{out}/{name}.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
    w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
def lp(x,a):  # one-pole lowpass, a in (0,1)
    y=np.empty_like(x); s=0.0
    for i in range(len(x)): s+=a*(x[i]-s); y[i]=s
    return y
def lp_fast(x,cut):
    # FFT-based brickwall-ish lowpass
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); X*=1/(1+(f/cut)**4); return np.fft.irfft(X,len(x))
def bp(x,lo,hi):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); X*=(1/(1+(lo/(f+1))**4))*(1/(1+(f/hi)**4)); return np.fft.irfft(X,len(x))
def env_adsr(n,a,r,shape=1.0):
    t=np.arange(n)/n; e=np.minimum(1,t/max(a,1e-4))*np.minimum(1,(1-t)/max(r,1e-4)); return np.clip(e,0,1)**shape
def fart(dur,f0,f1,wet=0.3,flutter=30,rough=0.6,squeak=0.0,seed=0):
    r=np.random.default_rng(seed); n=int(dur*SR); t=np.arange(n)/SR
    # pitch contour with jitter
    jitter=lp_fast(r.standard_normal(n),12)*40
    f=np.interp(t,[0,dur*0.15,dur],[f0*1.15,f0,f1])*(1+jitter*0.08)
    ph=np.cumsum(f)/SR
    # sphincter pulse train: narrow pulses
    duty=0.35+0.15*np.sin(2*np.pi*3*t)
    pulse=((ph%1)<duty).astype(float)
    pulse=pulse-lp_fast(pulse,30)
    # flutter amplitude
    fl=0.6+0.4*np.abs(np.sin(2*np.pi*flutter*t+r.random()*6+np.cumsum(r.standard_normal(n))*0.01))
    body=lp_fast(pulse*fl,900+squeak*2500)
    noise=bp(r.standard_normal(n),80,1800)*wet*(0.5+0.5*fl)
    sq=np.sin(2*np.pi*np.cumsum(f*4.0)/SR)*squeak*0.4
    x=body+noise+sq
    x+=rough*lp_fast(r.standard_normal(n),200)*0.5*fl
    e=env_adsr(n,0.02,0.25,0.7)
    # sputter at end
    sput=1-np.clip((t-dur*0.75)/(dur*0.25),0,1)*0.7*(np.sin(2*np.pi*9*t)>0)
    return x*e*sput
# variants
save('fart_short_1',fart(0.18,140,110,seed=1)); save('fart_short_2',fart(0.22,170,120,squeak=0.3,seed=2))
save('fart_short_3',fart(0.16,110,90,wet=0.6,seed=3))
save('fart_med_1',fart(0.55,120,80,seed=4)); save('fart_med_2',fart(0.7,150,95,flutter=22,seed=5))
save('fart_med_3',fart(0.6,95,70,wet=0.5,seed=6))
save('fart_long_1',fart(1.3,105,55,flutter=18,rough=0.9,seed=7)); save('fart_long_2',fart(1.5,85,48,wet=0.6,flutter=15,rough=1.0,seed=8))
save('fart_squeak_1',fart(0.45,320,260,squeak=1.0,wet=0.1,rough=0.2,seed=9)); save('fart_squeak_2',fart(0.8,380,220,squeak=0.9,wet=0.1,rough=0.2,seed=10))
save('fart_squeak_long',fart(1.3,300,170,squeak=0.8,wet=0.2,seed=11))
# mega: layered with sub rumble
n=int(2.0*SR); t=np.arange(n)/SR
mega=fart(2.0,75,38,wet=0.8,flutter=12,rough=1.2,seed=12)+0.6*np.sin(2*np.pi*np.cumsum(np.interp(t,[0,2],[55,30]))/SR)*env_adsr(n,0.01,0.6)
save('fart_mega',mega)
# stomach gurgle / pressure build (loopable 2s)
n=int(2.0*SR); t=np.arange(n)/SR
g=np.zeros(n)
for k in range(14):
    c=r=rng.random()*1.8; d=0.08+rng.random()*0.2; f=180+rng.random()*300
    idx=(t>c)&(t<c+d); tt=t[idx]-c
    g[idx]+=np.sin(2*np.pi*(f+np.sin(2*np.pi*40*tt)*80)*tt)*np.sin(np.pi*tt/d)
g=lp_fast(g,700)+lp_fast(rng.standard_normal(n),120)*0.6
fade=np.minimum(1,np.minimum(t/0.05,(2-t)/0.05)); save('gurgle',g*fade)
# charge rising tone (balloon stretch) 2.5s
n=int(2.5*SR); t=np.arange(n)/SR; f=np.interp(t,[0,2.5],[90,420])
x=np.sign(np.sin(2*np.pi*np.cumsum(f)/SR))*0.4+np.sin(2*np.pi*np.cumsum(f*2.01)/SR)*0.3
x=lp_fast(x*(0.7+0.3*np.sin(2*np.pi*7*t)),1500)+bp(rng.standard_normal(n),300,2000)*0.15
save('charge',x*env_adsr(n,0.1,0.02))
# overload alarm / kettle whistle 1.2s loop
n=int(1.2*SR); t=np.arange(n)/SR
wh=np.sin(2*np.pi*np.cumsum(1900+250*np.sin(2*np.pi*6*t))/SR)
wh=wh*0.6+bp(rng.standard_normal(n),1500,3500)*0.5
beep=(np.sin(2*np.pi*4*t)>0)*np.sin(2*np.pi*880*t)*0.5
save('overload',(wh+beep)*np.minimum(1,np.minimum(t/0.03,(1.2-t)/0.03)))
# explosion
n=int(2.2*SR); t=np.arange(n)/SR
ex=lp_fast(rng.standard_normal(n),900)*np.exp(-t*2.2)+lp_fast(rng.standard_normal(n),150)*np.exp(-t*1.2)*1.5
ex+=np.sin(2*np.pi*np.cumsum(np.interp(t,[0,1],[70,25]))/SR)*np.exp(-t*2)*1.2
ex+=0.5*fart(2.2,70,35,wet=1,rough=1.5,seed=30)
save('explosion',ex*env_adsr(n,0.002,0.3))
# thuds/impacts
for i,(f,d) in enumerate([(70,0.35),(100,0.25),(55,0.5)]):
    n=int(d*SR); t=np.arange(n)/SR
    x=np.sin(2*np.pi*f*t*np.exp(-t*4))*np.exp(-t*12)+lp_fast(rng.standard_normal(n),1200)*np.exp(-t*30)*0.6
    save(f'thud_{i+1}',x)
# wood/ceramic clatter
for i in range(3):
    n=int(0.4*SR); t=np.arange(n)/SR; x=np.zeros(n)
    for k in range(5):
        c=rng.random()*0.25; idx=t>c; tt=t[idx]-c; fr=900+rng.random()*2500
        x[idx]+=np.sin(2*np.pi*fr*tt)*np.exp(-tt*40)*(0.5+rng.random())
    save(f'clatter_{i+1}',x+bp(rng.standard_normal(n),2000,6000)*np.exp(-t*25)*0.3)
# glass clink
n=int(0.8*SR); t=np.arange(n)/SR
save('glass',sum(np.sin(2*np.pi*f*t)*np.exp(-t*d) for f,d in [(2400,6),(3770,9),(5210,12),(6900,16)]))
# whoosh (dodge)
n=int(0.35*SR); t=np.arange(n)/SR
save('whoosh',bp(rng.standard_normal(n),400,3000)*np.sin(np.pi*t/0.35)**2)
# jump boing
n=int(0.3*SR); t=np.arange(n)/SR
save('jump',np.sin(2*np.pi*np.cumsum(np.interp(t,[0,0.3],[180,520]))/SR)*np.exp(-t*6))
# voices: formant synth
def vowel(dur,f0s,f0e,forms,seed=0,breath=0.1):
    n=int(dur*SR); t=np.arange(n)/SR; r=np.random.default_rng(seed)
    f0=np.interp(t,[0,dur],[f0s,f0e])*(1+0.02*np.sin(2*np.pi*5.5*t))
    src=np.zeros(n); ph=np.cumsum(f0)/SR
    for h in range(1,40): src+=np.sin(2*np.pi*h*ph)/h
    src+=r.standard_normal(n)*breath
    X=np.fft.rfft(src); f=np.fft.rfftfreq(n,1/SR); H=np.zeros_like(f)
    for (fc,bw,g) in forms: H+=g/(1+((f-fc)/bw)**2)
    y=np.fft.irfft(X*H,n); return y*env_adsr(n,0.05,0.3)
O=[(450,80,1),(800,90,0.5),(2830,150,0.1)]; A=[(730,90,1),(1090,100,0.7),(2440,150,0.2)]; U=[(300,60,1),(870,80,0.3),(2240,150,0.05)]
E=[(530,80,1),(1840,120,0.5),(2480,150,0.2)]
# male (Sierżant)
save('m_ugh',vowel(0.35,140,90,A,1)); save('m_oh',vowel(0.6,180,110,O,2)); save('m_hah',vowel(0.5,150,120,A,3,0.4))
save('m_strain',vowel(1.0,110,150,E,4,0.5)); save('m_aaa',vowel(1.2,160,320,A,5))
# female (Halinka)
save('f_ugh',vowel(0.3,300,220,A,6)); save('f_oh',vowel(0.6,380,260,O,7)); save('f_hah',vowel(0.45,330,280,E,8,0.3))
save('f_strain',vowel(1.0,250,330,E,9,0.5)); save('f_aaa',vowel(1.2,350,700,A,10))
# crowd/audience "ooh" (restaurant guests): chorus of vowels
mix=sum(vowel(1.4,120+40*i,100+30*i,O,20+i,0.2) for i in range(6)); save('crowd_ooh',mix)
mix=sum(vowel(1.2,140+50*i,220+50*i,A,40+i,0.3) for i in range(6)); save('crowd_cheer',mix)
# UI
n=int(0.08*SR); t=np.arange(n)/SR; save('ui_move',np.sin(2*np.pi*660*t)*np.exp(-t*40))
n=int(0.25*SR); t=np.arange(n)/SR; save('ui_ok',(np.sin(2*np.pi*660*t)*(t<0.1)+np.sin(2*np.pi*990*t)*(t>=0.1))*np.exp(-t*8))
n=int(0.6*SR); t=np.arange(n)/SR; save('bell',sum(np.sin(2*np.pi*f*t)*np.exp(-t*d) for f,d in [(1320,4),(2650,6),(3960,9)]))
print('sfx done')
