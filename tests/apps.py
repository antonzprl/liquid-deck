# Checks buttons that open an app: the real icon in the outline of the glass, the dot, Handoff, and what stays on glass
import re,sys
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
s=[dict([('key',l.split()[0])]+[x.split('=') for x in l.split()[1:]]) for l in re.findall(r'^SCENE (.*)',t,re.M)]
need([x['key'] for x in s]==['1','2','3','5','6','7','1','7'],'keys missing: %s'%[x['key'] for x in s])
if len(s)==8:
    need([x['icon'] for x in s]==['true','true','false','false','false','true','true','true'],'which keys are an icon: %s'%[x['icon'] for x in s])
    need(all((x['icon']=='true')!=(x['glass']=='true') for x in s),'glass and icon at once, or neither')
    a,g=s[0],s[2]; need(a['side']==g['side'] and a['round']==g['round']=='0.2600','icon and glass differ in outline: %s %s / %s %s'%(a['side'],a['round'],g['side'],g['round']))
    need(float(s[1]['side'])<float(a['side'])*0.8,'no room for the name')
    need([x['dot'] for x in s]==['true','false','true','false','false','false','false','false'],'dots: %s'%[x['dot'] for x in s])
    need([x['badge'] for x in s]==['']*5+['iphone','',''],'Handoff badge: %s'%[x['badge'] for x in s])
need(re.findall(r'^WOULD (.*)',t,re.M)==['open Safari.app','take over Music.app','open Music.app'],'presses: %s'%re.findall(r'^WOULD (.*)',t,re.M))
need('round 0.52 ' in t,'the old standard roundness is not brought to the outline of an icon')
p=re.findall(r'^SNAP .*packetErrors=(\d+)',t,re.M); need(p==['0','0'],'pictures: %s'%p); need('SHOT window 0' in t,'no picture of the window')
print('apps:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
