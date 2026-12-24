# Every setting must be the same after a restart, and after a restart with a damaged layout file
import json,re,sys
a,b,c=(json.load(open(f'{sys.argv[1]}/layout-{i}.json')) for i in (1,2,3)); bad=[]
want={}
for l in open('tests/restart.txt'):
    w=l.split(' ',2)
    if w[0]=='glass': want['glass']=json.loads(l[6:])
    if w[0]=='pageglass': want['page']=json.loads(l[10:])
    if w[0]=='key': want['key']=json.loads(w[2])
p=a['pages'][1]
if a.get('glass')!=want['glass']: bad.append('glass not saved')
if p.get('glass')!=want['page']: bad.append('page glass not saved')
if p['slots'][5]!=want['key']: bad.append('button not saved')
if (p['touch'].get('color'),p['touch'].get('still'),p['bar']['show'],p['bar'].get('text'),a.get('lights'),p['bar']['volume'],p['wall'],p['name'])!=('match',True,'text','Hallo',0.4,False,'std-dusk','Test'): bad.append('page settings not saved')
# the app may only gain settings it did not know yet when the file was written
fields=set(re.findall(r'\b(\w+) = n\(\.',open('app/LiquidGlass.swift').read())+re.findall(r'\b(\w+) = b\(\.',open('app/LiquidGlass.swift').read()))|{'type','tint'}
if fields!=set(want['glass']): bad.append('restart.txt does not cover: %s'%(fields^set(want['glass'])))
if a!=b: bad.append('changed by a restart')
if a!=c: bad.append('backup not used for a damaged file')
s=json.load(open(sys.argv[1]+'/settings-3.json'))         # adjusted before the restart, one more slider after it
if (s.get('saver'),s.get('saverLooks'))!=('drops',{'silk':{'colors':'ocean'},'drops':{'frost':0.5,'tint':'#0a84ff','big':1.2}}): bad.append('screensaver settings: %s'%s)
print('restart:','FAILED '+'; '.join(bad) if bad else 'ok, every setting survived')
sys.exit(bool(bad))
