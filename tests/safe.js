// safe test run: nothing reaches Spotify, the lamp, Claude, the volume or the screen
process.env.NEO_WAVE_PORT=process.env.NEO_WAVE_PORT||"1";      // never the real Wave Link: nothing listens on port 1
const cp=require("child_process"),real=cp.spawn,{EventEmitter}=require("events");
cp.execFile=(f,a,o,cb)=>{if(typeof a=="function"){cb=a;a=[]}else if(typeof o=="function")cb=o;const n=String(f).split("/").pop();
 const j=(a||[]).join(" ");let out="";if(n=="osascript"&&/output volume/.test(j))out="50|false";if(n=="pmset")out=" 82%; discharging";
 setTimeout(()=>cb&&cb(n=="security"||n=="osascript"&&!out?new Error("stub "+n):null,out,""),5);const e=new EventEmitter();e.kill=()=>{};e.stdin={write(){},end(){}};e.stdout=new EventEmitter();e.stderr=new EventEmitter();return e};
cp.spawn=(f,a,o)=>{if(String(f).endsWith("/helper"))return real(process.execPath,[__dirname+"/helper-wrap.js",String(f)+"-real"],{...o,env:{...process.env,NODE_OPTIONS:""}});const e=new EventEmitter();e.kill=()=>{};e.stdin={write(){},end(){}};e.stdout=new EventEmitter();e.stderr=new EventEmitter();return e};
