# Elgato parity: own pictures on glass, name styles, the new actions
import re,sys
t=open(sys.argv[1]).read(); bad=[]
def need(ok,what):
    if not ok: bad.append(what)
need('engine connected' in t,'engine did not connect')
need(re.findall(r'^PICTURE (\d) glass=(\w+)',t,re.M)==[('1','true'),('2','true'),('5','true'),('6','false')],'glass versions: %s'%re.findall(r'^PICTURE .*',t,re.M))
s=re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) lights.*packetErrors=(\d+)',t,re.M)
need([x[0] for x in s]==['look'] and s[0][2]=='0','pictures: %s'%s)
need(all(f'WOULD {w}' in t for w in ('open Calculator.app','send POST to example.com','play Glass.aiff')),'actions did not run')
need('SHOT inspector 0' in t,'no picture of the Inspector')
print('elgato:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
