#!/usr/bin/env python3
"""Configure the owner-approved Invora Firebase runtime without printing secrets."""
import base64,importlib.util,json,os,re,secrets,subprocess,time,urllib.error,urllib.request
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1];PROJECT='smartplaza-12656';NUMBER='716245733456';RUNTIME=f'invora-runtime@{PROJECT}.iam.gserviceaccount.com'
spec=importlib.util.spec_from_file_location('invora_firebase_ops',ROOT/'scripts/firebase-reset.py');ops=importlib.util.module_from_spec(spec);spec.loader.exec_module(ops)

def api(url,token,body=None,method=None,okay=(200,201,204)):
    req=urllib.request.Request(url,data=None if body is None else json.dumps(body).encode(),method=method,headers={'Authorization':'Bearer '+token,'Content-Type':'application/json',**({'X-Goog-User-Project':PROJECT} if 'billingbudgets.googleapis.com' in url else {})})
    try:
        with urllib.request.urlopen(req,timeout=60) as r:return json.load(r) if r.status!=204 else {}
    except urllib.error.HTTPError as e:
        if e.code in okay:return {}
        raise RuntimeError(f'{urllib.parse.urlparse(url).netloc} returned HTTP {e.code}; credential values are not logged.') from None

def enable(service,token):
    url=f'https://serviceusage.googleapis.com/v1/projects/{NUMBER}/services/{service}';state=api(url,token)
    if state.get('state')=='ENABLED':return
    operation=api(url+':enable',token,{})
    for _ in range(60):
        if operation.get('done'):break
        time.sleep(1);operation=api('https://serviceusage.googleapis.com/v1/'+operation['name'],token)
    if operation.get('error'):raise RuntimeError('API activation failed: '+service)

def secret(name,value,token):
    parent=f'https://secretmanager.googleapis.com/v1/projects/{PROJECT}/secrets'
    try:api(parent+'/'+name,token)
    except RuntimeError:api(parent+'?secretId='+name,token,{'replication':{'automatic':{}}})
    encoded=base64.b64encode(value.encode()).decode()
    try:current=api(parent+'/'+name+'/versions/latest:access',token).get('payload',{}).get('data')
    except RuntimeError:current=None
    if current!=encoded:api(parent+'/'+name+':addVersion',token,{'payload':{'data':encoded}})
    policy=api(parent+'/'+name+':getIamPolicy',token);bindings=policy.setdefault('bindings',[]);binding=next((b for b in bindings if b['role']=='roles/secretmanager.secretAccessor'),None)
    if not binding:binding={'role':'roles/secretmanager.secretAccessor','members':[]};bindings.append(binding)
    member='serviceAccount:'+RUNTIME
    if member not in binding['members']:binding['members'].append(member)
    api(parent+'/'+name+':setIamPolicy',token,{'policy':policy})

