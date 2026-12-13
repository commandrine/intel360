#!/usr/bin/env bash
set -euo pipefail
umask 077
DIR="${INTEL360_DIR:-${COMMANDRINE_DIR:-$HOME/intel360}}"
LEGACY="$HOME/commandrine-intelligence"
if ! command -v python3 >/dev/null || ! python3 -m venv --help >/dev/null 2>&1; then
 sudo apt-get update; sudo apt-get install -y python3 python3-venv python3-pip
fi
# Preserve the legacy installation as a rollback copy; migrate only persistent data.
if [ "$DIR" != "$LEGACY" ] && [ -d "$LEGACY" ] && [ ! -e "$DIR" ]; then
 if [ -x "$LEGACY/stop.sh" ]; then "$LEGACY/stop.sh"; fi
 if command -v ss >/dev/null && ss -H -ltn 'sport = :8501' | grep -q .; then
  echo 'Port 8501 is occupied. Stop Intel360 before migration.' >&2; exit 1
 fi
 STAGE=$(mktemp -d "$(dirname "$DIR")/.intel360-migrate.XXXXXX")
 trap 'rm -rf -- "$STAGE"' EXIT
 python3 - "$LEGACY" "$STAGE" <<'MIGRATE'
import pathlib, sqlite3, shutil, sys
old,new=map(pathlib.Path,sys.argv[1:])
if (old/'intelligence.db').is_file():
 with sqlite3.connect(old/'intelligence.db') as src, sqlite3.connect(new/'intelligence.db') as dst:
  src.backup(dst)
  if dst.execute('PRAGMA integrity_check').fetchone()[0]!='ok': raise RuntimeError('Database integrity check failed')
for p in old.glob('intelligence-backup-*.db'): shutil.copy2(p,new/p.name)
if (old/'tls').is_dir(): shutil.copytree(old/'tls',new/'tls')
MIGRATE
 mv -T -- "$STAGE" "$DIR"
 trap - EXIT
 echo "Migrated intelligence to $DIR; original retained at $LEGACY"
elif [ "$DIR" != "$LEGACY" ] && [ -f "$LEGACY/intelligence.db" ] && [ ! -f "$DIR/intelligence.db" ] && [ -e "$DIR" ]; then
 echo "Destination exists without a database; refusing to overwrite or silently skip migration: $DIR" >&2; exit 1
fi
mkdir -p "$DIR"
if [ -x "$DIR/stop.sh" ]; then "$DIR/stop.sh"; fi
# Persist deployment preferences; explicit environment overrides take precedence.
readarray -t DEPLOY < <(python3 - "$DIR" <<'DEPLOY_READ'
import json,os,sys,pathlib
p=pathlib.Path(sys.argv[1])/'deployment.json'
c=json.loads(p.read_text()) if p.exists() else {}
port=int(os.environ.get('INTEL360_PORT',c.get('port',1360)))
tls=str(os.environ.get('INTEL360_HTTPS',int(c.get('https',True))))
if not 1024<=port<=65535 or tls not in ('0','1'): raise SystemExit('Invalid port or HTTPS setting')
print(port);print(tls)
DEPLOY_READ
)
[ "${#DEPLOY[@]}" = 2 ] || { echo 'Invalid deployment configuration' >&2; exit 1; }
PORT=${DEPLOY[0]}; HTTPS=${DEPLOY[1]}
python3 - "$PORT" <<'PORT_CHECK'
import socket,sys
with socket.socket() as s:
 try:s.bind(('127.0.0.1',int(sys.argv[1])))
 except OSError:raise SystemExit('Selected port is occupied; choose INTEL360_PORT explicitly.')
PORT_CHECK
chmod 700 "$DIR"
if [ -f "$DIR/intelligence.db" ]; then
 python3 - "$DIR" <<'BACKUP'
import sqlite3,sys,datetime,pathlib
p=pathlib.Path(sys.argv[1]); dest=p/('intelligence-backup-'+datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')+'.db')
with sqlite3.connect(p/'intelligence.db') as src, sqlite3.connect(dest) as dst:
 src.backup(dst)
 if dst.execute('PRAGMA integrity_check').fetchone()[0]!='ok':raise RuntimeError('Backup integrity check failed')
print('Database backup:',dest)
BACKUP
fi
for f in app.py start.sh; do [ ! -f "$DIR/$f" ] || cp -p "$DIR/$f" "$DIR/$f.previous"; done
if ! python3 -m venv "$DIR/.venv"; then
 sudo apt-get update; sudo apt-get install -y python3-venv; python3 -m venv "$DIR/.venv"
fi
"$DIR/.venv/bin/pip" install 'streamlit>=1.40,<2' 'requests>=2.32,<3' 'beautifulsoup4>=4.12,<5' 'pandas>=2.2,<3' 'keyring>=25,<26' 'SecretStorage>=3.3,<4' 'openai>=1.60,<3' 'httpx>=0.27,<1' 'python-dotenv>=1,<2'
if [ "$HTTPS" = 1 ]; then
 if ! command -v mkcert >/dev/null || ! command -v certutil >/dev/null || ! command -v openssl >/dev/null; then
  sudo apt-get update; sudo apt-get install -y mkcert libnss3-tools openssl
 fi
 mkcert -install
 CA=$(mkcert -CAROOT)
 chmod 700 "$CA"; chmod 600 "$CA/rootCA-key.pem"
 mkdir -p "$DIR/tls"; chmod 700 "$DIR/tls"
 if ! openssl x509 -in "$DIR/tls/cert.pem" -noout -checkend 2592000 >/dev/null 2>&1 || ! openssl verify -CAfile "$CA/rootCA.pem" -verify_hostname localhost "$DIR/tls/cert.pem" >/dev/null 2>&1 || ! cmp -s <(openssl x509 -in "$DIR/tls/cert.pem" -pubkey -noout 2>/dev/null) <(openssl pkey -in "$DIR/tls/key.pem" -pubout 2>/dev/null) || [ ! -s "$DIR/tls/key.pem" ]; then
  mkcert -cert-file "$DIR/tls/cert.pem" -key-file "$DIR/tls/key.pem" localhost 127.0.0.1 ::1
 fi
 chmod 600 "$DIR/tls/key.pem"
 openssl verify -CAfile "$CA/rootCA.pem" -verify_hostname localhost "$DIR/tls/cert.pem"
 python3 - "$DIR" "$CA" <<'TLS_CHECK'
import ssl,sys,pathlib
p=pathlib.Path(sys.argv[1]); c=ssl.create_default_context(cafile=str(pathlib.Path(sys.argv[2])/'rootCA.pem')); c.load_cert_chain(p/'tls/cert.pem',p/'tls/key.pem')
TLS_CHECK
fi
python3 - "$DIR" "$PORT" "$HTTPS" <<'DEPLOY_WRITE'
import json,sys,pathlib,os
p=pathlib.Path(sys.argv[1])/'deployment.json'; t=p.with_suffix('.tmp'); t.write_text(json.dumps({'port':int(sys.argv[2]),'https':sys.argv[3]=='1'})); os.chmod(t,0o600); t.replace(p)
DEPLOY_WRITE
cat > "$DIR/security.py" <<'SECURITY'
from pathlib import Path
import os, tempfile, re
from dotenv import dotenv_values
from dotenv.parser import parse_stream
from io import StringIO
import httpx
BASE='https://integrate.api.nvidia.com/v1'
SERVICE='Commandrine.Intel360.NVIDIA'
ACCOUNT='api-key'
def backend():
    try:
        from keyring.backends.SecretService import Keyring
        b=Keyring()
        if b.priority>0: return b
    except Exception: pass
    return None
def legacy(path):
    return (dotenv_values(path,interpolate=False).get('NVIDIA_API_KEY') or '').strip() if path.exists() else ''
def remove_legacy(path):
    original=path.read_text(); parts=list(parse_stream(StringIO(original)))
    if any(p.error for p in parts): raise ValueError('Configuration requires manual review')
    clean=''.join(p.original.string for p in parts if p.key!='NVIDIA_API_KEY')
    if 'NVIDIA_API_KEY' in dotenv_values(stream=StringIO(clean),interpolate=False): raise ValueError('Cleanup failed')
    fd,tmp=tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd,'w') as f: f.write(clean); f.flush(); os.fsync(f.fileno())
        os.replace(tmp,path)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)
