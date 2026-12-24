# Checks the first start of a new user on the simulated Neo: what is there, what asks to be set up, switching Claude on and off
import json,os,plistlib,re,struct,sys,zlib
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
need('glass room: ready' in t,'live glass did not start'); need('engine connected' in t,'engine did not connect')
# macOS counts the microphone meter as part of the app: a permission text that is missing there stops the meter
plist=lambda p: plistlib.load(open(p,'rb'))
need(not [k for k in plist('engine/miclevel.plist') if k.endswith('UsageDescription') and not plist('app/Info.plist').get(k)],'permission texts of the microphone meter are missing in app/Info.plist')
need('slots=vol,play,skip,focus,-,app,keys,folder' in t,'not the standard page')
s=re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) lights.*packetErrors=(\d+)',t,re.M)
need([x[0] for x in s]==['rest','press','setup','usage','ready','second'],'pictures missing: %s'%[x[0] for x in s])
need('lights=8:strip 9:strip' in t,'touch lights do not show gradients')
for n,p,e in s:
    need(e=='0',n+': packet errors')
    if n=='rest': need(len(p.split())>=9,n+': not every key was drawn')
for n in ('window','connections','sun','case','try','turned','straight','back'): need(f'SHOT {n} 0' in t,'no picture of the window: '+n)
c=re.findall(r'^CONNECTED (.*)',t,re.M)
need([('usage=true' in x,'messages=true' in x) for x in c]==[(False,False),(True,True),(False,False)],'connections: %s'%c)
need(all(x.endswith('error=') for x in c),'connection errors: %s'%c)
need([x.split()[-1] for x in re.findall(r'^SUN .*',t,re.M)]==['day','night','day','night','day','dawn'],'sun: %s'%re.findall(r'^SUN .*',t,re.M))
st=re.findall(r'^STATE .*',t,re.M)
case,st,go=st[:-7],st[-7:-3]+st[-1:],st[-3:-1]; need(['page=1' in go[0],'page=0' in go[1]]==[True]*2,'the pages cannot be clicked in Try: %s'%[x[:30] for x in go]); need(['page=1' in st[0],'page=0' in st[1],'page=1' in st[2],'page=0' in st[3],'pick=key(7)' in st[4]]==[True]*5,'clicks on the turned Neo: %s'%[x[:30] for x in st]); st=case
need('slots=vol,u5,skip,focus,-,lamp,play,dictate' in st[-3],'dragging on the case: '+st[-3]); need('pick=bar' in st[-2] and 'pick=touch' in st[-1],'Infobar or touch points cannot be clicked')
tl=[float(x) for x in re.findall(r'^TILT (\S+)',t,re.M)]; mid=lambda *v: any(0.02<x<0.98 for x in v)       # one of two looks has to catch it on the way, the Mac is busy during the tests
need(len(tl)==8 and mid(tl[0],tl[1]) and abs(tl[2]-1)<0.01 and mid(tl[4],tl[5]) and tl[6]<0.01,'tilting is not animated both ways, or Edit cannot be clicked in Try: %s'%tl)
yw=[int(x) for x in re.findall(r'^TILT .* yaw=(-?\d+)',t,re.M)]; need(yw[2:3]==[-22] and yw[3:4]>[15],'dragging the case does not turn it: %s'%yw)
def light(path,x0,y0,x1,y1):
    """brightest pixel of a part of a picture, 0 to 1, the part in fractions of its size"""
    b=open(path,'rb').read(); w,h,deep,kind=struct.unpack('>IIBB',b[16:26]); i=8; z=b''
    while i<len(b):
        n=struct.unpack('>I',b[i:i+4])[0]
        if b[i+4:i+8]==b'IDAT': z+=b[i+8:i+8+n]
        i+=n+12
    s=deep//8*{2:3,6:4}[kind]; row=w*s; z=zlib.decompress(z); old=bytearray(row); top=0
    for y in range(int(h*y1)):
        f=z[y*(row+1)]; c=bytearray(z[y*(row+1)+1:(y+1)*(row+1)])
        for k in range(row if f else 0):
            a=c[k-s] if k>=s else 0; u=old[k]; d=old[k-s] if k>=s else 0
            if f==4: e=a+u-d; g,q,v=abs(e-a),abs(e-u),abs(e-d); e=a if g<=q and g<=v else u if q<=v else d
            c[k]=(c[k]+(a if f==1 else u if f==2 else (a+u)//2 if f==3 else e))&255
        if y>=h*y0:
            for x in range(int(w*x0),int(w*x1)): top=max(top,*c[x*s:x*s+3*deep//8:deep//8])
        old=c
    return top/255
if yw[-1]<120: bad.append('the Neo cannot be turned around: %s'%yw)
elif 'SHOT back 0' in t: v=light(sys.argv[2]+'/back.png',0.30,0.25,0.65,0.60); need(v<0.45,'the back of the Neo is open, something shines through: %.2f'%v)
need(os.path.exists(sys.argv[2]+'/layout.json'),'layout not saved')
m=re.search(r'TIMES.*',t); print('new user:','FAILED '+'; '.join(bad) if bad else 'ok,',m and m[0] or '')
sys.exit(bool(bad))
