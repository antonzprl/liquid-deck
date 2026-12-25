// safe test run: nothing reaches Spotify, Music, Cider, the lamp, Claude, the volume or the screen
process.env.NEO_WAVE_PORT=process.env.NEO_WAVE_PORT||"1";      // never the real Wave Link: nothing listens on port 1
process.env.NEO_CIDER_PORT=process.env.NEO_CIDER_PORT||"1";    // nor the real Cider
const songs=require("./songs");
const cp=require("child_process"),real=cp.spawn,{EventEmitter}=require("events");
cp.execFile=(f,a,o,cb)=>{if(typeof a=="function"){cb=a;a=[]}else if(typeof o=="function")cb=o;const n=String(f).split("/").pop();
 const j=(a||[]).join(" ");let out="";if(n=="osascript"&&/output volume/.test(j))out="50|false";
 const song=n=="osascript"?songs.run(a||[]):null;if(song)out=song.out||"";if(n=="open")songs.note("OPEN "+j);
 setTimeout(()=>cb&&cb(n=="security"||n=="osascript"&&!out&&!(song&&song.out!==undefined)?new Error("stub "+n):null,out,song&&song.err||""),5);const e=new EventEmitter();e.kill=()=>{};e.stdin={write(){},end(){}};e.stdout=new EventEmitter();e.stderr=new EventEmitter();return e};
cp.spawn=(f,a,o)=>String(f).endsWith("/helper")?real(process.execPath,[__dirname+"/fakehelper.js"],{...o,env:{}}):real(f,a,o);
