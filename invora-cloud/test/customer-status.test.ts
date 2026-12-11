import test from 'node:test';
import assert from 'node:assert/strict';
import {customerDealingsAllowed,customerStatusChange} from '../src/customer-status.js';

test('contact preference and dealing restrictions remain distinct',()=>{
 for(const safetyStatus of [undefined,'','Clear','DoNotContact'])assert(customerDealingsAllowed({safetyStatus}));
 for(const safetyStatus of ['Blocked','Defaulter','Fraud','Blacklist','Unknown'])assert(!customerDealingsAllowed({safetyStatus}));
});
test('contact changes preserve money, record a bounded reason and the actor/time',()=>{
 const old={id:'c',safetyStatus:'Clear',sourceOriginalAmount:'500',note:'Unchanged financial evidence'};
 for(const status of ['Clear','DoNotContact','Blocked','Defaulter','Fraud','Blacklist']){
  const changed=customerStatusChange(old,{status,reason:' Owner reviewed ',expectedStatus:'Clear'},'owner','2026-12-08T10:00:00Z');
  assert.equal(changed.safetyStatus,status==='Blacklist'?'Blocked':status);
  assert.equal(changed.safetyNote,'Owner reviewed');assert.equal(changed.safetyUpdatedById,'owner');
  assert.equal(changed.safetyUpdatedAtUtc,'2026-12-08T10:00:00Z');assert.equal(changed.sourceOriginalAmount,'500');
  assert.equal(old.safetyStatus,'Clear');
 }
});
test('stale edits, invalid statuses and missing or oversized reasons fail closed',()=>{
 assert.throws(()=>customerStatusChange({safetyStatus:'Blocked'},{status:'Clear',expectedStatus:'Clear',reason:'Reviewed'},'u','now'),/changed/);
 for(const body of [{status:'Unknown',reason:'Reviewed'},{status:'Clear',reason:''},{status:'Blocked',reason:'x'.repeat(501)}]){
  assert.throws(()=>customerStatusChange({safetyStatus:'Clear'},body,'u','now'));
 }
});
