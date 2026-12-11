// Finish verified post-move recovery copies; no database writes or Auth changes.
import fs from 'node:fs/promises';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {seal,unseal,deriveBackupKey} from '../lib/sync.js';
const root=new URL('../../',import.meta.url).pathname;
const dir=root+'.private-backups/account-move-2026-12-07T13-49-49.407Z/';
const manifest=JSON.parse(await fs.readFile(dir+'operation.json','utf8'));
assert.equal(manifest.phase,'data_finalized_backups_pending');
const cfg=JSON.parse(await fs.readFile(root+'.private-backups/cloud-runtime/local-backup.json','utf8'));
assert.equal(cfg.remote,'invora-b2:invora');
const master=(await fs.readFile(root+'.private-backups/cloud-runtime/backup-master.key','utf8')).trim();
execFileSync('firebase',['projects:list','--json'],{stdio:'pipe',timeout:30000});
const token=JSON.parse(execFileSync('firebase',['login:list','--json'],{stdio:'pipe',timeout:15000})).result.find(a=>a.user.email==='vahidmansuri702@gmail.com').tokens.access_token;
const after=[];
for(const sid of [manifest.sourceShop,manifest.targetShop]){
 const snap=JSON.parse(await fs.readFile(dir+'after-snapshot-'+sid+'.json','utf8'));
 assert.equal(snap.shopId,sid);assert.equal(snap.revision,sid===manifest.sourceShop?37:1);
 assert.equal(snap.shop.maintenance,null);
 const key=deriveBackupKey(master,sid),file=dir+'after-account-move-'+sid+'.invora';
 let bytes;try{bytes=await fs.readFile(file);assert.deepEqual(unseal(bytes,key),snap);}catch(e){if(e.code!=='ENOENT')throw e;bytes=seal(snap,key);await fs.writeFile(file,bytes,{mode:0o600});}
 const sha=createHash('sha256').update(bytes).digest('hex');assert.deepEqual(unseal(bytes,key),snap);
 await fs.writeFile(file+'.sha256',sha+'\n',{mode:0o600});
 const name=`invora/${sid}/after-account-move-${manifest.operation}.invora`,bucket='smartplaza-12656-invora-recovery';
 let r=await fetch(`https://storage.googleapis.com/storage/v1/b/${bucket}/o/${encodeURIComponent(name)}?alt=media`,{headers:{Authorization:'Bearer '+token},signal:AbortSignal.timeout(30000)});
 if(r.status===404){
  r=await fetch(`https://storage.googleapis.com/upload/storage/v1/b/${bucket}/o?uploadType=media&ifGenerationMatch=0&name=${encodeURIComponent(name)}`,{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/octet-stream'},body:bytes,signal:AbortSignal.timeout(30000)});assert(r.ok,`Post-move backup upload failed (${r.status})`);
  r=await fetch(`https://storage.googleapis.com/storage/v1/b/${bucket}/o/${encodeURIComponent(name)}?alt=media`,{headers:{Authorization:'Bearer '+token},signal:AbortSignal.timeout(30000)});
 }
 assert(r.ok);assert.equal(createHash('sha256').update(Buffer.from(await r.arrayBuffer())).digest('hex'),sha);
 execFileSync('rclone',['copyto',file,cfg.remote+'/'+name,'--immutable'],{stdio:'pipe',timeout:60000});
 assert.equal(createHash('sha256').update(execFileSync('rclone',['cat',cfg.remote+'/'+name],{stdio:'pipe',maxBuffer:64*1024*1024,timeout:60000})).digest('hex'),sha);
 const disk=cfg.destination+'/'+sid;await fs.mkdir(disk,{recursive:true,mode:0o700});const diskFile=disk+'/'+name.split('/').at(-1);
 await fs.writeFile(diskFile,bytes,{mode:0o600});assert.equal(createHash('sha256').update(await fs.readFile(diskFile)).digest('hex'),sha);
 after.push({shopId:sid,revision:snap.revision,file,sha256:sha,object:name,diskFile,roundTripVerified:true});
 console.log(JSON.stringify({postBackupVerified:sid,revision:snap.revision,places:['local recovery','physical disk','GCS','Backblaze']}));
}
manifest.after=after;manifest.phase='post_backups_verified';
await fs.writeFile(dir+'operation.json',JSON.stringify(manifest,null,2),{mode:0o600});
console.log('Both post-move archives authenticated and verified on all four copies.');