def client(key, timeout=90):
    from openai import OpenAI
    def guard(request):
        if request.url.scheme!='https' or request.url.host!='integrate.api.nvidia.com' or request.url.port not in (None,443): raise RuntimeError('Endpoint blocked')
    return OpenAI(api_key=key,base_url=BASE,timeout=float(timeout),max_retries=0,http_client=httpx.Client(verify=True,trust_env=False,follow_redirects=False,event_hooks={'request':[guard]}))
def safe_error(exc):
    status=getattr(exc,'status_code',None)
    return {401:'Check your API key.',403:'Access denied.',429:'Rate limit or quota reached.',400:'Unsupported request or model.',404:'Model unavailable.',500:'Provider error.',503:'Provider unavailable.'}.get(status,'Connection failed or timed out. Check network and provider availability.')

import logging
for logger in ('openai','httpx','httpcore'):
 logging.getLogger(logger).disabled=True
 logging.getLogger(logger).setLevel(logging.CRITICAL)
def redact(text,key=''):
 if not isinstance(text,str):return text
 if key:text=text.replace(key,'[redacted]')
 return re.sub(r'nvapi-[A-Za-z0-9_-]+','[redacted]',text)
def reject_secret(text,key):
 if redact(text,key)!=text:raise ValueError('Credential-like content blocked.')
def safe_finish(value):
 return value if value in ('stop','length','content_filter','tool_calls','function_call') else 'unknown'
def safe_count(value):return value if type(value) is int and value>=0 else None

SECURITY
cat > "$DIR/credentials.py" <<'CREDS'
from security import backend, SERVICE, ACCOUNT, legacy, remove_legacy

class Credentials:
    def __init__(self, state, store=backend):
        self.s, self.store = state, store
    def read(self):
        b = self.store()
        if b is None: raise RuntimeError('Secure store unavailable')
        return b.get_password(SERVICE, ACCOUNT)
    def status(self):
        try:
            saved = self.read()
            return ('present' if saved else 'absent', bool(saved and saved == self.s.get('api_key')))
        except Exception: return 'unknown', False
    def activate(self, key, source):
        worker=self.s.get('ai_worker_state')
        if worker:
            with worker['lock']:
                worker['epoch']+=1
                worker.update(error=None,result=None,model=None)
        self.s['api_key'] = key
        self.s['credential_origin'] = source
        self.s['auto_loaded'] = True
        for name in ('models','catalogue_error','result','model_test','selected_model','ai_models','ai_catalogue_status'):
            self.s.pop(name,None)
        self.s['key_input']=''
        self.s['remember_key']=False
        self.s['confirm_remove']=False
    def notice(self, level, message): self.s['credential_notice']=(level,message)
    def load(self):
        if self.s.get('auto_loaded'): return
        self.s['auto_loaded']=True
        try:
            key=self.read()
            if key: self.activate(key,'saved')
        except Exception: self.notice('warning','Credential store unavailable or locked. Saved credential status unknown.')
    def save(self,key):
        b=self.store()
        if b is None: raise RuntimeError('Secure store unavailable')
        b.set_password(SERVICE,ACCOUNT,key)
        if self.read()!=key: raise RuntimeError('Verification failed')
    def apply(self):
        key=self.s.get('key_input','').strip()
        if not key: return
        remember=self.s.get('remember_key',False)
        self.activate(key,'session')
        if remember:
            try:
                self.save(key); self.s['credential_origin']='saved'
                self.notice('success','API key applied, securely saved and verified. Authentication not yet tested.')
            except Exception: self.notice('warning','Secure saving could not be verified. Session-only key active; a saved credential may remain. No plaintext fallback.')
        else: self.notice('success','Session-only API key active. Authentication not yet tested.')
    def clear(self):
        self.activate('','none')
        status,_=self.status()
        self.notice('success' if status!='unknown' else 'warning', {'present':'Session API key cleared. Your securely saved credential remains stored.','absent':'Session API key cleared. No active API key is configured.','unknown':'Session API key cleared. Saved credential status unknown.'}[status])
    def use_saved(self):
        try:
            key=self.read()
            if not key: raise RuntimeError('No saved key')
            self.activate(key,'saved'); self.notice('success','Securely stored API key active. Authentication not yet tested.')
        except Exception: self.notice('warning','Unable to retrieve saved credential. Check your OS credential store.')
    def remove(self):
        if not self.s.get('confirm_remove'): return
        self.activate('','none')
        try:
            b=self.store()
            if b is None: raise RuntimeError('Secure store unavailable')
            if b.get_password(SERVICE,ACCOUNT) is not None: b.delete_password(SERVICE,ACCOUNT)
            if self.read() is not None: raise RuntimeError('Deletion not verified')
            self.notice('success','Saved API key successfully removed. The active session credential has also been cleared.')
        except Exception: self.notice('warning','Session key cleared, but removal could not be verified. Saved credential may remain stored.')
    def migrate(self,path):
        if not self.s.get('migration_consent'): return
        self.s['migration_consent']=False
        try:
            if self.s.get('migration_action')=='Move to secure storage':
                key=legacy(path)
                if not key: raise RuntimeError('No legacy key')
                self.save(key); self.activate(key,'saved')
            remove_legacy(path)
            self.notice('success','Legacy plaintext entry removed.')
        except Exception: self.notice('warning','Migration incomplete. Plaintext entry may remain; check secure storage and configuration.')

