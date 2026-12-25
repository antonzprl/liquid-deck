# Checks the screensaver: when it starts, that it moves, that the first press only ends it, and that no key waits for a slow deck
import json,re,struct,sys,zlib
if sys.argv[1]=='seed':       # made-up files to add: an animated GIF (red, green, blue), a picture (orange left, blue right), and one that is broken
    D=sys.argv[2]; w,h=64,40
    def lzw(c):           # without compression: 7 bit codes, cleared before they get longer
        codes=[]
        for i in range(w*h):
            if i%100==0: codes.append(128)
            codes.append(c)
        codes.append(129); v=n=0; out=bytearray()
        for x in codes:
            v|=x<<n; n+=8
            while n>=8: out.append(v&255); v>>=8; n-=8
        if n: out.append(v&255)
        return b'\x07'+b''.join(bytes([len(out[i:i+255])])+bytes(out[i:i+255]) for i in range(0,len(out),255))+b'\0'
    g=b'GIF89a'+struct.pack('<HHBBB',w,h,0xf6,0,0)+bytes([255,0,0, 0,255,0, 0,0,255])+bytes(125*3)+b'\x21\xff\x0bNETSCAPE2.0\x03\x01\0\0\0'
    for c in range(3): g+=b'\x21\xf9\x04\x04'+struct.pack('<H',40)+b'\0\0'+b'\x2c'+struct.pack('<HHHHB',0,0,w,h,0)+lzw(c)
    open(D+'/colors.gif','wb').write(g+b';')
    p=b'GIF89a'+struct.pack('<HHBBB',w,h,0xf6,0,0)+bytes([255,0,0, 0,255,0, 0,0,255])+bytes(125*3)       # fast, then a long pause
    for i in range(20): p+=b'\x21\xf9\x04\x04'+struct.pack('<H',300 if i==19 else 5)+b'\0\0'+b'\x2c'+struct.pack('<HHHHB',0,0,w,h,0)+lzw(i%3)
    open(D+'/pause.gif','wb').write(p+b';')
    def part(k,b): return struct.pack('>I',len(b))+k+b+struct.pack('>I',zlib.crc32(k+b))
    rows=b''.join(b'\0'+bytes([255,120,0])*300+bytes([0,90,255])*300 for _ in range(400))
    open(D+'/halves.png','wb').write(b'\x89PNG\r\n\x1a\n'+part(b'IHDR',struct.pack('>IIBBBBB',600,400,8,2,0,0,0))+part(b'IDAT',zlib.compress(rows))+part(b'IEND',b''))
    open(D+'/broken Annas.mov','wb').write(b'this is not a video'*50); sys.exit()
t=open(sys.argv[1]).read(); D=sys.argv[2]; bad=[]
def need(ok,what):
    if not ok: bad.append(what)
