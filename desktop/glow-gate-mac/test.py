import http.server,ssl,threading,hashlib,json,re,subprocess,os,time,urllib.request,shutil,base64,socket
from datetime import datetime,timedelta,timezone
log=[];users={};bad=[0];mode={'redir':False,'tell':None,'md5':False};PW='T3st"pa\\ss é'
def H(s,a):return hashlib.new('sha256' if a else 'md5',s.encode()).hexdigest()
def mk(tls,sha=True):
  class D(http.server.BaseHTTPRequestHandler):
    protocol_version='HTTP/1.1'
    def log_message(s,*a):pass
    def out(s,c,b=b'',h={}):
      s.send_response(c)
      for k,v in h.items():s.send_header(k,v)
      s.send_header('Content-Length',str(len(b)));s.end_headers();s.wfile.write(b)
    def go(s):
      n=int(s.headers.get('Content-Length') or 0);b=s.rfile.read(n)
      if mode['redir'] and not tls:return s.out(302,b'',{'Location':'https://127.0.0.2'+s.path})
      a=s.headers.get('Authorization')
      if not a:
        s.send_response(401);s.send_header('WWW-Authenticate','Digest qop="auth", realm="DS-K", nonce="abc", algorithm=MD5')
        if sha:s.send_header('WWW-Authenticate','Digest qop="auth", realm="DS-K", nonce="abd", algorithm=SHA-256')
        s.send_header('Content-Length','0');s.end_headers();return
      f=dict((k,x or y) for k,x,y in re.findall(r'(\w+)=(?:"((?:[^"\\]|\\.)*)"|([^,\s]+))',a));sh=f.get('algorithm')=='SHA-256'
      ok=H(':'.join([H('admin:DS-K:'+PW,sh),f['nonce'],f['nc'],f['cnonce'],'auth',H(s.command+':'+s.path,sh)]),sh)==f['response'] and f['uri']==s.path
      if mode['md5'] and sh:ok=False
      if not ok:
        bad[0]+=1;t=mode['tell'];return s.out(401,b'' if t is None else ('<userCheck><statusValue>401</statusValue><lockStatus>%s</lockStatus><unlockTime>%d</unlockTime><retryLoginTime>%d</retryLoginTime></userCheck>'%t).encode())
      log.append((s.command,s.path,b));p=s.path
      if 'deviceInfo' in p:return s.out(200,b'<?xml version="1.0"?><DeviceInfo version="2.0"><deviceName>Gate</deviceName><model>DS-K1T341CMF</model><serialNumber>SN1</serialNumber><macAddress>8c:22:d2:01:02:03</macAddress><firmwareVersion>V3</firmwareVersion></DeviceInfo>')
      if 'UserInfo/SetUp' in p:u=json.loads(b)['UserInfo'];users[u['employeeNo']]=u
      if 'UserInfo/Delete' in p:users.pop(json.loads(b)['UserInfoDelCond']['EmployeeNoList'][0]['employeeNo'],None)
      if 'UserInfo/Search' in p:return s.out(200,json.dumps({'UserInfoSearch':{'UserInfo':[{'employeeNo':x['employeeNo'],'numOfFace':1,'numOfFP':0,'numOfCard':0} for x in json.loads(b)['UserInfoSearchCond']['EmployeeNoList']]}}).encode())
      if 'CaptureFingerPrint' in p:return s.out(200,b'<C><fingerData>QUJD\nRA==</fingerData></C>')
      if 'CaptureCard' in p:return s.out(200,b'{"CardInfo":{"cardNo":"777"}}')
      if 'AcsEvent' in p:
        k=json.loads(b)['AcsEventCond']['searchResultPosition']
        return s.out(200,json.dumps({'AcsEvent':{'responseStatusStrg':'MORE' if k==0 else 'OK','InfoList':[{'time':'2026-12-25T20:00:00+03:00','employeeNoString':'1001','minor':75,'name':'x'}]*(30 if k==0 else 5)}}).encode())
      if 'System/time' in p:return s.out(200,('<Time><localTime>%s+03:00</localTime></Time>'%(datetime.now(timezone(timedelta(hours=3)))+timedelta(minutes=7)).strftime('%Y-%m-%dT%H:%M:%S')).encode())
      s.out(200,b'{"statusCode":1}')
    do_GET=do_PUT=do_POST=go
  return D
