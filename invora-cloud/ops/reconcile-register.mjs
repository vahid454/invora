// Read-only: never resets, posts cash, or edits the source workbook.
import fs from 'node:fs/promises';
import {execFileSync} from 'node:child_process';
import assert from 'node:assert/strict';
import {prepareRegisterMigration} from '../lib/register-migration.js';
import {openOrigins,money,decimal,hash} from '../lib/core.js';
const root=new URL('../../',import.meta.url).pathname;
const email='vahidmansuri022@gmail.com',shopId='165b16b444083361a7ed77854b4e5c3b',project='smartplaza-12656';
execFileSync('firebase',['projects:list','--json'],{stdio:['ignore','pipe','pipe']});
const token=JSON.parse(execFileSync('firebase',['login:list','--json'],{stdio:['ignore','pipe','pipe']})).result.find(a=>a.user.email==='vahidmansuri702@gmail.com').tokens.access_token;
async function api(url,body){const r=await fetch(url,{method:body?'POST':'GET',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined});assert(r.ok,`Operator API failed ${r.status}`);return r.json();}
const base=`https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents`;
function unpack(v){if('nullValue'in v)return null;if('stringValue'in v)return v.stringValue;if('booleanValue'in v)return v.booleanValue;if('integerValue'in v)return Number(v.integerValue);if('doubleValue'in v)return v.doubleValue;if('timestampValue'in v)return v.timestampValue;if('arrayValue'in v)return(v.arrayValue.values??[]).map(unpack);if('mapValue'in v)return decode(v.mapValue.fields??{});throw Error('Unsupported field');}
function decode(f){return Object.fromEntries(Object.entries(f).map(([k,v])=>[k,unpack(v)]));}
async function doc(path){const d=await api(base+'/'+path);return {...decode(d.fields??{}),id:d.name.split('/').at(-1)};}
async function list(c){let page;const rows=[];do{const q=new URLSearchParams({pageSize:'1000',...page?{pageToken:page}:{}});const d=await api(base+'/shops/'+shopId+'/'+c+'?'+q);rows.push(...(d.documents??[]).map(r=>({...decode(r.fields??{}),id:r.name.split('/').at(-1)})));page=d.nextPageToken;}while(page);return rows;}
const auth=await api(`https://identitytoolkit.googleapis.com/v1/projects/${project}/accounts:lookup`,{email:[email]});assert.equal(auth.users.length,1);const user=auth.users[0];assert(user.emailVerified);
assert.equal((await doc('profiles/'+user.localId)).shopId,shopId);
const member=await doc(`shops/${shopId}/members/${user.localId}`);assert(member.isOwner&&member.isActive);
const source=JSON.parse(await fs.readFile(root+'.private-backups/source-register-2026-11-30.json','utf8'));
source.tabs.Transactions.values=[source.tabs.Transactions.values[0],...source.tabs.Transactions.values.slice(1).filter(r=>r[3]&&r[8])];
const plan=prepareRegisterMigration(source,new Date().toISOString());
const [ledger,accounts,parties,shop,followups,branches,business]=await Promise.all([list('ledger'),list('accounts'),list('parties'),doc('shops/'+shopId),list('followups'),list('branches'),doc(`shops/${shopId}/config/business`)]);
const origins=parties.flatMap(p=>openOrigins(ledger.filter(e=>e.partyId===p.id&&e.branchId==='main')));
const mismatches=plan.documents.filter(d=>d.path.startsWith('ledger/')).filter(d=>money(d.value.debit)!==(origins.find(o=>o.id===d.value.id)?.remaining??0)).map(d=>d.value.id);
const customerMismatches=plan.documents.filter(d=>d.path.startsWith('accounts/')).filter(d=>d.value.netBalance!==accounts.find(a=>a.id===d.value.id)?.netBalance).map(d=>d.value.partyId);
assert.equal(mismatches.length,0,'Per-entry balances differ; do not overwrite app payments.');
assert.equal(customerMismatches.length,0,'Customer balances differ; owner review needed.');
const changes=[];
for(const d of plan.documents.filter(d=>d.path.startsWith('ledger/'))){const current=ledger.find(r=>r.id===d.value.id);
 if(!current){changes.push({id:d.value.id,kind:'missing',sourceRemaining:d.value.debit});continue;}
 const target=d.value,original=current.sourceRecord??{};
 const fields=['Remaining Payment','Received','Given Later','Other Credits','Status','Original Date','Original Payment','Notes','Review Note'];
 const changed=fields.filter(k=>String(original[k]??'')!==String(target.sourceRecord[k]??''));
 if(changed.length)changes.push({id:target.id,kind:'changed-source',fields:changed,originalOpeningDue:current.debit,previousSourceRemaining:original['Remaining Payment'],sourceRemaining:target.debit,partyId:target.partyId,
 appEntries:ledger.filter(e=>e.partyId===target.partyId&&!e.id.startsWith('register-')).map(e=>({id:e.id,date:e.businessDate,kind:e.kind,debit:e.debit,credit:e.credit,sourceId:e.sourceId})),appBalance:accounts.filter(a=>a.partyId===target.partyId).map(a=>a.netBalance)});
}
const report={performedAtUtc:new Date().toISOString(),shopId,ownerEmail:email,shopName:(await doc(`shops/${shopId}/config/business`)).tradeName,revision:shop.revision,sourceHash:hash(source),sourceSummary:plan.summary,perEntryBalancesMatch:true,customerBalancesMatch:true,current:{customers:parties.filter(p=>p.type==='Customer').length,ledgerEntries:ledger.length,netBalance:decimal(accounts.reduce((n,a)=>n+money(a.netBalance,true),0))},changes};
await fs.writeFile(root+'.private-backups/register-reconciliation-2026-11-30.json',JSON.stringify({report,normalizedSource:source,prepared:plan,appSnapshot:{shopId,revision:shop.revision,exportedAtUtc:new Date().toISOString(),collections:{ledger,accounts,parties,followups,branches,config:[{...business,id:'business'}]}}},null,2),{mode:0o600});
console.log(JSON.stringify(report));
