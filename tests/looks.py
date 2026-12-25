# How the fields of the dials can look on a simulated Stream Deck +, and the buttons for displays
import json,re,struct,sys,zlib
t=open(sys.argv[1]).read(); D=sys.argv[2]; bad=[]
def need(ok,what):
    if not ok: bad.append(what)
def pixels(name):
    d=open('%s/%s.png'%(D,name),'rb').read(); at=8; z=b''
    while at<len(d):
        n,k=struct.unpack('>I4s',d[at:at+8]); b=d[at+8:at+8+n]; at+=12+n
        if k==b'IHDR': w,h,depth,kind=struct.unpack('>IIBB',b[:10])
        if k==b'IDAT': z+=b
    c={2:3,6:4}[kind]; raw=zlib.decompress(z); step=w*c+1; last=bytearray(w*c); rows=[]
    for y in range(h):
        f=raw[y*step]; r=bytearray(raw[y*step+1:(y+1)*step])
        for i in range(len(r)):
            a=r[i-c] if i>=c else 0; u=last[i]; q=last[i-c] if i>=c else 0
            if f==1: p=a
            elif f==2: p=u
            elif f==3: p=(a+u)//2
            elif f==4: s=a+u-q; p=min((abs(s-a),0,a),(abs(s-u),1,u),(abs(s-q),2,q))[2]
            else: p=0
            r[i]=(r[i]+p)&255
        rows.append(r); last=r
    return lambda x,y: tuple(rows[y][x*c:x*c+3])
def near(a,b): return all(abs(x-y)<26 for x,y in zip(a,b))
p,b,f=pixels('plain'),pixels('big'),pixels('full')
need(near(p(50,437),(48,209,88)) and near(p(110,437),(255,255,255)),'the standard bar: %s %s'%(p(50,437),p(110,437)))
need(not near(p(110,432),(255,255,255)) and near(b(110,432),(255,255,255)) and near(b(50,432),(48,209,88)),'the big bar: %s %s'%(b(110,432),b(50,432)))
need(near(f(110,392),(191,90,242)) and near(f(50,392),(255,159,10)) and near(f(425,392),(255,69,58)),'the whole field in its colors: %s'%[f(110,392),f(50,392),f(425,392)])
s=dict(re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights',t,re.M))
n=int((re.search(r'8:(\d+)',s.get('move2','')) or [0,0])[1]); need(n>=4,'moving text stands still: %s'%s.get('move2')); need(s.get('low2')=='','moving text in low power: %s'%s.get('low2'))
need(re.findall(r'^FIT (.*)',t,re.M)==['1000,0 1500x900','1750,0 750x900','1550,120 400x300','-800,0 800x600'],'places on the other display: %s'%re.findall(r'^FIT.*',t,re.M))
need(re.findall(r'^GOAL (.*)',t,re.M)==['a>b','b>c','a>c','a>b','-','-'],'which display: %s'%re.findall(r'^GOAL.*',t,re.M))
need('WOULD move the window to next' in t and 'WOULD connect any iPad' in t,'the buttons for displays do nothing')
l=json.load(open(D+'/layout-plus.json'))['pages'][0]['dials']; need(l[1].get('look')=={'fill':'#0a84ff','bar':'full'} and not l[0].get('look'),'the look is not saved: %s'%l)
for w in ('panel','window','ipad'): need('SHOT %s 0'%w in t,'no picture of the window: '+w)
print('looks of dials, displays:','FAILED '+'; '.join(bad) if bad else 'ok'); sys.exit(bool(bad))
