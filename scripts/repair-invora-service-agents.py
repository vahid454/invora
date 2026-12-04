#!/usr/bin/env python3
"""Apply only Firebase's documented deployment bindings for Google agents."""
import importlib.util,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('invora_activation',ROOT/'scripts/activate-invora-cloud.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
token=m.ops.token();url=f'https://cloudresourcemanager.googleapis.com/v1/projects/{m.PROJECT}'
policy=m.api(url+':getIamPolicy',token,{})
needed={
 'roles/iam.serviceAccountTokenCreator':f'serviceAccount:service-{m.NUMBER}@gcp-sa-pubsub.iam.gserviceaccount.com',
 'roles/run.invoker':f'serviceAccount:{m.NUMBER}-compute@developer.gserviceaccount.com',
 'roles/eventarc.eventReceiver':f'serviceAccount:{m.NUMBER}-compute@developer.gserviceaccount.com',
}
for role,member in needed.items():
    binding=next((b for b in policy.setdefault('bindings',[])if b['role']==role),None)
    if not binding:binding={'role':role,'members':[]};policy['bindings'].append(binding)
    if member not in binding['members']:binding['members'].append(member)
m.api(url+':setIamPolicy',token,{'policy':policy})
print('Firebase managed-service deployment bindings are present. No human user was granted access.')
