#!/usr/bin/env bash
set -euo pipefail
umask 077
DIR="${INTEL360_DIR:-${COMMANDRINE_DIR:-$HOME/intel360}}"
# Permit upgrades of existing Intel360 installations, but reject unknown directories.
if [ -e "$DIR" ] || [ -L "$DIR" ]; then
 if [ -L "$DIR" ] || [ ! -d "$DIR" ] || [ ! -f "$DIR/intelligence.db" ] || [ ! -f "$DIR/app.py" ] || [ ! -x "$DIR/stop.sh" ]; then
  echo "Destination is not a recognised Intel360 installation: $DIR" >&2; exit 1
 fi
 echo "Upgrading existing Intel360 installation: $DIR"
fi
if ! command -v python3 >/dev/null || ! python3 -m venv --help >/dev/null 2>&1; then
 sudo apt-get update; sudo apt-get install -y python3 python3-venv python3-pip
fi
mkdir -p "$DIR"
if [ ! -f "$DIR/intelligence.db" ] && [ ! -f "$DIR/backup-policy.json" ]; then
 printf '%s\n' '{"limit":3,"enabled":true,"pins":[]}' > "$DIR/backup-policy.json"
fi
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
# Rotation is performed after the new maintenance module is installed.
BACKUP
fi
for f in app.py start.sh; do [ ! -f "$DIR/$f" ] || cp -p "$DIR/$f" "$DIR/$f.previous"; done
if ! python3 -m venv "$DIR/.venv"; then
 sudo apt-get update; sudo apt-get install -y python3-venv; python3 -m venv "$DIR/.venv"
fi
"$DIR/.venv/bin/pip" install 'streamlit>=1.40,<2' 'requests>=2.32,<3' 'beautifulsoup4>=4.12,<5' 'pandas>=2.2,<3'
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
cat > "$DIR/organisation_search.py" <<'ORGSEARCH'
import re, json, unicodedata
from urllib.parse import urlsplit

def normal_name(value):
    value=unicodedata.normalize('NFKC',value).casefold()
    value=' '.join(re.findall(r'[^\W_]+',value))
    return re.sub(r'\s+(?:private limited|pte ltd|pte limited|p te ltd|limited|ltd)$','',value).strip()

def domain(value):
    value=value.strip()
    if not value or any(c.isspace() for c in value): return ''
    try:
        u=urlsplit(value if '://' in value else '//'+value)
        if u.scheme not in ('','http','https') or u.username or u.password: return ''
        host=(u.hostname or '').rstrip('.').encode('idna').decode().lower()
        if host.startswith('www.'): host=host[4:]
        if len(host)>253 or not re.fullmatch(r'(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?',host): return ''
        return host
    except (ValueError,UnicodeError): return ''

def matches(name,company,aliases,hostname):
    found=[]; n=normal_name(name)
    for label,term in [('Company',company)]+[('Alias',a) for a in aliases]:
        term=term.strip(); t=normal_name(term)
        if not t: continue
        if name.strip().casefold()==term.casefold(): kind='Exact name' if label=='Company' else 'Alias'
        elif n==t: kind='Normalised name' if label=='Company' else 'Normalised alias'
        elif len(t)>=4 and (' '+t+' ') in (' '+n+' '): kind='Potential name'
        else: continue
        found.append((kind,term))
    if hostname and domain(name)==hostname: found.append(('Domain-form victim name',hostname))
    return found

def search_records(c,company,aliases,hostname,year=None):
    sql="SELECT r.id,r.year,r.payload,r.updated,l.status,l.last_checked FROM records r LEFT JOIN lifecycle l ON r.id=l.id WHERE r.category='Ransomware'"
    args=()
    if year is not None: sql+=' AND r.year=?'; args=(year,)
    sql+=' ORDER BY r.year DESC,r.id'
    results=[]
    for rid,y,p,updated,status,checked in c.execute(sql,args):
        data=json.loads(p); name=data.get('Organisation','')
        if not isinstance(name,str): continue
        found=matches(name,company,aliases,hostname)
        if found:
            results.append({'Record ID':rid,'Year':y,'Organisation':name,'Actor':data.get('Actor'),'Reported':data.get('Reported'),'Match classification':'; '.join(dict.fromkeys(k for k,t in found)),'Matched criteria':'; '.join(dict.fromkeys(t for k,t in found)),'Change status':status or 'Unknown','Last changed':updated,'Last checked':checked,'Source':data.get('Source')})
    return sorted(results,key=lambda r:(r['Year'],r['Reported'] or ''),reverse=True)

def safe_csv(frame):
    # Prevent spreadsheet formula interpretation of source or user supplied text.
    return frame.apply(lambda col:col.map(lambda v:"'"+v if isinstance(v,str) and v.lstrip().startswith(('=','+','-','@')) else v)).to_csv(index=False)
ORGSEARCH
cat > "$DIR/maintenance.py" <<'MAINT'
import sqlite3, datetime, re, json, os
from pathlib import Path
from zoneinfo import ZoneInfo
TZ=ZoneInfo('Asia/Singapore')
def stamp():return datetime.datetime.now(TZ).isoformat(timespec='seconds')
def pretty(v):
 try:return datetime.datetime.fromisoformat(v).astimezone(TZ).strftime('%d %b %Y %H:%M SGT')
 except (ValueError,TypeError):return str(v or '')
def schema(c):
 c.execute('CREATE TABLE IF NOT EXISTS exclusions(year INTEGER, category TEXT, PRIMARY KEY(year,category))')
 c.execute('CREATE TABLE IF NOT EXISTS maintenance_log(time TEXT, action TEXT, detail TEXT)')
def excluded(c,y,cat):return bool(c.execute('SELECT 1 FROM exclusions WHERE year=? AND category=?',(y,cat)).fetchone())
def audit(c,action,detail):c.execute('INSERT INTO maintenance_log VALUES(?,?,?)',(stamp(),action,detail))
def inventory(root):return sorted((p for p in root.glob('intelligence-backup-*.db') if re.fullmatch(r'intelligence-backup-\d{8}-\d{6}-\d{6}\.db',p.name) and p.is_file() and not p.is_symlink()),key=lambda p:p.name,reverse=True)
def verify(p):
 with sqlite3.connect(p.as_uri()+'?mode=ro',uri=True) as c:
  if c.execute('PRAGMA integrity_check').fetchall()!=[('ok',)]:raise ValueError('Integrity check failed')
  if not c.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='records'").fetchone():raise ValueError('Not an Intel360 database')
  if not c.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='validated_installation'").fetchone():raise ValueError('Legacy database is not eligible for restoration into this clean installation')
def policy(root):
 p=root/'backup-policy.json'
 return json.loads(p.read_text()) if p.exists() else {'limit':3,'enabled':False,'pins':[]}
