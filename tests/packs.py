# Icon packs: seed DIR makes some, good and bad ones, all drawn here; check OUT DIR looks what became of them
import json,math,os,re,struct,sys,zipfile,zlib
def need(ok,what):
    if not ok: bad.append(what)
bad=[]
if sys.argv[1]=='seed':
    d=sys.argv[2]; el=d+'/elgato'; os.makedirs(el,exist_ok=True)
    def turned(f,n,**k): return ''.join('<g transform="rotate(%.1f 72 72)">%s</g>'%(360*i/n,f) for i in range(n))
    def poly(n,r,s): return '<polygon points="%s"/>'%' '.join('%.1f,%.1f'%(72+(r if i%2==0 else r*s)*math.sin(math.pi*i/n),72-(r if i%2==0 else r*s)*math.cos(math.pi*i/n)) for i in range(2*n))
    stem='<path d="M70 70h4v46h-4z"/>'
    kinds=[('Blossom',['flower','spring'],turned('<ellipse cx="72" cy="46" rx="13" ry="20"/>',5)+'<circle cx="72" cy="72" r="8" fill="BACK"/>'),
     ('Daisy',['flower','summer'],turned('<ellipse cx="72" cy="42" rx="7" ry="20"/>',10)+'<circle cx="72" cy="72" r="13"/>'),
     ('Tulip',['flower','garden'],'<path d="M48 40l12 12 12-18 12 18 12-12v26a24 24 0 0 1-48 0z"/>'+stem),
     ('Clover',['leaf','luck'],turned('<circle cx="72" cy="52" r="15"/>',4)),
     ('Star',['sky','night'],poly(5,40,.45)),('Sun',['sky','day'],poly(12,42,.72)),
     ('Moon',['sky','night'],'<path d="M88 34a40 40 0 1 0 20 54a34 34 0 0 1-20-54z"/>'),
     ('Heart',['love'],'<path d="M72 110C20 76 36 38 58 38c8 0 12 5 14 10 2-5 6-10 14-10 22 0 38 38-14 72z"/>'),
     ('Drop',['water','rain'],'<path d="M72 32c18 24 26 34 26 48a26 26 0 0 1-52 0c0-14 8-24 26-48z"/>'),
     ('Diamond',['shape'],'<path d="M72 32l34 40-34 40-34-40z"/>')]
    colors=[('Rose','#ff5c8a'),('Coral','#ff7a59'),('Amber','#f7a325'),('Lime','#7ac74f'),('Mint','#2fc6a0'),('Sky','#3aa9f5'),('Indigo','#5b6cf0'),('Violet','#9a5cf0'),('Plum','#c24fc0'),('Graphite','#4a4f5c')]
    marks=[('White','#ffffff'),('Cream','#ffeeca'),('Night','#1d2233'),('Clear','')]          # Clear: only the shape, in its color
    def pack(p,name,n=400,author='Example Studio'):
        os.makedirs(p+'/icons',exist_ok=True); l=[]
        for m,mc in marks:
            for c,cc in colors:
                for k,tags,body in kinds:
                    f='%s %s %s.svg'%(k,c,m) ; l.append({'path':f,'name':'%s %s%s'%(k,c,'' if m=='White' else ' '+m),'tags':tags+[c.lower(),m.lower()]})
                    if len(l)<=n: open(p+'/icons/'+f,'w').write('<svg xmlns="http://www.w3.org/2000/svg" width="144" height="144" viewBox="0 0 144 144">%s<g fill="%s">%s</g></svg>'%('<rect width="144" height="144" fill="%s"/>'%cc if mc else '',mc or cc,body.replace('BACK',cc)))
        json.dump({'Name':name,'Version':'1.0.0','Author':author,'Description':'Made up','Icon':'icons/'+l[0]['path'],'License':'license.txt'},open(p+'/manifest.json','w'))
        open(p+'/license.txt','w').write('Made up for a test.\nCopyright nobody. Do what you like with it.'); return l[:n]
    p=el+'/com.example.garden.sdIconPack'; l=pack(p,'Example Garden')
    # what a list must not reach: a file outside, a link to one, a kind of file that is no icon, one that is not there
    open(d+'/secret.png','wb').write(b'x'); os.path.lexists(p+'/icons/link.png') or os.symlink(d+'/secret.png',p+'/icons/link.png')
    l+=[{'path':'../../../secret.png','name':'Outside','tags':[]},{'path':'link.png','name':'Link','tags':[]},{'path':'../manifest.json','name':'List','tags':[]},{'path':'gone.png','name':'Gone','tags':[]},{'name':'Nothing'}]
    # by hand: a mark at the start and a comma too many
    open(p+'/icons.json','w').write('\ufeff'+json.dumps(l)[:-1]+',\n]')
    p=el+'/com.example.sealed.sdIconPack'; os.makedirs(p,exist_ok=True); open(p+'/manifest.json','wb').write(b'ELGATO'+bytes(range(40)))
    def png(n,f):
        raw=b''.join(b'\0'+b''.join(bytes(f(x,y)) for x in range(n)) for y in range(n)); c=lambda t,b:struct.pack('>I',len(b))+t+b+struct.pack('>I',zlib.crc32(t+b))
        return b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',n,n,8,6,0,0,0))+c(b'IDAT',zlib.compress(raw))+c(b'IEND',b'')
    ring=png(72,lambda x,y:(255,255,255,255) if 14<math.hypot(x-35.5,y-35.5)<26 else (40,90,200,255))
    huge=b'\x89PNG\r\n\x1a\n'+struct.pack('>I',13)+b'IHDR'+struct.pack('>IIBBBBB',60000,60000,8,6,0,0,0)+struct.pack('>I',0)
    gif=b'GIF89a\x08\0\x08\0\x80\0\0\xff\x9f\x0a\0\0\0!\xf9\x04\0\x0a\0\0\0,\0\0\0\0\x08\0\x08\0\0\x02\x07\x84\x8f\xa9\xcb\xed\x5d\0;'
    man=json.dumps({'Name':'Paper Rings','Author':'Example Maker','Icon':'icons/ring.png','Licence':'license.txt'}); ico=json.dumps([{'path':'ring.png','name':'Ring','tags':'round, café'},{'path':'more/blink.gif','name':'Blink','tags':['moves']},{'path':'huge.png','name':'Huge','tags':[]}])
    def z(name,root,extra=(),man=man,ico=ico):
        with zipfile.ZipFile(d+'/'+name,'w',zipfile.ZIP_DEFLATED) as f:
            for n,b in [('manifest.json',man),('icons.json',ico),('license.txt','Free'),('icons/ring.png',ring),('icons/more/blink.gif',gif),('icons/huge.png',huge),('previews/1.png',ring),('icons/run.sh','echo no')]: f.writestr(root+n,b)
            for n,b in extra: f.writestr(n,b)
    r='com.example.rings.sdIconPack/'; z('Rings.streamDeckIconPack',r); z('Outside.streamDeckIconPack',r,[(r+'icons/../../../../out.png',ring)])
    i=zipfile.ZipInfo(r+'icons/link.png'); i.create_system=3; i.external_attr=0o120777<<16; z('Link.streamDeckIconPack',r,[(i,d+'/secret.png')])
    z('Bomb.streamDeckIconPack',r,[(r+'icons/big.png',bytes(30<<20))]); z('Sealed.streamDeckIconPack',r,man=b'ELGATO'+bytes(50))
    # says it is small, but is not
    z('Liar.streamDeckIconPack',r,[(r+'icons/big.png',bytes(3<<20))]); b=bytearray(open(d+'/Liar.streamDeckIconPack','rb').read()); at=b.rfind(b'PK\1\2'); b[at+24:at+28]=struct.pack('<I',5000); open(d+'/Liar.streamDeckIconPack','wb').write(b)
    open(d+'/Broken.streamDeckIconPack','wb').write(open(d+'/Rings.streamDeckIconPack','rb').read()[:900]); open(d+'/Whole.streamDeckIconPack','wb').write(b'ELGATO'+bytes(999))
    # other packs: one in a folder with the same name, two whose names have no plain letter
    for n,root,name in [('Other',r,'Paper Squares'),('猫','','Cats'),('犬','','Dogs')]: z(n+'.streamDeckIconPack',root,man=json.dumps({'Name':name,'Author':'Example Maker','Icon':'icons/ring.png'}))
    # pictures that would take minutes to draw, one that uses itself, and one as Illustrator writes it
    v=lambda n,b,top='':open(d+'/%s.svg'%n,'w').write(top+'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 9 9">%s</svg>'%b)
    v('plain','<defs><linearGradient id="g"/><path id="a" d="M0 0h9v9z"/></defs>'+'<use href="#a" fill="url(#g)"/>'*50); v('round','<g id="a"><use href="#b"/></g><g id="b"><use href="#a"/></g>')
    v('laughs','<defs><path id="a0" d="M0 0h1v1z"/>'+''.join('<g id="a%d">%s</g>'%(i,('<use xlink:href="#a%d"/>'%(i-1))*10) for i in range(1,7))+'</defs><use xlink:href="#a6"/>')
    v('adobe','<path d="M0 0h9v9z"/>','<!DOCTYPE svg [<!ENTITY ns "http://example.com/one/">]>'); v('entities','<path d="&b;"/>','<!DOCTYPE svg [<!ENTITY a "M0 0"><!ENTITY b "&a;&a;">]>')
    zipfile.ZipFile(d+'/Rings.streamDeckIconPack').extractall(d+'/loose')          # a folder with the pack in it
    # a profile whose button wears an icon of a pack
    q=d+'/Packed.sdProfile/Profiles/A1.sdProfile'; os.makedirs(q,exist_ok=True); json.dump({'Name':'Packed','Pages':{'Pages':['a1']}},open(d+'/Packed.sdProfile/manifest.json','w'))
    im=lambda p:{'UUID':'com.elgato.streamdeck.system.website','Name':'Website','Settings':{'path':'https://example.com'},'State':0,'States':[{'Image':p}]}
    json.dump({'Controllers':[{'Type':'Keypad','Actions':{'0,0':im('/somewhere/IconPacks/com.example.garden.sdIconPack/icons/Star Sky White.svg'),'1,0':im('com.example.garden.sdIconPack/../../secret.png')}}]},open(q+'/manifest.json','w'))
    sys.exit()
