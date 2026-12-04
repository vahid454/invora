// Operator-only, tenant-scoped replacement requested by the shop owner.
// Dry run by default. Never changes Auth, another shop, the source Sheet or archives.
import fs from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { createHash, randomUUID } from 'node:crypto';
import assert from 'node:assert/strict';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { prepareRegisterMigration } from '../lib/register-migration.js';
import { seal, unseal, deriveBackupKey, MIRROR_COLLECTIONS } from '../lib/sync.js';
import { hash, money, decimal } from '../lib/core.js';
const root = new URL('../../', import.meta.url).pathname;
const project = 'smartplaza-12656', ownerEmail = 'vahidmansuri022@gmail.com', shopId = '165b16b444083361a7ed77854b4e5c3b';
const source = JSON.parse(await fs.readFile(root+'.private-backups/source-register-2026-11-29.json','utf8'));
const prepared = prepareRegisterMigration(source, new Date().toISOString());
assert.equal(prepared.summary.customers,314); assert.equal(prepared.summary.totalDue,'561342.00');
execFileSync('firebase',['projects:list','--json'],{stdio:['ignore','pipe','pipe']});
const token=JSON.parse(execFileSync('firebase',['login:list','--json'],{stdio:['ignore','pipe','pipe']})).result.find(a=>a.user.email==='vahidmansuri702@gmail.com').tokens.access_token;
const app=initializeApp({projectId:project,credential:{getAccessToken:async()=>({access_token:token,expires_in:3600})}});
const base=`https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents`, shopUrl=base+'/shops/'+shopId;
async function google(url,body,method) {
  const r=await fetch(url,{method:method??(body?'POST':'GET'),headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined});
  assert(r.ok,`Google API failed with HTTP ${r.status}; credentials were not printed.`);
  return r.status===204?{}:r.json();
}
function unpack(v) {
 if('nullValue' in v)return null;
 if('stringValue' in v)return v.stringValue;
 if('booleanValue' in v)return v.booleanValue;
 if('integerValue' in v)return Number(v.integerValue);
 if('doubleValue' in v)return v.doubleValue;
 if('timestampValue' in v)return v.timestampValue;
 if('arrayValue' in v)return (v.arrayValue.values??[]).map(unpack);
 if('mapValue' in v)return decode(v.mapValue.fields??{});
 throw Error('Unsupported backup field type; no reset performed.');
}
function decode(fields) {return Object.fromEntries(Object.entries(fields).map(([k,v])=>[k,unpack(v)]));}
function pack(v) {
 if(v===null || v===undefined)return {nullValue:null};
 if(typeof v==='string')return {stringValue:v};
 if(typeof v==='boolean')return {booleanValue:v};
 if(typeof v==='number')return Number.isInteger(v)?{integerValue:String(v)}:{doubleValue:v};
 if(Array.isArray(v))return {arrayValue:{values:v.map(pack)}};
 return {mapValue:{fields:Object.fromEntries(Object.entries(v).map(([k,x])=>[k,pack(x)]))}};
}
function fields(row) {return Object.fromEntries(Object.entries(row).map(([k,v])=>[k,pack(v)]));}
async function all(parent) {
 const ids=[];let page;
 do {const d=await google(parent+':listCollectionIds',{pageSize:1000,...page?{pageToken:page}:{}});ids.push(...d.collectionIds??[]);page=d.nextPageToken;} while(page);
 const docs=[];
 for(const id of ids) {page=undefined;do {const q=new URLSearchParams({pageSize:'1000',...page?{pageToken:page}:{}});const d=await google(parent+'/'+id+'?'+q);for(const doc of d.documents??[]){docs.push(doc);if(!MIRROR_COLLECTIONS.includes(id) && !['integrations','publicStatus','workerLeases','outbox','imports'].includes(id)) docs.push(...await all('https://firestore.googleapis.com/v1/'+doc.name));}page=d.nextPageToken;}while(page);}
 return docs;
}
const name=path=>`projects/${project}/databases/(default)/documents/shops/${shopId}/${path}`;
const write=(path,value,extra={})=>({update:{name:name(path),fields:fields(value)},...extra});
async function commit(writes) {for(let i=0;i<writes.length;i+=250)await google(base+':commit',{writes:writes.slice(i,i+250)});}
const keep=new Set(['config','branches','members','categories','brands','taxRates','integrations','publicStatus','workerLeases','audit','commands','sequences','outbox']);
let manifest, manifestFile;
try {
 const user=await getAuth(app).getUserByEmail(ownerEmail);
 assert(user.emailVerified,'Owner email is not verified.');
 const profile=decode((await google(base+'/profiles/'+user.uid)).fields);
 assert.equal(profile.shopId,shopId,'Registered owner belongs to another shop.');
 const member=decode((await google(shopUrl+'/members/'+user.uid)).fields);
 assert(member.isOwner && member.isActive,'Owner membership is not active.');
 const shop=await google(shopUrl), shopData=decode(shop.fields);
 assert(!shopData.maintenance,'Shop is already in maintenance; recover the existing operation first.');
 const docs=await all(shopUrl);
 const counts={};for(const d of docs){const c=d.name.split('/shops/'+shopId+'/')[1].split('/')[0];counts[c]=(counts[c]??0)+1;}
 const settings=decode(docs.find(d=>d.name===name('config/settings')).fields);
 const linked=decode(docs.find(d=>d.name===name('integrations/sheets')).fields);
 assert(linked.spreadsheetId && linked.spreadsheetId!==source.spreadsheetId,'Source workbook must never be the writable mirror.');
 console.log(JSON.stringify({mode:process.argv.includes('--apply')?'backed-up replacement':'preview only',shopId,verifiedOwner:ownerEmail,existingCounts:counts,import:prepared.summary,gstRegistered:settings.gstRegistered,gstinConfigured:!!settings.gstin,kept:'Login, staff, shop configuration, category/brand/tax configuration, audit, command receipts, numbering and archives',sourceSheet:'read-only'}));
 if(!process.argv.includes('--apply')) process.exitCode=0;
 else {
   // The root is the serialisation point used by every posting transaction.
   const op=randomUUID(), clock=new Date().toISOString(), dir=root+'.private-backups/register-replacement-'+clock.replaceAll(':','-');
   await fs.mkdir(dir,{recursive:true,mode:0o700});
   await google(base+':commit',{writes:[{update:{name:shop.name,fields:fields({...shopData,maintenance:{kind:'RegisterReplacement',operation:op,startedAtUtc:clock}})},currentDocument:{updateTime:shop.updateTime}}]});
   manifest={operation:op,shopId,phase:'locked',sourceHash:prepared.sourceHash};manifestFile=dir+'/operation.json';await fs.writeFile(manifestFile,JSON.stringify(manifest,null,2),{mode:0o600});
   // Finish any pre-existing worker before snapshotting the frozen primary.
   const leases=docs.filter(d=>d.name.includes('/workerLeases/')).map(d=>decode(d.fields));
   assert(!leases.some(l=>l.expiresAt>Date.now()),'A backup/mirror worker is active. Shop left safely locked; retry after verifying the operation.');
   const frozen=await all(shopUrl);
   const master=(await fs.readFile(root+'.private-backups/cloud-runtime/backup-master.key','utf8')).trim(), key=deriveBackupKey(master,shopId);
   const collections={};for(const c of MIRROR_COLLECTIONS)collections[c]=frozen.filter(d=>d.name.startsWith(name(c+'/')) && d.name.slice(name(c+'/').length).split('/').length===1).map(d=>({...decode(d.fields),id:d.name.split('/').at(-1)}));
   const snapshot={format:'invora-shop-v1',shopId,revision:shopData.revision,exportedAtUtc:clock,shop:shopData,collections,operatorArchive:{rawDocuments:frozen,sourceWorkbook:source}};
   const bytes=seal(snapshot,key),digest=createHash('sha256').update(bytes).digest('hex'),file=dir+'/before-reset.invora';
   await fs.writeFile(file,bytes,{mode:0o600});await fs.writeFile(dir+'/before-reset.sha256',digest+'\n',{mode:0o600});
   assert.deepEqual(unseal(await fs.readFile(file),key),snapshot);
   const object=`invora/${shopId}/${clock.replaceAll(':','-')}-before-register-reset.invora`, bucket='smartplaza-12656-invora-recovery';
   const uploaded=await fetch(`https://storage.googleapis.com/upload/storage/v1/b/${bucket}/o?uploadType=media&name=${encodeURIComponent(object)}`,{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/octet-stream'},body:bytes});assert(uploaded.ok,'Private backup upload failed; no data cleared.');
   const downloaded=await fetch(`https://storage.googleapis.com/storage/v1/b/${bucket}/o/${encodeURIComponent(object)}?alt=media`,{headers:{Authorization:'Bearer '+token}});assert(downloaded.ok);assert.equal(createHash('sha256').update(Buffer.from(await downloaded.arrayBuffer())).digest('hex'),digest);
   execFileSync('rclone',['copyto',file,'invora-b2:invora/'+object,'--immutable'],{stdio:['ignore','pipe','pipe']});
   assert.equal(createHash('sha256').update(execFileSync('rclone',['cat','invora-b2:invora/'+object],{maxBuffer:64*1024*1024,stdio:['ignore','pipe','pipe']})).digest('hex'),digest);
   // Existing local recovery directory is used by the daily disk-copy service.
   const cfg=JSON.parse(await fs.readFile(root+'.private-backups/cloud-runtime/local-backup.json','utf8'));
   const disk=cfg.destination+'/'+shopId;await fs.mkdir(disk,{recursive:true,mode:0o700});await fs.writeFile(disk+'/'+object.split('/').at(-1),bytes,{mode:0o600});
   manifest={...manifest,phase:'backup_verified',archive:file,sha256:digest,offsiteObject:object};await fs.writeFile(manifestFile,JSON.stringify(manifest,null,2),{mode:0o600});
   const removed=frozen.filter(d=>!keep.has(d.name.split('/shops/'+shopId+'/')[1].split('/')[0]));
   manifest.phase='clearing';await fs.writeFile(manifestFile,JSON.stringify(manifest,null,2),{mode:0o600});
   await commit(removed.map(d=>({delete:d.name,currentDocument:{updateTime:d.updateTime}})));
   manifest.phase='cleared';await fs.writeFile(manifestFile,JSON.stringify(manifest,null,2),{mode:0o600});
   const revision=Number(shopData.revision??0)+1;
   await commit(prepared.documents.map(d=>write(d.path,{...d.value,revision,actorId:user.uid,actorName:'Source register import'})));
   const imported=await all(shopUrl), acc=imported.filter(d=>d.name.startsWith(name('accounts/'))).map(d=>decode(d.fields)), led=imported.filter(d=>d.name.startsWith(name('ledger/'))).map(d=>decode(d.fields));
   assert.equal(acc.length,314);assert.equal(led.length,321);assert.equal(decimal(acc.reduce((n,a)=>n+money(a.netBalance,true),0)),'561342.00');
   assert.equal(led.filter(l=>money(l.debit)>0).length,269);
   await commit([write('audit/'+op,{id:op,action:'OwnerRequestedRegisterReplacement',createdAtUtc:clock,actorId:user.uid,sourceHash:prepared.sourceHash,summary:prepared.summary,archiveSha256:digest}),write('outbox/'+String(revision).padStart(16,'0'),{revision,createdAtUtc:clock,status:'pending',paths:prepared.documents.map(d=>d.path)}),write('publicStatus/sync',{sheets:'pending',backup:'pending',offsite:'pending',lastRegisterImportUtc:clock,registerImportSummary:prepared.summary},{updateMask:{fieldPaths:['sheets','backup','offsite','lastRegisterImportUtc','registerImportSummary']}})]);
   await google(base+':commit',{writes:[{update:{name:shop.name,fields:fields({...shopData,revision,maintenance:null,updatedAtUtc:new Date().toISOString()})}}]});
   manifest.phase='completed';manifest.summary=prepared.summary;await fs.writeFile(manifestFile,JSON.stringify(manifest,null,2),{mode:0o600});
   console.log(JSON.stringify({completed:true,removedBusinessRecords:removed.length,importedDocuments:prepared.documents.length,summary:prepared.summary,backup:'Encrypted and SHA-256 verified on disk, GCS and Backblaze',manifest:manifestFile}));
 }
} catch(e) {
 if(manifest && ['locked','backup_verified'].includes(manifest.phase)) {
   const current=await google(shopUrl);const value=decode(current.fields);
   if(value.maintenance?.operation===manifest.operation) await google(base+':commit',{writes:[{update:{name:current.name,fields:fields({...value,maintenance:null})},currentDocument:{updateTime:current.updateTime}}]});
   manifest.phase='stopped_before_reset';await fs.writeFile(manifestFile,JSON.stringify(manifest,null,2),{mode:0o600});
 }
 console.error('Register replacement stopped safely: '+e.message);if(manifestFile)console.error('Operation journal: '+manifestFile+'; keep maintenance until recovery/reconciliation.');process.exitCode=1;}
finally {await deleteApp(app);}
