import numpy as np, json, subprocess
from scipy.signal import butter, sosfilt, fftconvolve
SR=44100
rng=np.random.default_rng(7)
T=lambda s:np.arange(int(SR*s))/SR
def bp(x,lo,hi,o=2): return sosfilt(butter(o,[lo,hi],'band',fs=SR,output='sos'),x)
def lp(x,f,o=2): return sosfilt(butter(o,f,'low',fs=SR,output='sos'),x)
def hp(x,f,o=2): return sosfilt(butter(o,f,'high',fs=SR,output='sos'),x)
def noise(s): return rng.standard_normal(int(SR*s))
def att(x,a=.002):
    n=int(SR*a); x=x.copy(); x[:n]*=np.linspace(0,1,n)**.5; return x
def fade(x,r=.03):
    n=min(len(x),int(SR*r)); x=x.copy(); x[-n:]*=np.cos(np.linspace(0,np.pi/2,n)); return x
def modal(s,fs,amps,decs,det=0):
    t=T(s); return att(sum(a*np.sin(2*np.pi*f*t+rng.uniform(0,.4))*np.exp(-t/d) for f,a,d in zip(fs,amps,decs)),.0015)
def drop(s,f0,f1,k,d):   # falling sine: the body of a thump
    t=T(s); f=f1+(f0-f1)*np.exp(-t/k); return att(np.sin(2*np.pi*np.cumsum(f)/SR)*np.exp(-t/d),.002)
def mix(s,*layers):
    out=np.zeros(int(SR*s))
    for at,g,x in layers:
        i=int(SR*at); n=min(len(x),len(out)-i); out[i:i+n]+=g*x[:n]
    return out
def room(x,size=.25,wet=.16,tone=5200):
    n=int(SR*size); ir=lp(rng.standard_normal(n)*np.exp(-np.arange(n)/SR/(size/5)),tone); ir/=np.sqrt((ir**2).sum())
    return np.concatenate([x,np.zeros(n)])+wet*fftconvolve(np.concatenate([x,np.zeros(n)]),ir)[:len(x)+n]