def save_policy(root,p):
 tmp=root/'backup-policy.tmp';tmp.write_text(json.dumps(p));os.chmod(tmp,0o600);tmp.replace(root/'backup-policy.json')
def backup(root):
 dest=root/('intelligence-backup-'+datetime.datetime.now(TZ).strftime('%Y%m%d-%H%M%S-%f')+'.db')
 try:
  with sqlite3.connect((root/'intelligence.db').as_uri()+'?mode=ro',uri=True) as src,sqlite3.connect(dest) as dst:src.backup(dst)
  os.chmod(dest,0o600);verify(dest)
 except Exception:
  dest.unlink(missing_ok=True);raise
 return dest
def rotate(root,new,c):
 p=policy(root)
 if not p['enabled'] or p['limit'] is None:return
 verify(new)
 files=[f for f in inventory(root) if f.name not in p['pins']]
 keep=files[:p['limit']]
 for f in keep:verify(f)
 for f in files[p['limit']:]:
  if f==new:continue
  f.unlink();audit(c,'Backup deleted',f.name)
def purge(c,years,cats,current):
 if not years or not cats or any(y>=current for y in years):raise ValueError('Select historical years only')
 for y in years:
  for cat in cats:
   c.execute('INSERT OR IGNORE INTO exclusions VALUES(?,?)',(y,cat))
   for table in ('changes','lifecycle','significant'):
    c.execute(f'DELETE FROM {table} WHERE id IN (SELECT id FROM records WHERE year=? AND category=?)',(y,cat))
   c.execute('DELETE FROM records WHERE year=? AND category=?',(y,cat))
   if cat=='Infostealer':c.execute('DELETE FROM retrievals WHERE substr(month,1,4)=?',(str(y),))
 audit(c,'Local purge',json.dumps({'years':years,'categories':cats}))
 if c.execute('PRAGMA integrity_check').fetchall()!=[('ok',)]:raise ValueError('Integrity check failed')
DARK_RADAR_FIRST_YEAR=2025  # Observed usable source coverage; review if archive expands.
def panel(st,root,w,db,current,section):
 busy=w['status']=='Running'
 def perform(fn,message):
  try:
   with w['lock']:
    if w['status']=='Running':raise ValueError('Wait for synchronisation to finish')
    with db() as c:fn(c)
   st.session_state['maintenance_notice']=message;st.rerun()
  except Exception as e:st.error(str(e))
 if st.session_state.get('maintenance_notice'):st.success(st.session_state.pop('maintenance_notice'))
 if section=='Update intelligence':
  st.subheader('Download historical data')
  st.caption('Ransomware.live retrieves all available years together. Infostealer reports are automatically retrieved from 2025 onwards. Deleted data stays excluded until you allow retrieval again.')
  ys=st.multiselect('Historical years',list(range(2017,current)),default=list(range(2017,current)))
  if st.button('Download selected historical years',disabled=busy or not ys):
   if w['launch'](sorted(ys)):st.rerun()
 if section=='Manage stored data':
  st.subheader('Manage stored data')
  st.write('Select historical data to delete from this device. Current-year data cannot be deleted here.')
  with db() as c:
   counts=c.execute('SELECT year,category,count(*) FROM records GROUP BY year,category ORDER BY year DESC,category').fetchall(); ex=c.execute('SELECT year,category FROM exclusions ORDER BY year DESC,category').fetchall()
  chosen=[]
  cols=st.columns([1,2,4,3]);
  for col,label in zip(cols,['Select','Year','Category','Stored records']):col.caption(label)
  for y,k,n in counts:
   cols=st.columns([1,2,4,3])
   if cols[0].checkbox(f'Select {y} {k}',key=f'data_select_{y}_{k}',disabled=busy or y>=current,label_visibility='collapsed'):chosen.append((y,k,n))
   cols[1].write(str(y));cols[2].write('Infostealer monthly reports' if k=='Infostealer' else 'Ransomware claims');cols[3].write(str(n))
  if not counts:st.info('No stored records yet. Use Update intelligence to download data.')
  st.caption(f'{sum(n for y,k,n in chosen)} records selected. A verified safety backup is created before deletion. Existing backups may retain deleted records.')
  key=__import__('hashlib').sha256(repr(chosen).encode()).hexdigest()
  confirm=st.checkbox('Confirm deletion of selected records',key='purge_confirm_'+key,disabled=not chosen or busy)
  def do_purge(c):
   for y,k,n in chosen:
    if c.execute('SELECT count(*) FROM records WHERE year=? AND category=?',(y,k)).fetchone()[0]!=n:raise ValueError('Stored data changed; review your selection again')
   b=backup(root);audit(c,'Backup created',b.name)
   for y,k,n in chosen:purge(c,[y],[k],current)
   c.commit();rotate(root,b,c)
  if st.button('Delete selected records',disabled=busy or not(confirm and chosen)):
   perform(do_purge,f'Deleted {sum(n for y,k,n in chosen)} selected records. Retrieval is excluded until explicitly allowed.')
  st.subheader('Previously deleted data')
  if not ex:st.caption('No retrieval exclusions.')
  restore=[]
  for y,k in ex:
   if st.checkbox(f'{y} — {k}',key=f'allow_{y}_{k}',disabled=busy):restore.append((y,k))
  if st.button('Allow data retrieval again',disabled=busy or not restore):
   def allow(c):
    for y,k in restore:c.execute('DELETE FROM exclusions WHERE year=? AND category=?',(y,k))
    audit(c,'Exclusions removed',json.dumps(restore))
   perform(allow,'Retrieval allowed. Open Update intelligence to download the relevant years.')
  st.caption('Allowing retrieval does not download data immediately. Infostealer automatic coverage starts at 2025.')
 if section=='Backup & Restore':
  st.subheader('Backup & Restore')
  p=policy(root); files=inventory(root); names=[f.name for f in files]
  st.caption(f'Active database + {len(files)} backups · {sum(f.stat().st_size for f in files)/1048576:.2f} MiB backup storage')
  st.caption('Automatic rotation: '+('Enabled' if p['enabled'] else 'Not enabled')+' · '+('Unlimited' if p['limit'] is None else f'Keep latest {p["limit"]} unprotected backups'))
  def label(name):
   try:return datetime.datetime.strptime(name[len('intelligence-backup-'):-3],'%Y%m%d-%H%M%S-%f').strftime('%d %b %Y, %H:%M:%S')+' SGT'
   except ValueError:return name
  if names:st.caption('Latest backup: '+label(names[0]))
  def create(c):
   b=backup(root);audit(c,'Backup created',b.name);rotate(root,b,c)
  if st.button('Back up now',disabled=busy,type='primary'):perform(create,'Verified backup created.')
  st.markdown('**Available backups**')
  if not names:st.info('No backups yet. Select Back up now to create a verified copy of the active database.')
  else:
   chosen=[]
   cols=st.columns([1,4,2,2]);cols[0].caption('Select');cols[1].caption('Created (SGT)');cols[2].caption('Size');cols[3].caption('Protected')
   for f in files:
    cols=st.columns([1,4,2,2]);name=f.name
    if cols[0].checkbox('Select '+name,key='backup_select_'+name,label_visibility='collapsed'):chosen.append(name)
    cols[1].write(label(name));cols[2].write(f'{f.stat().st_size/1048576:.2f} MiB');cols[3].write('Yes' if name in p['pins'] else 'No')
   st.caption(f'{len(chosen)} selected. Restore and download require one backup.')
   single=len(chosen)==1
   if single and not busy:
    f=root/chosen[0];st.download_button('Download selected backup',f.read_bytes(),f.name,'application/octet-stream')
   def pin(c,protect):
    pol=policy(root);pins=set(pol['pins']);pins.update(chosen) if protect else pins.difference_update(chosen);pol['pins']=sorted(pins);save_policy(root,pol);audit(c,'Backup protection updated',json.dumps(chosen))
   cols=st.columns(3)
   if cols[0].button('Verify selected',disabled=busy or not chosen):
    for name in chosen:
     try:verify(root/name);st.success(label(name)+': integrity check passed')
     except Exception as e:st.error(label(name)+': '+str(e))
   if cols[1].button('Protect selected',disabled=busy or not chosen):perform(lambda c:pin(c,True),'Selected backups protected.')
   if cols[2].button('Unprotect selected',disabled=busy or not chosen):perform(lambda c:pin(c,False),'Selected backups unprotected.')
   # Confirmation is tied to the exact selection, not a previously selected file.
   selection_key=__import__('hashlib').sha256('|'.join(chosen).encode()).hexdigest()
   if single:
    confirm=st.checkbox('Confirm restoration: replace active database and exclusions',key='restore_'+selection_key)
    if st.button('Restore selected backup',disabled=busy or not confirm):
     def recover(c):
      name=chosen[0];f=root/name;verify(f);b=backup(root);pol=policy(root);pol['pins']=sorted(set(pol['pins']+[b.name]));save_policy(root,pol)
      c.commit()
      with sqlite3.connect(f.as_uri()+'?mode=ro',uri=True) as src:src.backup(c)
      schema(c);audit(c,'Restored backup',name);c.commit();verify(root/'intelligence.db');rotate(root,b,c)
     perform(recover,'Database restored. A protected pre-restore backup was created.')
   if chosen:
    protected=any(n in p['pins'] for n in chosen)
    if protected:st.caption('Protected backups cannot be deleted. Unprotect them explicitly first.')
    confirm=st.checkbox('Confirm permanent deletion of selected backups',key='delete_'+selection_key)
    if st.button('Delete selected backups',disabled=busy or protected or not confirm):
     def delete(c):
      if set(chosen)&set(policy(root)['pins']):raise ValueError('Protected backup selected')
      if not set(chosen)<=set(f.name for f in inventory(root)):raise ValueError('Backup inventory changed; select again')
      for name in chosen:(root/name).unlink();audit(c,'Backup deleted',name)
     perform(delete,'Selected backups deleted.')
  if st.checkbox('Show advanced settings',key='backup_advanced'):
   limit=st.selectbox('Retain recent unprotected backups',[3,5,10,None],index=[3,5,10,None].index(p['limit']),format_func=lambda v:'Unlimited' if v is None else f'Keep latest {v} unprotected backups')
   enabled=st.checkbox('Automatically rotate verified backups',value=p['enabled'])
   consent=st.checkbox('Confirm policy may delete older unprotected backups') if enabled else False
   if st.button('Save preferences',disabled=busy or (enabled and not consent)):
    def apply(c):
     if enabled:b=backup(root);audit(c,'Backup created',b.name)
     save_policy(root,{'limit':limit,'enabled':enabled,'pins':p['pins']});audit(c,'Backup policy updated',str(limit))
     if enabled:rotate(root,b,c)
    perform(apply,'Backup preferences saved.')
   if st.button('Verify active database',disabled=busy):
    try:verify(root/'intelligence.db');st.success('Integrity check passed')
    except Exception as e:st.error(str(e))
   with db() as c:st.dataframe([dict(Time=pretty(t),Action=a,Detail=d) for t,a,d in c.execute('SELECT * FROM maintenance_log ORDER BY time DESC')],hide_index=True)

