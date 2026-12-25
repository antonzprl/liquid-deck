# What holds the screensaver back: the focus timer and dictation, but not a microphone another program keeps on for ever. The log says why it waits
import re,sys
t=open(sys.argv[1]).read(); bad=[]
v=re.findall(r'^SAVER (\S+)',t,re.M)
if v!=['-','-','clock']: bad.append('it must wait for the timer and for dictation, then begin: %s'%v)
w=re.findall(r'^LOG the screensaver waits: (.*)',t,re.M)
if w!=['the focus timer runs','dictation is on']: bad.append('the log does not say why it waits, or too often: %s'%w)
print('waiting:','FAILED '+'; '.join(bad) if bad else 'ok'); sys.exit(bool(bad))
