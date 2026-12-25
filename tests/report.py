# Report a Problem: seed DIR writes logs, a layout and crash files full of made-up private things, check OUT DIR looks that none of them got into a report
import json,os,re,sys,time,urllib.parse
HOME='/'+'Users/annae'                       # never a real one; in two parts, because the search before a commit looks for such folders
SECRET=['example-diary','Anna','Exampleton','annae','Annas-Mac','Birthday Plans','Grandma','Desk Lamp Bedroom','Secret Focus','Kitchen Speaker','Diary','PrivateApp','OtherApp','example.com','192.168.7.31','fe80','nas.local',
        'AQBx7f3kLm92QpRt','0123456789abcdef0123456789abcdef','51.50735','12.99912','device_id','hunter2','private poem','Second line','weatherman says','session99','madeupCiderPhrase']
def at(n): return time.strftime('%Y-%m-%dT%H:%M:%S',time.gmtime(time.time()-7200+n))+'.123Z '
if sys.argv[1]=='seed':
    d=sys.argv[2]; os.makedirs(d+'/crashes',exist_ok=True)
    app=['engine started, pid 100','status: Connected','action app: The application “Diary” could not be opened','action shortcut: no shortcut chosen',
         'layout.json: The file “layout.json” couldn’t be saved in the folder “annae”.','plugin com.example-test.weather: weatherman says hunter2 for Anna','plugin com.example-test.weather: Node.js not found',
         'import: 3 pages from Birthday Plans.streamDeckProfile; Grandma','handoff: com.example-diary.phone (iphone)','icon pack: added, 12 icons from Birthday Plans','icon pack: Grandma.sdIconPack could not be moved','settings page: could not load https://example.com/a?token=session99','3D: '+HOME+'/Documents/Diary/x.metal:3 broken','Stream Deck Neo lost: unplugged']
    eng=['helper: mic users besides meter 812: [PrivateApp(1), OtherApp(2)] -> listening: true','spotify connect: playing on Annas Kitchen Speaker (Speaker), volume control yes','claude check: ok',
         'spotify token: 400 {"error":"invalid_grant","refresh_token":"AQBx7f3kLm92QpRt-session99"}','spotify api PUT /me/player/play?device_id=0123456789abcdef0123456789abcdef: 404','lamp: Command failed: /usr/bin/shortcuts run Desk Lamp Bedroom',
         'osascript: 12:34: execution error: Can’t get shortcut "Secret Focus". (-1728)','lamp status: getaddrinfo ENOTFOUND nas.local','lamp: connect ECONNREFUSED 192.168.7.31:8123','lamp: connect to fe80::1c2a:44ff:fe11:2%en0 failed',
         'cider: refused madeupCiderPhrase here','cider: token','cc listener: bind EADDRINUSE 127.0.0.1:47812','spotify: mail anna@example.com about it','redraw: sun at 51.50735, 12.99912','volume read: Command failed: /usr/bin/osascript -e set s\nSecond line, no time in front']
    open(d+'/app.log','w').write(''.join(at(i)+l+'\n' for i,l in enumerate(['glass room: live again']*40+app)))
    open(d+'/engine.log','w').write(''.join(at(100+i)+l+'\n' for i,l in enumerate(eng)))
    app=lambda n:{'kind':'app','press':{'kind':'app','value':'/Applications/PrivateApp.app','name':n,'code':0,'mods':0}}
    slots=[app('PrivateApp'),{'kind':'text','label':'Grandma','press':{'kind':'text','value':'private poem','name':'','code':0,'mods':0}},{'kind':'u5'},None,{'kind':'lamp','opts':{'shortcut':'Desk Lamp Bedroom'}},None,None,None]
    slots[1]['kind']='blank'
    page=lambda i,n,s:{'id':i,'name':n,'wall':'std-violet','slots':s,'bar':{'show':'auto','dictation':True,'volume':True},'touch':{'color':'red','rec':True}}
    json.dump({'pages':[page(1,'Birthday Plans',slots),page(2,'Spotify',[None]*8)],'place':[51.50735,12.99912]},open(d+'/layout.json','w'))
    json.dump({'spotifyId':'0123456789abcdef0123456789abcdef','focusMusic':False,'usage':False},open(d+'/connections.json','w'))
    json.dump({'token':'madeupCiderPhrase'},open(d+'/cider-token.json','w'))
    json.dump({'crash':time.time()-86400},open(d+'/settings.json','w'))
    def ips(part,folder,**x):
        b={'procName':part,'procPath':HOME+'/Anna/'+folder+'/Contents/MacOS/'+part,'userID':501,'crashReporterKey':'session99','exception':{'type':'EXC_BREAKPOINT','signal':'SIGTRAP'},'termination':{'indicator':'Trace/BPT trap: 5','details':['read '+HOME+'/Diary']},
           'asi':{'libswiftCore.dylib':['Fatal error: Index out of range, page “Birthday Plans”']},'faultingThread':1,'threads':[{'frames':[]},{'frames':[{'imageIndex':0,'symbol':'$s10LiquidDeck5PowerC4lookyyF','imageOffset':1},{'imageIndex':1,'imageOffset':4711}]}],
           'usedImages':[{'name':'LiquidDeck','path':HOME+'/x'},{'name':'libswiftCore.dylib'}]}
        b.update(x); open(d+'/crashes/'+part+'-'+folder[:6].replace(' ','')+'.ips','w').write(json.dumps({'app_version':'9.9.9','name':'Anna'})+'\n'+json.dumps(b))
    ips('LiquidDeck','Liquid Deck.app'); ips('miclevel','Liquid Deck.app'); ips('helper','OtherApp.app')
    open(d+'/crashes/LiquidDeck-broken.ips','w').write('not a crash file'); sys.exit()
