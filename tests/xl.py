# Checks the simulated Stream Deck XL: all 32 keys, the volume in the lower rows, its own layout, and changing to a Neo and back
import os,re,sys
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
need('glass room: ready' in t,'live glass did not start')
s={n:({int(x.split(':')[0]) for x in p.split()},e) for n,p,e in re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights.*packetErrors=(\d+)',t,re.M)}
need(list(s)==['rest','press','volume','second','neo','back'],'pictures missing: %s'%list(s))
for n,(p,e) in s.items(): need(e=='0',n+': packet errors')
for n,w in (('rest',set(range(32))),('neo',set(range(9))),('back',set(range(32)))): need(s.get(n,({},0))[0]==w,n+': not every key was drawn')
need('WOULD open Safari.app' in t,'key 5 did not press Safari, or really opened it');
need(5 in s.get('press',({},0))[0],'press: key 5 did not move'); need({18,26}<=s.get('volume',({},0))[0],'volume: both keys should move')
k=[x.split(',') for x in re.findall(r'^STATE .*slots=(\S+)',t,re.M)]
need([len(x) for x in k]==[32,8,32],'number of keys: %s'%[len(x) for x in k])
need(len(k)==3 and k[0][31]=='folder' and (k[2][18],k[2][26],k[2][31])==('vol','-','blank'),'the XL did not keep its own layout')
need('WOULD open Mail.app' in t and re.findall(r'^TILT (\S+)',t,re.M)==['1.00'],'not in space, or a click on a key there did not press Mail')
for n in ('window','neowindow','xlwindow','space'): need(f'SHOT {n} 0' in t,'no picture of the window: '+n)
need(all(os.path.exists(sys.argv[2]+'/'+f) for f in ('layout-xl.json',)),'layout not saved')
m=re.search(r'TIMES.*',t); print('xl:','FAILED '+'; '.join(bad) if bad else 'ok,',m and m[0] or '')
sys.exit(bool(bad))
