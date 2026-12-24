# Checks choosing a Stream Deck without owning it, pressing buttons in the window, and the simulated Mini and Classic
import os,re,sys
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
need(re.findall(r'^NAP (.*)',t,re.M)==['0','900','0','900'],"the deck's own sleep timer: %s"%re.findall(r'^NAP (.*)',t,re.M))       # off, the Mac sleeps, off again, a deck that doesn't know it
need('HELD UP' not in t and 'TOLD' not in t and t.count('sleep timer: no proper answer, 3 8 90')==1,"a deck that doesn't know the sleep timer")
need(3 in s.get('mute',({},0))[0],'a key waited for the answer about the sleep timer')
need(re.findall(r'^LET GO nap=(.*)',t,re.M)[-1:]==['900'],'quitting did not give the deck its own sleep timer back')
print('decks:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
