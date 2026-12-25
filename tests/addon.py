# A made-up add-on in the data folder: its button is there, it goes over every other key and leaves nothing behind, its switch works, and a mistake in it stops nothing
import json,os,re,struct,sys,zlib
t,d=open(sys.argv[1]).read(),sys.argv[2]; bad=[]
def need(ok,what):
    if not ok: bad.append(what)
p={n:l for n,l in re.findall(r'^SNAP \S+/(\w+)\.png (.*)',t,re.M)}
need(list(p)==['start','out','pressed','home'],'pictures: %s'%list(p))
def green(n):         # how many pixels of the visitor, key by key
    b=open(d+'/'+n+'.png','rb').read(); w,h,deep,kind=struct.unpack('>IIBB',b[16:26]); i=8; z=b''
    while i<len(b):
        l=struct.unpack('>I',b[i:i+4])[0]
        if b[i+4:i+8]==b'IDAT': z+=b[i+8:i+8+l]
        i+=l+12
    k=deep//8; s=k*{2:3,6:4}[kind]; row=w*s; z=zlib.decompress(z); old=bytearray(row); out=[0]*8
    for y in range(h):
        f=z[y*(row+1)]; c=bytearray(z[y*(row+1)+1:(y+1)*(row+1)])
        for q in range(row if f else 0):
            a=c[q-s] if q>=s else 0; u=old[q]; g=old[q-s] if q>=s else 0; e=a+u-g
            c[q]=(c[q]+(a if f==1 else u if f==2 else (a+u)//2 if f==3 else a if abs(e-a)<=abs(e-u) and abs(e-a)<=abs(e-g) else u if abs(e-u)<=abs(e-g) else g))&255
        for x in range(w):
            if c[x*s+k]>200 and c[x*s]<90 and c[x*s+2*k]<90 and y*320//h<248: out[min(3,x*4//w)+4*min(1,y*2*320//h//248)]+=1
        old=c
    return out
if not bad:
    need(sum(green('start')+green('home'))==0,'nothing may stay behind: %s, %s'%(green('start'),green('home')))
    for n in ('out','pressed'): g=green(n); need(g[1]==0 and min(g[:1]+g[2:])>500,'it has to be on every key but its own, %s: %s'%(n,g))
need(re.findall(r'^CONNECTED .*?addons=(\S*)',t,re.M)==['','sample',''],'the switch: %s'%re.findall(r'^CONNECTED.*',t,re.M))
m=re.findall(r'^MISSING (.*)',t,re.M); need([x.split(',')[0]=='1' for x in m]==[True,False],'what is not set up: %s'%m)
s=d+'/../home-addon/.claude/settings.json'; need(not os.path.exists(s) or json.load(open(s))=={},'settings.json has to be as before')
log=open(d+'/engine.log').read() if os.path.exists(d+'/engine.log') else ''; need('add-on 1: ready' in log and log.count('a mistake')==1 and 'PRIVATE' not in log and 'sample' not in log,'the log')
own=open(d+'/addons/visitor/log.txt').read(); need('PRIVATE' in own,'its own log has the details'); need(len(re.findall(r'^\S+ touched$',own,re.M))==3,'it hears of every press, also of a button with its own action: %d'%len(re.findall(r'^\S+ touched$',own,re.M))); got=re.findall(r'^\S+ (press|hold)$',own,re.M); need('now used=number front=boolean dictating=boolean focus=boolean music=boolean' in own,'what goes on: %s'%re.findall(r'now .*',own)); need(got==['press'],'one short press has to arrive as one: %s'%got)
for n in ('off','on','card'): need('SHOT %s 0'%n in t,'no picture of the window: '+n)
need(all('packetErrors=0' in l for l in p.values()),'packets')
print('add-ons: '+('; '.join(bad) if bad else 'ok')); sys.exit(bool(bad))
