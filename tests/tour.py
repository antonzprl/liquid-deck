# Checks the tutorial, the help page and the look for a whole page: python3 tests/tour.py OUTPUT FOLDER
import re,sys,os
t=open(sys.argv[1]).read(); D=sys.argv[2]; bad=[]
got=[(s,d,int(p),n,tint) for s,d,p,n,tint in re.findall(r'^TOUR step=(\S+) of=\d+ done=(\w+) pages=(\d+) page=(\w+) tint=(\S+)',t,re.M)]
want=[('-1','false',2,'Home'),('add','false',3,'Practice'),('add','true',3,'Practice'),('press','false',3,'Practice'),('press','true',3,'Practice'),('wall','false',3,'Practice'),('wall','true',3,'Practice'),
      ('try','true',3,'Practice'),('9','false',3,'Practice'),('-','false',2,'Home'),('-','false',4,'Practice'),('-','false',4,'Practice'),('-','false',4,'Practice'),
      ('glass','false',5,'Practice'),('glass','false',5,'Practice'),('-','false',2,'Home'),('-','false',4,'Home'),('-','false',4,'Work'),('top','false',5,'Practice')]          # another page does not come, undo does not take the page; another model ends it
if [g[:4] for g in got]!=want: bad.append('steps: %s'%[g[:4] for g in got])
if [g[4] for g in got[11:13]]!=['#ff2d8a','-']: bad.append('the look of the page: %s'%[g[4] for g in got[11:13]])
looks=re.findall(r'^THEME worn=(\S+) same=(\w+) voice=(\w+)',t,re.M)
want=[('-','false','false'),('rose','false','false'),('-','true','false'),('ultra','false','true'),('ultra','false','true'),('-','true','true'),('-','true','true'),('-','true','true'),('-','true','true'),('sunset','false','true'),('-','true','true')]+[('-','true','true')]*4
if looks!=want: bad.append('themes: %s'%looks)
import json
for f in ('layout.json','layout-plus.json'):
    l=json.load(open(D+'/'+f)); n=[p['name'] for p in l['pages']]
    if any('practice' in p or 'bare' in p for p in l['pages']) or 'bare' in l or len(n)!=(4 if f=='layout.json' else 2): bad.append('%s after quitting in the middle: %s'%(f,n))
over=re.findall(r'^OVER (.*)',t,re.M)
if len(over)!=3 or 'ScrollView' not in over[0]: bad.append('the library cannot be used in the first step')
found=re.findall(r'^HELP ?(.*)',t,re.M)
if len(found)!=4 or found[0]!='bubbles' or len(found[1].split())<20 or found[2] or 'saver' not in found[3]: bad.append('help: %s'%found)
for n in 'ask add added style wall bar pages try top end theme help helpall'.split():
    if not os.path.exists('%s/%s.png'%(D,n)): bad.append('no picture '+n)
if 'xyzzy' in ''.join(re.findall(r'^LOG .*',t,re.M)): bad.append('what is searched got into the log')
print('tour: '+('ok' if not bad else 'FAILED '+'; '.join(bad))); sys.exit(bool(bad))
