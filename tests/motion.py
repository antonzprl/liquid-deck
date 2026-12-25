# Checks the base for wallpapers that move: frames reach every key, pause while no picture can be taken, stop on a still wallpaper
import json,os,re,sys
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
s={n:{int(a):int(b) for a,b in re.findall(r'(\d+):(\d+)',p)} for n,p in re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights',t,re.M)}
m=re.findall(r'^MOTION wall=(\S+) frames=(\d+) held=(\w+) draw median=(\d+) max=(\d+) ms room median=(-?\d+)',t,re.M)
need(len(m)==9,'motion: %s'%m)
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
# your own: an animated picture and a video become wallpapers that move, a broken file does not, and in low power a new one shows its still picture
a=re.findall(r'^PHOTO (\S+) moves=(\w+) clip=(.*?) all=(\d+)',t,re.M)
need([x[1] for x in a]==['true','true','true','false','true','true'] and a[3][0]=='nothing' and [x[3] for x in a]==['1','2','3','3','4','5'] and a[0][2].startswith('20 '),'your own: %s'%a)
if len(m)==9:
    p=s.get('gif',{}); need(len(p)>=9 and min(p.values())>=2 and m[5][0]==a[1][0],'an animated picture does not move: %s %s'%(p,m[5]))
    p=s.get('film',{}); need(len(p)>=9 and min(p.values())>=12 and m[6][0]==a[2][0] and int(m[6][3])<40,'a video does not move: %s %s'%(p,m[6]))
    need(sum(s.get('low',{}).values())<=2,'in low power a video must hold still: %s'%s.get('low'))
    p=s.get('on',{}); need(len(p)>=9 and min(p.values())>=2,'after low power it must go on: %s'%p)
    p=s.get('xl',{}); need(len(p)>=32 and 6<=min(p.values()) and max(p.values())<=26,'your own on the XL: %s'%p)
    W=sys.argv[2]+'/walls'; need(sorted(x for x in os.listdir(W))==sorted({x[0] for x in a if x[0]!='nothing'}),'left over: %s'%os.listdir(W))
    for x in a:
        if x[0]!='nothing': need({'video.mp4','clip.json','full.jpg','name.txt','bg','tile'}<=set(os.listdir(W+'/'+x[0])),'files of %s'%x[0]); c=json.load(open(W+'/'+x[0]+'/clip.json')); need(5<=c['fps']<=30 and c['at']>0,'what is known about it: %s'%c)
need('Annas' not in t,'the name of a file is in the log')
print('motion: '+('ok, '+'frames drawn in %s ms (median), glass photo %s ms'%(m[0][3],m[0][5]) if not bad else 'FAILED '+'; '.join(bad)))
sys.exit(1 if bad else 0)