def credential_input(model_cache):
    import streamlit as st
    from pathlib import Path
    path=Path(__file__).resolve().parent/'.env'
    s=st.session_state; c=Credentials(s); c.load()
    status,match=c.status(); key=s.get('api_key','')
    origin=s.get('credential_origin')
    if not key: st.info('No active API key configured')
    elif origin=='saved' and match: st.success('Securely stored API key active')
    elif origin=='saved' and status=='unknown': st.warning('Active API key retrieved earlier; secure storage status unknown')
    else: st.success('Session-only API key active')
    st.caption({'present':'Secure store available · saved key present' + (' · inactive' if not match else ''),'absent':'Secure store available · no saved key','unknown':'Credential store unavailable or locked · saved credential status unknown'}[status])
    pending=st.text_input('Enter new or replacement NVIDIA API key',type='password',key='key_input')
    st.caption('Saved credentials are never populated into this field.')
    if status=='unknown': s['remember_key']=False; s['confirm_remove']=False
    st.checkbox('Remember API key securely on this device',key='remember_key',disabled=status=='unknown')
    st.button('Apply API key',on_click=c.apply,disabled=not pending.strip())
    a,b=st.columns(2)
    a.button('Clear session API key',on_click=c.clear,disabled=not(key or pending))
    b.button('Use saved API key',on_click=c.use_saved,disabled=status!='present' or (match and origin=='saved'))
    confirm=st.checkbox('Confirm removal of saved credential',key='confirm_remove',disabled=status!='present')
    st.button('Remove saved API key',on_click=c.remove,disabled=status!='present' or not confirm)
    st.caption('Clearing does not cancel an in-flight request. Local removal does not revoke the key at NVIDIA.')
    try: old=bool(legacy(path))
    except Exception: old=False; st.warning('Legacy configuration could not be read.')
    if old:
        st.warning('Legacy plaintext key detected. Removal does not erase disk remnants or backups. Revoke and replace if exposure is suspected.')
        st.radio('Legacy key action',['Remove plaintext key','Move to secure storage'],key='migration_action')
        consent=st.checkbox('Confirm modification of existing configuration (secure migration replaces any saved key)',key='migration_consent')
        st.button('Apply migration',on_click=c.migrate,args=(path,),disabled=not consent)
    if s.get('credential_notice'):
        level,message=s.pop('credential_notice'); getattr(st,level)(message)
    st.caption('Applying a key does not authenticate it with NVIDIA.')
    return key
CREDS
cat > "$DIR/app.py" <<'PY'
import streamlit as st
from credentials import credential_input
from security import client as nvidia_client, safe_error as diagnostic, redact, reject_secret, safe_finish, safe_count
import threading, sqlite3, requests, pandas as pd, json, re, calendar, hashlib, time
from collections import Counter
from bs4 import BeautifulSoup
from datetime import datetime
from zoneinfo import ZoneInfo
from pathlib import Path
st.set_page_config(page_title='Intel360',page_icon='🛡️',layout='wide')
ROOT=Path(__file__).parent
now=lambda: datetime.now(ZoneInfo('Asia/Singapore')).isoformat(timespec='seconds')
year_now=datetime.now(ZoneInfo('Asia/Singapore')).year

def db():
 c=sqlite3.connect(ROOT/'intelligence.db',timeout=30)
 c.executescript('''CREATE TABLE IF NOT EXISTS records (id TEXT PRIMARY KEY, category TEXT, year INTEGER, payload TEXT, updated TEXT); CREATE TABLE IF NOT EXISTS changes (time TEXT, source TEXT, id TEXT, action TEXT, before TEXT, after TEXT); CREATE TABLE IF NOT EXISTS runs (time TEXT, source TEXT, status TEXT, detail TEXT);''')
 c.execute("CREATE TABLE IF NOT EXISTS retrievals (month TEXT PRIMARY KEY, checked TEXT, status TEXT, detail TEXT)")
 c.execute("CREATE TABLE IF NOT EXISTS lifecycle (id TEXT PRIMARY KEY, status TEXT, misses INTEGER, first_seen TEXT, last_seen TEXT, last_checked TEXT)")
 c.execute("INSERT OR IGNORE INTO lifecycle SELECT id,'Unchanged',0,NULL,updated,NULL FROM records")
 c.execute("CREATE TABLE IF NOT EXISTS significant (id TEXT PRIMARY KEY, status TEXT, changed TEXT)")
 c.execute("INSERT OR IGNORE INTO significant SELECT r.id, COALESCE((SELECT action FROM changes WHERE id=r.id ORDER BY time DESC,rowid DESC LIMIT 1),l.status), COALESCE((SELECT time FROM changes WHERE id=r.id ORDER BY time DESC,rowid DESC LIMIT 1),r.updated) FROM records r JOIN lifecycle l ON r.id=l.id")
 c.commit()
 return c

def transition(c,key,status,misses=0,seen=False):
 old=c.execute('SELECT status,misses FROM lifecycle WHERE id=?',(key,)).fetchone()
 c.execute('UPDATE lifecycle SET status=?,misses=?,last_checked=?,last_seen=CASE WHEN ? THEN ? ELSE last_seen END WHERE id=?',(status,misses,now(),seen,now(),key))
 if status!='Unchanged' and (not old or old[0]!=status or status=='Amended'):
  c.execute('INSERT OR REPLACE INTO significant VALUES (?,?,?)',(key,status,now()))
 if old and old[0]!=status and status in ('Pending verification','Removed','Restored'):
  c.execute('INSERT INTO changes VALUES (?,?,?,?,?,?)',(now(),'Source reconciliation',key,status,old[0],status))

