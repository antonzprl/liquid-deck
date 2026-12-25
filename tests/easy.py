# Checks what makes the window easy: copy and paste, the keyboard, filling keys, dropped things, pages, the welcome, what is not set up
import re,sys
bad=[]
def need(ok,what):
    if not ok: bad.append(what)
def pages(t):
    """every PAGES line as (page in front, [(name, slots)], steps to redo)"""
    return [(int(a),[(n,s.split(',')) for n,s in (p.rsplit(':',1) for p in l.split(' | '))],int(r)) for a,l,r in re.findall(r'^PAGES at=(\d+) (.*) redo=(\d+)$',t,re.M)]
def picks(t): return re.findall(r'^STATE .*? pick=(\S+)',t,re.M)
t=open(sys.argv[1]).read(); u=open(sys.argv[2]).read(); c=open(sys.argv[3]).read(); e=open(sys.argv[4]).read(); h=open(sys.argv[5]).read()

p=[x[1][0][1] for x in pages(t)]; r=[x[2] for x in pages(t)]; full='vol,play,skip,focus,-,app,keys,folder'.split(',')
def at(i,what,**w):
    for k,v in w.items(): need(i<len(p) and p[i][int(k[1:])]==v,'%s: %s'%(what,p[i] if i<len(p) else 'missing'))
need(len(p)==14,'the first part stopped early: %d'%len(p))
need(p[:1]==[full],'not the standard page: %s'%p[:1])
at(1,'cut',k5='-'); at(2,'paste',k5='app'); need(p[3:4]==[full],'duplicate on a full page: %s'%p[3:4])
at(4,'undo twice, redo once',k5='-'); need(r[4:6]==[1,0],'redo: %s'%r[4:6]); at(5,'redo twice',k5='app')
at(6,'Delete removes one button, not the next one too',k5='app',k6='-',k7='folder')
at(7,'paste at a key',k6='app'); need(p[8:9]==p[7:8],'a filled key was filled again, or a second focus timer appeared: %s'%p[8:9])
need(picks(t)==['key(2)','key(6)','page','page'],'arrows and Escape: %s'%picks(t))
m=re.findall(r'^MISSING (.*)',t,re.M); need(m==['6,7','5','5'],'what is not set up: %s'%m)
need('SUGGESTED app,web,keys,short,folder recent=\n' in t,'suggestions: %s'%re.findall(r'^SUGGESTED .*',t,re.M))
x=re.findall(r'^RECEIVE (\w+)',t,re.M); need(x==['true','false','false','true','true','true'],'dropped things: %s'%x)
at(9,'a link, an app and an empty website',k5='web',k6='app',k7='web'); at(10,'a picture on a button changes only its icon',k6='app')
at(11,'a folder, and an app in the place of a link',k5='blank',k7='app')
q=[x[1] for x in pages(t)]
need(len(q)>13 and q[12][0][1][7]=='-' and q[12][1][1][5]=='app' and q[12][0][1][0]=='vol','moving a button to another page: %s'%q[12:13])
need(len(q)>13 and q[13][0][1][7]=='app' and q[13][1][1][5]=='-','undoing that must bring it back: %s'%q[13:14])

g=pages(u); names=[[n for n,_ in x[1]] for x in g]; front=[x[0] for x in g]
need(len(g)==10,'the second part stopped early: %d'%len(g))
need(names[:5]==[['Home','Second Page','Music','Claude'],['Home','Claude','Second Page','Music'],['Claude','Second Page','Home','Music'],['Second Page','Home','Music'],['Second Page','Home','Music']],'pages: %s'%names[:5])
need(front[:5]==[3,1,2,1,1],'another page came to the front: %s'%front[:5])
need('FOUND vol\n' in u and 'FOUND \n' in u and 'anywhere' in (re.findall(r'^FOUND (.*anywhere.*)',u,re.M) or [''])[0],'search: %s'%re.findall(r'^FOUND.*',u,re.M))
need(picks(u)==['page','page'],'the settings changed what is chosen: %s'%picks(u))
s=lambda i,j: g[i][1][j][1] if i<len(g) and j<len(g[i][1]) else []
need(s(0,2)=='vol,play,play,skip,-,spotify,app,app'.split(','),'the Music page on a Neo: %s'%s(0,2))
need('vol' not in s(5,2)+s(5,3) and '-' not in s(5,2)[:6],'ready-made pages on a +: %s'%s(5,2))
need(s(6,2)[-1:]==['folder'] and s(6,2)[:1]==['vol'],'a page on a Mini needs a way to the next one: %s'%s(6,2))
need(names[7:8]==[['Music','Work']],'the welcome did not replace the standard pages: %s'%names[7:8]); need(names[8:9]==[names[4]],'undoing the welcome: %s'%names[8:9])
need(names[9:10]==[names[4]+['Streaming']],'pages added later must come after yours: %s'%names[9:10])

