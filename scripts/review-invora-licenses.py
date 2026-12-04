#!/usr/bin/env python3
"""Operator-only QR verification. Never approves from a customer's claim alone; compare your bank receipt first."""
import argparse,decimal,importlib.util,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('invora_operator',ROOT/'scripts/firebase-reset.py');ops=importlib.util.module_from_spec(spec);spec.loader.exec_module(ops)
def main():
 p=argparse.ArgumentParser(description=__doc__);g=p.add_mutually_exclusive_group(required=True);g.add_argument('--list',action='store_true');g.add_argument('--approve',metavar='CLAIM');g.add_argument('--reject',metavar='CLAIM');g.add_argument('--mark-refunded',metavar='CLAIM');p.add_argument('--shop');p.add_argument('--received-utr');p.add_argument('--amount',default='499');p.add_argument('--confirm-bank-receipt',action='store_true');p.add_argument('--confirm-bank-refund',action='store_true');p.add_argument('--refund-reference');p.add_argument('--reason');a=p.parse_args()
 if not a.list and not a.shop:raise RuntimeError('--shop is required.')
 if (a.reject or a.mark_refunded) and not a.reason:raise RuntimeError('Enter --reason for this review decision.')
 if a.approve and not a.confirm_bank_receipt:raise RuntimeError('First verify the actual ₹499 bank receipt and UTR; then add --confirm-bank-receipt.')
 if a.mark_refunded and not a.confirm_bank_refund:raise RuntimeError('First make and verify the actual refund; then add --confirm-bank-refund.')
 amount=decimal.Decimal(a.amount)*100
 if amount!=amount.to_integral_value():raise RuntimeError('Amount must have at most two decimals.')
 access=ops.token()
 if a.list:
  result=ops.request(ops.BASE+':runQuery',access,{'structuredQuery':{'from':[{'collectionId':'platformManualClaims'}],'where':{'fieldFilter':{'field':{'fieldPath':'status'},'op':'EQUAL','value':{'stringValue':'Pending'}}},'limit':100}})
  for row in result:
   d={k:next(iter(v.values())) for k,v in row.get('document',{}).get('fields',{}).items()}
   if d:print(json.dumps({k:d.get(k) for k in ['shopName','shopId','claimId','reference','amount','status']},ensure_ascii=False))
  return
 payload={'project':'smartplaza-12656','accessToken':access,'shopId':a.shop,'claimId':a.approve or a.reject or a.mark_refunded,'decision':'Approve' if a.approve else 'Reject' if a.reject else 'Refunded','verification':{'operator':'Firebase CLI operator vahidmansuri702@gmail.com','reference':a.received_utr,'amount':int(amount),'confirmedReceived':a.confirm_bank_receipt,'confirmedRefunded':a.confirm_bank_refund,'refundReference':a.refund_reference,'reason':a.reason or 'Bank receipt verified for annual Invora license.'}}
 subprocess.run(['node',str(ROOT/'invora-cloud/ops/review-license-payment.mjs')],cwd=ROOT/'invora-cloud',input=json.dumps(payload),text=True,check=True)
if __name__=='__main__':
 try:main()
 except (RuntimeError,decimal.InvalidOperation,KeyboardInterrupt) as e:raise SystemExit('License review stopped safely: '+str(e))
