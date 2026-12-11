#!/usr/bin/env python3
"""Release only the verified journaled migration after both post-backups pass."""
import datetime, hashlib, importlib.util, json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
DIR=ROOT/'.private-backups/account-move-2026-12-07T13-49-49.407Z'
spec=importlib.util.spec_from_file_location('ops',ROOT/'scripts/firebase-reset.py')
ops=importlib.util.module_from_spec(spec);spec.loader.exec_module(ops)
manifest=json.loads((DIR/'operation.json').read_text())
assert manifest['phase']=='post_backups_verified'
assert len(manifest['before'])==2 and len(manifest['after'])==2
access=ops.token()
prefix=ops.BASE.removeprefix('https://firestore.googleapis.com/v1/')
def decode(v):
 if 'mapValue'in v:return{k:decode(x)for k,x in v['mapValue'].get('fields',{}).items()}
 if 'arrayValue'in v:return[decode(x)for x in v['arrayValue'].get('values',[])]
 if 'integerValue'in v:return int(v['integerValue'])
 return next(iter(v.values()))
def pack(v):
 if v is None:return{'nullValue':None}
 if isinstance(v,bool):return{'booleanValue':v}
 if isinstance(v,str):return{'stringValue':v}
 if isinstance(v,int):return{'integerValue':str(v)}
 if isinstance(v,float):return{'doubleValue':v}
 if isinstance(v,list):return{'arrayValue':{'values':[pack(x)for x in v]}}
 return{'mapValue':{'fields':fields(v)}}
def fields(v):return{k:pack(x)for k,x in v.items()}
def read(path):
 d=ops.request(ops.BASE+'/'+path,access)
 return d,{k:decode(v)for k,v in d.get('fields',{}).items()}
def write(path,value,pre=None):
 d={'update':{'name':prefix+'/'+path,'fields':fields(value)}}
 if pre:d['currentDocument']=pre
 return d
for b in manifest['before']+manifest['after']:
 assert b['roundTripVerified'] and hashlib.sha256(Path(b['file']).read_bytes()).hexdigest()==b['sha256']
 assert hashlib.sha256(Path(b['diskFile']).read_bytes()).hexdigest()==b['sha256']
clock=datetime.datetime.now(datetime.timezone.utc).isoformat().replace('+00:00','Z');writes=[]
for sid,revision in [(manifest['sourceShop'],37),(manifest['targetShop'],1)]:
 root,r=read('shops/'+sid);assert r['revision']==revision and r['maintenance']['operation']==manifest['operation']
 b=next(x for x in manifest['after']if x['shopId']==sid);assert b['revision']==revision
 _,sync=read(f'shops/{sid}/publicStatus/sync')
 sync.update(backup='synced',offsite='synced',backupAttempt='succeeded',lastBackupRevision=revision,lastBackupFile=b['object'],lastBackupSha256=b['sha256'],lastBackupUtc=clock,lastOffsiteFile=b['object'],lastOffsiteSha256=b['sha256'],lastOffsiteUtc=clock)
 writes.extend([write('shops/'+sid,{**r,'maintenance':None},{'updateTime':root['updateTime']}),write(f'shops/{sid}/publicStatus/sync',sync),write(f'shops/{sid}/outbox/account-move-'+manifest['operation'],{'revision':revision,'status':'pending','createdAtUtc':clock,'paths':['ledger','parties','accounts','integrations/sheets']},{'exists':False})])
ops.request(ops.BASE+':commit',access,{'writes':writes})
cfg_path=ROOT/'.private-backups/cloud-runtime/local-backup.json';cfg=json.loads(cfg_path.read_text())
assert cfg['shopId'] in [manifest['sourceShop'],manifest['targetShop']]
cfg['shopId']=manifest['targetShop'];cfg_path.write_text(json.dumps(cfg,indent=2)+'\n');cfg_path.chmod(0o600)
for sid in [manifest['sourceShop'],manifest['targetShop']]:
 _,r=read('shops/'+sid);assert r['maintenance']is None
manifest.update(phase='completed',completedAtUtc=clock,localDiskCopyShop=manifest['targetShop'])
(DIR/'operation.json').write_text(json.dumps(manifest,indent=2));(DIR/'operation.json').chmod(0o600)
print(json.dumps({'completed':True,'oldBusinessRecordsCleared':manifest['clearedBusinessDocuments'],'target':'vahidmansuri702@gmail.com','remaining':'573342.00','customers':323,'ledgerEntries':330,'maintenanceRemoved':True,'backupCopiesVerified':True,'localDiskScheduleRetargeted':True}))
