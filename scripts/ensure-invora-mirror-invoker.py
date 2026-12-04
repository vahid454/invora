#!/usr/bin/env python3
"""Inspect one private mirror-service binding. --apply requires explicit owner approval.
Never grants project-wide access, changes runtime identity, or makes an endpoint public.
"""
import argparse, importlib.util, json
from pathlib import Path
root=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('firebase_ops',root/'scripts/firebase-reset.py')
ops=importlib.util.module_from_spec(spec);spec.loader.exec_module(ops)
parser=argparse.ArgumentParser();parser.add_argument('--apply',action='store_true');args=parser.parse_args()
service=f'https://run.googleapis.com/v2/projects/{ops.PROJECT}/locations/asia-south1/services/mirror'
member='serviceAccount:invora-runtime@smartplaza-12656.iam.gserviceaccount.com'
access=ops.token();policy=ops.request(service+':getIamPolicy',access)
found=any(b.get('role')=='roles/run.invoker' and member in b.get('members',[]) for b in policy.get('bindings',[]))
if found:
 print('The exact private mirror invocation binding is present.')
elif not args.apply:
 print('Missing: roles/run.invoker for the Invora runtime on service mirror only. Apply only after explicit owner approval.')
else:
 # The pending approval in the Invora task concerns exactly this resource/member/role.
 before=root/'.private-backups/mirror-invoker-policy-before.json';before.write_text(json.dumps(policy,indent=2));before.chmod(0o600)
 bindings=policy.setdefault('bindings',[])
 binding=next((b for b in bindings if b.get('role')=='roles/run.invoker' and not b.get('condition')),None)
 if binding is None:
  binding={'role':'roles/run.invoker','members':[]};bindings.append(binding)
 binding['members']=sorted(set(binding['members']+[member]))
 assert not any(v in ('allUsers','allAuthenticatedUsers') for v in binding['members'])
 ops.request(service+':setIamPolicy',access,{'policy':policy})
 verified=ops.request(service+':getIamPolicy',access)
 assert any(b.get('role')=='roles/run.invoker' and member in b.get('members',[]) for b in verified.get('bindings',[]))
 print('Verified the single-service runtime invocation binding. The mirror service remains private.')
