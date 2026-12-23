# Elgato parity: own pictures on glass, name styles, the new actions
import re,sys
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
need('engine connected' in t,'engine did not connect')
need(re.findall(r'^PICTURE (\d) glass=(\w+)',t,re.M)==[('1','true'),('2','true'),('5','true'),('6','false')],'glass versions: %s'%re.findall(r'^PICTURE .*',t,re.M))
s=re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) lights.*packetErrors=(\d+)',t,re.M)
need(all(f'WOULD {w}' in t for w in ('open Calculator.app','send POST to example.com','play Glass.aiff')),'actions did not run')
need('SHOT inspector 0' in t,'no picture of the Inspector')
# an Elgato profile, as a ZIP: two pages and a folder, one plugin, one button too many, one of Elgato's own left out
need('IMPORT pages=3 plugins=com.example.weather notes=2 dials=\n' in t,'import: %s'%re.findall(r'^IMPORT .*',t,re.M))
st=re.findall(r'^STATE .*',t,re.M)
need(st and 'page=2' in st[-1] and 'slots=web,app,keys,blank,skip,blank,folder,plugin' in st[-1],'imported page: %s'%st)
need([x[0] for x in s]==['look','imported','folder','counted'] and all(x[2]=='0' for x in s),'pictures: %s'%s)
# a Stream Deck + profile: its keys come across, its dials are listed page by page from left to right
need('IMPORT pages=3 plugins= notes=0 dials=Mixer 1: Channel Volume (Example Mixer), Mix Volume (Example Mixer), Example Light; Mixer 2: com.example.nameless\n' in t,'dials left out: %s'%re.findall(r'^IMPORT .*',t,re.M))
# an Elgato plugin: starts, learns the deck, draws, counts a press, keeps settings; its settings page talks to it
need('PLUGIN com.example.counter actions=1 locked=false' in t,'plugin not installed')
need('PLUGIN none actions=0 locked=true' in t,'an encrypted Marketplace plugin was not recognised')
for w in ('DEVICE 9 4x2','APPEAR p0-2 5','COUNT 6','PI OPEN','SETTINGS 100','FROM PI {"hello":"p0-2"}','GLOBAL {"theme":"glass"}'):
    need(f'plugin com.example.counter: {w}' in t,'plugin did not say '+w)
need(re.findall(r'^FACES (.*)',t,re.M)[:2]==['2:Count 5','2:Count 6'],'plugin titles: %s'%re.findall(r'^FACES .*',t,re.M))
need(re.findall(r'^SETTINGS (.*)',t,re.M)==['{"count":6}','{"count":100}'],'plugin settings: %s'%re.findall(r'^SETTINGS .*',t,re.M))
for n in ('pluginpage','library'): need(f'SHOT {n} 0' in t,'no picture: '+n)
print('elgato:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
