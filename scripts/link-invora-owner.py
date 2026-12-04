#!/usr/bin/env python3
"""Link an explicitly identified verified owner to the approved pilot workbook.

No financial records, Auth passwords or existing integrations are replaced.
"""
import importlib.util, json, datetime
from pathlib import Path
root = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('firebase_ops', root/'scripts/firebase-reset.py')
ops = importlib.util.module_from_spec(spec); spec.loader.exec_module(ops)
owner = json.loads((root/'.private-backups/cloud-runtime/first-shop.json').read_text())
assert owner['project'] == ops.PROJECT
access = ops.token(); sid = owner['shopId']; uid = owner['ownerUid']
auth = ops.request(f'https://identitytoolkit.googleapis.com/v1/projects/{ops.PROJECT}/accounts:lookup', access, {'localId':[uid]})['users']
assert len(auth) == 1 and auth[0]['email'].lower() == owner['ownerEmail'].lower() and auth[0]['emailVerified']
member = ops.request(ops.BASE+f'/shops/{sid}/members/{uid}',access)['fields']
assert member['isOwner']['booleanValue'] and member['isActive']['booleanValue']
config = root/'invora-cloud/.env.smartplaza-12656'
values = dict(line.split('=',1) for line in config.read_text().splitlines() if '=' in line)
workbook = values['INVORA_INITIAL_WORKBOOK_ID']; clock = datetime.datetime.now(datetime.timezone.utc).isoformat()
prefix = f'projects/{ops.PROJECT}/databases/(default)/documents'
def string_fields(values): return {k:{'stringValue':v} for k,v in values.items()}
integration = f'{prefix}/shops/{sid}/integrations/sheets'
registry = f'{prefix}/workbookLinks/{workbook}'
try:
    old = ops.request('https://firestore.googleapis.com/v1/'+integration,access)
except RuntimeError as e:
    if '404' not in str(e): raise
    old = None
if old:
    assert old['fields']['spreadsheetId']['stringValue'] == workbook, 'Existing link is different; nothing overwritten.'
    print('This exact owner shop is already linked; no change needed.')
else:
    writes = [
      {'update':{'name':integration,'fields':string_fields({'spreadsheetId':workbook,'linkedOwnerEmail':owner['ownerEmail'],'createdAtUtc':clock})},'currentDocument':{'exists':False}},
      {'update':{'name':registry,'fields':string_fields({'shopId':sid,'ownerUid':uid,'createdAtUtc':clock})},'currentDocument':{'exists':False}},
      {'update':{'name':f'{prefix}/shops/{sid}/outbox/workbook-link','fields':{'revision':{'integerValue':'0'},'status':{'stringValue':'pending'},'createdAtUtc':{'stringValue':clock}}},'currentDocument':{'exists':False}},
    ]
    ops.request(ops.BASE+':commit',access,{'writes':writes})
    print('Verified owner shop linked to its pilot workbook; sync event queued. No business records changed.')
values['INVORA_INITIAL_OWNER_EMAIL']=owner['ownerEmail']
config.write_text('\n'.join(k+'='+v for k,v in values.items())+'\n');config.chmod(0o600)
