#!/usr/bin/env bash
set -euo pipefail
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
if command -v ss >/dev/null && ss -H -ltn 'sport = :8501' | grep -q .; then
 echo 'Port 8501 is occupied. Stop the existing application before upgrading.' >&2; exit 1
fi
chmod 700 "$DIR"
if [ -f "$DIR/intelligence.db" ]; then
 python3 - "$DIR" <<'BACKUP'
import sqlite3,sys,datetime,pathlib
p=pathlib.Path(sys.argv[1]); dest=p/('intelligence-backup-'+datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')+'.db')
with sqlite3.connect(p/'intelligence.db') as src, sqlite3.connect(dest) as dst: src.backup(dst)
print('Database backup:',dest)
BACKUP
fi
for f in app.py start.sh; do [ ! -f "$DIR/$f" ] || cp -p "$DIR/$f" "$DIR/$f.previous"; done
if ! python3 -m venv "$DIR/.venv"; then
 sudo apt-get update; sudo apt-get install -y python3-venv; python3 -m venv "$DIR/.venv"
fi
"$DIR/.venv/bin/pip" install 'streamlit>=1.40,<2' 'requests>=2.32,<3' 'beautifulsoup4>=4.12,<5' 'pandas>=2.2,<3'
cat > "$DIR/app.py" <<'PY'
import streamlit as st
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
st.caption('v0.1.3.2 | Public source observations, not confirmed national incident totals')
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
with st.expander('Optional NVIDIA intelligence brief'):
 key=st.text_input('NVIDIA API key (session only)',type='password');model=st.text_input('Model identifier')
 if st.button('Discover NVIDIA models',disabled=not key):
  try:
   r=requests.get('https://integrate.api.nvidia.com/v1/models',headers={'Authorization':'Bearer '+key},timeout=20);r.raise_for_status();st.session_state['models']=[x['id'] for x in r.json()['data']]
  except Exception as e:st.error('Model discovery failed: '+str(e))
 if st.session_state.get('models'):model=st.selectbox('Discovered model',st.session_state['models'])
 st.caption('Only aggregate counts are sent to NVIDIA. No victim names or credentials.')
 if st.button('Generate brief',disabled=not(key and model)):
  try:
   summary={'year':year,'ransomware_claims':len(active_rw) if not rw.empty else None,'infostealer_months':len(inf),'machine_observations':int(inf['Machines'].sum()) if 'Machines' in inf and inf['Machines'].notna().any() else None}
   r=requests.post('https://integrate.api.nvidia.com/v1/chat/completions',headers={'Authorization':'Bearer '+key},json={'model':model,'messages':[{'role':'system','content':'Write a cautious short cyber intelligence brief. Data are incomplete source observations, not national totals. Do not infer causality or invent facts.'},{'role':'user','content':json.dumps(summary)}],'max_tokens':600},timeout=60);r.raise_for_status();st.write(r.json()['choices'][0]['message']['content'])
  except Exception as e:st.error('NVIDIA request failed: '+str(e))
PY
mkdir -p "$DIR/.streamlit"
cat > "$DIR/.streamlit/config.toml" <<'CONF'
[theme]
base = "dark"
primaryColor = "#38bdf8"
backgroundColor = "#0b1220"
secondaryBackgroundColor = "#152033"
CONF
if [ "${INTEL360_HTTPS:-0}" = 1 ] && { [ ! -f "$DIR/tls/cert.pem" ] || [ ! -f "$DIR/tls/key.pem" ]; }; then
 sudo apt-get update
 sudo apt-get install -y mkcert libnss3-tools
 mkcert -install
 mkdir -p "$DIR/tls"
 mkcert -cert-file "$DIR/tls/cert.pem" -key-file "$DIR/tls/key.pem" localhost 127.0.0.1 ::1
 chmod 600 "$DIR/tls/key.pem"
fi
cat > "$DIR/lifecycle.py" <<'LIFE'
import os,sys,signal,time,socket,subprocess,fcntl
from pathlib import Path
root=Path(__file__).resolve().parent
pidfile=root/'intel360.pid'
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
 tls=all((root/'tls'/x).is_file() for x in ('cert.pem','key.pem'))
 url=('https' if tls else 'http')+'://localhost:8501'
 for _ in range(30):
  try:
   with urllib.request.urlopen(url+'/_stcore/health',timeout=1,context=ssl._create_unverified_context() if tls else None) as r:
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
 with socket.socket() as s:
  try:s.bind(('127.0.0.1',8501))
  except OSError:raise SystemExit('Port 8501 occupied; stop the other process first.')
 (root/'sync-running').unlink(missing_ok=True)
 (root/'cancel-sync').unlink(missing_ok=True)
 args=[str(root/'.venv/bin/streamlit'),'run',str(root/'app.py'),'--server.address','127.0.0.1','--server.port','8501','--browser.gatherUsageStats','false','--server.headless','true']
 tls=all((root/'tls'/x).is_file() for x in ('cert.pem','key.pem'))
 if tls:args+=['--server.sslCertFile',str(root/'tls/cert.pem'),'--server.sslKeyFile',str(root/'tls/key.pem')]
 with (root/'intel360.log').open('ab') as log:
  proc=subprocess.Popen(args,cwd=root,stdout=log,stderr=log,start_new_session=True)
 pidfile.write_text(str(proc.pid));time.sleep(2)
 if proc.poll() is not None:pidfile.unlink(missing_ok=True);raise SystemExit('Launch failed; inspect intel360.log')
 print('Intel360 launched: '+('https' if tls else 'http')+'://localhost:8501');open_browser()
with (root/'lifecycle.lock').open('w') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX)
 action=sys.argv[1]
 if action=='stop':stop()
 elif action=='start':start()
 elif action=='restart':stop();start()
 elif action=='status':print('Running PID '+str(owned()) if owned() else 'Not running (managed instance)')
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
echo "Upgrade installed in $DIR. Launch with $DIR/start.sh; stop with $DIR/stop.sh."
"$DIR/start.sh"
