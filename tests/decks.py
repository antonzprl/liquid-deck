# Checks choosing a Stream Deck without owning it, pressing buttons in the window, and the simulated Mini and Classic
import os,re,struct,sys,zlib
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
st=[dict(x.split('=',1) for x in l.split() if '=' in x) for l in re.findall(r'^STATE (.*)',t,re.M)]
def at(i,what,**w):
    need(i<len(st) and all(st[i].get(k)==v for k,v in w.items()),what+': %s'%(st[i] if i<len(st) else 'missing'))
at(0,'a click did not add the Mini',board='mini',linked='false',mine='neo+mini',page='0',suns='0',wall='sun-std')       # the Neo is still plugged in and must not take over
at(1,'a click in Edit must select, not press',pick='key(5)',page='0')
at(2,'a click in Try did not press the Page Link',page='1')
need('WOULD' in t,'a click in Try did not press Play')
at(3,'the Mini was not used after plugging it in',board='mini',linked='true',page='1')
at(4,'the Classic was not added',board='classic',linked='false',mine='neo+classic+mini',suns='0',wall='sun-std')
at(5,'the Mini was not removed',mine='neo+classic')
at(6,'a Neo that is plugged in should be used at once',board='neo',linked='true',suns='1',wall='sun-old')
at(7,'closing the window did not give the Neo back its pages',board='neo',linked='true')
s={n:({int(x.split(':')[0]) for x in p.split()},e) for n,p,e in re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights.*packetErrors=(\d+)',t,re.M)}
for n,w in (('mini',6),('classic',15),('awake',15),('neo',9)): need(s.get(n,({},0))==(set(range(w)),'0'),n+': not every key was drawn correctly')
need(3 in s.get('press',({},0))[0],'press: key 3 did not move'); need('SHOT window 0' in t,'no picture of the window')
need(re.findall(r'^TILT (\S+)',t,re.M)==['1.00']*2 and all('SHOT %s-space 0'%n in t for n in ('mini','classic')),'the Mini or the Classic is not shown in space')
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
# the flattest keys: pressed they go below the case, whose hole is only painted black
v=light(sys.argv[2]+'/classic-down.png',0.385,0.39,0.41,0.425) if 'SHOT classic-down 0' in t else 0; need(v>0.3,'a pressed key of the Classic is black in space: %.2f'%v)
nap=re.findall(r'^NAP (\d+) bright=(\d+)',t,re.M); need([x[0] for x in nap]==['0','900','0','900'],"the deck's own sleep timer: %s"%nap)       # off, the Mac sleeps, off again, a deck that cannot
# like the real Neo: it obeys a command but takes seconds to answer it. So few of them, and no key waits
told=re.findall(r'^TOLD (\d+ \d+)',t,re.M); need(told[:2]==['3 8','3 13'] and set(told)=={'3 8','3 13'},'commands to a slow deck: %s'%told)
need(nap and nap[-1][1]=='60','the brightness did not arrive: %s'%nap); need('900 s, could not be switched off, refused' in t,"a deck whose sleep timer cannot be written")
need(re.findall(r'^NAP .*hint=(\w+)',t,re.M)==['false','false','false','true'] and st[-1]['stuck']=='false','the hint below the brightness must show only while the deck refuses it')
need('900 s, off now' in t and len(re.findall('could not be switched off',t))==1,'the timer is off, but Liquid Deck does not believe it')          # it answers with the old time for a moment
need({3}<=s.get('mute',({},0))[0],'a key waited for an answer of the deck')
need(re.findall(r'^LET GO nap=(.*)',t,re.M)[-1:]==['900'],'quitting did not give the deck its own sleep timer back')
print('decks:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