def main():
    token=ops.token();info=api(f'https://cloudbilling.googleapis.com/v1/projects/{PROJECT}/billingInfo',token)
    if not info.get('billingEnabled'):raise RuntimeError('Blaze is not active; no paid service configuration was changed.')
    for service in ['iam.googleapis.com','secretmanager.googleapis.com','cloudfunctions.googleapis.com','run.googleapis.com','cloudbuild.googleapis.com','artifactregistry.googleapis.com','eventarc.googleapis.com','pubsub.googleapis.com','cloudscheduler.googleapis.com','sheets.googleapis.com','billingbudgets.googleapis.com']:
        print('Checking API:',service,flush=True);enable(service,token)
    sa=f'https://iam.googleapis.com/v1/projects/{PROJECT}/serviceAccounts/{RUNTIME}'
    try:api(sa,token)
    except RuntimeError:api(f'https://iam.googleapis.com/v1/projects/{PROJECT}/serviceAccounts',token,{'accountId':'invora-runtime','serviceAccount':{'displayName':'Invora tenant-scoped runtime'}})
    resource=f'https://cloudresourcemanager.googleapis.com/v1/projects/{PROJECT}'
    policy=api(resource+':getIamPolicy',token,{})
    for role in ['roles/datastore.user','roles/firebaseauth.admin','roles/eventarc.eventReceiver']:
        binding=next((b for b in policy.setdefault('bindings',[]) if b['role']==role),None)
        if not binding:binding={'role':role,'members':[]};policy['bindings'].append(binding)
        if 'serviceAccount:'+RUNTIME not in binding['members']:binding['members'].append('serviceAccount:'+RUNTIME)
    api(resource+':setIamPolicy',token,{'policy':policy})
    bucket=PROJECT+'-invora-recovery';bucketapi='https://storage.googleapis.com/storage/v1/b/'+bucket
    try:api(bucketapi,token)
    except RuntimeError:api('https://storage.googleapis.com/storage/v1/b?project='+PROJECT,token,{'name':bucket,'location':'ASIA-SOUTH1','iamConfiguration':{'uniformBucketLevelAccess':{'enabled':True},'publicAccessPrevention':'enforced'},'versioning':{'enabled':True},'retentionPolicy':{'retentionPeriod':'604800'}})
    policy=api(bucketapi+'/iam',token);bindings=policy.setdefault('bindings',[])
    for role in ['roles/storage.objectCreator','roles/storage.objectViewer']:
        binding=next((b for b in bindings if b['role']==role),None)
        if not binding:binding={'role':role,'members':[]};bindings.append(binding)
        if 'serviceAccount:'+RUNTIME not in binding['members']:binding['members'].append('serviceAccount:'+RUNTIME)
    api(bucketapi+'/iam',token,policy,method='PUT')
    private=ROOT/'.private-backups/cloud-runtime';private.mkdir(mode=0o700,exist_ok=True);keyfile=private/'backup-master.key'
    if not keyfile.exists():keyfile.write_text(base64.b64encode(secrets.token_bytes(32)).decode());keyfile.chmod(0o600)
    print('Saving server-only backup secrets; values are hidden.',flush=True);secret('INVORA_BACKUP_KEY',keyfile.read_text().strip(),token)
    remotes=json.loads(subprocess.check_output(['rclone','config','dump'],stderr=subprocess.DEVNULL));remote=remotes.get('invora-b2');assert remote and remote.get('type')=='b2','The approved invora-b2 remote is unavailable.'
    pair=base64.b64encode((remote['account']+':'+remote['key']).encode()).decode();req=urllib.request.Request('https://api.backblazeb2.com/b2api/v3/b2_authorize_account',headers={'Authorization':'Basic '+pair})
    with urllib.request.urlopen(req,timeout=30)as r:b2=json.load(r)
    endpoint=b2['apiInfo']['storageApi']['s3ApiUrl'];region=endpoint.split('.')[1]
    secret('INVORA_B2_ACCESS_KEY',remote['account'],token);secret('INVORA_B2_SECRET_KEY',remote['key'],token)
    configuration={'INVORA_BACKUP_BUCKET':bucket,'INVORA_B2_BUCKET':'invora','INVORA_B2_ENDPOINT':endpoint,'INVORA_B2_REGION':region,'INVORA_INITIAL_OWNER_EMAIL':(json.loads((private/'first-shop.json').read_text())['ownerEmail'] if (private/'first-shop.json').exists() else 'vahidmansuri702@gmail.com'),'INVORA_INITIAL_WORKBOOK_ID':'1I6H1hX-6DEaoXRw6Ps9UO34KAuHa7VeY32NRSrUueTM'}
    env=ROOT/'invora-cloud/.env.smartplaza-12656';env.write_text(''.join(k+'='+v+'\n' for k,v in configuration.items()));env.chmod(0o600)
    # PITR protects writes between daily recovery files; it has a usage charge.
    pitr='enabled'
    try:api(f'https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)?updateMask=pointInTimeRecoveryEnablement',token,{'pointInTimeRecoveryEnablement':'POINT_IN_TIME_RECOVERY_ENABLED'},method='PATCH')
    except RuntimeError:
        pitr='pending_billing_propagation'
        print('PITR is pending billing propagation; all other configuration will continue.',flush=True)
    account=api('https://cloudbilling.googleapis.com/v1/'+info['billingAccountName'],token);currency='INR';units='1000'
    budgets='https://billingbudgets.googleapis.com/v1/'+info['billingAccountName']+'/budgets';old=api(budgets,token)
    if not any(b.get('displayName')=='Invora pilot monthly alert' for b in old.get('budgets',[])):
        api(budgets,token,{'displayName':'Invora pilot monthly alert','budgetFilter':{'projects':['projects/'+NUMBER],'calendarPeriod':'MONTH'},'amount':{'specifiedAmount':{'currencyCode':currency,'units':units}},'thresholdRules':[{'thresholdPercent':0.5},{'thresholdPercent':0.9},{'thresholdPercent':1.0}]})
    report={'project':PROJECT,'runtime':RUNTIME,'backupBucket':bucket,'offsiteBucket':'invora','pitr':pitr,'budgetAlert':units+' '+currency,'budgetIsHardCap':False,'workbookId':configuration['INVORA_INITIAL_WORKBOOK_ID']}
    (private/'configuration-status.json').write_text(json.dumps(report,indent=2));print(json.dumps(report))

if __name__=='__main__':
    try:main()
    except Exception as e:raise SystemExit('Cloud activation stopped safely: '+str(e))
