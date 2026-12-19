import numpy as np, wave
SR=22050
def note(m): return 440*2**((m-69)/12)
def lp(x,cut):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); X*=1/(1+(f/cut)**4); return np.fft.irfft(X,len(x))
def track(bpm,bars,chords,mel,swing=0.0,kazoo=True,seed=1,name='m'):
    r=np.random.default_rng(seed); beat=60/bpm; n=int(bars*4*beat*SR); out=np.zeros(n)
    def add(sig,t0):
        i=int(t0*SR); j=min(n,i+len(sig)); out[i:j]+=sig[:j-i]
    def tone(f,d,kind='saw',a=0.01,r=0.1,vib=0):
        m=int(d*SR); t=np.arange(m)/SR; ff=f*(1+vib*np.sin(2*np.pi*5.5*t)*np.minimum(1,t/0.2)); ph=np.cumsum(ff)/SR
        if kind=='saw': s=2*(ph%1)-1
        elif kind=='sq': s=np.sign(np.sin(2*np.pi*ph))*0.6
        else: s=np.sin(2*np.pi*ph)
        e=np.minimum(1,t/a)*np.minimum(1,(d-t)/r).clip(0,1); return s*e
    for b in range(bars):
        root,third,fifth=chords[b%len(chords)]
        for q in range(4):
            t0=(b*4+q)*beat
            # tuba: root on 1,3 fifth on 2,4
            m=root-24 if q%2==0 else fifth-24
            add(lp(tone(note(m),beat*0.7,'saw',0.01,0.1),500)*0.9,t0)
            # kick / snare
            if q%2==0:
                k=int(0.25*SR); tt=np.arange(k)/SR; add(np.sin(2*np.pi*60*tt*np.exp(-tt*8))*np.exp(-tt*14)*1.0,t0)
            else:
                k=int(0.2*SR); tt=np.arange(k)/SR; add(lp(r.standard_normal(k),5000)*np.exp(-tt*22)*0.45,t0)
            # offbeat brass stab
            t1=t0+beat*(0.5+swing)
            stab=sum(lp(tone(note(x),beat*0.3,'sq',0.005,0.08),1800) for x in (root,third,fifth))
            add(stab*0.22,t1)
            # hihat
            k=int(0.05*SR); tt=np.arange(k)/SR
            hh=np.diff(r.standard_normal(k+1))*np.exp(-tt*80)*0.12
            add(hh,t0); add(hh,t1)
    if mel:
        t=0
        for (m,d) in mel*(1 if bars<=16 else 2):
            if m>0:
                s=tone(note(m),d*beat*0.95,'saw',0.02,0.05,vib=0.012)
                X=np.fft.rfft(s); f=np.fft.rfftfreq(len(s),1/SR)
                H=1/(1+((f-700)/120)**2)+0.6/(1+((f-1200)/150)**2)+0.3/(1+((f-2600)/250)**2)
                s=np.fft.irfft(X*H,len(s))
                add(s*0.55,t*beat)
            t+=d
            if t*beat*SR>=n: break
    out/=np.max(np.abs(out))*1.12
    w=wave.open(f'game/audio/{name}.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((out*32767).astype('<i2').tobytes()); w.close()
F=(65,69,72); Bb=(70,74,77); C=(72,76,79); Dm=(74,77,81); G7=(67,71,74)
fight=[F,F,Bb,Bb,F,F,C,C,Dm,Dm,Bb,Bb,F,C,F,C]
mel=[(72,1),(74,0.5),(72,0.5),(69,1),(65,1),(67,0.5),(69,0.5),(70,1),(69,2),
     (70,1),(72,0.5),(70,0.5),(69,1),(65,1),(67,1),(64,1),(65,2),
     (72,1),(72,0.5),(74,0.5),(76,1),(77,1),(79,0.5),(77,0.5),(76,1),(72,2),
     (74,1),(72,1),(70,1),(69,1),(67,2),(0,2),
     (77,1),(76,0.5),(74,0.5),(72,1),(70,1),(69,1),(67,1),(65,2),
     (70,1),(69,1),(67,1),(64,1),(65,3),(0,1),
     (72,0.5),(74,0.5),(72,0.5),(69,0.5),(70,1),(67,1),(69,1),(65,1),(67,1),(64,1),(65,4)]
track(152,16,fight,mel,name='music_fight',seed=2)
menu=[(62,66,69),(62,66,69),(67,71,74),(67,71,74),(64,67,71),(69,73,76),(62,66,69),(69,73,76)]
mel2=[(74,1.5),(73,0.5),(74,1),(78,1),(76,2),(74,2),(71,1.5),(73,0.5),(74,1),(71,1),(69,4),
      (76,1.5),(74,0.5),(73,1),(71,1),(69,2),(66,2),(67,1),(69,1),(71,1),(73,1),(74,4)]
track(116,16,menu,mel2,swing=0.08,name='music_menu',seed=5)
print('ok')
