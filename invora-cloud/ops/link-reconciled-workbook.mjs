// Guarded configuration-only workbook switch. Never changes financial records or Sheet source data.
import fs from 'node:fs/promises';
import {execFileSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import assert from 'node:assert/strict';
const root=new URL('../../',import.meta.url).pathname,project='smartplaza-12656',email='vahidmansuri022@gmail.com',sid='165b16b444083361a7ed77854b4e5c3b';
const destination='1WaWqjN46UkowjIKiz_dsTzzGufhm0ySGnwEcjahmNM8',oldId='1I6H1hX-6DEaoXRw6Ps9UO34KAuHa7VeY32NRSrUueTM';
assert.notEqual(destination,'16hK5MBUDYcad-78OAqZyCp7pk7regxs77im7NUtpvjc');
execFileSync('firebase',['projects:list','--json'],{stdio:['ignore','pipe','pipe']});
const token=JSON.parse(execFileSync('firebase',['login:list','--json'],{stdio:['ignore','pipe','pipe']})).result.find(a=>a.user.email==='vahidmansuri702@gmail.com').tokens.access_token;
const base=`https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents`,prefix=`projects/${project}/databases/(default)/documents`;
async function api(url,body){const r=await fetch(url,{method:body?'POST':'GET',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined});if(r.status===404)return null;assert(r.ok,`Operator API failed ${r.status}; no credentials printed`);return r.json();}
function unpack(v){if('nullValue'in v)return null;if('stringValue'in v)return v.stringValue;if('booleanValue'in v)return v.booleanValue;if('integerValue'in v)return Number(v.integerValue);if('doubleValue'in v)return v.doubleValue;if('timestampValue'in v)return v.timestampValue;if('arrayValue'in v)return(v.arrayValue.values??[]).map(unpack);if('mapValue'in v)return decode(v.mapValue.fields??{});throw Error('Unsupported field');}
function decode(f){return Object.fromEntries(Object.entries(f).map(([k,v])=>[k,unpack(v)]));}
function pack(v){if(v==null)return{nullValue:null};if(typeof v==='string')return{stringValue:v};if(typeof v==='boolean')return{booleanValue:v};if(typeof v==='number')return Number.isInteger(v)?{integerValue:String(v)}:{doubleValue:v};if(Array.isArray(v))return{arrayValue:{values:v.map(pack)}};return{mapValue:{fields:fields(v)}};}
function fields(v){return Object.fromEntries(Object.entries(v).map(([k,v])=>[k,pack(v)]));}
const auth=await api(`https://identitytoolkit.googleapis.com/v1/projects/${project}/accounts:lookup`,{email:[email]});assert.equal(auth.users.length,1);const user=auth.users[0];assert(user.emailVerified);
const profile=await api(base+'/profiles/'+user.localId);assert.equal(decode(profile.fields).shopId,sid);
const member=decode((await api(base+`/shops/${sid}/members/${user.localId}`)).fields);assert(member.isOwner&&member.isActive);
const [shop,link,registry]=await Promise.all([api(base+'/shops/'+sid),api(base+`/shops/${sid}/integrations/sheets`),api(base+'/workbookLinks/'+destination)]);
const shopData=decode(shop.fields),old=decode(link.fields),proof=JSON.parse(await fs.readFile(root+'.private-backups/register-reconciliation-2026-11-30.json','utf8')).report;
if(old.spreadsheetId===destination){assert.equal(old.linkedOwnerEmail,email);console.log('This exact verified shop is already linked to the new workbook.');process.exit(0);}
assert.equal(old.spreadsheetId,oldId);assert.equal(old.linkedOwnerEmail,email);assert(!shopData.maintenance);
assert.equal(proof.revision,shopData.revision,'Shop changed since reconciliation; re-run the read-only comparison first.');assert(proof.perEntryBalancesMatch&&proof.customerBalancesMatch);
if(registry){const r=decode(registry.fields);assert.equal(r.shopId,sid);assert.equal(r.ownerUid,user.localId);}
const clock=new Date().toISOString(),revision=shopData.revision+1;
const write=(path,value,extra={})=>({update:{name:prefix+'/'+path,fields:fields(value)},...extra});
const writes=[
write(`shops/${sid}/integrations/sheets`,{...old,spreadsheetId:destination,linkedOwnerEmail:email,linkedOwnerUid:user.localId,readableWorkbook:true,archivedSpreadsheetId:oldId,linkedAtUtc:clock,workbookTitle:'Smart Plaza — LenDen — '+email},{currentDocument:{updateTime:link.updateTime}}),
write('workbookLinks/'+destination,{shopId:sid,ownerUid:user.localId,createdAtUtc:clock},{currentDocument:registry?{updateTime:registry.updateTime}:{exists:false}}),
write(`shops/${sid}/publicStatus/sync`,{sheets:'pending',spreadsheetId:destination,workbookTitle:'Smart Plaza — LenDen — '+email,linkedOwnerEmail:email,sourceReconciliationSummary:proof.sourceSummary,lastReconciledUtc:clock},{updateMask:{fieldPaths:['sheets','spreadsheetId','workbookTitle','linkedOwnerEmail','sourceReconciliationSummary','lastReconciledUtc']}}),
write(`shops/${sid}/imports/reconciled-${proof.sourceHash.slice(0,20)}`,{id:'reconciled-'+proof.sourceHash.slice(0,20),kind:'ReadOnlySourceReconciliation',sourceHash:proof.sourceHash,summary:proof.sourceSummary,perEntryBalancesMatch:true,customerBalancesMatch:true,createdAtUtc:clock,financialRecordsChanged:false}),
write(`shops/${sid}/audit/${randomUUID()}`,{action:'ReconciledWorkbookLink',actorId:user.localId,createdAtUtc:clock,previousSpreadsheetId:oldId,spreadsheetId:destination,sourceHash:proof.sourceHash,financialRecordsChanged:false}),
write(`shops/${sid}/outbox/${String(revision).padStart(16,'0')}`,{revision,status:'pending',createdAtUtc:clock,paths:['integrations/sheets']},{currentDocument:{exists:false}}),
write('shops/'+sid,{revision,updatedAtUtc:clock},{updateMask:{fieldPaths:['revision','updatedAtUtc']},currentDocument:{updateTime:shop.updateTime}}),
];
console.log(JSON.stringify({ready:true,apply:process.argv.includes('--apply'),shopId:sid,ownerEmail:email,destination,financialRecordsChanged:false,allSourceBalancesMatch:true}));
if(process.argv.includes('--apply')){
 await fs.writeFile(root+'.private-backups/workbook-link-before-2026-11-30.json',JSON.stringify({previous:old,shopRevision:shopData.revision,destination},null,2),{mode:0o600});
 await api(base+':commit',{writes});console.log('New workbook linked; automatic projection queued. Old workbook and source retained.');
}
