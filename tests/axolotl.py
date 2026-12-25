# The axolotl that comes with the app: its button is there, shows what Claude Code does, leaves its key, and its switch leaves nothing behind
import json,os,re,struct,sys,zlib
t,d=open(sys.argv[1]).read(),sys.argv[2]; bad=[]
def need(ok,what):
    if not ok: bad.append(what)
p=re.findall(r'^SNAP \S+/(\w+)\.png',t,re.M); need(p==['rest','reading','testing','needs','finished','out','gone','looks','stays','forgot'],'pictures: %s'%p)
def pink(n):         # how much of the axolotl is there, key by key
    b=open(d+'/'+n+'.png','rb').read(); w,h,deep,kind=struct.unpack('>IIBB',b[16:26]); i=8; z=b''
    while i<len(b):
        l=struct.unpack('>I',b[i:i+4])[0]
        if b[i+4:i+8]==b'IDAT': z+=b[i+8:i+8+l]
        i+=l+12
    k=deep//8; s=k*{2:3,6:4}[kind]; row=w*s; z=zlib.decompress(z); old=bytearray(row); out=[0]*8
    for y in range(h):
        f=z[y*(row+1)]; c=bytearray(z[y*(row+1)+1:(y+1)*(row+1)])
        for q in range(row if f else 0):
            a=c[q-s] if q>=s else 0; u=old[q]; g=old[q-s] if q>=s else 0; e=a+u-g
            c[q]=(c[q]+(a if f==1 else u if f==2 else (a+u)//2 if f==3 else a if abs(e-a)<=abs(e-u) and abs(e-a)<=abs(e-g) else u if abs(e-u)<=abs(e-g) else g))&255
        for x in range(w):
            if c[x*s]>235 and 135<c[x*s+k]<185 and 170<c[x*s+2*k]<220 and y*320//h<248: out[min(3,x*4//w)+4*min(1,y*2*320//h//248)]+=1
        old=c
    return out
if not bad:
    h={n:pink(n) for n in p}; need(h['rest'][0]>200 and sum(h['rest'][1:])==0,'at home: %s'%h['rest']); need(sum(h['out'][1:])>200,'it has to be out: %s'%h['out'])
    need(sum(h['gone'])==0,'its button is gone, so it has to be too: %s'%h['gone']); need(h['stays'][0]>200 and sum(h['stays'][1:])==0,'it has to stay: %s'%h['stays'])
    b=[open('%s/%s.png'%(d,n),'rb').read() for n in p if n not in ('looks','stays','forgot')]          # those may be the same picture as at rest; need(len(set(b))==len(b),'every state has to look different')
on=re.findall(r'^CONNECTED .*?addons=(\S*)',t,re.M); need(on==['','axolotl',''],'the switch: %s'%on)
need(json.load(open(d+'/axolotl.json')).get('stay') is True,'what was chosen is kept')
s=d+'/../home-axolotl/.claude/settings.json'; need(not os.path.exists(s) or json.load(open(s))=={},'settings.json has to be as before')
log=open(d+'/engine.log').read() if os.path.exists(d+'/engine.log') else ''; need('built-in add-on 1: ready' in log and 'a mistake' not in log,'the log')
print('axolotl: '+('; '.join(bad) or 'ok')); sys.exit(bool(bad))