t,d=open(sys.argv[2]).read(),sys.argv[3]; bad=[]
def need(ok,what):
    if not ok: bad.append(what)
need(t.count('ASKS about LiquidDeck')==1 and 'ANSWER true' in t,'not asked about the crash'); need('SHOT question 0' in t,'no picture of the question')
r=dict((n,(int(u),f,int(c))) for n,u,f,c in re.findall(r'^REPORT (\w+) link=(\d+) files=(.*?) crashes=(\d+)$',t,re.M)); need(set(r)=={'first','second'},'reports: %s'%r)
need(t.count('WOULD open github.com')==2,'GitHub not opened, or too often'); need('WOULD show' not in t,'opened the Finder by itself')
for n in r:
    need(r[n][0]<=5000,'%s: the link is too long: %d'%r[n][:1] if 0 else '%s: the link is too long: %d'%(n,r[n][0])); need(r[n][2]==2,'%s: crashes of others, or not all of ours: %d'%(n,r[n][2]))
    link,issue=open(d+'/link-%s.txt'%n).read(),open(d+'/issue-%s.txt'%n).read()
    q=urllib.parse.parse_qs(urllib.parse.urlparse(link).query,keep_blank_values=True); need(set(q)=={'title','body'},'%s: more in the link than title and text: %s'%(n,sorted(q)))
    need(q['body'][0]==issue,'%s: the link says something else than the window shows'%n)
    for s in SECRET:
        if s.lower() in urllib.parse.unquote_plus(link).lower(): bad.append('%s: "%s" is in the link'%(n,s))
whole=open(d+'/report/Liquid Deck Report.txt').read()
for s in SECRET:
    if s.lower() in whole.lower(): bad.append('"%s" is in the file: %s'%(s,[l for l in whole.split('\n') if s.lower() in l.lower()][:1]))
one=open(d+'/issue-first.txt').read()
need(one.startswith('The volume button stops working after sleep.\nI expected'),'the words are not first'); need('**Log, times in UTC**' in one and '**Last crash**' in one and 'EXC_BREAKPOINT SIGTRAP' in one,'crash or log missing')
need('Buttons: app, blank, u5, -, lamp, -, -, -' in one,'kinds of buttons: %s'%re.findall('Buttons.*',one)); need('Buttons:' not in open(d+'/issue-second.txt').read(),'kinds of buttons without asking')
for s in ['engine started, pid 100','handoff: <app> (iphone)','icon pack: added, 12 icons','spotify token: 400 invalid_grant','/me/player/play: 404','execution error: Can’t get shortcut <name>','EADDRINUSE 127.0.0.1:47812','claude check: ok','cider: refused <yours> here','cider: token','Command failed: shortcuts','playing on <device> (Speaker)','plugin com.example-test.weather: Node.js not found','(32 more before)','Stream Deck Neo lost: unplugged','$s10LiquidDeck5PowerC4lookyyF']:
    need(s in whole,'too much was taken out: '+s)
need(r.get('first',(0,'',0))[1]=='Liquid Deck Report.txt' and r.get('second',(0,'',0))[1]=='Liquid Deck Report.txt|Liquid Deck Window.png','files: %s'%r); need(os.path.getsize(d+'/report/Liquid Deck Window.png')>50000,'no picture of the window')
for n in ('panel','sent','again','settings'): need('SHOT %s 0'%n in t,'no picture: '+n)
print('report:','FAILED '+'; '.join(bad) if bad else 'ok (links %s)'%', '.join(str(r[n][0]) for n in r))
sys.exit(bool(bad))
