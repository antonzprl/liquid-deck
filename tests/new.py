# Checks the first start of a new user on the simulated Neo: what is there, what asks to be set up, switching Claude on and off
import json,os,re,sys
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
need('glass room: ready' in t,'live glass did not start'); need('engine connected' in t,'engine did not connect')
need('slots=vol,play,skip,focus,-,app,keys,folder' in t,'not the standard page')
s=re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) lights.*packetErrors=(\d+)',t,re.M)
need([x[0] for x in s]==['rest','press','setup','usage','ready','second'],'pictures missing: %s'%[x[0] for x in s])
need('lights=8:strip 9:strip' in t,'touch lights do not show gradients')
for n,p,e in s:
    need(e=='0',n+': packet errors')
    if n=='rest': need(len(p.split())>=9,n+': not every key was drawn')
for n in ('window','connections','sun','case','try','straight'): need(f'SHOT {n} 0' in t,'no picture of the window: '+n)
c=re.findall(r'^CONNECTED (.*)',t,re.M)
need([('usage=true' in x,'messages=true' in x) for x in c]==[(False,False),(True,True),(False,False)],'connections: %s'%c)
need(all(x.endswith('error=') for x in c),'connection errors: %s'%c)
need([x.split()[-1] for x in re.findall(r'^SUN .*',t,re.M)]==['day','night','day','night','day','dawn'],'sun: %s'%re.findall(r'^SUN .*',t,re.M))
st=re.findall(r'^STATE .*',t,re.M)
case,st=st[:-3],st[-3:]; need([('page=1' in st[0]),('page=0' in st[1]),('pick=key(7)' in st[2])]==[True]*3,'clicks on the tilted Neo: %s'%[x[:30] for x in st]); st=case
need('slots=vol,u5,skip,focus,-,lamp,play,dictate' in st[-3],'dragging on the case: '+st[-3]); need('pick=bar' in st[-2] and 'pick=touch' in st[-1],'Infobar or touch points cannot be clicked')
tl=[float(x) for x in re.findall(r'^TILT (\S+)',t,re.M)]; need(len(tl)==4 and 0.02<tl[0]<0.98 and abs(tl[1]-1)<0.01 and 0.02<tl[2]<0.98 and tl[3]<0.01,'tilting is not animated both ways: %s'%tl)
need(os.path.exists(sys.argv[2]+'/layout.json'),'layout not saved')
m=re.search(r'TIMES.*',t); print('new user:','FAILED '+'; '.join(bad) if bad else 'ok,',m and m[0] or '')
sys.exit(bool(bad))
