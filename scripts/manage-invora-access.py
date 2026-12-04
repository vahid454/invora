#!/usr/bin/env python3
"""Firebase operator access control. No passwords/keys go in arguments or logs."""
import argparse,datetime,importlib.util,json,re,subprocess,uuid
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('license_setup',ROOT/'scripts/configure-invora-licensing.py');setup=importlib.util.module_from_spec(spec);spec.loader.exec_module(setup)
def main():
 p=argparse.ArgumentParser(description=__doc__);g=p.add_mutually_exclusive_group();g.add_argument('--free-email',nargs='+');g.add_argument('--remove-free-email',nargs='+');g.add_argument('--trial-email');g.add_argument('--status-email');p.add_argument('--days',type=int,default=14);p.add_argument('--request-id');p.add_argument('--reason',default='Owner-approved additional trial access.');a=p.parse_args()
 if not any([a.free_email,a.remove_free_email,a.trial_email,a.status_email]):p.print_help();return
 emails=[e.strip().lower() for e in (a.free_email or a.remove_free_email or [a.trial_email or a.status_email])];
 if any(not re.fullmatch(r'[^\s@]+@[^\s@]+\.[^\s@]+',e) for e in emails):raise RuntimeError('Enter complete email addresses.')
 if a.trial_email and not 1<=a.days<=365:raise RuntimeError('Choose 1 to 365 extra days.')
 access=setup.ops.token()
 if a.trial_email or a.status_email:
  request_id=a.request_id or str(uuid.uuid4())
  if a.trial_email:print('Trial request ID:',request_id,flush=True)
  payload={'project':'smartplaza-12656','action':'status' if a.status_email else 'trial','accessToken':access,'email':emails[0],'days':a.days,'requestKey':request_id,'reason':a.reason,'operator':'Firebase CLI operator vahidmansuri702@gmail.com'}
  subprocess.run(['node',str(ROOT/'invora-cloud/ops/manage-license-access.mjs')],cwd=ROOT/'invora-cloud',input=json.dumps(payload),text=True,check=True);return
 config=setup.read_config(access);before=config.get('freeOwnerEmails',[])
 if not isinstance(before,list):raise RuntimeError('freeOwnerEmails must be a Firestore array. Correct its type first.')
 current=set(e.strip().lower() for e in before if isinstance(e,str));current=current|set(emails) if a.free_email else current-set(emails);config['freeOwnerEmails']=sorted(current)
 update_time=config.pop('_updateTime',None);name=f'projects/{setup.PROJECT}/databases/(default)/documents/platformBilling/config';clock=datetime.datetime.now(datetime.timezone.utc).isoformat();audit=f'{name}/accessAudit/{uuid.uuid4()}'
 setup.ops.request(setup.ops.BASE+':commit',access,{'writes':[{'update':{'name':name,'fields':{k:setup.fields(v) for k,v in config.items()}},'currentDocument':{'updateTime':update_time} if update_time else {'exists':False}},{'update':{'name':audit,'fields':{k:setup.fields(v) for k,v in {'action':'FreeOwnerEmailsChanged','before':before,'after':sorted(current),'operator':'Firebase CLI operator vahidmansuri702@gmail.com','createdAtUtc':clock}.items()}},'currentDocument':{'exists':False}}]})
 print('Complimentary owner emails updated:',', '.join(sorted(current)) or '(none)');print('Paid licenses, trial dates and gateway settings were preserved.')
if __name__=='__main__':
 try:main()
 except (RuntimeError,KeyboardInterrupt) as e:raise SystemExit('Access update stopped safely: '+str(e))