MAINT
cat > "$DIR/app.py" <<'PY'
import streamlit as st
from organisation_search import domain as org_domain, normal_name, search_records, safe_csv
import threading, sqlite3, requests, pandas as pd, json, re, calendar, hashlib, time
from collections import Counter
from bs4 import BeautifulSoup
from datetime import datetime
from urllib.parse import urlsplit
from zoneinfo import ZoneInfo
from pathlib import Path
st.set_page_config(page_title='Intel360',page_icon='🛡️',layout='wide',initial_sidebar_state='expanded')
ROOT=Path(__file__).parent
import maintenance as mt
st.markdown("""<style>.block-container{padding-top:3.5rem;padding-bottom:1.5rem}[data-testid=stSidebarContent]{padding-top:0!important}[data-testid=stSidebarHeader]{padding-top:0!important;padding-bottom:0!important;min-height:0!important;height:1rem!important}[data-testid=stSidebarUserContent]{padding-top:0!important}[data-testid=stSidebar] .block-container{padding-top:0!important}[data-testid=stAppDeployButton], #MainMenu{display:none!important}[data-testid=stHeader]{background:transparent}[data-testid=stSidebarCollapsedControl], [data-testid=collapsedControl]{visibility:visible!important;pointer-events:auto!important;z-index:1000}[data-testid=stVerticalBlock]{gap:.65rem}</style>""",unsafe_allow_html=True)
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
 mt.schema(c)
 c.execute("CREATE TABLE IF NOT EXISTS validated_installation (version INTEGER)")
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
 if mt.excluded(c,year,cat):return 'Excluded'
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
  if mt.excluded(c,int(date[:4]),'Ransomware'):continue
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

