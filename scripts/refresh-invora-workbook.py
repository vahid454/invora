#!/usr/bin/env python3
"""Verify an existing shop/workbook binding; optionally run the existing mirror job.
Never reads passwords/keys into output or modifies shop transactions/sharing.
"""
import argparse, importlib.util, json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('invora_ops',ROOT/'scripts/firebase-reset.py')
ops=importlib.util.module_from_spec(spec);spec.loader.exec_module(ops)
def decode(v):
 if 'mapValue' in v:return {k:decode(x) for k,x in v['mapValue'].get('fields',{}).items()}
 if 'arrayValue' in v:return [decode(x) for x in v['arrayValue'].get('values',[])]
 if 'integerValue' in v:return int(v['integerValue'])
 return next(iter(v.values()))
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--workbook',required=True);p.add_argument('--run-sync',action='store_true');a=p.parse_args()
 if not __import__('re').fullmatch(r'[\w-]{20,100}',a.workbook):raise RuntimeError('Invalid workbook ID.')
 access=ops.token()
 def read(path):return {k:decode(v) for k,v in ops.request(ops.BASE+'/'+path,access).get('fields',{}).items()}
 link=read('workbookLinks/'+a.workbook);sid=link['shopId'];uid=link['ownerUid']
 cfg=read(f'shops/{sid}/integrations/sheets');member=read(f'shops/{sid}/members/{uid}');profile=read('profiles/'+uid)
 assert cfg['spreadsheetId']==a.workbook and member.get('isOwner') and member.get('isActive') and profile.get('shopId')==sid,'Shop/workbook ownership does not match.'
 users=ops.request(f'https://identitytoolkit.googleapis.com/v1/projects/{ops.PROJECT}/accounts:lookup',access,{'localId':[uid]})['users']
 assert len(users)==1 and users[0].get('emailVerified') and not users[0].get('disabled'),'Owner must be verified and active.'
 assert users[0]['email'].lower()==cfg['linkedOwnerEmail'].lower(),'Registered email changed; relink the verified shop first.'
 state=read(f'shops/{sid}/publicStatus/sync');shop=read('shops/'+sid)
 result={'shopId':sid,'ownerEmail':users[0]['email'],'workbook':a.workbook,'bindingVerified':True,'currentRevision':shop.get('revision'),'sheets':state.get('sheets'),'lastMirroredRevision':state.get('lastMirroredRevision'),'mirrorSchemaVersion':state.get('mirrorSchemaVersion'),'lastSheetsSyncUtc':state.get('lastSheetsSyncUtc')}
 if a.run_sync:
  jobs=ops.request(f'https://cloudscheduler.googleapis.com/v1/projects/{ops.PROJECT}/locations/asia-south1/jobs',access).get('jobs',[])
  found=[j for j in jobs if j['name'].endswith('/firebase-schedule-retryMirrors-asia-south1')]
  assert len(found)==1,'The existing mirror schedule was not uniquely found.'
  ops.request('https://cloudscheduler.googleapis.com/v1/'+found[0]['name']+':run',access,{});result['existingMirrorJobRequested']=True
 print(json.dumps(result,indent=2))
if __name__=='__main__':
 try:main()
 except Exception as e:raise SystemExit('Workbook operation stopped safely: '+str(e))