def cert(n):subprocess.run(['openssl','req','-x509','-newkey','rsa:2048','-nodes','-keyout',f'/tmp/{n}.k','-out',f'/tmp/{n}.c','-days','9','-subj',f'/CN={n}'],capture_output=True)
def serve(port,tls=None,sha=True):
  s=http.server.ThreadingHTTPServer(('127.0.0.2',port),mk(tls,sha));s.daemon_threads=True
  if tls:c=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER);c.load_cert_chain(f'/tmp/{tls}.c',f'/tmp/{tls}.k');s.socket=c.wrap_socket(s.socket,server_side=True)
  threading.Thread(target=s.serve_forever,daemon=True).start();return s
def stop(s):s.shutdown();s.server_close()
cert('one');cert('two')
E1='/tmp/ggd';shutil.rmtree(E1,ignore_errors=True);env=dict(os.environ,GLOWGATE_DIR=E1,GLOWGATE_QUIET='1')
P=subprocess.Popen(['/tmp/gg','--serve'],env=env,stdout=open('/tmp/gg.log','w'));time.sleep(1)
def api(p,b=None,h={}):
  q=urllib.request.Request('http://localhost:8787'+p,None if b is None else json.dumps(b).encode(),{'Content-Type':'application/json',**h})
  try:return json.load(urllib.request.urlopen(q,timeout=60))
  except urllib.error.HTTPError as e:return {'_':e.code,**json.load(e)}
