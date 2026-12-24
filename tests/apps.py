# Checks buttons that open an app: the real icon in the outline of the glass, Handoff, and what stays on glass, and its other looks
import os,re,struct,sys,zlib
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
s=[dict([('key',l.split()[0])]+[x.split('=') for x in l.split()[1:]]) for l in re.findall(r'^SCENE (.*)',t,re.M)]
looks=s[8:]; s=s[:8]
need([x['key'] for x in s]==['1','2','3','5','6','7','1','7'],'keys missing: %s'%[x['key'] for x in s])
if len(s)==8:
    need([x['icon'] for x in s]==['true','true','false','false','false','true','true','true'],'which keys are an icon: %s'%[x['icon'] for x in s])
    need(all((x['icon']=='true')!=(x['glass']=='true') for x in s),'glass and icon at once, or neither')
    a,g=s[0],s[2]; need(a['side']==g['side'] and a['round']==g['round']=='0.2600','icon and glass differ in outline: %s %s / %s %s'%(a['side'],a['round'],g['side'],g['round']))
    need(float(s[1]['side'])<float(a['side'])*0.8,'no room for the name')
    need([x['badge'] for x in s]==['']*5+['iphone','',''],'Handoff badge: %s'%[x['badge'] for x in s])
need(re.findall(r'^WOULD (.*)',t,re.M)==['open Safari.app','take over Music.app','open Music.app'],'presses: %s'%re.findall(r'^WOULD (.*)',t,re.M))
need('round 0.52 ' in t,'the old standard roundness is not brought to the outline of an icon')
only=re.findall(r'^SNAP \S+/only\.png pictures=(.*?) ?lights',t,re.M); need(len(only)==1 and {x.split(':')[0] for x in only[0].split()}<={'5','8'} and '5:' in only[0],'one changed key, but the deck got: %s'%only)
p=re.findall(r'^SNAP .*packetErrors=(\d+)',t,re.M); need(p==['0']*5,'pictures: %s'%p); need('SHOT window 0' in t,'no picture of the window')
def dots(f):
    b=open(f,'rb').read(); w,h,deep,kind=struct.unpack('>IIBB',b[16:26]); i=8; z=b''
    while i<len(b):
        n=struct.unpack('>I',b[i:i+4])[0]
        if b[i+4:i+8]==b'IDAT': z+=b[i+8:i+8+n]
        i+=n+12
    k=deep//8; s=k*{2:3,6:4}[kind]; row=w*s; z=zlib.decompress(z); old=bytearray(row); rows=[]
    for y in range(h):
        f=z[y*(row+1)]; c=bytearray(z[y*(row+1)+1:(y+1)*(row+1)])
        for q in range(row if f else 0):
            a=c[q-s] if q>=s else 0; u=old[q]; d=old[q-s] if q>=s else 0; e=a+u-d
            c[q]=(c[q]+(a if f==1 else u if f==2 else (a+u)//2 if f==3 else a if abs(e-a)<=abs(e-u) and abs(e-a)<=abs(e-d) else u if abs(e-u)<=abs(e-d) else d))&255
        rows.append(c); old=c
    def at(x,y): p=rows[int(y*h)][int(x*w)*s:int(x*w)*s+s:k]; return tuple(p)+(() if len(p)==4 else (255,))
    return at
# the looks: Clear lies on glass, the others are the key, one nobody knows is the usual icon. Without them (another macOS) all are the usual one
if 'draws no other looks' in t: need(all(x['icon']=='true' and x['glass']=='false' for x in looks) and len(looks)==5,'no other looks, but not the usual icon either')
else:
    need([(x['key'],x['icon'],x['glass']) for x in looks]==[('1','true','true'),('3','true','false'),('5','true','false'),('6','true','false'),('7','true','false')],'looks: %s'%looks)
    d=sys.argv[1][:-4]+'/icons/looks/'; have=sorted(os.listdir(d)) if os.path.isdir(d) else []
    need(have==['Notes-clear.png','Notes-dark.png','Notes-tinted-0a84ff-dark.png','Notes-tinted-ff453a-bright.png'],'pictures of the looks: %s'%have)
    if len(have)==4:
        clear,dark,blue,red=(dots(d+f) for f in have)
        # Notes: a bar at the top, two lines below it, paper around them
        need(clear(.5,.17)[3]>120 and max(clear(.5,y)[3] for y in (.42,.6,.8))<8,'Clear is not see-through: %s'%[clear(.5,y) for y in (.17,.42,.6,.8)])
        need(max(clear(x/50,y)[3] for x in range(10,41) for y in (.875,.885,.895))<8,'Clear kept the light at its edge')
        need(max(dark(.5,.6)[:3])<70 and dark(.5,.6)[3]==255,'Dark: %s'%(dark(.5,.6),))
        need(max(blue(.5,.6)[:3])<90 and red(.5,.6)[0]>200 and red(.5,.6)[2]<120,'Tinted: %s %s'%(blue(.5,.6),red(.5,.6)))
print('apps:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
