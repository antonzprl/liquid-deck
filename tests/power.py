# Checks low power: what switches it on by itself, that wallpapers hold still, and that the deck goes dark when nobody is there
import json,re,sys
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
p=[dict([('why',l.split()[0])]+[x.split('=') for x in l.split()[1:]]) for l in re.findall(r'^POWER (.*)',t,re.M)]
want=['full','saving','full','battery','hot','slow','slow','full','slow','slow','full','full','chosen','chosen','full','full','full','full','full','full','full','full','slow']
need([x['why'] for x in p]==want,'reasons: %s'%[x['why'] for x in p])
if len(p)==len(want):
    need([p[i]['solid'] for i in (8,9)]==['false','true'],'a Mac that cannot draw even the simple 3D Neo still gets it, or the other way round')
    need(p[-2]['solid']=='true' and p[-1]['solid']=='false','measuring how fast this Mac draws: %s'%p[-2:]); need(len(re.findall(r'LOG 3D: [\d.]+ ms a frame',t))==2 and 'drawn simply' in t,'not measured')
    f=[int(x['frames']) for x in p]
    need(f[11]>=8,'Living Sky did not move in full: %d'%f[11]); need(f[13]-f[12]<=1,'Living Sky still moves in low power: %s'%f[12:14]); need(f[14]-f[13]>=6,'Living Sky did not come back: %s'%f[13:15])
    need([x['dark'] for x in p[15:]]==['false','true','false','true','false','false','false','false'],'going dark: %s'%[x['dark'] for x in p[15:]])
tilt=re.findall(r'^TILT (\S+)',t,re.M); need(tilt and float(tilt[0])>0.98,'Try does not tilt in low power: %s'%tilt)
st=re.findall(r'^STATE page=(\d)',t,re.M); need(st==['0','0','1'],'the first press on a dark deck must only turn it on: pages %s'%st)
s=dict(re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights',t,re.M)); need(len(s.get('awake','').split())>=9,'not every key came back: %s'%s.get('awake'))
for n in ('try','settings'): need('SHOT %s 0'%n in t,'no picture: '+n)
c=json.load(open(sys.argv[2]+'/settings.json')); need(c=={'battery':True,'power':'low','rest':5},'settings.json: %s'%c)
print('power:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