def dots(path):       # the colors of a PNG, every 4th pixel
    d=open(path,'rb').read(); w,h,deep,kind=struct.unpack('>IIBB',d[16:26]); z=b''; i=8
    while i<len(d):
        n,=struct.unpack('>I',d[i:i+4]); z+=d[i+8:i+8+n] if d[i+4:i+8]==b'IDAT' else b''; i+=n+12
    k=deep//8; s=k*{2:3,6:4}[kind]; row=w*s; z=zlib.decompress(z); old=bytearray(row); rows=[]
    for y in range(h):
        f=z[y*(row+1)]; r=bytearray(z[y*(row+1)+1:(y+1)*(row+1)])
        for x in range(row):
            a=r[x-s] if x>=s else 0; b=old[x]; c=old[x-s] if x>=s else 0
            if f==1: r[x]=(r[x]+a)&255
            elif f==2: r[x]=(r[x]+b)&255
            elif f==3: r[x]=(r[x]+(a+b)//2)&255
            elif f==4:
                p=a+b-c; q=min((abs(p-a),0,a),(abs(p-b),1,b),(abs(p-c),2,c)); r[x]=(r[x]+q[2])&255
        old=r
        if y%4==0: rows.append([tuple(r[x*s+j*k] for j in range(3)) for x in range(0,w,4)])
    return rows
def apart(a,b): return sum(abs(p-q) for r,s in zip(a,b) for x,y in zip(r,s) for p,q in zip(x,y))/(len(a)*len(a[0])*3)
v=[dict([('kind',l.split()[0])]+[x.split('=') for x in l.split()[1:]]) for l in re.findall(r'^SAVER (.*)',t,re.M)]
want=['-','clock','-','clock','-','-','drops','silk','-','clock','clock','-','drops','PICTURE','PICTURE','VIDEO','-']
videos=set(re.findall(r'^ADDED (\S+) video=true',t,re.M))
need([x['kind'] if x['kind'][:4]!='own:' else 'VIDEO' if x['kind'] in videos else 'PICTURE' for x in v]==want,'when it runs: %s'%[x['kind'] for x in v])
if len(v)==len(want):
    f=[int(x['frames']) for x in v]
    need(f[1]>=15,'the clock hardly moved: %d'%f[1]); need(f[6]>=12 and f[7]>=12,'drops and silk hardly moved: %s'%f[6:8])
    # low power: one picture, one more for the window, one more if the minute changes
    need(1<=f[9]<=3 and f[10]-f[9]<=1,'in low power it must hold still: %s'%f[9:11]); need([x['dark'] for x in v[4:6]]==['true','false'],'after it the deck goes dark, a press brings it back')
    need(f[13]==f[14],'your own picture must hold still once it is there: %s'%f[13:15]); need(f[15]>=20,'your own video hardly moved: %d'%f[15])
    need(v[6]['mirrors']=='1' and v[6]['face']=='true','the window does not show it')
st=re.findall(r'^STATE page=(\d)',t,re.M); need(st==['0','0','0'],'the first press must only end it: pages %s'%st)
s={n:({int(x.split(':')[0]) for x in p.split()},e) for n,p,e in re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights.*packetErrors=(\d+)',t,re.M)}
for n in ('clock','back','drops','silk','lit','lit2'): need(s.get(n,(set(),0))==(set(range(9)),'0'),n+': not every key was drawn: %s'%(s.get(n),))
p={n:dots(D+'/'+n+'.png') for n in ('before','clock','back','dark','lit','drops','silk','red','dark2','lit2')}
need(apart(p['before'],p['clock'])>12,'the clock does not cover the buttons')
for a,b in (('before','back'),('before','lit'),('red','lit2')): need(apart(p[a],p[b])<3,'%s and %s should look the same: %.1f'%(a,b,apart(p[a],p[b])))
for n in ('dark','dark2'): need(max(max(x) for r in p[n] for x in r)<8,n+': something still shines')
need(any(x[0]>35 and x[1]<12 and x[2]<12 for x in p['red'][-6]),'the touch lights are not red')
need(set(re.findall(r'^TOLD (\d+ \d+)',t,re.M))<={'3 2'},'lights and going dark must not need commands: %s'%re.findall(r'^TOLD.*',t,re.M))
# your own: a picture, an animated GIF, the video made from it, and a file nobody can read
added=re.findall(r'^ADDED (\S+) video=(\w+) all=(\d+)',t,re.M); need([x[1:] for x in added]==[('false','1'),('true','2'),('true','3'),('true','4'),('false','3')] and added[-1][0]=='nothing','adding your own: %s'%added)
need(re.findall(r'^FORGOT all=(\d) saver=(\S+)',t,re.M)==[('3','-')],'moving one to the Trash'); need('Annas' not in t.split('ADDED nothing')[0].split('ADDED')[-1].replace('saver add',''),'a file name in the log')
o={n:dots(D+'/'+n+'.png') for n in ('halves','turned','color1','color2','color3','film1','film2')}
def like(c,*w): return any(all(abs(p-q)<45 for p,q in zip(c,x)) for x in w)
need(like(o['halves'][12][12],(255,120,0)) and like(o['halves'][12][-12],(0,90,255)),'your own picture does not fill the deck: %s %s'%(o['halves'][12][12],o['halves'][12][-12]))
u=o['turned']; need(like(u[12][12],(200,0,0)) and like(u[12][-12],(200,0,0)) and like(u[-12][len(u[0])//2],(0,20,150)),'an upright video from a phone lies on its side or is cut off: %s %s %s'%(u[12][12],u[12][-12],u[-12][len(u[0])//2]))
three=((255,0,0),(0,255,0),(0,0,255))
for k in ('color','film'):
    c=[v[12][12] for n,v in sorted(o.items()) if n.startswith(k)]; need(all(like(x,*three) for x in c) and len({x.index(max(x)) for x in c})>1,'your own %s does not play: %s'%(k,c))
# adjusted while it runs: green drops on black, silk in one color of your own, the clock without its date
g={n:dots(D+'/'+n+'.png') for n in ('plain','tinted','crimson','dated','undated')}
def whole(p): return [x for r in p for x in r if max(x)>24]
green=lambda c: sum(x[1]>x[0]+15 and x[1]>x[2]+10 for x in c)/max(1,len(c))         # not how far apart: that depends on the wallpaper, and so on the time of day
need(green(whole(g['plain']))<0.1 and green(whole(g['tinted']))>0.9,'the tint does not reach the drops: %.2f %.2f'%(green(whole(g['plain'])),green(whole(g['tinted'])))); need(sum(max(x)<10 for r in g['tinted'][:60] for x in r)>200,'the wallpaper does not get darker')
c=whole(g['crimson']); need(len(c)>200 and sum(x[0]>x[1]+15 and x[0]>x[2] for x in c)>0.9*len(c),'silk does not take a color of your own')
bar=lambda p: sum(min(x)>200 for r in p[-14:-2] for x in r[len(r)//4:3*len(r)//4]); need(bar(g['dated'])>20 and bar(g['undated'])==0,'the date cannot be switched off: %d %d'%(bar(g['dated']),bar(g['undated'])))
for n in ('drops','settings','adjust','adjusted','folds','digits'): need('SHOT %s 0'%n in t,'no picture: '+n)
c=json.load(open(D+'/settings.json')); need(c.get('saver')=='clock' and c.get('saverAfter')==5 and c.get('saverLooks')=={'silk':{'colors':'#ff0000'},'clock':{'date':False,'thick':0.6}},'settings.json: %s'%c)
print('saver:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
