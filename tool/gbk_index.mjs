import fs from 'node:fs';
// WHATWG gbk decoder, lead 81..FE, trail 40..FE (7F unused).
const decode=new TextDecoder('gbk',{fatal:true});
const codes=Buffer.alloc(126*191*2);
for(let a=129;a<=254;a++)for(let b=64;b<=254;b++){
 if(b===127)continue;
 try{codes.writeUInt16LE(decode.decode(Uint8Array.of(a,b)).charCodeAt(0),2*((a-129)*191+b-64));}catch{}
}
fs.writeFileSync('assets/media/gbk.bin',codes);