t,d=open(sys.argv[1]).read(),sys.argv[2]
l=re.findall(r'^PACKS (.*)$',t,re.M); garden,sealed,rings='Example Garden:400:Example Studio:elgato:license','sealed:0::elgato:locked','Paper Rings:3:Example Maker:mine:license'
need(l[:1]==['|'.join([garden,sealed])+' tab=symbols'],"Elgato's packs: %s"%l[:1])
need(l[1:2]==['|'.join([garden,rings,sealed])+' tab=Paper Rings'],'after adding: %s'%l[1:2])
need(l[2:3]==['|'.join([garden,rings,sealed])+' tab=Paper Rings'],'a bad one came in, or the pack is there twice: %s'%l[2:3])
need(l[3:4]==['|'.join([garden,sealed])+' tab=symbols'],'after removing: %s'%l[3:4]); need(l[4:5]==['|'.join([garden,sealed])+' tab=Example Garden'],"one of Elgato's was removed: %s"%l[4:5])
need(re.findall(r'^PACK (.*)$',t,re.M)==['added com.example.rings.sdIconPack icons=3','broken','broken','large','locked','broken','broken','locked']+['added com.example.rings.sdIconPack icons=3']*3+['added com.example.rings 2.sdIconPack icons=3','added 猫.sdIconPack icons=3','added 犬.sdIconPack icons=3'],'added: %s'%re.findall(r'^PACK (.*)$',t,re.M))
f=re.findall(r'^FOUND (\d+) (.*) ms=(\d+)$',t,re.M); need([x[:2] for x in f]==[('400','Blossom Rose,Daisy Rose,Tulip Rose,Clover Rose'),('160','Star Rose,Moon Rose,Star Coral,Moon Coral'),('4','Tulip Sky,Tulip Sky Cream,Tulip Sky Night,Tulip Sky Clear'),('0',''),('1','Ring')],'search: %s'%f)
need(all(int(x[2])<50 for x in f),'search is slow: %s'%f)
w=re.findall(r'^WORN (.*)$',t,re.M); on='own=true glass=true full=%s there=true'; no='own=false glass=false full=false there=false'
# 5: on glass, filled, the switch, another one picked with a click; 6: picked with a click; 0: a gigantic picture; 1 again: its pack is gone; then the imported page
need(w==['5 '+on%'false','5 '+on%'true','5 '+on%'false','5 '+on%'false','6 '+on%'false','1 '+on%'false','0 '+no,'1 '+on%'false','0 '+on%'false','1 '+no],'on the keys: %s'%w)
need('NOT THERE' not in t,'the picker of a button: %s'%re.findall('^NOT THERE.*',t,re.M)); need('|Add Pack…|' in t and '400 icons by Example Studio' in t and 'Made up for a test.' in t,'what the picker says')
for n in ('symbols','pack','search','sealed','window'): need('SHOT %s 0'%n in t,'no picture: '+n)
p=d+'/icon-packs/com.example.rings.sdIconPack'; files=sorted(os.path.relpath(os.path.join(a,x),p) for a,_,c in os.walk(p) for x in c)
need(sorted(os.listdir(d+'/icon-packs'))==sorted(['com.example.rings.sdIconPack','com.example.rings 2.sdIconPack','猫.sdIconPack','犬.sdIconPack']),'packs next to each other: %s'%os.listdir(d+'/icon-packs'))
need(re.findall(r'^FITS (\S+) (\w+)',t,re.M)==[('plain.svg','true'),('adobe.svg','true'),('laughs.svg','false'),('round.svg','false'),('entities.svg','false')],'pictures: %s'%re.findall(r'^FITS.*',t,re.M))
need(files==['icons.json','icons/huge.png','icons/more/blink.gif','icons/ring.png','license.txt','manifest.json'],'files of the added pack: %s'%files)
log=[x for x in t.split('\n') if x.startswith('LOG')]+open(d+'/app.log').read().split('\n'); need(not [x for x in log if re.search(r'\b(garden|rings|streamDeckIconPack|sdIconPack)\b',x,re.I)],'a name in the log'); need('LOG icon pack: added, 3 icons' in t,'not in the log')
print('packs:','FAILED '+'; '.join(bad) if bad else 'ok'); sys.exit(bool(bad))
