/* ===== ترميز الصفحات: CCITT G4، وPNG أحادي/رمادي، وكاتب PDF ===== */
const G4=(()=>{
  const WT='00110101 000111 0111 1000 1011 1100 1110 1111 10011 10100 00111 01000 001000 000011 110100 110101 101010 101011 0100111 0001100 0001000 0010111 0000011 0000100 0101000 0101011 0010011 0100100 0011000 00000010 00000011 00011010 00011011 00010010 00010011 00010100 00010101 00010110 00010111 00101000 00101001 00101010 00101011 00101100 00101101 00000100 00000101 00001010 00001011 01010010 01010011 01010100 01010101 00100100 00100101 01011000 01011001 01011010 01011011 01001010 01001011 00110010 00110011 00110100'.split(' ');
  const WM='11011 10010 010111 0110111 00110110 00110111 01100100 01100101 01101000 01100111 011001100 011001101 011010010 011010011 011010100 011010101 011010110 011010111 011011000 011011001 011011010 011011011 010011000 010011001 010011010 011000 010011011'.split(' ');
  const BT='0000110111 010 11 10 011 0011 0010 00011 000101 000100 0000100 0000101 0000111 00000100 00000111 000011000 0000010111 0000011000 0000001000 00001100111 00001101000 00001101100 00000110111 00000101000 00000010111 00000011000 000011001010 000011001011 000011001100 000011001101 000001101000 000001101001 000001101010 000001101011 000011010010 000011010011 000011010100 000011010101 000011010110 000011010111 000001101100 000001101101 000011011010 000011011011 000001010100 000001010101 000001010110 000001010111 000001100100 000001100101 000001010010 000001010011 000000100100 000000110111 000000111000 000000100111 000000101000 000001011000 000001011001 000000101011 000000101100 000001011010 000001100110 000001100111'.split(' ');
  const BM='0000001111 000011001000 000011001001 000001011011 000000110011 000000110100 000000110101 0000001101100 0000001101101 0000001001010 0000001001011 0000001001100 0000001001101 0000001110010 0000001110011 0000001110100 0000001110101 0000001110110 0000001110111 0000001010010 0000001010011 0000001010100 0000001010101 0000001011010 0000001011011 0000001100100 0000001100101'.split(' ');
  const XM='00000001000 00000001100 00000001101 000000010010 000000010011 000000010100 000000010101 000000010110 000000010111 000000011100 000000011101 000000011110 000000011111'.split(' ');
  const V={0:'1',1:'011',2:'000011',3:'0000011','-1':'010','-2':'000010','-3':'0000010'};
  return function encode(bits,w,h){ // bits: Uint8Array w*h، 1 = أسود
    const out=new Uint8Array(Math.max(1024,(w*h)>>2));let buf=out,len=0,acc=0,n=0;
    const put=s=>{for(let i=0;i<s.length;i++){acc=(acc<<1)|(s.charCodeAt(i)&1);if(++n===8){if(len>=buf.length){const nb=new Uint8Array(buf.length*2);nb.set(buf);buf=nb}buf[len++]=acc;acc=0;n=0}}};
    const run=(r,black)=>{const T=black?BT:WT,M=black?BM:WM;
      while(r>=2560){put(XM[12]);r-=2560}
      if(r>=64){const m=r>>6;put(m<=27?M[m-1]:XM[m-28]);r&=63}
      put(T[r])};
    let ref=new Uint8Array(w),cur;
    // أول عنصر متغيّر بعد x (أكبر منه) لونه c في السطر L، مع اعتبار ما قبل البداية أبيض
    const nextChange=(L,x,c)=>{for(let i=x<0?0:x+1;i<w;i++){const prev=i===0?0:L[i-1];if(L[i]!==prev&&L[i]===c)return i}return w};
    const nextAny=(L,x)=>{for(let i=x+1;i<w;i++)if(L[i]!==L[i-1])return i;return w};
    for(let y=0;y<h;y++){
      cur=bits.subarray(y*w,y*w+w);
      let a0=-1,color=0;
      while(a0<w){
        let a1=w;for(let i=a0<0?0:a0+1;i<w;i++)if(cur[i]!==color){a1=i;break}
        const b1=nextChange(ref,a0,1-color),b2=b1<w?nextAny(ref,b1):w;
        if(b2<a1){put('0001');a0=b2;continue}
        const d=a1-b1;
        if(d>=-3&&d<=3){put(V[d]);a0=a1;color=1-color;continue}
        let a2=w;for(let i=a1+1;i<w;i++)if(cur[i]===color){a2=i;break}
        put('001');run(a1-(a0<0?0:a0),color===1);run(a2-a1,color===0);a0=a2;
      }
      ref=cur;
    }
    put('000000000001000000000001');if(n)put('0'.repeat(8-n));
    return buf.slice(0,len);
  };
})();