N=[0]
def ck(n,c,x=''):N[0]+=1;print('OK ' if c else 'FAIL',n,'' if c else x)
C=dict(ip='127.0.0.2',user='admin',door=1,https=False,cloudUrl='',cloudKey='',token='');td=datetime.now(timezone(timedelta(hours=3)))
D=lambda n:(td+timedelta(days=n)).strftime('%Y-%m-%d')
api('/api/config',{**C,'pass':PW});r=api('/api/device');ck('offline','Cannot reach' in r.get('error',''),r)
a=serve(80);api('/api/config',C);r=api('/api/device');ck('http + SHA-256 digest',r.get('model')=='DS-K1T341CMF',r)
r=api('/api/members/save',dict(name='ن'*40,phone='0500000000',plan='g1',start=D(-1),end=D(29),status='active',card='55'));ck('save member',r.get('msg')=='saved+device' and r['id']=='1001',r)
u=users['1001'];ck('validity',u['Valid']['endTime']==D(29)+'T23:59:59' and len(u['name'])==30 and u['RightPlan'][0]['doorNo']==1,u)
api('/api/members/save',dict(name='b',phone='1',plan='g1',start=D(-60),end=D(-2),status='active'));ck('expired is closed',users['1002']['Valid']['endTime']<D(0),users['1002'])
api('/api/members/save',dict(id='1001',name='a',phone='0500000000',plan='g1',start=D(-1),end=D(29),status='frozen',card='55'));ck('frozen is closed',users['1001']['Valid']['endTime']==D(-1)+'T23:59:59',users['1001'])
api('/api/members/save',dict(id='1001',name='a',phone='0500000000',plan='g1',start=D(-1),end=D(29),status='active',card='56'));ck('old card removed',any('CardInfo/Delete' in p and b'55' in b for _,p,b in log));ck('member list',[m['allowed'] for m in sorted(api('/api/members'),key=lambda m:m['id'])]==[True,False],api('/api/members'))
ck('duplicate card','belongs' in api('/api/members/save',dict(name='c',start=D(0),end=D(3),status='active',card='56')).get('error',''))
ck('finger',api('/api/finger',{'id':'1001','n':1}).get('ok') and any(b'QUJDRA==' in b for *_,b in log));ck('card',api('/api/card').get('card')=='777')
ck('face',api('/api/face',{'id':'1001','jpg':base64.b64encode(b'\xff\xd8jpg').decode()}).get('ok') and any('FDSetUp' in p and b'\xff\xd8jpg' in b for _,p,b in log))
ck('door',api('/api/door',{'cmd':'open'}).get('ok') and log[-1][2]==b'<RemoteControlDoor><cmd>open</cmd></RemoteControlDoor>',log[-1]);ck('events paged',len(api('/api/events'))==35)
r=api('/api/autoopen',{'on':False});ck('auto-open off closes all',users['1001']['Valid']['endTime']<D(0) and r.get('open') is False,r);api('/api/autoopen',{'on':True});ck('auto-open on',users['1001']['Valid']['endTime']>D(0))
ck('access',api('/api/access?id=1001').get('face')==1);ck('foreign origin',api('/api/door',{},{'Origin':'https://evil.example'})['_']==403);ck('foreign host',api('/api/me',None,{'Host':'evil.example:8787'})['_']==403)
ck('delete',api('/api/members/delete',{'id':'1002'}).get('ok') and '1002' not in users)
# https redirect
mode['redir']=True;s=serve(443,'one');api('/api/config',C);r=api('/api/device');ck('http sends to https',r.get('model')=='DS-K1T341CMF' and api('/api/config')['https'],r);stop(a)
api('/api/config',C);ck('https only',api('/api/device').get('ok'),r);ck('door on https',api('/api/door',{}).get('ok'))
stop(s);s=serve(443,'two');n=len(log);r=api('/api/device');ck('other certificate refused','شهادة' in r.get('error','') and len(log)==n,r);api('/api/config',C);ck('accepted after saving again',api('/api/device').get('ok'))
b0=bad[0];api('/api/config',{**C,'pass':'wrong'});[api('/api/device') for _ in range(4)];r=api('/api/sync',{});ck('wrong password tried once',bad[0]-b0==1,(bad[0]-b0,r));api('/api/config',{**C,'pass':PW});ck('right password again',api('/api/device').get('ok'))
# refusals explained, lock respected, nothing repeated after a restart
def restart():
  global P
  P.terminate();P.wait();P=subprocess.Popen(['/tmp/gg','--serve'],env=env,stdout=open('/tmp/gg.log','a'));time.sleep(1)