def save(c,key,cat,year,data,source):
 p=json.dumps(data,sort_keys=True,ensure_ascii=False); old=c.execute('SELECT payload FROM records WHERE id=?',(key,)).fetchone()
 if old and old[0]==p:
  prior=c.execute('SELECT status FROM lifecycle WHERE id=?',(key,)).fetchone()
  transition(c,key,'Restored' if prior and prior[0] in ('Removed','Pending verification') else 'Unchanged',seen=True)
  return 'Unchanged'
 action='New' if not old else 'Amended'
 c.execute('INSERT OR REPLACE INTO records VALUES (?,?,?,?,?)',(key,cat,year,p,now()))
 c.execute('INSERT OR IGNORE INTO lifecycle VALUES (?,?,?,?,?,?)',(key,action,0,now(),now(),now()))
 transition(c,key,action,seen=True)
 c.execute('INSERT OR REPLACE INTO significant VALUES (?,?,?)',(key,action,now()))
 c.execute('INSERT INTO changes VALUES (?,?,?,?,?,?)',(now(),source,key,action,old[0] if old else None,p));return action

def get(url):
 r=requests.get(url,timeout=20,headers={'User-Agent':'Commandrine-Intelligence-POC/0.1 (research dashboard)'});r.raise_for_status();return r

def ransomware(c):
 url='https://api.ransomware.live/v2/countryvictims/SG'; data=get(url).json()
 if not isinstance(data,list) or not data:raise ValueError('Empty or unexpected response; existing records retained')
 counts={}; seen=set(); invalid=0; prepared=[]
 for x in data:
  if not isinstance(x,dict):invalid+=1;continue
  name=x.get('victim') or x.get('post_title') or x.get('name'); actor=x.get('group') or x.get('group_name'); date=str(x.get('discovered') or x.get('published') or '')[:10]
  try: datetime.strptime(date,'%Y-%m-%d')
  except ValueError:invalid+=1;continue
  if not isinstance(name,str) or not name.strip() or not isinstance(actor,str) or not actor.strip():invalid+=1;continue
  key='rw:'+hashlib.sha256(json.dumps([name,actor,date],ensure_ascii=False).encode()).hexdigest()[:24]
  if key in seen:invalid+=1;continue
  seen.add(key);prepared.append((key,name,actor,date))
 if not prepared:raise ValueError('No recognised records; check API schema')
 existing=c.execute("SELECT r.id,l.status,l.misses,r.payload FROM records r JOIN lifecycle l ON r.id=l.id WHERE r.category='Ransomware' AND l.status!='Removed'").fetchall()
 missing=[(k,status,n,p) for k,status,n,p in existing if k not in seen]
 guarded=bool(invalid or len(missing)>max(2,len(existing)*0.10))
 # No guessed identity merges: flag possible replacements by actor/date, retain both.
 oldkeys={r[0] for r in existing}; candidates=[]
 for key,name,actor,date in prepared:
  if key not in oldkeys:
   for k,status,n,p in missing:
    old=json.loads(p)
    if old.get('Actor')==actor and old.get('Reported')==date:candidates.append((k,key))
  action=save(c,key,'Ransomware',int(date[:4]),{'Organisation':name,'Actor':actor,'Reported':date,'Source':url,'Country':'SG'},'Ransomware.live');counts[action]=counts.get(action,0)+1
 if guarded:return str(counts)+'; reconciliation skipped: malformed, duplicate or unusually reduced snapshot'
 for k,status,n,p in missing:
  # Absence alone never establishes withdrawal or reclassification.
  transition(c,k,'Pending verification',n+1)
 return str(counts)+f'; missing: {len(missing)}; possible replacement pairs: {len(candidates)}; absence requires analyst review'

def parse_report(html):
 soup=BeautifulSoup(html,'html.parser')
 for tag in soup(['script','style','noscript']):tag.decompose()
 text=' '.join(soup.stripped_strings)
 text=re.sub(r'\s+',' ',text)
 patterns={'Machines':r'infected (?:machines|devices|computers)|sample machines','Employee accounts':r'employee (?:accounts|credentials)','Customer accounts':r'customer (?:accounts|credentials)','Android devices':r'Android devices','Domains':r'Domains','Families':r'Families','Risk score':r'Risk score'}
 result={}
 # Prefer the summary block, not narrative or sector breakdown.
 block=re.search(r'\bReport period\b(.+?)(?:Top 10|Breakdown of leaks|Report contents|$)',text,re.I)
 scope=block.group(1) if block else text
 for k,p in patterns.items():
  matches=set(int(v.replace(',','')) for v in re.findall(rf'\b(?:{p})\s*[:–—]?\s*([0-9][0-9,]*)(?![\d,.%])',scope,re.I))
  if not matches and k in ('Machines','Employee accounts','Customer accounts'):
   matches=set(int(v.replace(',','')) for v in re.findall(rf'(?<![\d.,])([0-9][0-9,]*)\s+(?:{p})\b',scope,re.I))
  if len(matches)==1:result[k]=matches.pop()
 if not any(k in result for k in ('Machines','Employee accounts','Customer accounts')):raise ValueError('No unambiguous core metrics; review report layout')
 families=re.search(r'Top 10 malware families\s+infections\s+(.+?)(?:Top 10 antivirus|Breakdown of leaks|Report contents|$)',text,re.I)
 if families:
  items=re.findall(r'(?:^|\s)(\d{1,2})\s+([A-Za-z][A-Za-z0-9 _.-]*?)\s+([\d,]+)(?=\s+\d{1,2}\s+[A-Za-z]|$)',families.group(1).strip())
  if items:result['Malware breakdown']={name.strip():int(n.replace(',','')) for _,name,n in items}
 return result

def expected_months(year):
 return [f'{year}-{m:02}' for m in range(1,13) if year<year_now or m<datetime.now(ZoneInfo('Asia/Singapore')).month]

