# Dials and mute buttons for Wave Link on a simulated Stream Deck +, with a simulated Wave Link
import json,re,struct,sys,zlib
t,asked=(open(f).read() for f in sys.argv[1:3]); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
need('CHANNELS on Music,Microphone,Games and Everything Else' in t,'channels: %s'%re.findall(r'^CHANNELS.*',t,re.M))
s=[[d.split('|') for d in l.split(';')][:3] for l in re.findall(r'^STRIP (.*)',t,re.M)]       # kind, text, title, sub, grow, here, loud
need(len(s)==10,'strip states missing: %d'%len(s))
if len(s)==10:
    rest,turn,mute,still,dial,here,quiet,back,shut,off=s
    need([d[0] for d in rest]==['wave:MUSIC-1','wave:MIC-2','wave:GAME-3'] and [d[2] for d in rest]==['Music','Microphone','Games and Everything Else'],'dials: %s'%rest)
    need([d[1] for d in rest]==['50%','80%','100%'],'volumes: %s'%rest)
    need(turn[0][1]=='70%' and float(turn[0][4])>.9,'turning did not change the volume: %s'%turn[0])
    need(mute[1][1]=='Muted' and mute[0][1]=='70%','the button did not mute its channel: %s'%mute)
    need(still[1][1]=='Muted','turning made a muted channel live: %s'%still[1])
    need(dial[0][1]=='Muted','pressing the dial did not mute: %s'%dial[0])
    need([d[5] for d in rest]==['']*3 and [d[5] for d in here]==['','','here'],'the channel of the app in front is not lit: %s'%here)
    need(all(float(x[0][6])>.3 for x in (rest,here,back)) and float(rest[2][6])==0,'sound levels: %s'%[rest,here,back]); need(float(here[1][6])==-1,'a muted channel shows a level: %s'%here[1]); need([d[6] for d in quiet]==['-1.00']*3,'levels cannot be switched off: %s'%quiet)
    need([d[3] for d in rest]==['']*3 and [d[3] for d in shut]==['Not Open']*3 and [d[2] for d in shut]==[d[2] for d in rest],'without Wave Link: %s'%shut)
    need([d[3] for d in off]==['Set Up']*3,'switched off: %s'%off)
a=[(x[1],json.loads(x[2])) for x in (l.split(' ',2) for l in asked.splitlines() if l.startswith('SET'))]
need([x for x in a if 'isMuted' in x[1]]==[('MIC-2',{'isMuted':True}),('MUSIC-1',{'isMuted':True}),('MUSIC-1',{'isMuted':False})],'mutes sent: %s'%a)
need([x[1]['level'] for x in a if x[0]=='MUSIC-1' and 'level' in x[1]][-1:]==[.7] and [x[1]['level'] for x in a if x[0]=='MIC-2' and 'level' in x[1]][-1:]==[.7],'volumes sent: %s'%a)
h=re.findall(r'^HEAR MUSIC-1 (\w+)',asked,re.M); need(h[-5:]==['true','false','true','false','true'],'levels must stop while they are off and while the deck is dark: %s'%h)
need(re.findall(r'^MOVE (.*)',asked,re.M)==['com.example.browser GAME-3'],'moves: %s'%re.findall(r'^MOVE.*',asked,re.M))
l=json.load(open(sys.argv[3]+'/layout-plus.json'))['pages'][0]
need([d.get('name') for d in l['dials'][:3]]==['Music','Microphone','Games and Everything Else'],'names of the channels not saved: %s'%l['dials'])
p=re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights.*packetErrors=(\d+)',t,re.M)
need([x[0] for x in p]==['setup','rest','turned','muted','mutedturn','app','here','noname','off'] and all(x[2]=='0' for x in p),'pictures: %s'%[(x[0],x[2]) for x in p])
for n in ('window','dial','button','app','connections'): need('SHOT %s 0'%n in t,'no picture of the window: '+n)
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
# the sound is a layer of its own (StripLayer.bars): is it in the picture the deck gets?
px=dots(sys.argv[3]+'/rest.png'); green=lambda x0,x1: sum(1 for y in range(780,1000,2) for x in range(int(x0*1000),int(x1*1000),2) for c in [px(x/1000,y/1000)] if c[1]>170 and c[0]<90 and c[2]<120)
need(green(0,.25)>30,'no green sound level in the first field: %d'%green(0,.25)); need(green(.5,.75)<3,'a silent channel is green: %d'%green(.5,.75))
# the name of the channel below the icon of the button, and gone when it is switched off
def white(f): at=dots(sys.argv[3]+'/'+f+'.png'); return sum(1 for y in range(180,212) for x in range(880,925) if min(at(x/1000,y/1000)[:3])>215)
need(white('here')>10 and white('noname')<3,'the name of the channel: %d, switched off: %d'%(white('here'),white('noname')))
print('wave link:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