N=lambda m:440*2**((m-69)/12)
# hollow wooden box
def wood(p=1,s=.28): return modal(s,[196*p,318*p,470*p,742*p,1130*p,1710*p],[1,.8,.62,.4,.22,.1],[.075,.06,.045,.03,.02,.012])
# marimba-like note
def mar(m,s=.7,b=.5): f=N(m); return modal(s,[f,f*3.93,f*9.2],[1,.28*b,.08*b],[.24,.07,.025])
# crystal: glassy, slightly out of tune partials
def crystal(m,s=1.3,d=.5): f=N(m); return modal(s,[f,f*1.003,f*2.01,f*2.76,f*4.07,f*5.4],[1,.6,.42,.3,.16,.08],[d,d*.9,d*.6,d*.4,d*.22,d*.12])
def clink(s=.4,p=1): return modal(s,[2110*p,2134*p,3390*p,4860*p,6530*p],[1,.7,.62,.34,.16],[.11,.1,.075,.045,.025])
S={}
# grab: a quick "fwip" up and a soft pop
t=T(.13); n=noise(.13); f=np.linspace(0,1,len(t)); sw=sum(bp(n,lo,hi)*np.exp(-((f-c)/.2)**2) for lo,hi,c in((500,1100,.15),(1000,2200,.5),(2000,4200,.85)))
tp=T(.11); pop=att(np.sin(2*np.pi*np.cumsum(330+520*(tp/.11)**.6)/SR)*np.exp(-tp/.03))
S['Grab']=room(mix(.3,(0,.32,sw*np.sin(np.pi*np.linspace(0,1,len(sw)))),(.075,.9,pop),(.075,.25,wood(1.9,.15))),.15,.1)
# place: heavy box set down on a wooden bench
S['Place']=room(mix(.42,(0,.95,drop(.3,165,74,.03,.075)),(0,.75,wood(1)),(.004,.16,lp(noise(.08),1800)*np.exp(-T(.08)/.018)),(.085,.22,wood(1.25,.2)),(.14,.1,wood(1.4,.2))),.22,.14)
# land: round and soft, falls into grass
S['Land']=room(mix(.6,(0,1,drop(.45,118,50,.045,.12)),(0,.3,lp(noise(.35),620)*np.exp(-T(.35)/.075)),(0,.42,wood(.72,.35)),(.1,.13,wood(1.05,.2)),(.165,.07,wood(1.15,.2))),.3,.15,2600)
# better crates: the same thump with a warm chord on top, no explosion
S['LandBig']=room(mix(1.5,(0,1,drop(.6,112,44,.06,.17)),(0,.26,lp(noise(.4),560)*np.exp(-T(.4)/.09)),(0,.4,wood(.66,.35)),*[(.05+i*.05,.17,crystal(m,1.3,.42)) for i,m in enumerate((72,76,79,84))]),.5,.22,5000)
# fall: soft air, getting lower
t=T(1.7); n=noise(1.7); k=t/1.7; air=sum(bp(n,c*.8,c*1.25)*np.exp(-((k-p)/.24)**2) for c,p in((1500,.05),(1150,.3),(850,.55),(620,.8),(480,1)))
S['Fall']=fade(att(air*(.35+.65*k),.25),.12)
S['Tick']=room(mix(.16,(0,1,modal(.14,[880,1420,2380],[1,.45,.18],[.028,.018,.01]))),.1,.08)
S['Reel']=mix(.07,(0,1,modal(.06,[1250,2100,3600],[1,.5,.2],[.009,.006,.004])))
S['Ready']=room(mix(.95,(0,.8,mar(79)),(.115,1,mar(84)),(.115,.16,crystal(96,.7,.22))),.35,.16)
# open: latch, lid pops, little sparkle
S['Open']=room(mix(.75,(0,.4,modal(.08,[1900,3100,4700],[1,.6,.3],[.012,.009,.006])),(.07,.8,wood(1.3)),(.07,.6,drop(.2,240,120,.025,.05)),*[(.13+i*.045,.2,crystal(m,.5,.16)) for i,m in enumerate((84,88,91,96))]),.3,.16)
S['Gem']=room(mix(1.5,*[(i*.06,.55+.1*i,crystal(m,1.3,.4)) for i,m in enumerate((79,84,88))],(0,.3,drop(.15,300,160,.03,.05))),.5,.2,7000)
S['Coin']=room(mix(.34,(0,.7,clink()),(.035,.55,clink(.3,1.19))),.12,.08,8000)
j=[(0,72),(.1,76),(.2,79),(.32,84)]
S['Payday']=room(mix(1.9,*[(a,.6,mar(m,.8,.8)) for a,m in j],*[(.32,.42,mar(m,.9)) for m in(76,79,88)],(.32,.5,drop(.3,150,70,.04,.1)),*[(.38+i*.075,.17,clink(.35,[1,1.12,1.26,1.12,1.41,1.26,1.5][i])) for i in range(7)]),.45,.2,6500)
S['Note']=room(mix(.9,(0,.9,mar(72,.8,.7)),(0,.2,crystal(84,.7,.2))),.3,.14)
S['Beat']=room(mix(.34,(0,1,drop(.3,130,56,.035,.085)),(0,.12,lp(noise(.05),900)*np.exp(-T(.05)/.012))),.15,.1,2000)
S['Reveal']=room(mix(2.7,(0,.8,drop(.6,125,48,.06,.16)),*[(i*.035,.3,crystal(m,2.4,.85)) for i,m in enumerate((60,67,72,76,79,84))],*[(.3+i*.09,.13,crystal(m,1.2,.3)) for i,m in enumerate((88,91,96,91,100))]),.8,.28,6500)
S['Lose']=room(mix(.95,(0,.8,mar(67)),(.16,.9,mar(62,.8))),.3,.14)
LEVEL=dict(Tick=.5,Reel=.42,Coin=.5,Fall=.4,Grab=.62,Beat=.8)
regions={};out=[np.zeros(int(.15*SR))];pos=.15
for k,x in S.items():
    x=hp(x,35); x=fade(x,.04)
    x=np.tanh(1.15*x/np.abs(x).max()); x=x/np.abs(x).max()*LEVEL.get(k,.78)
    regions[k]=(round(pos,3),round(pos+len(x)/SR,3)); out+=[x,np.zeros(int(SR*.25))]
    pos+=len(x)/SR+ int(SR*.25)/SR
y=np.concatenate(out)
import scipy.io.wavfile as w
w.write('./gem_sounds.wav',SR,(y*32767).astype(np.int16))
subprocess.run('ffmpeg -y -loglevel error -i ./gem_sounds.wav -c:a libvorbis -q:a 7 ./gem_sounds.ogg',shell=True,check=True)
json.dump(regions,open('./regions.json','w'))
for k,(a,b) in regions.items():
    z=y[int(a*SR):int(b*SR)]; F=np.abs(np.fft.rfft(z)); fr=np.fft.rfftfreq(len(z),1/SR); e=np.cumsum(z**2)
    print(f"{k:8} {a:6.2f}-{b:6.2f} len {b-a:.2f} rms {20*np.log10(np.sqrt((z**2).mean())+1e-9):6.1f}dB centroid {int((F*fr).sum()/F.sum()):5}Hz 90%energy by {np.searchsorted(e,.9*e[-1])/SR:.2f}s")
print('total',len(y)/SR)
