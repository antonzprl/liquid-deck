# Dictate Anywhere and Ask Anywhere: Claude's keys go down with the button and always up again, whatever happens
import re,sys
t,log=open(sys.argv[1]).read(),open(sys.argv[2]+'/engine.log').read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
w=re.findall(r'WOULD (.*)',log)
# let go, another page, unplugged, a key nobody listens to, Dictate in between (no key held), quit while it is down
need(w==['hold 54','letgo','hold 54,61','letgo','insert','hold 54','letgo','hold 60','letgo','hold 54','letgo'],'keys: %s'%w)
need(log.count('keys 60 were held, but nothing listened')==1,'the button must say when nothing listens: %d'%log.count('nothing listened'))
p=dict(re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights',t,re.M)); need(list(p)==['idle','talk','after','ask'],'pictures: %s'%list(p))
def moved(n): return sorted(int(x.split(':')[0]) for x in p.get(n,'').split() if ':' in x)
need(moved('talk')==[1,8] and moved('after')==[1,8] and moved('ask')==[2,8],'only the button in use may move: %s'%{n:moved(n) for n in p})
need(all('packetErrors=0' in l for l in t.splitlines() if l.startswith('SNAP')),'packets')
for n in ('actions','ask'): need('SHOT %s 0'%n in t,'no picture of the window: '+n)
print('talk: '+('; '.join(bad) if bad else 'ok')); sys.exit(bool(bad))