const CRC=(()=>{const t=new Uint32Array(256);for(let n=0;n<256;n++){let c=n;for(let k=0;k<8;k++)c=c&1?0xEDB88320^(c>>>1):c>>>1;t[n]=c>>>0}
  return (u8,c=0xFFFFFFFF)=>{for(let i=0;i<u8.length;i++)c=t[(c^u8[i])&255]^(c>>>8);return c}})();
async function zlib(u8){const s=new Blob([u8]).stream().pipeThrough(new CompressionStream('deflate'));return new Uint8Array(await new Response(s).arrayBuffer())}
function chunk(type,data){const b=new Uint8Array(12+data.length),dv=new DataView(b.buffer);dv.setUint32(0,data.length);
  for(let i=0;i<4;i++)b[4+i]=type.charCodeAt(i);b.set(data,8);dv.setUint32(8+data.length,(CRC(b.subarray(4,8+data.length))^0xFFFFFFFF)>>>0);return b}
async function pngGray(px,w,h,depth){ // depth 1: px 1=أسود ؛ depth 8: px = درجة الرمادي
  const stride=depth===1?Math.ceil(w/8):w,raw=new Uint8Array((stride+1)*h);
  for(let y=0;y<h;y++){const o=y*(stride+1)+1,r=y*w;
    if(depth===1){for(let x=0;x<w;x++)if(!px[r+x])raw[o+(x>>3)]|=0x80>>(x&7)}      // 1 = أبيض في PNG
    else raw.set(px.subarray(r,r+w),o)}
  const ih=new Uint8Array(13),dv=new DataView(ih.buffer);dv.setUint32(0,w);dv.setUint32(4,h);ih[8]=depth;ih[9]=0;
  return new Blob([new Uint8Array([137,80,78,71,13,10,26,10]),chunk('IHDR',ih),chunk('IDAT',await zlib(raw)),chunk('IEND',new Uint8Array(0))],{type:'image/png'})}

/* كاتب PDF صغير: كل صفحة صورة واحدة، وأرقام صفحاته أرقام الكتاب */
function buildPdf(items,labels){ // item: {w,h,jpeg:Blob} أو {w,h,g4:Uint8Array}
  const parts=[],off=[];let pos=0;
  const add=p=>{parts.push(p);pos+=typeof p==='string'?p.length:(p.size??p.length)};
  const obj=(i,body)=>{off[i]=pos;add(i+' 0 obj\n');body();add('\nendobj\n')};
  const n=items.length,kids=[];for(let k=0;k<n;k++)kids.push((3+k*3)+' 0 R');
  add('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n');
  obj(1,()=>add('<< /Type /Catalog /Pages 2 0 R /PageLabels << /Nums ['+labels.map((l,i)=>i+' << /P ('+String(l).replace(/[^0-9A-Za-z\- ]/g,'')+') >>').join(' ')+'] >> >>'));
  obj(2,()=>add('<< /Type /Pages /Kids ['+kids.join(' ')+'] /Count '+n+' >>'));
  items.forEach((it,k)=>{const p=3+k*3,c=p+1,im=p+2,W=(it.w*72/150).toFixed(2),H=(it.h*72/150).toFixed(2),cs='q '+W+' 0 0 '+H+' 0 0 cm /Im0 Do Q';
    obj(p,()=>add('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 '+W+' '+H+'] /Resources << /XObject << /Im0 '+im+' 0 R >> >> /Contents '+c+' 0 R >>'));
    obj(c,()=>add('<< /Length '+cs.length+' >>\nstream\n'+cs+'\nendstream'));
    obj(im,()=>{const data=it.jpeg||it.g4,L=data.size??data.length;
      add('<< /Type /XObject /Subtype /Image /Width '+it.w+' /Height '+it.h+' '+(it.jpeg
        ?'/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode'
        :'/ColorSpace /DeviceGray /BitsPerComponent 1 /Filter /CCITTFaxDecode /DecodeParms << /K -1 /Columns '+it.w+' /Rows '+it.h+' >>')+' /Length '+L+' >>\nstream\n');
      add(data);add('\nendstream')})});
  const total=3+n*3,xref=pos;let x='xref\n0 '+total+'\n0000000000 65535 f \n';
  for(let i=1;i<total;i++)x+=String(off[i]).padStart(10,'0')+' 00000 n \n';
  add(x+'trailer\n<< /Size '+total+' /Root 1 0 R >>\nstartxref\n'+xref+'\n%%EOF\n');
  return new Blob(parts.map(p=>typeof p==='string'?Uint8Array.from(p,ch=>ch.charCodeAt(0)):p),{type:'application/pdf'});
}
if(typeof module!=='undefined')module.exports={G4,pngGray,buildPdf};
