# يقص صمت الأطراف، ويقصّر الوقفات الطويلة، ويوحّد المستوى، ويحسب توقيت كل كلمة
import subprocess as sp,numpy as np,json,re
SR=48000;V='/home/claude/voice/'
TXT=[x['text'] for x in json.load(open(V+'list.json'))]
for i in range(1,8):
    x=np.frombuffer(sp.check_output(['ffmpeg','-loglevel','error','-i',f'{V}v{i}.webm','-af','highpass=f=75,afftdn=nr=8:nf=-45','-ac','1','-ar',str(SR),'-f','f32le','-']),np.float32).copy()
    h=SR//100;n=len(x)//h;rms=np.sqrt((x[:n*h].reshape(n,h)**2).mean(1)+1e-12);db=20*np.log10(rms);on=db>-42
    # مقاطع الكلام: تُدمج الفجوات القصيرة، وتُهمل الطقات الأقصر من 0.12 ث
    seg=[];a=None
    for k in range(n+1):
        o=k<n and on[k]
        if o and a is None:a=k
        if not o and a is not None:
            if seg and a-seg[-1][1]<22:seg[-1][1]=k
            else:seg.append([a,k])
            a=None
    seg=[s for s in seg if s[1]-s[0]>=12]
    out=[];voiced=[];t=0
    for j,(a,b) in enumerate(seg):
        pre=6 if j==0 else 0;gap=0
        if j:
            gap=min(a-seg[j-1][1],40)   # أطول وقفة 0.4 ث
            g0=x[seg[j-1][1]*h:(seg[j-1][1]+gap)*h];f=min(len(g0),h*4);
            if a-seg[j-1][1]>40:g0=np.concatenate([x[seg[j-1][1]*h:(seg[j-1][1]+20)*h],x[(a-20)*h:a*h]])
            out.append(g0);t+=len(g0)/SR
        s=x[max(0,a-pre)*h:(b+(14 if j==len(seg)-1 else 0))*h];voiced.append((t+pre/100*(j==0),t+(b-a+pre)/100));out.append(s);t+=len(s)/SR
    y=np.concatenate(out);f=h;y[:f]*=np.linspace(0,1,f);y[-3*f:]*=np.linspace(1,0,3*f)
    raw=y.astype('<f4').tobytes();sp.run(['ffmpeg','-y','-loglevel','error','-f','f32le','-ar',str(SR),'-ac','1','-i','-','-af','acompressor=threshold=-20dB:ratio=2.5:attack=8:release=120:makeup=2,loudnorm=I=-16:TP=-1.5:LRA=7','-ar',str(SR),f'v{i}.wav'],input=raw,check=True)
    ws=TXT[i-1].split();w=[len(re.sub('[^\u0621-\u064a]','',q))+1.2 for q in ws];tot=sum(w);L=sum(b-a for a,b in voiced);acc=0;tm=[]
    for q in w:
        p=acc/tot*L;c=0
        for a,b in voiced:
            if p<c+b-a or (a,b)==voiced[-1]:tm.append(round(.15+a+p-c,2));break
            c+=b-a
        acc+=q
    json.dump({'words':ws,'t':tm},open(f't{i}.json','w'),ensure_ascii=False)
    print(i,'raw',round(len(x)/SR,2),'->',round(len(y)/SR,2),[(round(a,2),round(b,2)) for a,b in voiced]);print('  ',' '.join(f'{a}@{b}' for a,b in zip(ws,tm)))
