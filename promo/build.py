# يبني الفيديو: v1.wav … v7.wav (ما نقص منها يُقدَّر طوله ويبقى بلا صوت)
import json,os,subprocess as sp,numpy as np,wave,sys
EST=[6.5,6.3,7.4,5.6,5.8,5.2,6.4];SR=48000
TAPS={1:[.62],2:[.42,.68],3:[.12,.52,.78],4:[.14],5:[.14,.42,.78],6:[.72],7:[]}
def dur(f): return float(sp.check_output(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',f]))
D=[];V=[]
for i in range(1,8):
    f=f'v{i}.wav';ok=os.path.exists(f);V.append(ok);D.append(round(((dur(f) if ok else EST[i-1])+(.45 if i<7 else 1.8))*30)/30)
print('durations',D,flush=True)
old=eval(open('d.txt').read()) if os.path.exists('d.txt') else [0]*7
for i,d in enumerate(D,1):
    if not(os.path.exists(f's{i}.mp4') and old[i-1]==d): sp.check_call(['node','r.js',str(i),f'{d:.4f}']);print('scene',i,flush=True)
open('d.txt','w').write(repr(D))
T=sum(D);x=np.zeros(int(T*SR)+SR);rng=np.random.default_rng(7)
def put(s,t):
    a=int(t*SR);x[a:a+len(s)]+=s[:len(x)-a]
n=int(.45*SR);w=rng.standard_normal(n);k=np.ones(24)/24;w=np.convolve(w,k,'same')*np.sin(np.linspace(0,np.pi,n))**2*.22
tt=np.arange(int(.09*SR))/SR;c=np.sin(2*np.pi*(1150-3500*tt)*tt)*np.exp(-tt*55)*.16
b=np.arange(int(1.6*SR))/SR;bell=sum(np.sin(2*np.pi*f*b)*np.exp(-b*3.2)*.05 for f in(523.25,659.25,783.99))
t=0
for i,d in enumerate(D,1):
    put(w,t);[put(c,t+q) for q in json.load(open(f'taps{i}.json'))]
    if i==7: put(bell,t+.1)
    t+=d
with wave.open('sfx.wav','wb') as f: f.setnchannels(1);f.setsampwidth(2);f.setframerate(SR);f.writeframes((np.clip(x,-1,1)*32767).astype('<i2').tobytes())
open('l.txt','w').write(''.join(f"file 's{i}.mp4'\n" for i in range(1,8)))
sp.check_call('ffmpeg -y -loglevel error -f concat -i l.txt -c copy v.mp4',shell=True)
inp=['-i','v.mp4','-i','sfx.wav'];fl=[];lab='[1:a]';k=2;t=0
for i,d in enumerate(D):
    if V[i]: inp+=['-i',f'v{i+1}.wav'];fl.append(f'[{k}:a]aresample={SR},adelay={int((t+.15)*1000)}:all=1[a{k}]');lab+=f'[a{k}]';k+=1
    t+=d
fc=';'.join(fl+[f'{lab}amix=inputs={k-1}:normalize=0:duration=first,loudnorm=I=-15:TP=-1.5,aresample={SR}[o]'])
sp.check_call(['ffmpeg','-y','-loglevel','error',*inp,'-filter_complex',fc,'-map','0:v','-map','[o]','-c:v','copy','-c:a','aac','-b:a','160k','-t',f'{T:.3f}','-movflags','+faststart','out.mp4'])
print('DONE',T)
