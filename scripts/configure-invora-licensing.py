#!/usr/bin/env python3
"""Operator-only setup. Default is a dry run. Secrets are read hidden and sent over TLS; never print or commit them."""
import argparse,base64,datetime,getpass,importlib.util,json,re,urllib.request,urllib.error
from urllib.parse import urlencode
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('invora_operator',ROOT/'scripts/firebase-reset.py');ops=importlib.util.module_from_spec(spec);spec.loader.exec_module(ops)
PROJECT='smartplaza-12656';RUNTIME='serviceAccount:invora-runtime@smartplaza-12656.iam.gserviceaccount.com'
CONFIG=ops.BASE+'/platformBilling/config'
KEY='INVORA_RAZORPAY_KEY_SECRET';WEBHOOK='INVORA_RAZORPAY_WEBHOOK_SECRET'
def fields(value):
 if value is None:return {'nullValue':None}
 if isinstance(value,bool):return {'booleanValue':value}
 if isinstance(value,int):return {'integerValue':str(value)}
 if isinstance(value,float):return {'doubleValue':value}
 if isinstance(value,list):return {'arrayValue':{'values':[fields(v) for v in value]}}
 if isinstance(value,dict):return {'mapValue':{'fields':{k:fields(v) for k,v in value.items()}}}
 return {'stringValue':str(value)}
def decode_field(value):
 if 'arrayValue' in value:return [decode_field(v) for v in value['arrayValue'].get('values',[])]
 if 'mapValue' in value:return {k:decode_field(v) for k,v in value['mapValue'].get('fields',{}).items()}
 if 'integerValue' in value:return int(value['integerValue'])
 if 'doubleValue' in value:return float(value['doubleValue'])
 return next(iter(value.values()))
def read_config(access):
 try:
  doc=ops.request(CONFIG,access);return {**{k:decode_field(v) for k,v in doc.get('fields',{}).items()},'_updateTime':doc['updateTime']}
 except RuntimeError as e:
  if 'HTTP 404' in str(e):return {}
  raise
def save_config(access,value):
 update_time=value.pop('_updateTime',None);precondition={'currentDocument.updateTime':update_time} if update_time else {'currentDocument.exists':'false'}
 ops.request(CONFIG+'?'+urlencode(precondition),access,{'fields':{k:fields(v) for k,v in value.items()}},method='PATCH')
def store_secret(access,name,value):
 parent=f'https://secretmanager.googleapis.com/v1/projects/{PROJECT}/secrets'
 try:ops.request(parent+'/'+name,access)
 except RuntimeError as e:
  if 'HTTP 404' not in str(e):raise
  ops.request(parent+'?secretId='+name,access,{'replication':{'automatic':{}}})
 ops.request(parent+'/'+name+':addVersion',access,{'payload':{'data':base64.b64encode(value.encode()).decode()}})
 return parent+'/'+name

