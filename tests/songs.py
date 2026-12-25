# Apple Music and Cider beside Spotify, on a simulated Neo and a simulated +, with made-up songs and a simulated Cider
import json,os,re,stat,sys
D=sys.argv[1]; bad=[]
def need(ok,what):
    if not ok: bad.append(what)
a,b,did,asked=(open(D+'/'+f).read() for f in ('songs.txt','songs2.txt','songs-asked.txt','songs-cider.txt'))
def snaps(t): return {n:(p,e) for n,p,e in re.findall(r'^SNAP \S+/(\w+)\.png pictures=(.*?) ?lights.*packetErrors=(\d+)',t,re.M)}
for t,l in ((a,['token','covers','paused','plain','worn','moment','bar']),(b,['spotify','music','plain','late','big'])):
    s=snaps(t); need(list(s)==l and all(e=='0' for _,e in s.values()),'pictures: %s'%s)
s=snaps(a); need(all(k+':' in ' '+s[n][0] for n,k in (('covers',' 3'),('paused',' 2'),('paused',' 8'),('plain',' 2'),('moment',' 8'),('bar',' 8')) if n in s),'a button or the Infobar was not drawn: %s'%s)
need(re.findall(r'^PLAYERS (.*)',a,re.M)==['music=on cider=token','music=on cider=on','music=on cider=token','music=off cider=off'],'states: %s'%re.findall(r'^PLAYERS (.*)',a,re.M))
for n in ('button','connections','connected'): need('SHOT %s 0'%n in a,'no picture of the window: '+n)
need('SHOT switched 0' in b,'no picture of the switches')
need('REFUSED GET is-playing' in asked and 'DO cider next' in asked and 'UNKNOWN' not in asked,'Cider was asked: %s'%asked[-300:])
need('UNGUARDED' not in did and did.count('DO music playpause')==1 and did.count('DO music next')==1,'Music was asked: %s'%re.findall(r'DO.*',did))
s=[l.split(';')[1].split('|') for l in re.findall(r'^STRIP (.*)',b,re.M)]          # kind, text, title, sub
need([(x[2],x[3]) for x in s]==[('Green Hills','The Examples'),('Paper Lanterns','Sample Quartet'),('Streamed Song','Nobody Special'),('Late Cover','Sample Quartet'),('Paper Lanterns','Paused'),('Green Hills','Paused')],'the dial: %s'%s)
home=D+'/songs'; need(not os.path.exists(home+'/cider-token.json') and not os.path.exists(home+'/cider-token.json.new'),'an empty token leaves its file')
mode=stat.S_IMODE(os.stat(D+'/songs2/cider-token.json').st_mode); need(mode==0o600,'others can read the token: %o'%mode)
for f in ('songs','songs2'):
    for n in os.listdir(D+'/'+f):
        if n.endswith(('.log','.json','.backup','.old')) and n!='cider-token.json': need('made-up-token' not in open(D+'/'+f+'/'+n).read(),'the token is in '+n)
    l=open(D+'/'+f+'/engine.log').read(); need(not any(w in l for w in ('Lanterns','Violet','Streamed','Green Hills')),f+': a song is in the log')
print('songs:','FAILED '+'; '.join(bad) if bad else 'ok')
sys.exit(bool(bad))
