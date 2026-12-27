// node r.js <scene> <dur> [still times...]
let pw;try{pw=require('playwright-core')}catch{pw=require(require('child_process').execSync('npm root -g').toString().trim()+'/playwright')}
const {spawn}=require('child_process'),http=require('http'),fs=require('fs'),path=require('path');
const [,,s,d,...st]=process.argv,FPS=30,N=Math.round(d*FPS);
const mt={'.html':'text/html','.css':'text/css','.js':'text/javascript'};
const srv=http.createServer((q,r)=>{const f=path.join(__dirname,decodeURIComponent(q.url.split('?')[0]));fs.readFile(f,(e,b)=>{r.writeHead(e?404:200,{'content-type':mt[path.extname(f)]||'application/octet-stream'});r.end(b||'')})}).listen(0,async()=>{
 const o=fs.existsSync('/usr/bin/google-chrome')?{executablePath:'/usr/bin/google-chrome'}:{};const b=await pw.chromium.launch({...o,args:['--no-sandbox']}),p=await b.newPage({viewport:{width:1080,height:1920}});p.on('pageerror',e=>console.log('ERR',e.message));
 await p.goto(`http://127.0.0.1:${srv.address().port}/film.html?s=${s}&d=${d}`);await p.evaluate(()=>go());
 let ff;if(!st.length)ff=spawn('ffmpeg',['-y','-loglevel','error','-f','image2pipe','-c:v','mjpeg','-framerate','30','-i','-','-vf','format=yuv420p','-c:v','libx264','-crf','19','-preset','veryfast',`s${s}.tmp.mp4`],{stdio:['pipe','inherit','inherit']});
 const want=st.map(x=>Math.round(x*N));
 for(let i=0;i<N;i++){await p.evaluate(()=>step(1/30));
  if(ff){const j=await p.screenshot({type:'jpeg',quality:92});if(!ff.stdin.write(j))await new Promise(r=>ff.stdin.once('drain',r))}
  else if(want.includes(i))await p.screenshot({path:`k${s}_${want.indexOf(i)}.jpg`,type:'jpeg',quality:80})}
 fs.writeFileSync(`taps${s}.json`,JSON.stringify(await p.evaluate(()=>taps)));
 if(ff){ff.stdin.end();await new Promise(r=>ff.on('close',c=>{if(!c)fs.renameSync(`s${s}.tmp.mp4`,`s${s}.mp4`);r()}))}
 await b.close();srv.close()});