dg=lambda:{x['k']:(x['st'],x['d']) for x in api('/api/diag',{})['list']}
d=dg();ck('check: all well but the site',d['login'][0]=='ok' and d['reach'][0]=='ok' and d['clock']==('bad','7') and d['site'][0]=='bad',d)
mode['tell']=('unlock',0,4);b0=bad[0];api('/api/config',{**C,'pass':'wrong'});r=api('/api/device');ck('tries left are told','بقي 4' in r['error'],r)
restart();api('/api/device');d=dg();ck('refused password not repeated after restart or by the check',bad[0]-b0==1 and 'بقي 4' in d['login'][1],(bad[0]-b0,d))
mode['tell']=('lock',1500,0);b0=bad[0];api('/api/config',{**C,'pass':'wrong2'});r=api('/api/device');ck('lock is told','25 دقيقة' in r['error'],r)
api('/api/config',{**C,'pass':PW});r=api('/api/device');restart();r2=api('/api/device');ck('no try while locked',bad[0]-b0==1 and 'أقفل' in r['error'] and 'أقفل' in r2['error'],(bad[0]-b0,r,r2))
p=E1+'/gate-config.json';P.terminate();P.wait();j=json.load(open(p));j['lockTill']=int(time.time())-1;json.dump(j,open(p,'w'));P=subprocess.Popen(['/tmp/gg','--serve'],env=env,stdout=open('/tmp/gg.log','a'));time.sleep(1)
ck('connects by itself after the lock ends',api('/api/device').get('ok'),api('/api/device'))
mode.update(tell=None,md5=True);P.terminate();P.wait();j=json.load(open(p));j['serial']='';json.dump(j,open(p,'w'));P=subprocess.Popen(['/tmp/gg','--serve'],env=env,stdout=open('/tmp/gg.log','a'));time.sleep(1)
b0=bad[0];r=api('/api/device');r2=api('/api/device');ck('terminal that accepts MD5 only',r.get('ok') and r2.get('ok') and bad[0]-b0==1,(r,r2,bad[0]-b0));mode['md5']=False
r=api('/api/find',{});print('find:',{k:r.get(k) for k in('connected','found','has','error')})
# website mock
calls=[]
def ph(p):x=os.urandom(16);return '1000$%s$%s'%(base64.b64encode(x).decode(),base64.b64encode(hashlib.pbkdf2_hmac('sha1',p.encode(),x,1000,32)).decode())
PO,PS=ph('246810'),ph('135791')
class W(http.server.BaseHTTPRequestHandler):
  def log_message(s,*a):pass
  def do_POST(s):
    b=json.loads(s.rfile.read(int(s.headers['Content-Length'])));f=s.path.split('/')[-1];calls.append((f,b))
    r={'gate_members':[dict(id=5001,name='سارة',phone='05',email=None,plan='g1',start_date=D(-1),end_date=D(9),status='active',card=None)],'gate_team':{'team':[dict(id=900001,kind='staff',name='t',active=True,start=D(-5),card='88')],'days':[]},'gate_pins':{'owner':PO,'staff':PS},'gate_save_member':5002}.get(f)
    o=json.dumps(r).encode();s.send_response(200);s.send_header('Content-Length',str(len(o)));s.end_headers();s.wfile.write(o)
threading.Thread(target=http.server.ThreadingHTTPServer(('127.0.0.1',9911),W).serve_forever,daemon=True).start()
api('/api/config',{**C,'cloudUrl':'http://localhost:9911','cloudKey':'k','token':'tok'});r=api('/api/sync',{});ck('website sync',r.get('ok')==2 and '5001' in users and '900001' in users and '1001' not in users,r)
ck('entries uploaded',sum(len(b['rows']) for f,b in calls if f=='gate_entries')==35 and all(b['token']=='tok' for _,b in calls))
ck('locked by number',api('/api/members')['_']==401);k=api('/api/login',{'pin':'135791'});h={'X-Glow':k.get('key','')};ck('staff',k.get('role')=='staff' and len(api('/api/members',None,h))==1 and api('/api/config',C,h)['_']==403 and api('/api/quit',{},h)['_']==403,k)
k=api('/api/login',{'pin':'246810'});h={'X-Glow':k.get('key','')};ck('owner',k.get('role')=='owner');r=api(f'/api/team?d1={D(-1)}&d2={D(0)}',None,h);ck('team + clock',r.get('clock')==7,r)
r=api('/api/members/save',dict(name='n',start=D(0),end=D(5),status='active'),h);ck('new number from website',r.get('id')=='5002',r)
f=''.join(open(E1+'/'+x,errors='ignore').read() for x in('gate-config.json','gate-log.txt'));ck('no secrets in files',PW not in f and '"tok"' not in f and 'T3st' not in f)
ck('modes 0600',all(os.stat(E1+'/'+x).st_mode&0o77==0 for x in os.listdir(E1)))
ck('quit',api('/api/quit',{},h).get('ok'));time.sleep(1.2);ck('stopped',P.poll()==0)
subprocess.run(['/tmp/gg'],env=env);t=urllib.request.urlopen('http://localhost:8787/').read();ck('icon starts it',len(t)>1e5);subprocess.run(['/tmp/gg'],env=env);ck('one copy only',subprocess.run('pgrep -fc "gg --serv[e]"',shell=True,capture_output=True,text=True).stdout.strip()=='1')
os.system('pkill -f "gg --serv[e]"')