def darkradar(c,year,progress=lambda *args:None):
 outcomes=[]
 for i,month in enumerate(expected_months(year)):
  if cancelled():break
  progress(i+1,month)
  m=int(month[-2:]); url=f'https://darkradar.com/country-reports/singapore-infostealers-monthly-analysis-{calendar.month_name[m].lower()}-{year}'
  try:
   for attempt in range(2):
    try:
     response=get(url); break
    except (requests.Timeout,requests.ConnectionError,requests.HTTPError) as e:
     if attempt or (isinstance(e,requests.HTTPError) and e.response.status_code not in (429,500,502,503,504)):raise
     delay=2
     if isinstance(e,requests.HTTPError) and e.response.headers.get('Retry-After','').isdigit():
      delay=int(e.response.headers['Retry-After'])
      if delay>30:raise
     if (ROOT/"cancel-sync").exists():break
     for _ in range(delay):
      if cancelled():break
      time.sleep(1)
     if cancelled():break
   if cancelled():break
   data=parse_report(response.text)
   visible=BeautifulSoup(response.text,'html.parser').get_text(' ',strip=True)
   if not re.search(r'\bSingapore\b',visible,re.I):raise ValueError('Singapore attribution not found')
   data.update({'Month':month,'Source':url,'Method':'Experimental HTML extraction; review source'})
   missing=[k for k in ('Machines','Employee accounts','Customer accounts') if k not in data]
   old=c.execute('SELECT payload FROM records WHERE id=?',('dr:'+month,)).fetchone()
   if old and missing and any(k in json.loads(old[0]) for k in missing):
    raise ValueError('Partial response would discard existing metrics; prior record retained')
   detail=save(c,'dr:'+month,'Infostealer',year,data,'Dark Radar')+'; missing: '+', '.join(missing)
   status='Partial' if missing else 'Retrieved'
  except Exception as e:status='Failed';detail=str(e)[:300]
  c.execute('INSERT OR REPLACE INTO retrievals VALUES (?,?,?,?)',(month,now(),status,detail));c.commit()
  outcomes.append(month+': '+status+' '+detail)
 return '; '.join(outcomes)

def cancelled():
 return (ROOT/"cancel-sync").exists()

def sync(year,update):
 failures=[]
 with db() as c:
  for source,fn in [('Ransomware.live',lambda:ransomware(c)),('Dark Radar',lambda:darkradar(c,year,lambda i,m:update(step=i,detail='Dark Radar — '+m)))]:
   if cancelled():break
   update(detail=source)
   try:
    detail=fn();status='Review monthly results' if source=='Dark Radar' else 'Success'
    if 'Failed' in detail or 'Partial' in detail or 'reconciliation skipped' in detail:failures.append(source)
   except Exception as e:c.rollback();detail=str(e);status='Failed';failures.append(source)
   c.execute('INSERT INTO runs VALUES (?,?,?,?)',(now(),source,status,detail));c.commit()
 return 'Cancelled' if cancelled() else ('Completed with warnings' if failures else 'Completed')

st.title('Intel360 by Commandrine · Singapore')
st.caption('v0.1.3.6 | Public source observations, not confirmed national incident totals')
with db() as c:
 years={r[0] for r in c.execute('SELECT DISTINCT year FROM records')}
with st.sidebar:
 year=st.selectbox('Year',sorted(years|set(range(2020,year_now+1)),reverse=True));category=st.radio('Category',['All','Ransomware','Infostealer']);search=st.text_input('Search records'); refresh=st.button('Synchronise selected year');st.caption('No scheduled polling. Historical infostealer years require manual synchronisation.')
@st.cache_resource
def worker():
 state={'thread':None,'lock':threading.Lock(),'status':'Idle','step':0,'total':1,'detail':'','finished':None,'generation':0}
 def update(**kw):
  with state['lock']:state.update(kw)
 def launch(y):
  with state['lock']:
   if state['thread'] and state['thread'].is_alive():return False
   (ROOT/'cancel-sync').unlink(missing_ok=True)
   (ROOT/'sync-running').touch()
   state.update(status='Running',step=0,total=1+len(expected_months(y)),detail='Starting',finished=None,year=y)
   def run():
    try:status=sync(y,update)
    except Exception as e:status='Failed';update(detail=str(e))
    finally:
     with state['lock']:
      state.update(status=status,finished=now(),generation=state['generation']+1)
      (ROOT/'sync-running').unlink(missing_ok=True)
   state['thread']=threading.Thread(target=run,daemon=True);state['thread'].start();return True
 state['launch']=launch;launch(year_now);return state
w=worker()
if refresh and not w['launch'](year):st.warning('Synchronisation already running.')
with w['lock']: displayed_generation=w['generation']
@st.fragment(run_every=2)
def sync_panel():
 with w['lock']: snapshot={k:v for k,v in w.items() if k not in ('lock','thread','launch')}
 if snapshot['generation']!=displayed_generation:st.rerun()
 with st.container(border=True):
  st.subheader('Intelligence synchronisation')
  st.write(snapshot['status']+' · '+str(snapshot.get('year','')))
  if snapshot['status']=='Running':
   st.progress(min(snapshot['step']/snapshot['total'],0.99),text=snapshot['detail'])
   if cancelled():st.info('Cancellation requested; waiting for current request to finish.')
   elif st.button('Cancel synchronisation'):(ROOT/'cancel-sync').touch();st.rerun(scope='fragment')
  else:
   if snapshot['status']=='Completed':st.success('Synchronisation completed successfully.')
   elif snapshot['status']=='Completed with warnings':st.warning('Review source health and monthly retrieval results.')
   elif snapshot['status']=='Failed':st.error(snapshot['detail'])
   if snapshot['finished']:st.caption('Finished: '+snapshot['finished'])
sync_panel()
st.button('Refresh display')
with db() as c:
 rows=c.execute('SELECT r.category,r.payload,r.updated,l.status,l.first_seen,l.last_seen,l.last_checked,s.status,s.changed FROM records r JOIN lifecycle l ON r.id=l.id LEFT JOIN significant s ON r.id=s.id WHERE r.year=?',(year,)).fetchall(); retrievals=pd.read_sql_query('SELECT * FROM retrievals ORDER BY month',c); changes=pd.read_sql_query('SELECT * FROM changes ORDER BY time DESC',c);runs=pd.read_sql_query('SELECT * FROM runs ORDER BY time DESC',c)
