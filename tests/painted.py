# Checks the painted screensavers: that they move, hold still in low power, take their settings, never jump, that every wheel meshes, and that they cost no more than Drops
import json,re,struct,sys,zlib
t=open(sys.argv[1]).read(); chip=open(sys.argv[2]).read(); D=sys.argv[3]; bad=[]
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
        old=r; rows.append([tuple(r[x*s+j*k] for j in range(3)) for x in range(w)])
    return rows
def apart(a,b): return sum(abs(p-q) for r,s in zip(a[::4],b[::4]) for x,y in zip(r[::4],s[::4]) for p,q in zip(x,y))/(len(a[::4])*len(a[0][::4])*3)
kinds=['blossoms','neon','pixels','clockwork']
v=[(l.split()[0],int(re.search(r'frames=(\d+)',l)[1])) for l in re.findall(r'^SAVER (.*)',t,re.M)]
need([k for k,_ in v]==kinds+['clockwork','clockwork','-'],'when they run: %s'%v)
if len(v)==7:
    for k,n in v[:4]: need(n>=15,'%s hardly moves: %d frames'%(k,n))
    need(v[5][1]-v[4][1]<=1,'in low power it must hold still: %s'%v[4:6])
s={n:set(int(x.split(':')[0]) for x in p.split()) for n,p in re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights',t,re.M)}
for n in kinds: need(s.get(n)==set(range(9)),n+': not every key was drawn: %s'%s.get(n))
need('screensaver ' not in ''.join(re.findall(r'^LOG .*(?:Error|error).*',t+chip,re.M)),'a shader does not work')
p={n:dots('%s/%s.png'%(D,n)) for n in kinds+['bare','ember','big','steel','buttons','both','all']}
for a,b in (('blossoms','bare'),('both','all'),('neon','ember'),('pixels','big'),('clockwork','steel'),('blossoms','neon'),('pixels','clockwork')): need(apart(p[a],p[b])>3,'%s and %s look the same: %.1f'%(a,b,apart(p[a],p[b])))
need(apart(p['ember'],p['both'])>1,'no petals in front of the city: %.1f'%apart(p['ember'],p['both']))
grey=lambda q: sum(max(x)-min(x) for r in q[::4] for x in r[::4])/(len(q[::4])*len(q[0][::4]))
need(grey(p['steel'])<0.6*grey(p['clockwork']),'steel is not grey: %.1f %.1f'%(grey(p['steel']),grey(p['clockwork'])))
# drawn alone, on three models
loops={k:(float(a),float(b)) for k,a,b in re.findall(r'^LOOP (\w+) step=([\d.]+) over=([\d.]+)',chip,re.M)}
need(set(loops)==set(kinds),'loops: %s'%loops)
for k,(a,b) in loops.items(): need(0<b<1.6*a+0.3,'%s jumps where it begins again: %.2f, otherwise %.2f'%(k,b,a))
mesh=[(b,int(n),float(w)) for b,n,w in re.findall(r'^MESH (\w+) pairs=(\d+) worst=([\d.]+)',chip,re.M)]
need(len(mesh)==9 and all(n>=6 and w<0.02 for _,n,w in mesh),'the wheels do not mesh: %s'%mesh)
cost={(b,k):float(c) for b,k,c in re.findall(r'^CHIP (\w+) (\w+) ([\d.]+) ms',chip,re.M)}
for b in ('neo','xl','plus'):
    for k in kinds: need(cost.get((b,k),99)<=max(2.5*cost.get((b,'drops'),0),6),'%s takes the graphics chip %.1f ms on %s, Drops %.1f'%(k,cost.get((b,k),99),b,cost.get((b,'drops'),0)))
q=dots(D+'/neo-pixels1.png'); block=lambda x,y: {q[24+y*8+j][24+x*8+i] for j in range(8) for i in range(8)}         # the first key begins at 24, a pixel of the picture is 8 wide
need(all(len(block(x,y))==1 for x in range(4,20) for y in range(4,20)),'the pixels are not sharp')
for n in ('sunset','neon','tiles','adjust','petals','chunky'): need('SHOT %s 0'%n in t,'no picture: '+n)
c=json.load(open(D+'/settings.json')).get('saverLooks'); need(c=={'blossoms':{'branch':False},'neon':{'colors':'ember'},'pixels':{'big':2},'clockwork':{'colors':'steel','patina':0}},'settings.json: %s'%c)
print('painted:','FAILED '+'; '.join(bad) if bad else 'ok, chip on neo '+', '.join('%s %.1f ms'%(k,cost[('neo',k)]) for k in kinds+['drops']))
sys.exit(bool(bad))
