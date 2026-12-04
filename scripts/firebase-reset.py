#!/usr/bin/env python3
"""Owner-operated backup/reset for this project's retired Firebase data.

CLI tokens and exported personal data are captured in memory, never printed.
Backup first; clearing requires the exact previously exported UID/document list.
Does not touch Google Sheets, other Firebase projects or recovery archives.
"""
import argparse, datetime, hashlib, json, os, subprocess, urllib.request, urllib.error
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
PROJECT='smartplaza-12656'
BASE=f'https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)/documents'

def token():
    # Refresh using the installed CLI; never forward login:list output to chat/logs.
    subprocess.run(['firebase','projects:list','--json'],capture_output=True,check=True)
    accounts=json.loads(subprocess.check_output(['firebase','login:list','--json'],stderr=subprocess.DEVNULL))['result']
    account=next(a for a in accounts if a.get('user',{}).get('email')=='vahidmansuri702@gmail.com')
    return account['tokens']['access_token']

def request(url,access,body=None,method=None):
    payload=None if body is None else json.dumps(body).encode()
    req=urllib.request.Request(url,data=payload,method=method,headers={'Authorization':'Bearer '+access,'Content-Type':'application/json'})
    try:
        with urllib.request.urlopen(req,timeout=60) as r:return json.load(r) if r.status!=204 else {}
    except urllib.error.HTTPError as e:
        # API error bodies can contain document paths or user data; do not echo.
        raise RuntimeError(f'Google API request failed with HTTP {e.code}; no credentials printed.') from None

def collections(parent,access):
    ids=[];page=None
    while True:
        data=request(parent+':listCollectionIds',access,{'pageSize':1000,**({'pageToken':page} if page else {})})
        ids.extend(data.get('collectionIds',[]));page=data.get('nextPageToken')
        if not page:return ids

def documents(parent,access):
    rows=[]
    for col in collections(parent,access):
        page=None
        while True:
            import urllib.parse
            params={'pageSize':1000,'showMissing':'true',**({'pageToken':page} if page else {})}
            data=request(parent+'/'+urllib.parse.quote(col,safe='')+'?'+urllib.parse.urlencode(params),access)
            for d in data.get('documents',[]):
                rows.append(d);rows.extend(documents('https://firestore.googleapis.com/v1/'+d['name'],access))
            page=data.get('nextPageToken')
            if not page:break
    return rows

def main():
    p=argparse.ArgumentParser();p.add_argument('action',choices=['backup','clear','billing']);p.add_argument('--backup',type=Path);args=p.parse_args();access=token()
    if args.action=='billing':
        data=request('https://cloudbilling.googleapis.com/v1/billingAccounts',access)
        accounts=[{'name':a['name'],'displayName':a.get('displayName'),'open':a.get('open')} for a in data.get('billingAccounts',[])]
        info=request(f'https://cloudbilling.googleapis.com/v1/projects/{PROJECT}/billingInfo',access)
        print(json.dumps({'project':PROJECT,'billingEnabled':info.get('billingEnabled',False),'billingAccounts':accounts}));return
    if args.action=='backup':
        auth=json.loads((ROOT/'.private-backups/firebase-auth-before-invora-reset.json').read_text())
        docs=documents(BASE,access)
        directory=ROOT/'.private-backups'/('firebase-before-reset-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ'))
        directory.mkdir(mode=0o700)
        path=directory/'recovery.json';data={'project':PROJECT,'createdAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'auth':auth,'documents':docs}
        path.write_text(json.dumps(data));os.chmod(path,0o600)
        digest=hashlib.sha256(path.read_bytes()).hexdigest();(directory/'recovery.sha256').write_text(digest+'\n')
        # Read the archive back before allowing any later reset.
        assert json.loads(path.read_text())['project']==PROJECT
        print(json.dumps({'backup':str(path),'users':len(auth.get('users',[])),'documents':len(docs),'collections':sorted(set(d['name'].split('/documents/')[1].split('/')[0] for d in docs)),'sha256':digest}));return
    if not args.backup:raise RuntimeError('--backup is required; nothing was deleted.')
    path=args.backup.resolve();assert path.is_relative_to(ROOT/'.private-backups')
    digest=hashlib.sha256(path.read_bytes()).hexdigest();assert digest==(path.parent/'recovery.sha256').read_text().strip()
    data=json.loads(path.read_text());assert data['project']==PROJECT
    # Fail closed if an unbacked document appeared while the old app was open.
    live=documents(BASE,access);saved={d['name']:d for d in data['documents']}
    assert all(d['name'] in saved and d.get('updateTime')==saved[d['name']].get('updateTime') for d in live),'Data changed after backup; back up again.'
    for start in range(0,len(live),250):
        request(BASE.rsplit('/documents',1)[0]+'/documents:commit',access,{'writes':[{'delete':d['name']} for d in live[start:start+250]]})
    uids=[u['localId'] for u in data['auth'].get('users',[])]
    if uids:request(f'https://identitytoolkit.googleapis.com/v1/projects/{PROJECT}/accounts:batchDelete',access,{'localIds':uids,'force':True})
    assert not documents(BASE,access)
    print(json.dumps({'project':PROJECT,'clearedDocuments':len(live),'clearedBackedUpUsers':len(uids),'backupKept':str(path),'sheets':'untouched'}))

if __name__=='__main__':
    try:main()
    except Exception as e:raise SystemExit('Firebase operation stopped safely: '+str(e))