# clicks in the window
w=pages(c); on=[[n for n,_ in x[1]] for x in w]; k=lambda i,j: w[i][1][j][1] if i<len(w) and j<len(w[i][1]) else []
need(len(w)==6,'the third part stopped early: %d'%len(w)); need('NOT THERE' not in c,'something to click is missing: %s'%re.findall(r'^NOT THERE.*',c,re.M))
need(re.findall(r'^SHOWN .*',c,re.M)!=[] and all(x.endswith('alpha=0') for x in re.findall(r'^SHOWN .* 392x\d+ .*',c,re.M)),'the picker of a test could be seen on the screen')
need(picks(c)[:1]==['key(5)'],'the picker did not fill the key it belongs to: %s'%picks(c)[:1]); need(re.findall(r'^TYPING (.*)',c,re.M)==['false'],'after the picker the cursor is in the search, Delete would go there'); need(k(0,0)[5:6]==['-'],'the Undo button: %s'%k(0,0))
need(on[1:2]==[['Home','Work','Page 3']] and w[1][0]==2,'New Page: %s'%on[1:2]); need(on[2:3]==[['Work','Page 3','Home']] and w[2][0]==2,'dragging a page to another place: %s'%w[2:3])
need('PART AXSlider|Frost|' in c and 'PART AXSlider|Edge Light|' not in c,'the glass of a button must begin with a few sliders'); need(re.search(r'^PART AXTextField\|\|Home\|599,',c,re.M),'a double click does not rename a page')
need(k(3,2)[5:6]==['app'],'dragging from the library: %s'%k(3,2)); need(k(4,2)[2:3]==['-'] and 'skip' in k(4,0),'dropping a button on another page: %s'%w[4:5])
need('board=mini' in c,'choosing a model in the settings'); need(on[5:6]==[['Music','Work']],'the welcome, by clicks: %s'%on[5:6])
# what was wrong in 2.33.1
w=pages(e); on=[[n for n,_ in x[1]] for x in w]; k=lambda i,j: w[i][1][j][1] if i<len(w) and j<len(w[i][1]) else []; fr=[x[0] for x in w]
need(len(w)==8,'the fourth part stopped early: %d'%len(w)); need('NOT THERE' not in e,'something to click is missing in the fourth part: %s'%re.findall(r'^NOT THERE.*',e,re.M))
need(re.findall(r'^TYPING (.*)',e,re.M)==['true','false','true','false'],'the cursor stays in a text field: %s'%re.findall(r'^TYPING (.*)',e,re.M)); need('web' not in k(0,0),'Delete right after a click in the library must remove the new button: %s'%k(0,0))
need(on[1:2]==[['Home','Work','Page 3']] and fr[1:2]==[0],'undoing a move of a page shows another one: %s'%w[1:2]); need(fr[2:3]==[0] and k(2,0)[1:2]==['play'],'undo must show the page something changed on: %s'%w[2:3])
need(k(3,0)[2:3]==['-'] and 'skip' not in sum([s for _,s in w[3][1]],[]) if len(w)>3 else False,'a button landed on a page nobody can see: %s'%w[3:4]); need(k(4,0)[1:2]==['play'],'letting go between the pages removed a button: %s'%k(4,0))
need(fr[5:6]==[1],'Next Page: %s'%fr[5:6]); need(k(6,2)==['-','app','app','app','-','-','-','-'],'several things dropped at once: %s'%k(6,2))
x=re.findall(r'^FOUND (.*)',e,re.M); need(len(x)==5 and x[0]=='vol,wave' and x[1].split(',')[0]=='vol' and x[1].split(',')[-1]=='blank' and x[3]=='focus','search: %s'%x)
need(re.search(r'^SUGGESTED .* recent=lamp$',e,re.M),'Recent: %s'%re.findall(r'^SUGGESTED .*',e,re.M)); need('|Choose App…|' in e.split('PARTS end')[0] and 'Finish Setting Up' in e,'the card has no button to choose the app')
need('|macOS refused this|' in e and 'WOULD open the login items' in e,'a refused Open at Login must be explained')
need(re.findall(r'^TYPED (.*)',e,re.M)[-1:]==['true'],'Escape must end Try'); need(on[7:8] and on[7][-2:]==['Music','Work'],'pages chosen in the welcome got lost: %s'%on[7:8])
# holding a key of the deck, and the message with Undo
w=pages(h); k=lambda i,j: w[i][1][j][1] if i<len(w) and j<len(w[i][1]) else []; x=re.findall(r'^(STATE .*? pick=\S+|WOULD .*)',h,re.M); x=[re.sub('^STATE .*pick=','',l) for l in x]
need(x==['key(5)','WOULD press keys','key(5)','key(3)','WOULD open example.org','key(2)','WOULD press keys','page'],'holding a key must choose its button and not press it, but Hold, a short press and Try stay as they are: %s'%x)
need('PART POPOVER' in h,'holding an empty key must open the picker'); need(len(w)==4,'the fifth part stopped early: %d'%len(w))
need(re.findall(r'^TOLD (.*)',h,re.M)==['“Safari” removed','-','“Work” deleted','-','-'],'the message about what is gone: %s'%re.findall(r'^TOLD (.*)',h,re.M))
need(k(0,0)[5:6]==['-'] and k(1,0)[5:6]==['app'],'Undo in the message: %s'%w[:2]); need(w[3:] and w[3][0]==1 and len(w[3][1])==2,'undoing the deletion of a page must show it: %s'%w[3:])
for w,x in (('first',t),('second',u),('third',c),('fourth',e),('fifth',h)): need('Fatal' not in x and 'quit' in x,'the %s part crashed'%w)
print('easy: '+('ok' if not bad else 'FAILED\n  '+'\n  '.join(bad))); sys.exit(bool(bad))
