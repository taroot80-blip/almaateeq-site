# واجهة الماك هي واجهة ويندوز نفسها مع تعديلات قليلة
import os
os.chdir(os.path.dirname(os.path.abspath(__file__)))
s=open('../../../apps/glow/gate/ui.html',encoding='utf-8').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a); s=s.replace(a,b)
r('إن سأل ويندوز عن السماح للبرنامج بالشبكة أثناء البحث، فاضغطي Allow access.','إن سأل الماك عن السماح للبرنامج بالأجهزة على الشبكة المحلية، فاضغطي «سماح» (Allow).',2)
r('If Windows asks about network access during the search, click Allow access.','If macOS asks to find devices on your local network, click Allow.')
r('<button class="btn ghost" type="button" id="updC">البحث عن تحديث</button>','<button class="btn ghost" type="button" id="updC" hidden>البحث عن تحديث</button><button class="btn ghost" type="button" id="quitB">إيقاف البرنامج</button>')
r('<p class="note" id="cNote">','<p class="note" id="dvWhy" role="status" hidden style="color:#ff9d9d;font-weight:700"></p>\n    <p class="note" id="cNote">')
r('d.querySelector("span").textContent=`متصل · ${j.model||"الجهاز"}`}','d.querySelector("span").textContent=`متصل · ${j.model||"الجهاز"}`;$("#dvWhy").hidden=true}')
r('d.querySelector("span").textContent="الجهاز غير متصل"}','d.querySelector("span").textContent="الجهاز غير متصل";const y=$("#dvWhy");y.hidden=e.message==="locked";y.textContent=e.message}')
r('$("#updC").onclick=','''$("#quitB").onclick=async()=>{if(!await ask({title:"إيقاف البرنامج",what:["تتوقف هذه الصفحة وتحديث المشتركات من الموقع.","يبقى الباب يعمل للمسجلات في الجهاز."],back:"افتحي Glow Gate من التطبيقات ليعمل من جديد.",yes:"إيقاف"}))return;try{await api("/api/quit",{});document.body.innerHTML='<p style="padding:80px 24px;text-align:center;font-size:24px">توقف Glow Gate. يمكن إغلاق هذه الصفحة.</p>'}catch(x){toast(x.message)}};
$("#updC").onclick=''')
r('"إن سأل الماك','"إيقاف البرنامج":"Stop the program","تتوقف هذه الصفحة وتحديث المشتركات من الموقع.":"This page and the member updates from the website stop.","يبقى الباب يعمل للمسجلات في الجهاز.":"The door keeps working for those registered in the terminal.","افتحي Glow Gate من التطبيقات ليعمل من جديد.":"Open Glow Gate from Applications to start it again.","إيقاف":"Stop","إن سأل الماك')
i=s.index('</style>');s=s[:i]+'''
/* شاشات كبيرة مثل iMac: كل شيء أكبر، والصفحة تملأ العرض */
@media (min-width:1500px){html{zoom:1.3}}
@media (min-width:1900px){html{zoom:1.6}}
@media (min-width:2500px){html{zoom:1.9}}
'''+s[i:]
open('ui.html','w',encoding='utf-8').write(s)