def validate_report(response,month,url):
 # URL alone is not evidence of reporting period: require explicit dates in content.
 final=urlsplit(response.url); requested=urlsplit(url)
 if final.scheme!='https' or final.hostname not in ('darkradar.com','www.darkradar.com') or final.path.rstrip('/')!=requested.path.rstrip('/'):
  raise ValueError('Unexpected final report URL; reporting period not verified')
 soup=BeautifulSoup(response.text,'html.parser')
 for tag in soup(['script','style','noscript']):tag.decompose()
 text=re.sub(r'\s+',' ',' '.join(soup.stripped_strings))
 headings=' '.join(t.get_text(' ',strip=True) for t in soup.find_all(['title','h1','h2']))
 if not re.search(r'\bSingapore\b',headings,re.I):raise ValueError('Singapore report heading not found')
 y,m=map(int,month.split('-')); last=calendar.monthrange(y,m)[1]
 # Accept explicit date ranges in common numeric and English date formats only.
 blocks=re.findall(r'\bReport period\b\s*[:–—]?\s*(.{1,140})',text,re.I)
 datepat=r'(?:\d{4}-\d{2}-\d{2}|\d{1,2}[./]\d{1,2}[./]\d{4}|\d{1,2}\s+[A-Za-z]+\s+\d{4}|[A-Za-z]+\s+\d{1,2},?\s+\d{4})'
 def parse_date(v):
  for fmt in ('%Y-%m-%d','%d.%m.%Y','%d/%m/%Y','%d %B %Y','%d %b %Y','%B %d, %Y','%b %d, %Y','%B %d %Y','%b %d %Y'):
   try:return datetime.strptime(v,fmt).date()
   except ValueError:pass
  raise ValueError('Unrecognised report date')
 periods=set()
 for block in blocks:
  match=re.match(rf'({datepat})\s*(?:–|—|-|to|through)\s*({datepat})',block,re.I)
  if match:periods.add(tuple(parse_date(v) for v in match.groups()))
  else:
   # Compact English range, e.g. 1–30 November 2026.
   match=re.match(r'(\d{1,2})\s*[–—-]\s*(\d{1,2})\s+([A-Za-z]+)\s+(\d{4})',block)
   if match:
    d1,d2,mon,yr=match.groups();periods.add((parse_date(f'{d1} {mon} {yr}'),parse_date(f'{d2} {mon} {yr}')))
 expected=(datetime(y,m,1).date(),datetime(y,m,last).date())
 if periods!={expected}:raise ValueError('Report period missing, ambiguous or different from requested month')
 return {'Final URL':response.url,'Verified period start':expected[0].isoformat(),'Verified period end':expected[1].isoformat(),'Validation version':1}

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
 if mt.excluded(c,year,'Infostealer'):return 'Excluded by retention policy'
 if year<mt.DARK_RADAR_FIRST_YEAR:return 'Skipped: before configured Dark Radar coverage (2025)' 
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
   provenance=validate_report(response,month,url)
   data=parse_report(response.text)
   data.update(provenance)
   data.update({'Month':month,'Source':url,'Method':'Experimental HTML extraction; review source'})
   missing=[k for k in ('Machines','Employee accounts','Customer accounts') if k not in data]
   old=c.execute('SELECT payload FROM records WHERE id=?',('dr:'+month,)).fetchone()
   if old and missing and any(k in json.loads(old[0]) for k in missing):
    raise ValueError('Partial response would discard existing metrics; prior record retained')
   detail=save(c,'dr:'+month,'Infostealer',year,data,'Dark Radar')+'; missing: '+', '.join(missing)
   status='Partial' if missing else 'Retrieved'
  except requests.HTTPError as e:
   status='Unavailable' if e.response is not None and e.response.status_code in (404,410) else 'Failed';detail=str(e)[:300]
  except ValueError as e:status='Rejected';detail=str(e)[:300]
  except Exception as e:status='Failed';detail=str(e)[:300]
  c.execute('INSERT OR REPLACE INTO retrievals VALUES (?,?,?,?)',(month,now(),status,detail));c.commit()
  outcomes.append(month+': '+status+' '+detail)
 return '; '.join(outcomes)

def cancelled():
 return (ROOT/"cancel-sync").exists()

def bulk_dark(c,years,update):
 results=[]; offset=1
 for y in years:
  if cancelled():break
  results.append(str(y)+': '+darkradar(c,y,lambda i,m:update(step=offset+i,detail='Dark Radar — '+m)))
  offset+=len(expected_months(y)) if y>=mt.DARK_RADAR_FIRST_YEAR else 0
 return '; '.join(results)

def sync(years,update):
 failures=[]
 with db() as c:
  for source,fn in [('Ransomware.live',lambda:ransomware(c)),('Dark Radar',lambda:bulk_dark(c,years,update))]:
   if cancelled():break
   update(detail=source)
   try:
    detail=fn();status='Review monthly results' if source=='Dark Radar' else 'Success'
    if any(x in detail for x in ('Failed','Partial','Rejected','Unavailable','reconciliation skipped')):failures.append(source)
   except Exception as e:c.rollback();detail=str(e);status='Failed';failures.append(source)
   c.execute('INSERT INTO runs VALUES (?,?,?,?)',(now(),source,status,detail));c.commit()
 return 'Cancelled' if cancelled() else ('Completed with warnings' if failures else 'Completed')

st.sidebar.title('Intel360')
st.sidebar.caption('by Commandrine · Singapore · v0.1.3.10')
page=st.sidebar.radio('Workspace',['Overview','Ransomware','Infostealers','Organisation Search','Data Management','About Intel360'],key='workspace')
with db() as c:
 years={r[0] for r in c.execute('SELECT DISTINCT year FROM records')}
choices=sorted(years|set(range(2017,year_now+1)),reverse=True)
if 'national_year' not in st.session_state:st.session_state.national_year=year_now
if page in ('Overview','Ransomware','Infostealers'):
 year=st.sidebar.selectbox('Reporting year',choices,index=choices.index(st.session_state.national_year),key='national_year_widget',on_change=lambda:st.session_state.update(national_year=st.session_state.national_year_widget))
elif page=='Data Management':
 year=year_now