def main():
 p=argparse.ArgumentParser(description=__doc__);g=p.add_mutually_exclusive_group();g.add_argument('--prepare',action='store_true');g.add_argument('--configure',choices=['test','live']);g.add_argument('--enable',action='store_true');g.add_argument('--enable-qr',action='store_true');g.add_argument('--status',action='store_true');p.add_argument('--test-shop',help='Only this shop may open test checkout when live QR licensing is enabled.');p.add_argument('--grant-runtime-secret-access',action='store_true',help='Grant secretAccessor on the two Razorpay secrets only; requires explicit operator approval.');a=p.parse_args()
 if not any([a.prepare,a.configure,a.enable,a.enable_qr,a.status]):
  print('Dry run: ₹499 INR / one shop / 12 months / no automatic debit. Use --enable-qr for the approved new-shop requirement and 14-day existing-shop grace.');print('After merchant activation: configure test keys + webhook, verify a captured TEST webhook, configure live keys, then --enable.');return
 access=ops.token();current=read_config(access)
 if a.status:
  print(json.dumps({k:current.get(k) for k in ['enabled','paymentsReady','mode','testWebhookVerifiedAtUtc','enforceFromUtc','existingGraceUntilUtc']},indent=2));return
 if a.prepare:
  if current:print('Existing licensing configuration retained. Use --status.');return
  save_config(access,{'enabled':False,'paymentsReady':False,'mode':'setup','annualPricePaise':49900,'currency':'INR','manualUpiId':'8109300454@ybl','manualPaymentsEnabled':False,'manualPayeeName':'Vahid Kha Mansuri','supportEmail':'vahidmansuri702@gmail.com'});print('License setup prepared. No charging or restrictions enabled.');return
 if a.configure:
  if not a.grant_runtime_secret_access:raise RuntimeError('Configuration needs --grant-runtime-secret-access after approval for roles/secretmanager.secretAccessor on the two named Razorpay secrets only.')
  mode=a.configure
  if mode=='test' and current.get('enabled') and not re.fullmatch(r'[a-f0-9]{32}',a.test_shop or ''):raise RuntimeError('Pass --test-shop with your internal shop ID. Other shops keep QR payment only.')
  if mode=='live' and not current.get('testWebhookVerifiedAtUtc'):raise RuntimeError('First verify a captured test payment through the signed webhook before configuring live keys.')
  key_id=input('Razorpay '+mode+' Key ID (public): ').strip();key_secret=getpass.getpass('Matching Key Secret (hidden): ').strip();webhook_secret=getpass.getpass('Webhook secret (hidden; use the identical value in Razorpay Dashboard): ').strip()
  if not key_id.startswith('rzp_'+mode+'_') or len(key_secret)<12 or len(webhook_secret)<24:raise RuntimeError('Mode/key format invalid. Webhook secret needs at least 24 characters.')
  req=urllib.request.Request('https://api.razorpay.com/v1/payments?count=1',headers={'Authorization':'Basic '+base64.b64encode((key_id+':'+key_secret).encode()).decode()})
  try:
   with urllib.request.urlopen(req,timeout=30) as r:json.load(r)
  except urllib.error.HTTPError:raise RuntimeError('Razorpay rejected this key pair or merchant access; nothing was enabled.') from None
  for name,value in [(KEY,key_secret),(WEBHOOK,webhook_secret)]:
   url=store_secret(access,name,value);policy=ops.request(url+':getIamPolicy',access);bindings=policy.setdefault('bindings',[]);role=next((b for b in bindings if b['role']=='roles/secretmanager.secretAccessor' and not b.get('condition')),None)
   if role is None:role={'role':'roles/secretmanager.secretAccessor','members':[]};bindings.append(role)
   role['members']=sorted(set(role['members']+[RUNTIME]));ops.request(url+':setIamPolicy',access,{'policy':policy})
  current.update({'enabled':current.get('enabled',False),'paymentsReady':True,'mode':mode,'keyId':key_id,'testShopId':a.test_shop or '', 'annualPricePaise':49900,'currency':'INR','manualPaymentsEnabled':current.get('manualPaymentsEnabled',False),'manualPayeeName':'Vahid Kha Mansuri','manualUpiId':'8109300454@ybl','supportEmail':'vahidmansuri702@gmail.com'});save_config(access,current)
  print('Keys verified and saved in Secret Manager; the two secret-level runtime grants were applied. Existing license policy was preserved.');print('Webhook: https://smartplaza-12656.web.app/api/v1/licensing/webhook');print('Events: payment.captured, order.paid, payment.refunded. Enable automatic payment capture in Razorpay.');print('Allow five minutes after rotating an existing secret for runtime cache refresh.');return
 if a.enable_qr:
  archive=ROOT/'.private-backups'/'license-policy-before-qr.json';archive.parent.mkdir(exist_ok=True,mode=0o700)
  if not archive.exists():archive.write_text(json.dumps(current,indent=2));archive.chmod(0o600)
  current.update({'mode':current.get('mode','setup'),'paymentsReady':current.get('paymentsReady',False),'manualPaymentsEnabled':True,'manualUpiId':'8109300454@ybl','manualPayeeName':'Vahid Kha Mansuri','annualPricePaise':49900,'currency':'INR','supportEmail':'vahidmansuri702@gmail.com'})
  timestamp=datetime.datetime.now(datetime.timezone.utc);current.update({'enabled':True,'enforceFromUtc':current.get('enforceFromUtc') or timestamp.isoformat().replace('+00:00','Z'),'existingGraceUntilUtc':current.get('existingGraceUntilUtc') or (timestamp+datetime.timedelta(days=14)).isoformat().replace('+00:00','Z')});save_config(access,current);print('UPI QR enabled for Vahid Kha Mansuri, 8109300454@ybl, INR 499. Bank-verified operator approval is required. New shops require a license; existing shops retain their original 14-day grace deadline.');return
 if a.enable:
  if current.get('enabled'):
   print('Paid licensing is already enabled; original grace dates are unchanged.');return
  if current.get('mode')!='live' or not current.get('paymentsReady') or not current.get('testWebhookVerifiedAtUtc'):raise RuntimeError('Live configuration and a successfully verified captured TEST webhook are required before enabling paid access.')
  timestamp=datetime.datetime.now(datetime.timezone.utc);current.update({'enabled':True,'enforceFromUtc':current.get('enforceFromUtc') or timestamp.isoformat().replace('+00:00','Z'),'existingGraceUntilUtc':current.get('existingGraceUntilUtc') or (timestamp+datetime.timedelta(days=14)).isoformat().replace('+00:00','Z')});save_config(access,current);print('Paid licensing enabled. Existing shops have 14 days of setup access; new shops need a verified ₹499 payment. Read/export access and backups remain available after expiry.')
if __name__=='__main__':
 try:main()
 except (RuntimeError,EOFError,KeyboardInterrupt) as e:raise SystemExit('Licensing setup stopped safely: '+str(e))
