const cp=require("child_process"),h=cp.spawn(process.argv[2],[],{stdio:["pipe","pipe","ignore"]});let on=false,b="",o="";
process.stdin.on("data",d=>{b+=d;const l=b.split("\n");b=l.pop();for(const x of l){if(x.startsWith("press ")){on=!on;setTimeout(()=>console.log(on?"1":"0"),120)}else h.stdin.write(x+"\n")}});
h.stdout.on("data",d=>{o+=d;const l=o.split("\n");o=l.pop();for(const x of l)if(x.startsWith("IMG"))console.log(x)});process.stdin.on("end",()=>{h.kill();process.exit()});