else:year=st.session_state.national_year
category={'Ransomware':'Ransomware','Infostealers':'Infostealer'}.get(page,'All')
dashboard=page in ('Overview','Ransomware','Infostealers')
st.header({'Overview':'Singapore Threat Landscape','Ransomware':'Ransomware Intelligence','Infostealers':'Infostealer Intelligence'}.get(page,page)+(f' — {year}' if dashboard else ''))
if dashboard:st.caption(f'Reporting scope: {year} · '+('Year to date' if year==year_now else 'Full calendar year (subject to source coverage)'))
if page not in ('About Intel360','Data Management'):st.caption('Singapore-attributed public source observations · not confirmed national incident totals')
# Contextual help contains no widgets that mutate filters or selections.
PAGE_HELP = {
 'Overview': ('Explore annual Singapore threat statistics and historical trends.', 'Choose a reporting year in the sidebar. Headline figures describe that year; annual trend charts show all retained years. Year-on-year infostealer comparisons use matching reporting months only. Public ransomware claims are not confirmed incidents. Device and account observations may repeat; missing data does not mean zero.'),
 'Ransomware': ('Explore monthly ransomware claims and retained victim records.', 'Choose a reporting year, then review monthly activity and threat actor labels. Use the month, record scope and text filters to narrow the table; these do not change the charts. Download the displayed records for further analysis. Claims and name matches require independent verification; pending records may still be counted.'),
 'Infostealers': ('Explore reported device infections, account exposure and malware families.', 'Choose a reporting year and select Annual or a specific month. Download summary or detailed records when available. Automatic Dark Radar coverage currently starts in 2025. Observations may repeat, Android overlap is unknown, and associated domains are not necessarily breached websites. Missing months are not zero. Family totals may differ from device counts.'),
 'Organisation Search': ('Search retained ransomware claims using organisation names, aliases or domains.', 'Enter at least one company name, alias or domain. Separate aliases with commas or new lines, choose a search period and select Search intelligence. Clear search resets the form and results. A match is not proof of compromise; no match is not proof of safety. Domain matching is limited to domain-form victim names. Dark Radar provides aggregate data only; the Hudson Rock link opens an external service with its own privacy terms.'),
}
SECTION_HELP = {
 'Update intelligence': 'Choose a year and select Update selected year, or select historical years and download them. Ransomware.live retrieves available years together; Dark Radar retrieves monthly reports from 2025 onwards. Startup requests the current year and also the previous year in January. Previously deleted data stays excluded until you allow retrieval again. Wait for collection to finish before managing data.',
 'Manage stored data': 'Tick the exact year and category rows to delete, review the count, confirm and select Delete selected records. Current-year records cannot be deleted here. A verified safety backup is created first; existing backups may still contain deleted records. To retrieve deleted data again, select it under Previously deleted data, allow retrieval, then use Update intelligence.',
 'Backup & Restore': 'Select Back up now to create a verified copy. Tick one backup to download or restore, or multiple backups to verify, protect or delete. Protected backups cannot be deleted until unprotected. Restoration replaces the active database and retrieval exclusions and creates a protected safety backup first. Advanced settings controls retention; keep an off-device copy of important backups.',
 'Sources & Data Quality': 'Choose a coverage year to review monthly report availability and retrieval reasons. Missing or rejected reports are not zero infections. Earlier years are outside automatic Dark Radar coverage based on observed availability. Review source health and synchronisation history for errors; the changelog records changes. Optional manual CSV imports are user supplied and not independently verified.',
}
if page in PAGE_HELP:
 description, guidance = PAGE_HELP[page]
 st.caption(description)
 with st.expander('How to use this page', expanded=False):
  st.write(guidance)
  st.caption('For missing data or retrieval issues, open Data Management → Sources & Data Quality.')
section=None;refresh=False
if page=='Data Management':
 st.caption('Collect, manage and safeguard your intelligence data.')
 section=st.radio('What would you like to do?',['Update intelligence','Manage stored data','Backup & Restore','Sources & Data Quality'],key='management_view',horizontal=True)
 with st.expander('How to use this section', expanded=False):
  st.write(SECTION_HELP[section])
 if section=='Update intelligence':
  st.subheader('Update intelligence')
  year=st.selectbox('Year to update',choices,key='update_year')
  refresh=st.button('Update selected year',type='primary')
 elif section=='Sources & Data Quality':year=st.selectbox('Coverage year',choices,key='coverage_year')
@st.cache_resource
def worker():
 state={'thread':None,'lock':threading.Lock(),'status':'Idle','step':0,'total':1,'detail':'','finished':None,'generation':0}
 def update(**kw):
  with state['lock']:state.update(kw)
 def launch(y):
  ys=[y] if isinstance(y,int) else list(y)
  with state['lock']:
   if state['thread'] and state['thread'].is_alive():return False
   (ROOT/'cancel-sync').unlink(missing_ok=True)
   (ROOT/'sync-running').touch()
   state.update(status='Running',step=0,total=1+sum(len(expected_months(v)) for v in ys if v>=mt.DARK_RADAR_FIRST_YEAR),detail='Starting',finished=None,year=(f"{min(ys)}–{max(ys)}" if len(ys)>1 and sorted(ys)==list(range(min(ys),max(ys)+1)) else ", ".join(map(str,ys))))
   def run():
    try:status=sync(ys,update)
    except Exception as e:status='Failed';update(detail=str(e))
    finally:
     with state['lock']:
      state.update(status=status,finished=now(),generation=state['generation']+1)
      (ROOT/'sync-running').unlink(missing_ok=True)
   state['thread']=threading.Thread(target=run,daemon=True);state['thread'].start();return True
 state['launch']=launch;launch([year_now-1,year_now] if datetime.now(ZoneInfo("Asia/Singapore")).month==1 else [year_now]);return state
w=worker()
if refresh and not w['launch'](year):st.warning('Synchronisation already running.')
with w['lock']: displayed_generation=w['generation']
@st.fragment(run_every=2)
def sync_panel():
 with w['lock']: snapshot={k:v for k,v in w.items() if k not in ('lock','thread','launch')}
 if snapshot['generation']!=displayed_generation:st.rerun()
 with st.container(border=page=='Data Management'):
  if page=='Data Management':st.subheader('Intelligence synchronisation')
  st.caption('Last collection operation: '+snapshot['status']+' · '+str(snapshot.get('year',''))+(' · '+mt.pretty(snapshot['finished']) if snapshot['finished'] else ''))
  if snapshot['status']=='Running':
   st.progress(min(snapshot['step']/snapshot['total'],0.99),text=snapshot['detail'])
   if cancelled():st.info('Cancellation requested; waiting for current request to finish.')
   elif st.button('Cancel synchronisation'):(ROOT/'cancel-sync').touch();st.rerun(scope='fragment')
  else:
   if snapshot['status']=='Completed' and page=='Data Management':st.success('Synchronisation completed successfully.')
   elif snapshot['status']=='Completed with warnings':st.warning('Open Data Management → Sources & Data Quality to review retrieval results.')
   elif snapshot['status']=='Failed':st.error(snapshot['detail'])