rw=pd.DataFrame([dict(json.loads(p), **{'Last changed':u,'Change status':status,'Last significant change':sig,'Significant change date':sd,'First seen':first,'Last seen':seen,'Last checked':checked,'Included in statistics':status!='Removed'}) for cat,p,u,status,first,seen,checked,sig,sd in rows if cat=='Ransomware']);inf=pd.DataFrame([dict(json.loads(p), **{'Last changed':u,'Change status':status,'Last significant change':sig,'Significant change date':sd,'First seen':first,'Last seen':seen,'Last checked':checked,'Included in statistics':status!='Removed'}) for cat,p,u,status,first,seen,checked,sig,sd in rows if cat=='Infostealer'])
active_rw=rw[rw['Included in statistics']] if not rw.empty else rw
months=expected_months(year)
if not inf.empty:inf=inf.sort_values('Month')
coverage=[]; quality=[]; family_rows=[]
for month in months:
 subset=inf[inf.Month==month] if 'Month' in inf else pd.DataFrame()
 record=subset.iloc[0].to_dict() if not subset.empty else {}
 attempts=retrievals[retrievals.month==month]
 attempt=attempts.iloc[0].to_dict() if not attempts.empty else {}
 missing=[k for k in ('Machines','Employee accounts','Customer accounts') if pd.isna(record.get(k))]
 coverage.append({'Month':month,'Coverage':'Missing' if not record else ('Partial' if missing else 'Available'),'Latest retrieval':attempt.get('status','Not recorded'),'Last checked':attempt.get('checked'),'Last changed':record.get('Last changed'),'Source':record.get('Source'),'Verification':'Manual import' if record.get('Source')=='Manual CSV' else ('Source attributed; not independently verified' if record else 'Unavailable'),'Detail':attempt.get('detail')})
 breakdown=record.get('Malware breakdown')
 if isinstance(breakdown,dict):
  for name,count in breakdown.items():family_rows.append({'Month':month,'Family':name,'Reported count':count,'Source':record.get('Source'),'Last checked':record.get('Last checked'),'Last changed':record.get('Last changed'),'Change status':record.get('Change status')})
  if pd.notna(record.get('Machines')) and sum(breakdown.values())!=record['Machines']:quality.append({'Month':month,'Check':'Listed family counts differ from infected devices','Reported':record['Machines'],'Listed':sum(breakdown.values())})
  if pd.notna(record.get('Families')) and len(breakdown)!=record['Families']:quality.append({'Month':month,'Check':'Listed family entries differ from reported families','Reported':record['Families'],'Listed':len(breakdown)})
 if record and missing:quality.append({'Month':month,'Check':'Missing metrics: '+', '.join(missing)})
st.warning('Singapore-attributed source observations, not national incident totals or unique assets. Geographic attribution and Android overlap are not established. Missing months are not zero.')
a,b,d=st.columns(3);a.metric('Ransomware & extortion claims',len(active_rw) if not rw.empty else 'No data');a.caption(f'{len(rw)} retained; {int((rw["Change status"]=="Pending verification").sum()) if not rw.empty else 0} pending');b.metric('Infected device observations',int(inf.Machines.sum()) if 'Machines' in inf and inf.Machines.notna().any() else 'No data');d.metric('Months available',f'{sum(x["Coverage"]!="Missing" for x in coverage)}/{len(months)}')
with st.expander('Data coverage and quality',expanded=True):
 st.dataframe(pd.DataFrame(coverage),column_config={'Source':st.column_config.LinkColumn('Original source')},hide_index=True)
 st.caption('Synchronise selected year to retry missing or failed months. Existing data are retained on failed retrievals.')
 if quality:st.dataframe(pd.DataFrame(quality),hide_index=True)
 else:st.caption('No discrepancies detected by the implemented checks.')
 st.caption('Differences may reflect source methodology or extraction errors; no automatic reconciliation is performed.')
with st.expander('Metric definitions and source limitations'):
 st.markdown('**Infected devices:** reported device observations. **Android devices:** separately reported; overlap unknown. **Employee/customer accounts:** provider-classified exposed accounts, not unique people or companies. **Domains:** associated domains, not necessarily breached sites. **Risk score:** proprietary source indicator. **Malware counts:** listed families only. Ransomware claims are public claims, not independently confirmed incidents.')
 st.markdown('Dark Radar country reports provide Singapore attribution; the underlying geographical attribution method is unverified. Monthly sums can include repeated assets. Manual imports are user supplied. Retrieval success is not independent verification.')
if category in ('All','Infostealer') and not inf.empty:
 selected=st.selectbox('Infostealer reporting period',['Annual']+months)
 view=inf if selected=='Annual' else inf[inf.Month==selected]
 for heading,metrics in [('Device infections',['Machines','Android devices','Domains']),('Account exposure',['Employee accounts','Customer accounts'])]:
  st.subheader(heading)
  cols=st.columns(len(metrics))
  for col,k in zip(cols,metrics):
   if k in view and view[k].notna().any():
    col.metric('Infected devices' if k=='Machines' else k,f'{view[k].sum():,.0f}');col.caption(f'{view[k].count()} reporting months')
  available=[k for k in metrics if k in view]
  if available and not view.empty:st.line_chart(view.set_index('Month')[available].rename(columns={'Machines':'Infected devices'}).reindex(months if selected=='Annual' else [selected]))
 st.subheader('Malware intelligence')
 if family_rows:
  f=pd.DataFrame(family_rows); f=f if selected=='Annual' else f[f.Month==selected]
  if not f.empty:
   st.bar_chart(f.groupby('Family')['Reported count'].sum().sort_values(ascending=False));st.line_chart(f.pivot_table(index='Month',columns='Family',values='Reported count',aggfunc='sum').reindex(months if selected=='Annual' else [selected]));st.download_button('Download malware detail',f.to_csv(index=False),f'infostealer-malware-families-{year}.csv')
 summary=view.drop(columns=['Malware breakdown'],errors='ignore').rename(columns={'Machines':'Infected devices'})
 st.download_button('Download infostealer summary',summary.to_csv(index=False),f'infostealer-summary-{year}.csv')
if category in ('All','Ransomware') and not rw.empty:st.bar_chart(active_rw.assign(Month=active_rw.Reported.str[:7]).groupby('Month').size());st.bar_chart(active_rw.groupby('Actor').size())
for cat,frame in [('Ransomware',rw),('Infostealer',inf)]:
 if category not in ('All',cat):continue
 st.subheader('Ransomware & Data Extortion' if cat=='Ransomware' else cat)
 if cat=='Ransomware' and not frame.empty:
  scope=st.radio('Record scope',['All retained','Included in statistics','Changed'],horizontal=True)
  if scope=='Included in statistics':frame=frame[frame['Included in statistics']]
  elif scope=='Changed':frame=frame[frame['Last significant change']!='Unchanged']
 if cat=='Infostealer' and not frame.empty and selected!='Annual':frame=view
 if search and not frame.empty:frame=frame[frame.astype(str).apply(lambda r:r.str.contains(search,case=False,regex=False).any(),axis=1)]
 frame=frame.rename(columns={'Machines':'Infected devices'})
 st.dataframe(frame,column_config={'Source':st.column_config.LinkColumn('Original source')},use_container_width=True);st.download_button('Download '+cat+' detailed records',frame.to_csv(index=False),f'{cat}-{year}.csv','text/csv')
