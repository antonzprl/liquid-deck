# Checks what makes the screensaver start and end: python3 tests/starts.py OUTPUT
import re,sys
t=open(sys.argv[1]).read(); bad=[]
got=[l.split()[0] for l in re.findall(r'^SAVER (.*)',t,re.M)]
want=[('deck: too early','-'),('deck: starts although the Mac is used','clock'),('deck: stays while the Mac is used','clock'),('deck: a press ends it','-'),
      ('both: the Mac is used','-'),('mac: the deck was just pressed','-'),('mac: starts','clock'),('mac: ends when the Mac is used','-'),
      ('stays: starts','clock'),('stays: the Mac does not end it','clock'),('stays: a press ends it','-'),
      ('lock: not locked','-'),('lock: starts','clock'),('lock: ends when unlocked','-'),
      ('lock: started by hand on an open Mac, nobody there','clock'),('lock: started by hand, someone is back','-'),('lock: starts again','clock'),('lock: a press shows the buttons for longer than a moment','-'),
      ('deck and dark: starts','clock'),('deck and dark: dark','-'),('deck and dark: using the Mac brings the screensaver back','clock'),('deck and dark: it stays','clock'),('deck and dark: a press ends it','-'),
      ('hand: never by itself','-'),('hand: the button starts it','clock'),('hand: stays','clock'),('hand: a press ends it','-'),('no screensaver chosen','-'),('deck: you are changing buttons in the window','-')]
if len(got)!=len(want): bad.append('%d answers instead of %d'%(len(got),len(want)))
bad+=['%s: %s'%(n,g) for (n,w),g in zip(want,got) if g!=w]
if re.findall(r'^STATE page=(\d)',t,re.M)!=['0','0']: bad.append('the press that ends it must do nothing else')
if 'action saver: no screensaver chosen' not in t: bad.append('without a screensaver the button must say so')
print('starts: '+('ok' if not bad else 'FAILED '+'; '.join(bad))); sys.exit(bool(bad))