if page!='About Intel360' and (page!='Data Management' or section=='Update intelligence' or w['status']=='Running'):sync_panel()
if page=='Data Management' and section=='Update intelligence':st.button('Refresh display')
with db() as c:
 excluded_categories={k for (k,) in c.execute('SELECT category FROM exclusions WHERE year=?',(year,))}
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
 coverage.append({'Month':month,'Coverage':'Missing' if not record else ('Partial' if missing else 'Available'),'Latest retrieval':attempt.get('status','Outside configured source coverage' if year<mt.DARK_RADAR_FIRST_YEAR else 'Not recorded'),'Last checked':attempt.get('checked'),'Last changed':record.get('Last changed'),'Source':record.get('Source'),'Verification':'Manual import' if record.get('Source')=='Manual CSV' else ('Source attributed; not independently verified' if record else 'Unavailable'),'Retrieval reason':attempt.get('detail','Automatic retrieval starts at 2025 based on observed coverage' if year<mt.DARK_RADAR_FIRST_YEAR else '')})
 breakdown=record.get('Malware breakdown')
 if isinstance(breakdown,dict):
  for name,count in breakdown.items():family_rows.append({'Month':month,'Family':name,'Reported count':count,'Source':record.get('Source'),'Last checked':record.get('Last checked'),'Last changed':record.get('Last changed'),'Change status':record.get('Change status')})
  if pd.notna(record.get('Machines')) and sum(breakdown.values())!=record['Machines']:quality.append({'Month':month,'Check':'Listed family counts differ from infected devices','Reported':record['Machines'],'Listed':sum(breakdown.values())})
  if pd.notna(record.get('Families')) and len(breakdown)!=record['Families']:quality.append({'Month':month,'Check':'Listed family entries differ from reported families','Reported':record['Families'],'Listed':len(breakdown)})
 if record and missing:quality.append({'Month':month,'Check':'Missing metrics: '+', '.join(missing)})
def display_times(frame):
 frame=frame.copy()
 for k in ('Last checked','Last changed','First seen','Last seen','Significant change date','time'):
  if k in frame:frame[k]=frame[k].map(lambda v:mt.pretty(v) if pd.notna(v) else '')
 return frame
def go_data():st.session_state.workspace='Data Management'
def empty_hint(cat):
 if cat in excluded_categories:return 'Data deliberately purged; retrieval is excluded. Use Data Management → Manage stored data to allow retrieval again.'
 if cat=='Infostealer' and year<mt.DARK_RADAR_FIRST_YEAR:return 'Automatic source data unavailable for this year under the current coverage policy (2025 onwards). This does not mean zero infections.'
 if cat=='Infostealer' and any(str(m).startswith(str(year)+'-') for m in retrievals.month):return 'No retained reports; review retrieval outcomes in Data Management.'
 return 'No retained records. Historical retrieval may be needed; absence is not evidence of zero incidents.'
if dashboard and ((page!='Infostealers' and rw.empty) or (page!='Ransomware' and inf.empty)):
 for cat,frame in [('Ransomware',rw),('Infostealer',inf)]:
  if frame.empty and (page=='Overview' or category==cat):st.info(cat+': '+empty_hint(cat))
 st.button('Go to Data Management',on_click=go_data)
def monthly_chart(frame,kind='line'):
 import altair as alt
 data=frame.reset_index();data.columns=['Month',*list(frame.columns)]
 data['Month']=data['Month'].map(lambda m:calendar.month_abbr[int(str(m)[-2:])])
 long=data.melt('Month',var_name='Metric',value_name='Value')
 chart=alt.Chart(long).mark_bar() if kind=='bar' else alt.Chart(long).mark_line(point=True)
 st.altair_chart(chart.encode(x=alt.X('Month:N',sort=list(calendar.month_abbr)[1:],axis=alt.Axis(labelAngle=0)),y='Value:Q',color='Metric:N',tooltip=['Month','Metric','Value']).properties(height=240),use_container_width=True)
def annual_history(c):
 data={}
 for y,cat,payload,status in c.execute("SELECT r.year,r.category,r.payload,l.status FROM records r JOIN lifecycle l ON r.id=l.id WHERE l.status!='Removed'"):
  if mt.excluded(c,y,cat):continue
  row=data.setdefault(y,{'Year':str(y),'Claims':None,'Devices':None,'Months':set(),'Monthly claims':{},'Monthly devices':{}})
  rec=json.loads(payload)
  if cat=='Ransomware':
   row['Claims']=(row['Claims'] or 0)+1
   m=rec.get('Reported','')[:7];row['Monthly claims'][m]=row['Monthly claims'].get(m,0)+1
  elif cat=='Infostealer' and isinstance(rec.get('Machines'),(int,float)) and rec.get('Month') in expected_months(y):
   m=rec['Month'];row['Monthly devices'][m]=rec['Machines'];row['Months'].add(m)
 for y,row in data.items():
  if row['Months']:row['Devices']=sum(row['Monthly devices'].values())
 return data

def annual_chart(history,metric):
 import altair as alt
 records=[{'Year':str(y)+('*' if y==year_now else ''),'Value':r[metric],'Coverage':f"{len(r['Months'])}/{len(expected_months(y))}" if metric=='Devices' else 'Retained public claims'} for y,r in sorted(history.items()) if r[metric] is not None]
 if not records:st.info('No retained observations available.');return
 st.altair_chart(alt.Chart(pd.DataFrame(records)).mark_bar().encode(x=alt.X('Year:N',axis=alt.Axis(labelAngle=0)),y=alt.Y('Value:Q',title=metric),tooltip=['Year','Value','Coverage']).properties(height=240),use_container_width=True)

def monthly_table(values,periods):
 vals=values.reindex(periods); previous=vals.shift(1)
 return pd.DataFrame({'Month':periods,'Observations':vals.values,'Change from previous month':(vals-previous).values})

if page=='Overview':
 a,b,d=st.columns(3);a.metric('Ransomware & extortion claims',f'{len(active_rw):,}' if not rw.empty else 'No data');a.caption(f'{len(rw)} retained; {int((rw["Change status"]=="Pending verification").sum()) if not rw.empty else 0} pending');b.metric('Infected device observations',f'{inf.Machines.sum():,.0f}' if 'Machines' in inf and inf.Machines.notna().any() else 'No data');d.metric('Infostealer reporting coverage',f'{sum(x["Coverage"]!="Missing" for x in coverage)}/{len(months)}')
 d.caption('Available reports / completed months')
 cols=st.columns(3)
 for col,k in zip(cols,['Android devices','Employee accounts','Customer accounts']):
  col.metric(k,f'{inf[k].sum():,.0f}' if k in inf and inf[k].notna().any() else 'No data')
  if k in inf:col.caption(f'{inf[k].count()} reporting months')
 st.caption('Observations may repeat; Android overlap is unknown.')
 with db() as c:history=annual_history(c)
 st.subheader('Annual historical trends — all retained years')
 st.caption('Independent of the selected reporting year. * Current year is incomplete. Missing years are not zero.')
 st.markdown('**Ransomware & extortion claims**');annual_chart(history,'Claims')
 st.markdown('**Infostealer device observations**');annual_chart(history,'Devices')
 st.caption('Annual infostealer totals reflect available months only; hover for coverage. Unequal coverage limits comparisons.')
 st.subheader(f'Year-on-year comparison — {year} vs {year-1}')
 cur=history.get(year,{});prev=history.get(year-1,{})
 cm=cur.get('Monthly devices',{});pm=prev.get('Monthly devices',{});common=sorted({m[-2:] for m in cm}&{m[-2:] for m in pm})
 if common:
  x=sum(cm[f'{year}-{m}'] for m in common);y=sum(pm[f'{year-1}-{m}'] for m in common)
  st.metric('Device observations — matching reporting months',f'{x:,}',f'{(x-y)/y:+.1%}' if y else None);st.caption(f'Previous year: {y:,} · Months: '+', '.join(calendar.month_abbr[int(m)] for m in common))
 else:st.info('No comparable infostealer reporting months.')
 st.caption('Ransomware historical totals are shown above; equivalent-period percentage changes are not calculated because source completeness is not established.')
 st.subheader(f'Leading ransomware actor labels — {year}')
 if not active_rw.empty:st.bar_chart(active_rw.groupby('Actor').size().nlargest(5),horizontal=True)
 else:st.info('No retained claims available.')
 st.subheader(f'Leading infostealer families — {year}')
 if family_rows:st.bar_chart(pd.DataFrame(family_rows).groupby('Family')['Reported count'].sum().nlargest(5),horizontal=True)
 else:st.info('No family observations available.')
 st.caption('Family counts may differ from device observations. See Data Management for coverage and quality.')