with st.expander('Manual infostealer CSV import'):
 st.caption('Columns: Month (YYYY-MM), Machines, Employee accounts, Customer accounts. Optional metrics may be blank. Imports are separately labelled.')
 upload=st.file_uploader('CSV',type=['csv'])
 if upload and st.button('Import CSV'):
  try:
   frame=pd.read_csv(upload).rename(columns={'Infected devices':'Machines'}); prepared=[]
   for _,row in frame.iterrows():
    month=str(row['Month']); datetime.strptime(month,'%Y-%m')
    if not re.fullmatch(r'\d{4}-\d{2}',month):raise ValueError('Invalid month')
    data={'Month':month,'Source':'Manual CSV','Method':'User supplied'}
    for k in ('Machines','Employee accounts','Customer accounts'):
     if k in row and pd.notna(row[k]):
      v=float(row[k]);
      if v<0 or not v.is_integer():raise ValueError('Invalid count')
      data[k]=int(v)
    if len(data)==3:raise ValueError('No metrics')
    prepared.append((month,data))
   with db() as c:
    for month,data in prepared:
     if not c.execute('SELECT 1 FROM records WHERE id=?',('dr:'+month,)).fetchone():save(c,'dr:'+month,'Infostealer',int(month[:4]),data,'Manual CSV')
   st.success('Imported missing months only. Existing records retained.');st.rerun()
  except Exception as e:st.error(str(e))
with st.expander('Synchronisation history and source health',expanded=True):st.dataframe(runs,use_container_width=True)
with st.expander('Changelog'):
 st.caption('All records retained. Legacy Removed means absent from two eligible SG feed snapshots, not confirmed withdrawal. New absences remain pending and provisionally counted until reviewed. Historical first-seen dates may be unknown.');st.dataframe(changes,use_container_width=True);st.download_button('Download changelog',changes.to_csv(index=False),'changelog.csv')
from openai import OpenAI, APIError, APITimeoutError, APIConnectionError
RECOMMENDED = ['nvidia/nemotron-3.5-bolt-e4b', 'nvidia/nemotron-3.5-lightning-30b-a3b', 'google/gemma-3-12b-it', 'nvidia/nemotron-3-ultra-550b-a55b', 'mistralai/mistral-large-4-1t-a52b', 'moonshotai/kimi-k3.1-pro']
def category(model):
    m = model.lower()
    if any(x in m for x in ('embed', 'nvclip')): return 'Embedding / retrieval'
    if any(x in m for x in ('guard', 'safety', 'detector', 'pii', 'ising', 'translate', 'decider', 'starcoder', 'poolside', 'cosmos')): return 'Specialised'
    if m in RECOMMENDED or any(x in m for x in ('gemma-', 'minimax-', 'kimi-', 'glm-', 'nemotron-3-nano', 'nemotron-3.5-super', 'step-5', 'inkling')): return 'Likely chat'
    return 'Unclassified'

def infer_nvidia(key,model,messages,budget,timeout):
 reject_secret(model,key)
 reject_secret(json.dumps(messages,ensure_ascii=False),key)
 started=time.monotonic()
 with nvidia_client(key,timeout) as client:
  response=client.chat.completions.create(model=model,messages=messages,max_tokens=budget)
 choice=response.choices[0] if response.choices else None
 content=choice.message.content if choice else None
 finish=choice.finish_reason if choice else None
 usage=response.usage
 return {'answer':redact(content,key) if isinstance(content,str) else '', 'finish':safe_finish(finish),'seconds':round(time.monotonic()-started,2),'input':safe_count(getattr(usage,'prompt_tokens',None)),'output':safe_count(getattr(usage,'completion_tokens',None))}

def validate_answer(result):
 if not result['answer'].strip():return 'No final answer returned (finish: '+str(result['finish'])+'). Try a larger token budget or another model.'
 if result['finish']=='length':return 'Output token limit reached; increase budget and retry. Incomplete assessment not saved.'
 if result['finish']!='stop':return 'Unexpected completion status: '+str(result['finish'])+'. Assessment not saved.'
 return None


with st.expander('NVIDIA AI configuration'):
 key=credential_input('ai_models')
 if st.button('Refresh model catalogue',disabled=not key):
  try:
   with nvidia_client(key,30) as client:st.session_state['ai_models']=sorted({m.id for m in client.models.list() if isinstance(m.id,str) and redact(m.id,key)==m.id})
   st.session_state['ai_catalogue_status']='connected'
  except Exception as e:
   st.session_state.pop('ai_models',None);st.session_state['ai_catalogue_status']='failed';st.error(diagnostic(e))
 ids=st.session_state.get('ai_models',[])
 if st.session_state.get('ai_catalogue_status')=='connected':st.success(f'Catalogue connected · {len(ids)} identifiers')
 elif st.session_state.get('ai_catalogue_status')=='failed':st.warning('Catalogue connection failed.')
 show_all=st.checkbox('Show all discovered models')
 options=[m for m in RECOMMENDED if m in ids]+[m for m in ids if m not in RECOMMENDED and (show_all or category(m)=='Likely chat')]
 model=st.selectbox('Discovered model',options+['Enter manually'])
 if model=='Enter manually':model=st.text_input('Model identifier').strip()
 st.caption('Catalogue membership and heuristic chat classification do not guarantee inference access.')
 budget=st.select_slider('Maximum output tokens',options=[512,1024,2048,4096,8192],value=8192)
 timeout=st.select_slider('API timeout (seconds)',options=[90,120,180,300,600],value=300)
 if st.button('Test connection (selected model)',disabled=not(key and model)):
  try:
   with st.spinner('Testing NVIDIA with a non-sensitive prompt…'):
    test=infer_nvidia(key,model,[{'role':'user','content':'Reply with the words: Connection successful.'}],budget,timeout)
   issue=validate_answer(test)
   if issue:st.warning(issue)
   else:st.success('Model returned a final answer.')
   st.text(test['answer']);st.caption(f"Response: {test['seconds']} s · input tokens: {test['input']} · output tokens: {test['output']} · finish: {test['finish']}")
  except Exception as e:st.error(diagnostic(e))
