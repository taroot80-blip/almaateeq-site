/* أصوات متجر مريم: ناعمة جدًا، مصنوعة في المتصفح (بلا ملفات)، ويطفئها زر الجرس.
   - البيانو: نغمات صندوق موسيقى على سلّم خماسي، لكل زر نغمته.
   - تثبيت الاختيار: جرس صغير بنغمتين.
   - الضغط العام: نقرة خشبية خافتة؛ والأقسام نقرة أرقّ؛ والقلب فقاعة؛ والسلة ثلاث نغمات صاعدة.
   - فتح اللوحة وإغلاقها: نفَس هواء قصير. وتبديل الواجهة واللغة: لمعة زجاجية. */
(function(){
"use strict";
var on=true;try{on=localStorage.getItem("mm-snd")!=="0"}catch(e){}
var ac=null,out=null,last=0;
function ctx(){if(!on)return null;
  if(!ac){var A=window.AudioContext||window.webkitAudioContext;if(!A)return null;ac=new A();
    var lp=ac.createBiquadFilter();lp.type="lowpass";lp.frequency.value=4200;lp.Q.value=.3;
    out=ac.createGain();out.gain.value=.55;out.connect(lp);lp.connect(ac.destination)}
  if(ac.state==="suspended")ac.resume();return ac}
function tone(f,t0,dur,g,type,f2){var c=ctx();if(!c)return;var t=c.currentTime+(t0||0),o=c.createOscillator(),v=c.createGain();
  o.type=type||"sine";o.frequency.setValueAtTime(f,t);if(f2)o.frequency.exponentialRampToValueAtTime(f2,t+Math.min(dur,.12));
  v.gain.setValueAtTime(0,t);v.gain.linearRampToValueAtTime(g,t+.006);v.gain.exponentialRampToValueAtTime(.0001,t+dur);
  o.connect(v);v.connect(out);o.start(t);o.stop(t+dur+.02)}
function pluck(f,t0,g,d){tone(f,t0,d||.42,g||.05);tone(f*2,t0,(d||.42)*.45,(g||.05)*.18);tone(f*3.01,t0,(d||.42)*.2,(g||.05)*.05)}
function air(up,t0){var c=ctx();if(!c)return;var t=c.currentTime+(t0||0),n=c.sampleRate*.3,b=c.createBuffer(1,n,c.sampleRate),d=b.getChannelData(0);
  for(var i=0;i<n;i++)d[i]=(Math.random()*2-1);var s=c.createBufferSource();s.buffer=b;var bp=c.createBiquadFilter();bp.type="bandpass";bp.Q.value=1.1;
  bp.frequency.setValueAtTime(up?500:1700,t);bp.frequency.exponentialRampToValueAtTime(up?1700:500,t+.26);
  var v=c.createGain();v.gain.setValueAtTime(0,t);v.gain.linearRampToValueAtTime(.022,t+.07);v.gain.exponentialRampToValueAtTime(.0001,t+.28);
  s.connect(bp);bp.connect(v);v.connect(out);s.start(t);s.stop(t+.3)}
var SCALE=[587.33,659.25,739.99,880,987.77,1174.66,1318.51,1479.98,1760,1975.53,2349.32];
function gap(ms){var n=Date.now();if(n-last<ms)return false;last=n;return true}
window.SFX={
  get on(){return on},
  set:function(v){on=!!v;try{localStorage.setItem("mm-snd",on?"1":"0")}catch(e){}if(on){ctx();pluck(880,0,.04);pluck(1318.51,.09,.035,.6)}},
  piano:function(i){pluck(SCALE[Math.max(0,Math.min(SCALE.length-1,i))],0,.04,.38)},
  lock:function(){pluck(1760,0,.035,.9);pluck(2637,.07,.022,1.1)},
  tap:function(){if(gap(40))tone(560,0,.07,.05,"sine",380)},
  chip:function(){if(gap(40))tone(760,0,.06,.035,"triangle",560)},
  card:function(){if(gap(60)){tone(440,0,.09,.04,"sine",330);air(true,.01)}},
  open:function(){air(true)},close:function(){air(false)},
  fav:function(){tone(660,0,.16,.045,"sine",1050);tone(1320,.05,.12,.015)},
  add:function(){pluck(783.99,0,.04);pluck(987.77,.075,.038);pluck(1174.66,.15,.036,.6)},
  ok:function(){pluck(1174.66,0,.035);pluck(1567.98,.08,.03,.6)},
  err:function(){tone(247,0,.22,.05,"sine",196)},
  glass:function(){[1567.98,2093,2637.02].forEach(function(f,i){tone(f,i*.035,.5,.016)})}
};
/* نقرات عامة: كل ضغطة لها صوت بحسب نوعها (البيانو له أصواته الخاصة) */
document.addEventListener("pointerdown",function(e){if(!on)return;ctx();var t=e.target;if(!t||!t.closest)return;
  if(t.closest("#pmenu,.pv,#clk,[data-snd=no]"))return;
  if(t.closest("[data-fav]"))return SFX.fav();
  if(t.closest(".chip"))return SFX.chip();
  if(t.closest(".card,[data-p]"))return SFX.card();
  if(t.closest("[data-md],[data-fn],[data-lang],#sndB"))return;
  if(t.closest("button,a,[role=button],select,label,.opt"))SFX.tap()},{capture:true,passive:true});
/* تهيئة الصوت مع أول لمسة في أي مكان، فلا تتأخر النغمة الأولى في البيانو */
document.addEventListener("touchstart",function(){if(on)ctx()},{capture:true,passive:true});
})();