if page=='Ransomware':
 st.metric('Public claims included in statistics',len(active_rw) if not rw.empty else 'No data')
 st.caption('Public claims are not independently confirmed incidents.')
if page=='Infostealers':
 st.caption('Device observations may repeat; Android overlap is unknown. Missing months are not zero.')
 if inf.empty:st.info('No locally retained infostealer records for this year.')
if page=='Infostealers' and not inf.empty:
 selected=st.selectbox('Infostealer reporting period',['Annual']+months)
 view=inf if selected=='Annual' else inf[inf.Month==selected]
 for heading,metrics in [('Device infections',['Machines','Android devices','Domains']),('Account exposure',['Employee accounts','Customer accounts'])]:
  st.subheader(heading)
  cols=st.columns(len(metrics))
  for col,k in zip(cols,metrics):
   if k in view and view[k].notna().any():
    col.metric('Infected devices' if k=='Machines' else k,f'{view[k].sum():,.0f}');col.caption(f'{view[k].count()} reporting months')
  available=[k for k in metrics if k in view]
  for metric in available:
   st.caption('Infected device observations' if metric=='Machines' else metric)
   chart=view.set_index('Month')[[metric]].reindex(months if selected=='Annual' else [selected])
   if selected=='Annual':
    monthly_chart(chart)
    if metric=='Machines':st.dataframe(monthly_table(chart[metric],months),hide_index=True,use_container_width=True)
   else:monthly_chart(chart,'bar')
 st.subheader('Malware intelligence')
 if family_rows:
  f=pd.DataFrame(family_rows); f=f if selected=='Annual' else f[f.Month==selected]
  if not f.empty:
   st.bar_chart(f.groupby('Family')['Reported count'].sum().sort_values(ascending=False));st.line_chart(f.pivot_table(index='Month',columns='Family',values='Reported count',aggfunc='sum').reindex(months if selected=='Annual' else [selected]));st.download_button('Download malware detail',f.to_csv(index=False),f'infostealer-malware-families-{year}.csv')
 summary=view.drop(columns=['Malware breakdown'],errors='ignore').rename(columns={'Machines':'Infected devices'})
 st.download_button('Download infostealer summary',summary.to_csv(index=False),f'infostealer-summary-{year}.csv')
if page=='Ransomware' and not rw.empty:
 st.subheader('Monthly public claims');monthly_claims=active_rw.assign(Month=active_rw.Reported.str[:7]).groupby('Month').size();monthly_chart(monthly_claims.to_frame('Claims'),'bar')
 periods=[f'{year}-{m:02}' for m in range(1,13) if year<year_now or m<=datetime.now(ZoneInfo('Asia/Singapore')).month]
 st.dataframe(monthly_table(monthly_claims,periods),hide_index=True,use_container_width=True);st.caption('Blank months have no retained claims; changes require observations in consecutive months. Current month may be incomplete.')
 st.subheader('Threat actor labels');st.bar_chart(active_rw.groupby('Actor').size().sort_values(ascending=False),horizontal=True,height=300)
for cat,frame in [('Ransomware',rw),('Infostealer',inf)]:
 if page != {'Ransomware':'Ransomware','Infostealer':'Infostealers'}[cat] or frame.empty:continue
 st.subheader('Ransomware & Data Extortion' if cat=='Ransomware' else cat)
 if cat=='Ransomware' and not frame.empty:
  month_filter=st.selectbox('Filter victim records by month',['All months']+[f'{year}-{m:02}' for m in range(1,13)])
  if month_filter!='All months':frame=frame[frame.Reported.str.startswith(month_filter)]
  scope=st.radio('Record scope',['All retained','Included in statistics','Changed'],horizontal=True)
  if scope=='Included in statistics':frame=frame[frame['Included in statistics']]
  elif scope=='Changed':frame=frame[frame['Last significant change']!='Unchanged']
 if cat=='Infostealer' and not frame.empty and selected!='Annual':frame=view
 search=st.text_input('Filter displayed records (table only)',key='filter_'+cat)
 if search and not frame.empty:frame=frame[frame.astype(str).apply(lambda r:r.str.contains(search,case=False,regex=False).any(),axis=1)]
 frame=frame.rename(columns={'Machines':'Infected devices'})
 st.caption(f'{len(frame)} matching records · table filters do not change charts')
 st.dataframe(display_times(frame),column_config={'Source':st.column_config.LinkColumn('Original source')},use_container_width=True);st.download_button('Download '+cat+' detailed records',frame.to_csv(index=False),f'{cat}-{year}.csv','text/csv')
