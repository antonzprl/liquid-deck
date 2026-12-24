# Checks the simulated Stream Deck + and + XL: dials, the touch strip that grows while you turn, mouse, and changing models
import os,re,sys
t,x=(open(f).read() for f in sys.argv[1:3]); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
def snaps(t): return {n:({int(x.split(':')[0]):int(x.split(':')[1]) for x in p.split()},e) for n,p,e in re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights.*packetErrors=(\d+)',t,re.M)}
def strips(t): return [[d.split('|') for d in l.split(';')] for l in re.findall(r'^STRIP (.*)',t,re.M)]        # kind, text, title, sub, grow
s,q=snaps(t),snaps(x); a,b=strips(t),strips(x)
for m,d in (('+',s),('+ XL',q)):
    for n,(p,e) in d.items(): need(e=='0','%s %s: packet errors'%(m,n))
need(set(s.get('rest',({},0))[0])==set(range(9)) and set(s.get('back',({},0))[0])==set(range(9)),'+: not everything was drawn')
need(set(q.get('rest',({},0))[0])==set(range(37))==set(q.get('replug',({},0))[0]),'+ XL: not everything was drawn')
need('WOULD open Mail.app' in t,'key 1 did not press Mail, or really opened it')
need(s.get('moving',({},0))[0].get(8,0)>=4,'the strip does not move smoothly')
need(len(a)==11 and len(b)==1,'strip states missing: %s %s'%(len(a),len(b)))
if len(a)==11 and len(b)==1:
    rest,vol,after,timer,run,pages,mute,mouse,field,held,later=a
    need([d[0] for d in rest]==['vol','spotify','focus','pages'] and all(d[4]=='0.00' for d in rest),'standard dials: %s'%rest)
    need(b[0][0][1]=='56%','an old answer from macOS took the volume back: %s'%b[0][0])          # it takes 1.1 s there, so one is always on its way
    need(vol[0][1]=='56%' and float(vol[0][4])>.9,'turning did not change the volume: %s'%vol[0]); need(float(after[0][4])==0,'the field did not shrink back')
    need(timer[2][1]=='30 min' and float(timer[2][4])>.9,'turning did not change the timer: %s'%timer[2]); need(re.match(r'29:5\d|30:00',run[2][1]),'pressing did not start the timer: %s'%run[2])
    need(pages[3][3]=='2 of 2','turning did not change the page: %s'%pages[3]); need(mute[0][1]=='Muted','a click did not mute: %s'%mute[0])
    need(re.match(r'3[4-7]:',mouse[2][1]),'the mouse did not turn the timer: %s'%mouse[2])
    clock=lambda x:int(x[2][1].split(':')[0])*60+int(x[2][1].split(':')[1])          # not the volume: a simulated Mac always says that it isn't muted
    need(clock(mouse)!=clock(field),'a click on its field did not start or pause the timer: %s'%field[2])
    need(clock(held)==clock(later),'a click on a dial of a turned + did not pause the timer: %s %s'%(held[2],later[2]))
    need(b[0][4][1]=='60%','+ XL: brightness %s'%b[0][4])
st=[dict(x.split('=',1) for x in l.split() if '=' in x) for l in re.findall(r'^STATE (.*)',t,re.M)]
need([(d['board'],d['page']) for d in st]==[('plus','1'),('plus','0'),('plus','0'),('neo','0'),('plus','0')],'pages or models: %s'%[(d['board'],d['page']) for d in st])
need(s.get('black',({},0))[0]=={i:1 for i in range(9)},'going dark is one black picture for everything: %s'%(s.get('black'),)); need(not s.get('asleep',({1:1},0))[0],'drew while asleep')
tl=lambda t: [(float(a),int(b)) for a,b in re.findall(r'^TILT (\S+) yaw=(-?\d+)',t,re.M)]
need([round(a,2) for a,_ in tl(t)]==[1,1] and tl(t)[1][1]>-10,'+: not in space, or it cannot be turned: %s'%tl(t)); need([round(a,2) for a,_ in tl(x)]==[1],'+ XL: not in space')
need('SHOT space 0' in x and 'WOULD open Mail.app' in x,'+ XL: a click on its key in space did not press Mail')
for n in ('window','panel','trying','turned'): need('SHOT %s 0'%n in t,'no picture of the window: '+n)
m=re.search(r'TIMES.*',t); print('plus:','FAILED '+'; '.join(bad) if bad else 'ok,',m and m[0] or '')
sys.exit(bool(bad))
