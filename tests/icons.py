# Checks your own icons: the editor's layers, clicks and undo, what lands on the keys, and Icon Composer's files (tests/icons, made for this)
import json,re,struct,sys,zlib
t=open(sys.argv[1]).read(); D=sys.argv[2]; bad=[]
def need(ok,what):
    if not ok: bad.append(what)
I=re.findall(r'^ICON (.*)',t,re.M)
def icon(n,name,style='normal',glass='false',undo=None,sel=None,box=None,lines=None):
    if n>=len(I): need(False,'editor said too little: %d'%len(I)); return
    v=I[n].split('|')
    if len(v)<7: need(False,'%d: %s'%(n,I[n])); return
    got=dict(name=v[0],style=v[1],glass=v[2][6:],undo=v[3][5:],sel=v[4][4:],lines=v[6]); b=[int(x) for x in v[5][4:].split(',')] if v[5]!='box=none' else None
    for k,w in dict(name=name,style=style,glass=glass,undo=undo,sel=sel,lines=lines).items():
        if w is not None: need(got[k]==str(w),'%d: %s is %s, not %s'%(n,k,got[k],w))
    if box: need(b and all(abs(p-q)<=6 for p,q in zip(b,box)),'%d: at %s, not %s'%(n,b,box))
star=(232,244,560,537)
icon(0,'My Icon 1',undo=0,sel=0,box=star,lines='Star')
icon(1,'My Icon 1',undo=1,sel=0,box=(232,232,560,560),lines='Circle,Star')
icon(2,'My Icon 1',undo=1,sel=1,box=star)                                         # a click in the list
icon(3,'My Icon 1',undo=2,sel=1,lines='Star,Circle')                              # dragged in the list
icon(4,'My Icon 1',undo=3,sel=0,box=(468,362,560,537))                            # dragged in the picture: the front one moves
icon(5,'My Icon 1',undo=4,lines='Star,Circle-')                                   # the eye
icon(6,'My Icon 1',sel=1,lines='/Group,>Text,>Star,Circle')                       # onto a folder
icon(7,'My Icon 1',sel=0,lines='Text,/Group,>Star,Circle')                        # and out of it
icon(8,'My Icon 1',undo=2,lines='Star,Circle')
need(I[9:10]==['closed'],'Done does not close the editor')
icon(10,'Odd',lines='')                                                           # nothing from outside its folder, nothing that is missing
icon(11,'Bulb',undo=0,sel=0,box=(362,637,300,150),lines='Bar,/Light,>Disc,>Hidden-')
icon(12,'Bulb Two',undo=0,lines='Bar,/Light,>Disc,>Hidden-')
icon(13,'Bulb Two',undo=0)                                                        # a folder that is no icon changes nothing
need(len(I)==14,'editor: %d answers'%len(I))
L=re.findall(r'^ICONS (.*)',t,re.M)
need(L==[' on ','My Icon 1 on 5:My Icon 1','My Icon 3|My Icon 2|My Icon 1 on 1:My Icon 3|2:gone|5:My Icon 1|6:My Icon 2|7:gone','Bulb Two|Bulb|Odd|My Icon 3|My Icon 2 on 1:My Icon 3|2:gone|5:gone|6:My Icon 2|7:gone'],'icons and buttons: %s'%L)
s=[dict([('key',l.split()[0])]+[x.split('=') for x in l.split()[1:]]) for l in re.findall(r'^SCENE (.*)',t,re.M)]
need([(x['key'],x['icon'],x['glass']) for x in s]==[('5','true','false'),('6','true','true'),('1','true','true'),('7','false','true'),('5','false','true')],'on the keys: %s'%[(x['key'],x['icon'],x['glass']) for x in s])
need(len({(x['side'],x['round']) for x in s[:3]})==1 and s and s[0]['round']=='0.2600','not all of them have the outline of an icon')
n=dict((a,(b,int(c))) for a,b,c in re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights.*packetErrors=(\d+)',t,re.M))
need(list(n)==['rest','press','gone'] and not any(e for _,e in n.values()),'pictures: %s'%n); need('5:' in n.get('press',('',0))[0],'the pressed icon does not move')
for w in ('editor','bulb','key'): need(f'SHOT {w} 0' in t,'no picture of the window: '+w)
need(t.count("icon import: can't read the picture of a layer (svg)")==2 and 'icon import: not an icon' in t,'files that are not right are not mentioned in the log')
need('missing' not in t,'the log says what a file is called: it can end up in a public report')
def dots(path):
    """size of a picture and a function for its pixels, as 8 bit RGBA"""
    b=open(path,'rb').read(); w,h,deep,kind=struct.unpack('>IIBB',b[16:26]); i=8; z=b''
    while i<len(b):
        n=struct.unpack('>I',b[i:i+4])[0]
        if b[i+4:i+8]==b'IDAT': z+=b[i+8:i+8+n]
        i+=n+12
    k=deep//8; s=k*{2:3,6:4}[kind]; row=w*s; z=zlib.decompress(z); old=bytearray(row); rows=[]
    for y in range(h):
        f=z[y*(row+1)]; c=bytearray(z[y*(row+1)+1:(y+1)*(row+1)])
        if f==2:
            for q in range(row): c[q]=(c[q]+old[q])&255
        elif f:
            for q in range(row):
                a=c[q-s] if q>=s else 0; u=old[q]; d=old[q-s] if q>=s else 0
                if f==4: e=a+u-d; g,o,v=abs(e-a),abs(e-u),abs(e-d); e=a if g<=o and g<=v else u if o<=v else d
                c[q]=(c[q]+(a if f==1 else (a+u)//2 if f==3 else e))&255
        rows.append(c); old=c
    def at(x,y): p=rows[int(y*h)][int(x*w)*s:int(x*w)*s+s:k]; return tuple(p)+(() if len(p)==4 else (255,))
    return at
near=lambda a,b,d=12: all(abs(x-y)<=d for x,y in zip(a,b))
try:
    one,two,dark=(dots(D+'/'+x+'.png') for x in ('one','two','dark'))
    grid=[(x/24,y/24) for x in range(1,24) for y in range(1,24)]
    need(near(one(.5,.45),(255,214,10,255)) and near(one(.5,.67),(255,0,0,255)),'colors: %s %s'%(one(.5,.45),one(.5,.67)))
    need(one(.02,.02)[3]==0 and one(.5,.12)[2]>one(.5,.85)[2]+60,'the background: %s to %s'%(one(.5,.12),one(.5,.85)))
    need(near(dark(.2,.5),(26,0,26,255)),'its own background for Dark: %s'%(dark(.2,.5),))
    need(all(near(one(*p),two(*p),4) for p in grid),'written and read again it looks different')
except Exception as e: need(False,'pictures of the icons: %r'%e)
print('icons:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