if page=='Organisation Search':
 st.caption('Search locally retained ransomware claims independently of dashboard filters. No external lookup is performed.')
 def clear_org():
  st.session_state.pop('org_query',None)
  for k in ('org_company','org_alias','org_domain'):st.session_state[k]=''
  st.session_state['org_period']='All available years'
 st.button('Clear search',on_click=clear_org)
 with st.form('organisation_search'):
  company=st.text_input('Company name',max_chars=250,key="org_company")
  alias_text=st.text_area('Alternative names / aliases (one per line or comma-separated)',max_chars=2000,height=80,key="org_alias")
  domain_text=st.text_input('Corporate domain (optional)',max_chars=253,key="org_domain")
  period=st.selectbox('Search period',['All available years']+sorted(years,reverse=True),key='org_period')
  submitted=st.form_submit_button('Search intelligence')
 if submitted:
  aliases=[a.strip() for a in re.split(r'[,\n]',alias_text) if a.strip()]
  hostname=org_domain(domain_text)
  st.session_state.pop('org_query',None)
  if domain_text.strip() and not hostname:st.error('Enter a valid domain or HTTP(S) URL.')
  elif not (normal_name(company) or any(normal_name(a) for a in aliases) or hostname):st.warning('Enter at least one company name, alias or domain.')
  else:st.session_state['org_query']=(company,aliases,hostname,None if period=='All available years' else period)
 if 'org_query' in st.session_state:
  company,aliases,hostname,selected_year=st.session_state['org_query']
  st.caption('Search: '+', '.join([v for v in [company,*aliases,hostname] if v])+' | '+str(selected_year or 'All available years'))
  with st.spinner('Searching local intelligence…'), sqlite3.connect((ROOT/'intelligence.db').as_uri()+'?mode=ro',uri=True,timeout=30) as c:
   results=search_records(c,company,aliases,hostname,selected_year)
   available=c.execute("SELECT DISTINCT year FROM records WHERE category='Ransomware' ORDER BY year").fetchall()
  st.caption('Locally retained ransomware record years: '+(', '.join(str(y[0]) for y in available) or 'None'))
  st.success(f'Search completed · {len(results)} matching retained records')
  st.subheader('Ransomware intelligence')
  if results:
   st.warning(f'{len(results)} matching retained claim(s). Name or domain matches do not verify identity or compromise. Pending and removed records are retained for historical context.')
   result_frame=pd.DataFrame(results)
   st.dataframe(result_frame,use_container_width=True,column_config={'Source':st.column_config.LinkColumn('Original source')})
   st.download_button('Download organisation search results',safe_csv(result_frame),'organisation-intelligence.csv','text/csv',key='org_export')
  elif not available or (selected_year is not None and (selected_year,) not in available):st.info('No locally retained ransomware records for this search period; coverage unavailable.')
  else:st.info('No matching ransomware claims in locally retained records. This does not establish absence of compromise.')
  st.subheader('Infostealer intelligence')
  st.info('Organisation-level intelligence unavailable: Dark Radar provides Singapore-wide aggregate statistics, not individual company or domain records.')
  st.markdown('[Open Hudson Rock lookup tools](https://www.hudsonrock.com/threat-intelligence-cybercrime-tools/) — external service; enter your domain there only if you accept its terms and privacy practices. Intel360 does not transmit your search criteria.')
  st.caption('Domain coverage is limited to victim names expressed as domains; dedicated corporate domain metadata is not collected.')
if page=='Data Management':
 mt.panel(st,ROOT,w,db,year_now,section)
if page=='Data Management' and section=='Sources & Data Quality':
 with st.expander('Data coverage and quality',expanded=True):
  st.dataframe(display_times(pd.DataFrame(coverage)),column_config={'Source':st.column_config.LinkColumn('Original source')},hide_index=True)
  st.caption('Review Retrieval reason for each month (scroll horizontally if needed). Automatic Dark Radar retrieval starts at 2025; earlier years are skipped. Existing data are retained on failed retrievals.')
  rejected=[{'Month':x['Month'],'Reason':x['Retrieval reason']} for x in coverage if x['Latest retrieval'] in ('Rejected','Failed','Unavailable','Partial')]
  if rejected:st.dataframe(pd.DataFrame(rejected),hide_index=True,use_container_width=True)
  if quality:st.dataframe(pd.DataFrame(quality),hide_index=True)
  else:st.caption('No discrepancies detected by the implemented checks.')
  st.caption('Differences may reflect source methodology or extraction errors; no automatic reconciliation is performed.')
 if st.session_state.get('import_notice'):st.success(st.session_state.pop('import_notice'))
 with st.expander('Manual infostealer CSV import'):
  st.caption('Columns: Month (YYYY-MM), Machines, Employee accounts, Customer accounts. Optional metrics may be blank. Imports are separately labelled.')
  upload=st.file_uploader('CSV',type=['csv'])
  if upload and st.button('Import CSV',disabled=w['status']=='Running'):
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
    with w['lock'], db() as c:
     if w['status']=='Running':raise ValueError('Synchronisation running')
     if any(mt.excluded(c,int(m[:4]),'Infostealer') for m,d in prepared):raise ValueError('Restore excluded years explicitly first')
     for month,data in prepared:
      if not c.execute('SELECT 1 FROM records WHERE id=?',('dr:'+month,)).fetchone():save(c,'dr:'+month,'Infostealer',int(month[:4]),data,'Manual CSV')
    st.session_state['import_notice']='Import completed. Existing records retained; only missing months added.';st.rerun()
   except Exception as e:st.error(str(e))
 with st.expander('Synchronisation history and source health',expanded=True):st.dataframe(display_times(runs),use_container_width=True)
 with st.expander('Changelog'):
  st.caption('All records retained. Legacy Removed means absent from two eligible SG feed snapshots, not confirmed withdrawal. New absences remain pending and provisionally counted until reviewed. Historical first-seen dates may be unknown.');st.dataframe(display_times(changes),use_container_width=True);st.download_button('Download changelog',changes.to_csv(index=False),'changelog.csv')
if page=='About Intel360':
 st.write('Intel360 by Commandrine is a locally hosted intelligence platform focused on Singapore. Explore public ransomware claims and infostealer observations without an API key.')
 st.caption('v0.1.3.10 · Core Intelligence Edition')
 st.subheader('Intelligence sources')
 st.markdown('- [Ransomware.live](https://www.ransomware.live/) — public ransomware claims.\n- [Dark Radar](https://darkradar.com/) — aggregate monthly infostealer reports.\n- [Hudson Rock](https://www.hudsonrock.com/threat-intelligence-cybercrime-tools/) — optional external organisation lookup, not an integrated data feed.')
 st.subheader('Limitations and privacy')
 st.write('Public claims and geographic attribution are not independently verified. Observations may repeat and missing records do not establish absence of compromise. Manual imports are user supplied. Intelligence is stored locally; external services have their own terms and privacy practices.')
 st.markdown('[Commandrine](https://commandrine.lovable.app/)')
 st.caption('Contextual guidance is available within each workspace and Data Management section.')
 with st.expander('Troubleshooting'):
  st.write('No data? Check the reporting year and source coverage. Collection failed? Review Data Management → Sources & Data Quality and retry. Browser unavailable? Check the application status and intel360.log using the installed start and stop scripts.')

PY
mkdir -p "$DIR/.streamlit"
cat > "$DIR/.streamlit/config.toml" <<'CONF'
[client]
showErrorDetails = "none"
toolbarMode = "minimal"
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
"$DIR/.venv/bin/python" -m py_compile "$DIR/app.py" "$DIR/maintenance.py" "$DIR/lifecycle.py" "$DIR/organisation_search.py"
# Preserve existing backups during installation; normal backup operations apply retention policy.

echo "Installation or upgrade completed in $DIR. Launch with $DIR/start.sh; stop with $DIR/stop.sh."
"$DIR/start.sh"
