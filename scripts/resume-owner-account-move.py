#!/usr/bin/env python3
"""Resume only the journaled owner-requested move after an uncertain gRPC commit.

Uses bounded REST batches, exact record comparisons and existing encrypted
backups. No Auth changes, key output, source Sheet writes or unscoped deletion.
"""
import concurrent.futures, datetime, importlib.util, json, subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DIR = ROOT / '.private-backups/account-move-2026-12-07T13-49-49.407Z'
spec = importlib.util.spec_from_file_location('ops', ROOT / 'scripts/firebase-reset.py')
ops = importlib.util.module_from_spec(spec); spec.loader.exec_module(ops)
access = ops.token()
base = ops.BASE
prefix = base.removeprefix('https://firestore.googleapis.com/v1/')
manifest = json.loads((DIR / 'operation.json').read_text())
plan = json.loads((DIR / 'plan.json').read_text())
assert manifest['phase'] in ['target_importing','target_verified','old_clearing','old_cleared']
assert manifest['sourceHash'] == plan['sourceHash'] == '85a3f28be31912ce58c36ae3a86d7846143ba68db2c768ea0a80498c5c229263'
OLD, NEW = manifest['sourceShop'], manifest['targetShop']
OLD_UID, NEW_UID = 'E99VnJksufSMElBTzzjqr2K0tBe2', 'EZMFvQF8HSgcNAW8xQGOtyOFmYc2'
WORKBOOK = '1m0gWiRFyiEMZPWxwZoKx8yaaRQvLu-QYdcmPbd7fsjQ'
keep = {'config','branches','members','categories','brands','taxRates','subscriptions','licenseOrders','licensePayments','licenseAudit','manualLicenseRequests','commands','sequences','integrations','publicStatus','workerLeases'}
mirror = json.loads((DIR / 'mirror-collections.json').read_text())
mutation = (set(mirror) - keep) | {'imports','outbox'}

def decode(v):
    if 'mapValue' in v: return {k: decode(x) for k,x in v['mapValue'].get('fields',{}).items()}
    if 'arrayValue' in v: return [decode(x) for x in v['arrayValue'].get('values',[])]
    if 'integerValue' in v: return int(v['integerValue'])
    return next(iter(v.values()))
def data(doc): return {k:decode(v) for k,v in doc.get('fields',{}).items()}
def pack(v):
    if v is None: return {'nullValue':None}
    if isinstance(v,bool): return {'booleanValue':v}
    if isinstance(v,str): return {'stringValue':v}
    if isinstance(v,int): return {'integerValue':str(v)}
    if isinstance(v,float): return {'doubleValue':v}
    if isinstance(v,list): return {'arrayValue':{'values':[pack(x) for x in v]}}
    return {'mapValue':{'fields':fields(v)}}
def fields(v): return {k:pack(x) for k,x in v.items()}
def get(path): return ops.request(base+'/'+path,access)
def write(path,value,precondition=None):
    d={'update':{'name':prefix+'/'+path,'fields':fields(value)}}
    if precondition is not None:d['currentDocument']=precondition
    return d
def commit(items):
    for start in range(0,len(items),60):
        ops.request(base+':commit',access,{'writes':items[start:start+60]})
        print(json.dumps({'verifiedBatchCommitted':min(start+60,len(items)),'of':len(items)}),flush=True)
def listing(sid,col):
    import urllib.parse
    rows=[]; page=None
    while True:
        q={'pageSize':300,**({'pageToken':page} if page else {})}
        d=ops.request(base+f'/shops/{sid}/{col}?'+urllib.parse.urlencode(q),access)
        rows.extend(d.get('documents',[]));page=d.get('nextPageToken')
        if not page:return rows
def inventory(sid):
    ids=ops.collections(base+'/shops/'+sid,access)
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
        return dict(zip(ids,ex.map(lambda c:listing(sid,c),ids)))
def journal(phase,**extra):
    manifest.update(phase=phase,**extra)
    (DIR/'operation.json').write_text(json.dumps(manifest,indent=2));(DIR/'operation.json').chmod(0o600)
def check_root(sid,revision):
    d=get('shops/'+sid);v=data(d)
    assert v['revision']==revision and v['maintenance']['operation']==manifest['operation']
    return d,v
def desired(d):return {**d['value'],'revision':1,'actorId':NEW_UID,'actorName':'Owner-requested reference Sheet import'}
def verify_target():
    live=inventory(NEW)
    actual={d['name'].split(f'/shops/{NEW}/',1)[1]:data(d) for rows in live.values() for d in rows}
    for d in plan['documents']:assert actual.get(d['path'])==desired(d),f"Import mismatch: {d['path']}"
    expected={d['path'] for d in plan['documents']}
    assert {p for p in actual if p.split('/')[0] in mutation}==expected
    accounts=[data(d)for d in live.get('accounts',[])];ledger=[data(d)for d in live.get('ledger',[])]
    assert len(accounts)==323 and len(ledger)==330 and len(live.get('parties',[]))==323
    from decimal import Decimal
    assert sum(Decimal(a['netBalance'])for a in accounts)==Decimal('573342.00')
    for a in accounts:
        assert Decimal(a['netBalance'])==sum(Decimal(e['debit'])-Decimal(e['credit'])for e in ledger if e['partyId']==a['partyId'] and e['branchId']==a['branchId'])
    assert not live.get('payments')
    return live

