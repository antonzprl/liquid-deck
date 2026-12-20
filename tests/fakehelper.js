const P="iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";const n={};
require("readline").createInterface({input:process.stdin}).on("line",l=>{const p=l.split(" ");if(p[0]=="spec"||p[0].startsWith("mirror"))console.log("IMG "+p[1]+" "+P);
 if(p[0]=="spec"){const k=p[2]+"x"+p[3];if(!n[k]){n[k]=1;console.error("draws "+k)}}if(p[0]=="press"){console.log("1");setTimeout(()=>console.log("0"),400)}}).on("close",()=>process.exit());
