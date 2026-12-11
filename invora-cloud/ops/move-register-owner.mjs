// One explicitly owner-authorized, backed-up account migration. Dry run by default.
// Credentials stay in process memory. Never touches Auth or the reference Sheet.
import fs from 'node:fs/promises';
import {execFileSync} from 'node:child_process';
import {randomUUID,createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {getFirestore} from 'firebase-admin/firestore';
import {getAuth} from 'firebase-admin/auth';
import {initializeOperator} from './operator-client.mjs';
import {prepareReviewedRegisterMigration} from '../lib/reviewed-register-migration.js';
import {snapshot,seal,unseal,deriveBackupKey,MIRROR_COLLECTIONS} from '../lib/sync.js';
import {money,decimal,hash,openOrigins} from '../lib/core.js';

const root=new URL('../../',import.meta.url).pathname,project='smartplaza-12656';
const from={email:'vahidmansuri022@gmail.com',sid:'165b16b444083361a7ed77854b4e5c3b',revision:36};
const to={email:'vahidmansuri702@gmail.com',sid:'1809070075146add790ad9962717087f',revision:0};
const workbook='1m0gWiRFyiEMZPWxwZoKx8yaaRQvLu-QYdcmPbd7fsjQ';
const source=JSON.parse(await fs.readFile(root+'.private-backups/source-register-2026-12-07.json','utf8'));
const clock=new Date().toISOString(),plan=JSON.parse(JSON.stringify(prepareReviewedRegisterMigration(source,clock)));
assert.equal(plan.sourceHash,'85a3f28be31912ce58c36ae3a86d7846143ba68db2c768ea0a80498c5c229263');
assert.equal(plan.summary.customers,323);assert.equal(plan.summary.entries,330);assert.equal(plan.summary.totalDue,'573342.00');
assert.notEqual(workbook,source.spreadsheetId);
execFileSync('firebase',['projects:list','--json'],{stdio:'pipe'});
const token=JSON.parse(execFileSync('firebase',['login:list','--json'],{stdio:'pipe'})).result.find(a=>a.user.email==='vahidmansuri702@gmail.com').tokens.access_token;
initializeOperator(project,token);
const db=getFirestore(),auth=getAuth(),operation=randomUUID();
const dir=root+'.private-backups/account-move-'+clock.replaceAll(':','-');
const cfg=JSON.parse(await fs.readFile(root+'.private-backups/cloud-runtime/local-backup.json','utf8'));
assert.equal(cfg.remote,'invora-b2:invora');assert.equal(cfg.shopId,from.sid);
const master=(await fs.readFile(root+'.private-backups/cloud-runtime/backup-master.key','utf8')).trim();
const keep=new Set(['config','branches','members','categories','brands','taxRates','subscriptions','licenseOrders','licensePayments','licenseAudit','manualLicenseRequests','commands','sequences','integrations','publicStatus','workerLeases']);
const mutationCollections=new Set([...MIRROR_COLLECTIONS.filter(c=>!keep.has(c)),'imports','outbox']);
let phase='preview',locked=false,destructive=false;
const refs=[from,to].map(o=>db.doc('shops/'+o.sid));
const journal=async(extra={})=>fs.writeFile(dir+'/operation.json',JSON.stringify({operation,phase,sourceHash:plan.sourceHash,from:from.email,to:to.email,sourceShop:from.sid,targetShop:to.sid,summary:plan.summary,...extra},null,2),{mode:0o600});
async function inventory(o){
 const ref=db.doc('shops/'+o.sid),cols=await ref.listCollections();
 const groups=await Promise.all(cols.map(async c=>[c.id,(await c.get()).docs]));
 return {collections:Object.fromEntries(groups.map(([c,docs])=>[c,docs])),documents:groups.flatMap(([,docs])=>docs)};
}
async function backup(o,label){
 const snap=await snapshot(o.sid),raw=await inventory(o);
 // A restored copy must not inherit the temporary operator maintenance lock.
 snap.shop={...snap.shop,maintenance:null};
 const full={...snap,operatorArchive:{operation,label,rawDocuments:raw.documents.map(d=>({path:d.ref.path,value:d.data()})),sourceWorkbook:source}};
 const key=deriveBackupKey(master,o.sid),bytes=seal(full,key),sha=createHash('sha256').update(bytes).digest('hex');
 const file=dir+`/${label}-${o.sid}.invora`;
 await fs.writeFile(file,bytes,{mode:0o600});await fs.writeFile(file+'.sha256',sha+'\n',{mode:0o600});
 assert.deepEqual(unseal(await fs.readFile(file),key),full);
 const name=`invora/${o.sid}/${clock.replaceAll(':','-')}-${label}-${operation}.invora`,bucket='smartplaza-12656-invora-recovery';
 let r=await fetch(`https://storage.googleapis.com/upload/storage/v1/b/${bucket}/o?uploadType=media&ifGenerationMatch=0&name=${encodeURIComponent(name)}`,{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/octet-stream'},body:bytes});
 assert(r.ok,`Private backup upload failed (${r.status}); no credential printed.`);
 r=await fetch(`https://storage.googleapis.com/storage/v1/b/${bucket}/o/${encodeURIComponent(name)}?alt=media`,{headers:{Authorization:'Bearer '+token}});assert(r.ok);
 assert.equal(createHash('sha256').update(Buffer.from(await r.arrayBuffer())).digest('hex'),sha);
 execFileSync('rclone',['copyto',file,cfg.remote+'/'+name,'--immutable'],{stdio:'pipe',timeout:180000});
 assert.equal(createHash('sha256').update(execFileSync('rclone',['cat',cfg.remote+'/'+name],{stdio:'pipe',maxBuffer:64*1024*1024,timeout:180000})).digest('hex'),sha);
 const physical=cfg.destination+'/'+o.sid;await fs.mkdir(physical,{recursive:true,mode:0o700});
 const physicalFile=physical+'/'+name.split('/').at(-1);await fs.writeFile(physicalFile,bytes,{mode:0o600});
 assert.equal(createHash('sha256').update(await fs.readFile(physicalFile)).digest('hex'),sha);
 return {shopId:o.sid,label,revision:snap.revision,file,sha256:sha,object:name,diskFile:physicalFile,roundTripVerified:true};
}
async function writes(items){for(let i=0;i<items.length;i+=250){const b=db.batch();for(const d of items.slice(i,i+250))d(b);await b.commit();}}
async function verifyTarget(){
 const now=await inventory(to),byPath=new Map(now.documents.map(d=>[d.ref.path.replace(`shops/${to.sid}/`,''),d.data()]));
 for(const d of plan.documents){const actual=byPath.get(d.path);assert(actual,`Missing imported record ${d.path}`);for(const [key,value] of Object.entries(d.value))assert.deepEqual(actual[key],value,`Imported field differs: ${d.path}/${key}`);}
 const ledger=(now.collections.ledger??[]).map(d=>d.data()),accounts=(now.collections.accounts??[]).map(d=>d.data());
 assert.equal((now.collections.parties??[]).length,323);assert.equal(ledger.length,330);assert.equal(accounts.length,323);
 assert.equal(decimal(accounts.reduce((n,a)=>n+money(a.netBalance,true),0)),'573342.00');
 assert.equal(decimal(openOrigins(ledger).reduce((n,e)=>n+e.remaining,0)),'573342.00');
 assert.equal((now.collections.payments??[]).length,0);
 return now;
}
try{
 for(const o of [from,to]){
  const u=await auth.getUserByEmail(o.email);assert(u.emailVerified&&!u.disabled);o.uid=u.uid;
  const [p,m,s,b]=await db.getAll(db.doc('profiles/'+u.uid),db.doc(`shops/${o.sid}/members/${u.uid}`),db.doc('shops/'+o.sid),db.doc(`shops/${o.sid}/branches/main`));
  assert.equal(p.get('shopId'),o.sid);assert.equal(m.get('email'),o.email);assert(m.get('isOwner')&&m.get('isActive'));assert(b.get('isActive'));assert.equal(s.get('revision'),o.revision);assert(!s.get('maintenance'));
 }
 const existing=await inventory(to);
 assert(!existing.documents.some(d=>mutationCollections.has(d.ref.parent.id)),'Target is no longer empty. Review instead of overwriting.');
 const targetConfig=await db.doc(`shops/${to.sid}/integrations/sheets`).get();assert(!targetConfig.get('spreadsheetId'));
 assert(!(await db.doc('workbookLinks/'+workbook).get()).exists,'Workbook was already assigned.');
 console.log(JSON.stringify({preview:true,from:from.email,to:to.email,source:plan.summary,targetEmpty:true,newWorkbook:workbook,sourceSheetReadOnly:true,apply:process.argv.includes('--apply')}));
 if(!process.argv.includes('--apply'))process.exit(0);
 await fs.mkdir(dir,{mode:0o700});
 await db.runTransaction(async tx=>{
  const roots=await tx.getAll(...refs);
  const leases=await Promise.all(refs.map(ref=>tx.get(ref.collection('workerLeases'))));
  for(let i=0;i<roots.length;i++){assert.equal(roots[i].get('revision'),[from,to][i].revision);assert(!roots[i].get('maintenance'));assert(!leases[i].docs.some(d=>d.get('expiresAt')>Date.now()),'A reporting or backup worker is active; retry later.');}
  roots.forEach(s=>tx.update(s.ref,{maintenance:{operation,kind:'OwnerRequestedAccountMove',startedAtUtc:clock}}));
 });
 locked=true;phase='locked';await journal();
 const before=[];for(const o of [from,to]){before.push(await backup(o,'before-account-move'));console.log(JSON.stringify({backupVerified:o.email,stage:'before',places:['local recovery','physical disk','GCS','Backblaze']}));}
 phase='backups_verified';await journal({before});
 const revision=to.revision+1;
  phase='target_importing';await journal({before});
 await writes(plan.documents.map(d=>batch=>batch.create(db.doc(`shops/${to.sid}/${d.path}`),{...d.value,revision,actorId:to.uid,actorName:'Owner-requested reference Sheet import'})));
 await verifyTarget();phase='target_verified';await journal({before});
 const frozen=await inventory(from),removed=frozen.documents.filter(d=>mutationCollections.has(d.ref.parent.id));
 destructive=true;await writes(removed.map(d=>batch=>batch.delete(d.ref,{lastUpdateTime:d.updateTime})));
 const empty=await inventory(from);assert(!empty.documents.some(d=>mutationCollections.has(d.ref.parent.id)),'Old business records are not fully cleared.');
 await verifyTarget();
 phase='old_cleared';await journal({before,clearedBusinessDocuments:removed.length});
 const linked={spreadsheetId:workbook,linkedOwnerEmail:to.email,linkedOwnerUid:to.uid,readableWorkbook:true,workbookName:'Smart Plaza_Shop — '+to.email,linkedAtUtc:clock,connectionMethod:'ExplicitlyApprovedAccountMove'};
 const final=db.batch();
 final.create(db.doc('workbookLinks/'+workbook),{shopId:to.sid,ownerUid:to.uid,createdAtUtc:clock});
 final.set(db.doc(`shops/${to.sid}/integrations/sheets`),linked);
 final.create(db.doc(`shops/${to.sid}/imports/account-move-${operation}`),{kind:'OwnerRequestedReferenceSheetImport',sourceHash:plan.sourceHash,sourceWorkbook:source.spreadsheetId,summary:plan.summary,sourceData:source,createdAtUtc:clock,previousShop:from.sid});
 for(const o of [from,to]){
  const next=o.revision+1;
  final.update(db.doc('shops/'+o.sid),{revision:next,updatedAtUtc:clock});
  final.set(db.doc(`shops/${o.sid}/publicStatus/sync`),{firebase:'ready',sheets:'pending',backup:'pending',offsite:'pending',...(o===to?{spreadsheetId:workbook,linkedOwnerEmail:to.email,workbookTitle:linked.workbookName,registerImportSummary:plan.summary,lastRegisterImportUtc:clock}:{registerImportSummary:null,sourceReconciliationSummary:null,accountMoveTo:to.email}),updatedAtUtc:clock},{merge:true});
  final.create(db.doc(`shops/${o.sid}/audit/${operation}`),{action:o===to?'ReferenceSheetImportedToOwnerAccount':'OwnerRequestedBusinessDataClear',actorId:o.uid,createdAtUtc:clock,sourceHash:plan.sourceHash,operation,backupArchives:before.map(x=>({shopId:x.shopId,object:x.object,sha256:x.sha256})),authAccountsChanged:false,summary:o===to?plan.summary:{businessDocumentsCleared:removed.length}});
 }
 await final.commit();
 // Verify new canonical backups before releasing either shop to ordinary work.
 const after=[];for(const o of [from,to]){after.push(await backup(o,'after-account-move'));console.log(JSON.stringify({backupVerified:o.email,stage:'after'}));}
 const finish=db.batch();
 for(const o of [from,to]){
  const saved=after.find(x=>x.shopId===o.sid);
  finish.update(db.doc('shops/'+o.sid),{maintenance:null});
  finish.set(db.doc(`shops/${o.sid}/publicStatus/sync`),{backup:'synced',offsite:'synced',backupAttempt:'succeeded',lastBackupRevision:saved.revision,lastBackupFile:saved.object,lastBackupSha256:saved.sha256,lastBackupUtc:new Date().toISOString(),lastOffsiteFile:saved.object,lastOffsiteSha256:saved.sha256,lastOffsiteUtc:new Date().toISOString()},{merge:true});
  finish.create(db.doc(`shops/${o.sid}/outbox/account-move-${operation}`),{revision:o.revision+1,status:'pending',createdAtUtc:new Date().toISOString(),paths:o===to?['ledger','parties','accounts','integrations/sheets']:['ledger','parties','accounts','products','sales','purchases','payments']});
 }
 await finish.commit();locked=false;
 await fs.writeFile(root+'.private-backups/cloud-runtime/local-backup.json',JSON.stringify({...cfg,shopId:to.sid},null,2)+'\n',{mode:0o600});
 phase='completed';await journal({before,after,clearedBusinessDocuments:removed.length,newWorkbook:workbook,localDiskCopyShop:to.sid});
 console.log(JSON.stringify({completed:true,fromCleared:true,target:to.email,summary:plan.summary,manifest:dir+'/operation.json',workbook,backupsVerified:true,loginAndShopSetupPreserved:true,automaticWhatsAppSending:false}));
}catch(error){
 if(locked&&!destructive&&['locked','backups_verified'].includes(phase)){
  // Leave the original intact; remove only this operation's temporary lock.
  for(const ref of refs){const s=await ref.get();if(s.get('maintenance')?.operation===operation)await ref.update({maintenance:null});}
  locked=false;
 }
 console.error(JSON.stringify({completed:false,phase,maintenanceKept:locked,error:String(error.message).slice(0,300),journal:phase==='preview'?null:dir+'/operation.json'}));process.exitCode=1;
}
