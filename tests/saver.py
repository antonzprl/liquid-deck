# Checks the screensaver: when it starts, that it moves, that the first press only ends it, and that no key waits for a slow deck
import json,re,struct,sys,zlib
t=open(sys.argv[1]).read(); D=sys.argv[2]; bad=[]
def need(ok,what):
    if not ok: bad.append(what)
def dots(path):       # the colors of a PNG, every 4th pixel
    d=open(path,'rb').read(); w,h,deep,kind=struct.unpack('>IIBB',d[16:26]); z=b''; i=8
    while i<len(d):
        n,=struct.unpack('>I',d[i:i+4]); z+=d[i+8:i+8+n] if d[i+4:i+8]==b'IDAT' else b''; i+=n+12
    k=deep//8; s=k*{2:3,6:4}[kind]; row=w*s; z=zlib.decompress(z); old=bytearray(row); rows=[]
    for y in range(h):
        f=z[y*(row+1)]; r=bytearray(z[y*(row+1)+1:(y+1)*(row+1)])
        for x in range(row):
            a=r[x-s] if x>=s else 0; b=old[x]; c=old[x-s] if x>=s else 0
            if f==1: r[x]=(r[x]+a)&255
            elif f==2: r[x]=(r[x]+b)&255
            elif f==3: r[x]=(r[x]+(a+b)//2)&255
            elif f==4:
                p=a+b-c; q=min((abs(p-a),0,a),(abs(p-b),1,b),(abs(p-c),2,c)); r[x]=(r[x]+q[2])&255
        old=r
        if y%4==0: rows.append([tuple(r[x*s+j*k] for j in range(3)) for x in range(0,w,4)])
    return rows
def apart(a,b): return sum(abs(p-q) for r,s in zip(a,b) for x,y in zip(r,s) for p,q in zip(x,y))/(len(a)*len(a[0])*3)
v=[dict([('kind',l.split()[0])]+[x.split('=') for x in l.split()[1:]]) for l in re.findall(r'^SAVER (.*)',t,re.M)]
want=['-','clock','-','clock','-','-','drops','silk','-','clock','clock','-']
need([x['kind'] for x in v]==want,'when it runs: %s'%[x['kind'] for x in v])
if len(v)==len(want):
    f=[int(x['frames']) for x in v]
    need(f[1]>=15,'the clock hardly moved: %d'%f[1]); need(f[6]>=12 and f[7]>=12,'drops and silk hardly moved: %s'%f[6:8])
    # low power: one picture, one more for the window, one more if the minute changes
    need(1<=f[9]<=3 and f[10]-f[9]<=1,'in low power it must hold still: %s'%f[9:11]); need([x['dark'] for x in v[4:6]]==['true','false'],'after it the deck goes dark, a press brings it back')
    need(v[6]['mirrors']=='1' and v[6]['face']=='true','the window does not show it')
st=re.findall(r'^STATE page=(\d)',t,re.M); need(st==['0','0','0'],'the first press must only end it: pages %s'%st)
s={n:({int(x.split(':')[0]) for x in p.split()},e) for n,p,e in re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights.*packetErrors=(\d+)',t,re.M)}
for n in ('clock','back','drops','silk','lit','lit2'): need(s.get(n,(set(),0))==(set(range(9)),'0'),n+': not every key was drawn: %s'%(s.get(n),))
p={n:dots(D+'/'+n+'.png') for n in ('before','clock','back','dark','lit','drops','silk','red','dark2','lit2')}
need(apart(p['before'],p['clock'])>12,'the clock does not cover the buttons')
for a,b in (('before','back'),('before','lit'),('red','lit2')): need(apart(p[a],p[b])<3,'%s and %s should look the same: %.1f'%(a,b,apart(p[a],p[b])))
for n in ('dark','dark2'): need(max(max(x) for r in p[n] for x in r)<8,n+': something still shines')
need(any(x[0]>35 and x[1]<12 and x[2]<12 for x in p['red'][-6]),'the touch lights are not red')
need(set(re.findall(r'^TOLD (\d+ \d+)',t,re.M))<={'3 2'},'lights and going dark must not need commands: %s'%re.findall(r'^TOLD.*',t,re.M))
for n in ('drops','settings'): need('SHOT %s 0'%n in t,'no picture: '+n)
c=json.load(open(D+'/settings.json')); need(c.get('saver')=='clock' and c.get('saverAfter')==5,'settings.json: %s'%c)
print('saver:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
