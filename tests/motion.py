# Checks the base for wallpapers that move: frames reach every key, pause while no picture can be taken, stop on a still wallpaper
import re,sys
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
s={n:{int(a):int(b) for a,b in re.findall(r'(\d+):(\d+)',p)} for n,p in re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights',t,re.M)}
m=re.findall(r'^MOTION wall=(\S+) frames=(\d+) held=(\w+) draw median=(\d+) max=(\d+) ms room median=(-?\d+)',t,re.M)
need(len(m)==5,'motion: %s'%m)
mv=s.get('moving',{})
need(len(mv)>=9 and min(mv.values())>=6,'Living Sky does not reach every key several times a second: %s'%mv)
need(m and m[0][0]=='live-sky' and int(m[0][3])<40,'drawing a frame is too slow: %s'%(m[:1],))
need(sum(s.get('blinded',{}).values())<=12,'frames went on while no picture could be taken: %s'%s.get('blinded'))
need(len(m)>1 and m[1][2]=='true','the motion did not hold still: %s'%(m[1:2],))
need(min(s.get('back',{0:0}).values() or [0])>=6,'the motion did not come back: %s'%s.get('back'))
need(sum(s.get('still',{}).values())<=2 and len(m)>2 and m[2][0]=='none','a still wallpaper still moves: %s %s'%(s.get('still'),m[2:3]))
p=s.get('plus',{})
need(len(p)>=9 and min(p.values())>=5 and len(m)>3 and m[3][0]=='live-sky','Living Sky on the Stream Deck +: %s'%p)
p=s.get('sea',{})
need(len(p)>=9 and min(p.values())>=5 and len(m)>4 and m[4][0]=='live-sunset' and int(m[4][3])<40,'Living Sunset: %s %s'%(p,m[4:]))
print('motion: '+('ok, '+'frames drawn in %s ms (median), glass photo %s ms'%(m[0][3],m[0][5]) if not bad else 'FAILED '+'; '.join(bad)))
sys.exit(1 if bad else 0)