with st.expander('Optional NVIDIA intelligence brief'):
 st.caption('Only aggregate counts are sent to NVIDIA. No victim names or stolen credentials.')
 consent=st.checkbox('I authorise sending aggregate statistics to NVIDIA for this brief.')
 if st.button('Generate brief',disabled=not(key and model and consent)):
  try:
   summary={'year':year,'ransomware_claims':len(active_rw) if not rw.empty else None,'infostealer_months':len(inf),'machine_observations':int(inf['Machines'].sum()) if 'Machines' in inf and inf['Machines'].notna().any() else None}
   result=infer_nvidia(key,model,[{'role':'system','content':'Write a cautious short cyber intelligence brief in British English. Data are incomplete source observations, not national totals. Do not infer causality or invent facts.'},{'role':'user','content':json.dumps(summary)}],budget,timeout)
   issue=validate_answer(result)
   if issue:st.warning(issue)
   else:st.write(result['answer'])
  except Exception as e:st.error(diagnostic(e))
PY
mkdir -p "$DIR/.streamlit"
cat > "$DIR/.streamlit/config.toml" <<'CONF'
[client]
showErrorDetails = "none"
[theme]
base = "dark"
primaryColor = "#38bdf8"
backgroundColor = "#0b1220"
secondaryBackgroundColor = "#152033"
CONF
cat > "$DIR/lifecycle.py" <<'LIFE'
import os,sys,signal,time,socket,subprocess,fcntl
from pathlib import Path
root=Path(__file__).resolve().parent
pidfile=root/'intel360.pid'
def deployment():
 import json
 c=json.loads((root/'deployment.json').read_text()); return int(c['port']),bool(c['https'])
def owned():
 try:
  pid=int(pidfile.read_text()); args=Path(f'/proc/{pid}/cmdline').read_bytes().split(b'\0')
  if str(root/'app.py').encode() in args and any(b'streamlit' in x for x in args):return pid
 except (OSError,ValueError):pass
 return None
def stop():
 pid=owned()
 if not pid:print('No managed Intel360 process running.');return
 (root/'cancel-sync').touch()
 for _ in range(160):
  if not (root/'sync-running').exists():break
  time.sleep(.5)
 else:raise SystemExit('Synchronisation still running; cancellation requested. Retry stop shortly.')
 os.kill(pid,signal.SIGTERM)
 for _ in range(60):
  if not owned():pidfile.unlink(missing_ok=True);print('Intel360 stopped.');return
  time.sleep(.5)
 raise SystemExit('Still stopping; wait and retry. No forced termination performed.')
def open_browser():
 import shutil,urllib.request,ssl
 port,tls=deployment()
 url=('https' if tls else 'http')+f'://localhost:{port}'
 context=ssl.create_default_context(cafile=str(Path(subprocess.check_output(['mkcert','-CAROOT'],text=True).strip())/'rootCA.pem')) if tls else None
 opener=urllib.request.build_opener(urllib.request.ProxyHandler({}),urllib.request.HTTPSHandler(context=context))
 for _ in range(30):
  try:
   with opener.open(url+'/_stcore/health',timeout=1) as r:
    if r.status==200:break
  except Exception:time.sleep(1)
 else:print('Readiness check failed; inspect intel360.log');return
 if not tls:print('HTTPS not configured; local HTTP only.')
 if os.environ.get('SSH_CONNECTION') or not (os.environ.get('DISPLAY') or os.environ.get('WAYLAND_DISPLAY')):print('Open manually:',url);return
 if shutil.which('xdg-open'):subprocess.Popen(['xdg-open',url],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 else:print('Open manually:',url)
def start():
 if owned():
  print('Intel360 already running.');open_browser();return
 port,tls=deployment()
 if tls:
  import ssl
  ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER);ctx.load_cert_chain(root/'tls/cert.pem',root/'tls/key.pem')
 with socket.socket() as s:
  try:s.bind(('127.0.0.1',port))
  except OSError:raise SystemExit(f'Port {port} occupied; stop the other process first.')
 (root/'sync-running').unlink(missing_ok=True)
 (root/'cancel-sync').unlink(missing_ok=True)
 args=[str(root/'.venv/bin/streamlit'),'run',str(root/'app.py'),'--server.address','127.0.0.1','--server.port',str(port),'--browser.gatherUsageStats','false','--server.headless','true']
 port,tls=deployment()
 if tls:args+=['--server.sslCertFile',str(root/'tls/cert.pem'),'--server.sslKeyFile',str(root/'tls/key.pem')]
 with (root/'intel360.log').open('ab') as log:
  proc=subprocess.Popen(args,cwd=root,stdout=log,stderr=log,start_new_session=True)
 pidfile.write_text(str(proc.pid));time.sleep(2)
 if proc.poll() is not None:pidfile.unlink(missing_ok=True);raise SystemExit('Launch failed; inspect intel360.log')
 print('Intel360 launched: '+('https' if tls else 'http')+f'://localhost:{port}');open_browser()
with (root/'lifecycle.lock').open('w') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX)
 action=sys.argv[1]
 if action=='stop':stop()
 elif action=='start':start()
 elif action=='restart':stop();start()
 elif action=='status':
  print('Running PID '+str(owned()) if owned() else 'Not running (managed instance)')
  port,tls=deployment();print(('https' if tls else 'http')+f'://localhost:{port}')
LIFE
for action in start stop restart status; do
 printf '#!/usr/bin/env bash\nexec python3 "$(dirname "$0")/lifecycle.py" %s\n' "$action" > "$DIR/$action.sh"
 chmod +x "$DIR/$action.sh"
done
mkdir -p "$HOME/.local/share/applications"
for action in start stop; do
 cat > "$HOME/.local/share/applications/intel360-$action.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Intel360 ${action^}
Exec="$DIR/$action.sh"
Terminal=true
Icon=utilities-terminal
Categories=Utility;
DESKTOP
done
"$DIR/.venv/bin/python" -m py_compile "$DIR/app.py" "$DIR/credentials.py" "$DIR/security.py" "$DIR/lifecycle.py"
echo "Upgrade installed in $DIR. Launch with $DIR/start.sh; stop with $DIR/stop.sh."
"$DIR/start.sh"
