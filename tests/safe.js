// safe test run: nothing reaches Spotify, Music, Cider, the lamp, Claude, the volume or the screen. NEO_VOLUME_MS: how long macOS takes to say how loud it is
process.env.NEO_HOOKS=process.env.NEO_HOOKS||"off";process.env.NEO_WAVE_PORT=process.env.NEO_WAVE_PORT||"1";      // never the real Wave Link: nothing listens on port 1
process.env.NEO_CIDER_PORT=process.env.NEO_CIDER_PORT||"1";    // nor the real Cider
const songs=require("./songs");
const cp=require("child_process"),real=cp.spawn,{EventEmitter}=require("events");
cp.execFile=(f,a,o,cb)=>{if(typeof a=="function"){cb=a;a=[]}else if(typeof o=="function")cb=o;const n=String(f).split("/").pop();
 const j=(a||[]).join(" ");let out="";if(n=="osascript"&&/output volume/.test(j))out="50|false";if(n=="pmset")out=" 82%; discharging";
 const song=n=="osascript"?songs.run(a||[]):null;if(song)out=song.out||"";if(n=="open")songs.note("OPEN "+j);
 setTimeout(()=>cb&&cb(n=="security"||n=="osascript"&&!out&&!(song&&song.out!==undefined)?new Error("stub "+n):null,out,song&&song.err||""),out=="50|false"?+process.env.NEO_VOLUME_MS||5:5);const e=new EventEmitter();e.kill=()=>{};e.stdin={write(){},end(){}};e.stdout=new EventEmitter();e.stderr=new EventEmitter();return e};
cp.spawn=(f,a,o)=>{if(String(f).endsWith("/helper"))return real(process.execPath,[__dirname+"/helper-wrap.js",String(f)+"-real"],{...o,env:{...process.env,NODE_OPTIONS:""}});const e=new EventEmitter();e.kill=()=>{};e.stdin={write(){},end(){}};e.stdout=new EventEmitter();e.stderr=new EventEmitter();return e};
// NEO_CLOCK=9:41 for pictures: the Infobar shows this time today
if(process.env.NEO_CLOCK){const[h,m]=process.env.NEO_CLOCK.split(":").map(Number),R=Date,at=new R();at.setHours(h,m,0,0);const off=at-R.now();globalThis.Date=class extends R{constructor(...a){a.length?super(...a):super(R.now()+off)}}}