check_root(OLD,36);check_root(NEW,0)
for uid,sid,email in [(OLD_UID,OLD,'vahidmansuri022@gmail.com'),(NEW_UID,NEW,'vahidmansuri702@gmail.com')]:
    assert data(get('profiles/'+uid))['shopId']==sid
    m=data(get(f'shops/{sid}/members/{uid}'));assert m['isOwner'] and m['isActive'] and m['email']==email
existing=inventory(NEW)
by_path={d['name'].split(f'/shops/{NEW}/',1)[1]:data(d) for rows in existing.values() for d in rows}
expected={d['path']:desired(d)for d in plan['documents']}
for p,v in by_path.items():
    if p.split('/')[0] in mutation:assert p in expected and expected[p]==v,'Unexpected partial import; stop instead of overwriting.'
missing=[write(f'shops/{NEW}/{p}',v,{'exists':False})for p,v in expected.items()if p not in by_path]
print(json.dumps({'existingVerified':sum(p in expected for p in by_path),'missing':len(missing),'oldRecordsIntact':True}),flush=True)
commit(missing)
verify_target();journal('target_verified')
old=inventory(OLD)
saved=json.loads((DIR/f'before-decoded-{OLD}.json').read_text())
saved_paths={d['path']:d['value']for d in saved['operatorArchive']['rawDocuments']}
removed=[d for col,rows in old.items() if col in mutation for d in rows]
for d in removed:
    p=d['name'].split('/documents/',1)[1]
    assert saved_paths.get(p)==data(d),'Old data changed since encrypted backup; do not delete.'
total_removed=manifest.get('clearedBusinessDocuments',len(removed))
journal('old_clearing',clearedBusinessDocuments=total_removed)
commit([{'delete':d['name'],'currentDocument':{'updateTime':d['updateTime']}}for d in removed])
assert not any(rows for col,rows in inventory(OLD).items()if col in mutation)
verify_target();journal('old_cleared')
clock=datetime.datetime.now(datetime.timezone.utc).isoformat().replace('+00:00','Z')
linked={'spreadsheetId':WORKBOOK,'linkedOwnerEmail':'vahidmansuri702@gmail.com','linkedOwnerUid':NEW_UID,'readableWorkbook':True,'workbookName':'Smart Plaza_Shop — vahidmansuri702@gmail.com','linkedAtUtc':clock,'connectionMethod':'ExplicitlyApprovedAccountMove'}
final=[write('workbookLinks/'+WORKBOOK,{'shopId':NEW,'ownerUid':NEW_UID,'createdAtUtc':clock},{'exists':False}),write(f'shops/{NEW}/integrations/sheets',linked),write(f'shops/{NEW}/imports/account-move-'+manifest['operation'],{'kind':'OwnerRequestedReferenceSheetImport','sourceHash':plan['sourceHash'],'sourceWorkbook':'16hK5MBUDYcad-78OAqZyCp7pk7regxs77im7NUtpvjc','summary':plan['summary'],'createdAtUtc':clock,'previousShop':OLD,'sourceData':json.loads((ROOT/'.private-backups/source-register-2026-12-07.json').read_text())},{'exists':False})]
for sid,uid,revision in [(OLD,OLD_UID,36),(NEW,NEW_UID,0)]:
    root,value=check_root(sid,revision)
    final.append(write('shops/'+sid,{**value,'revision':revision+1,'updatedAtUtc':clock},{'updateTime':root['updateTime']}))
    oldsync=data(get(f'shops/{sid}/publicStatus/sync'))
    sync={**oldsync,'firebase':'ready','sheets':'pending','backup':'pending','offsite':'pending','updatedAtUtc':clock}
    if sid==NEW:sync.update(spreadsheetId=WORKBOOK,linkedOwnerEmail='vahidmansuri702@gmail.com',workbookTitle=linked['workbookName'],registerImportSummary=plan['summary'],lastRegisterImportUtc=clock)
    else:sync.update(registerImportSummary=None,sourceReconciliationSummary=None,accountMoveTo='vahidmansuri702@gmail.com')
    final.append(write(f'shops/{sid}/publicStatus/sync',sync))
    final.append(write(f'shops/{sid}/audit/'+manifest['operation'],{'action':'ReferenceSheetImportedToOwnerAccount'if sid==NEW else'OwnerRequestedBusinessDataClear','actorId':uid,'createdAtUtc':clock,'operation':manifest['operation'],'sourceHash':plan['sourceHash'],'authAccountsChanged':False,'summary':plan['summary']if sid==NEW else{'businessDocumentsCleared':total_removed},'backupArchives':manifest['before']},{'exists':False}))
ops.request(base+':commit',access,{'writes':final})
journal('data_finalized_backups_pending')
for sid,revision in [(OLD,37),(NEW,1)]:
    root,value=check_root(sid,revision);live=inventory(sid)
    snap={'format':'invora-shop-v1','shopId':sid,'revision':revision,'exportedAtUtc':clock,'shop':{**value,'maintenance':None},'collections':{c:[{**data(d),'id':d['name'].split('/')[-1]}for d in live.get(c,[])]for c in mirror},'operatorArchive':{'operation':manifest['operation'],'rawDocuments':[{'path':d['name'].split('/documents/',1)[1],'value':data(d)}for rows in live.values()for d in rows]}}
    p=DIR/f'after-snapshot-{sid}.json';p.write_text(json.dumps(snap));p.chmod(0o600)
print(json.dumps({'dataVerified':True,'targetCustomers':323,'targetEntries':330,'targetRemaining':'573342.00','oldBusinessRecordsCleared':total_removed,'awaitingVerifiedPostBackups':True}),flush=True)
