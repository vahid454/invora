import { initializeApp, deleteApp } from 'firebase-admin/app';
import { readFile, readdir, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { randomUUID } from 'node:crypto';
import assert from 'node:assert/strict';
import { deriveBackupKey, unseal, snapshot } from '../lib/sync.js';
import { restoreToEmulator } from '../lib/recovery.js';

assert(/^127\.0\.0\.1:\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST??''),'Use the local demo-invora emulator only.');
const root = resolve('..'), privateDir = root+'/.private-backups/cloud-runtime';
const config = JSON.parse(await readFile(privateDir+'/local-backup.json','utf8'));
const files = (await readdir(config.destination+'/'+config.shopId)).filter(f=>f.endsWith('.invora')).sort();
assert(files.length,'Run the verified local copy first.');
const bytes = await readFile(config.destination+'/'+config.shopId+'/'+files.at(-1));
const master = (await readFile(privateDir+'/backup-master.key','utf8')).trim();
const source = unseal(bytes,deriveBackupKey(master,config.shopId));
assert.equal(source.shopId,config.shopId);
const app = initializeApp({projectId:'demo-invora'});
try {
  const target='drill-'+randomUUID(), count=await restoreToEmulator(source,target);
  const restored=await snapshot(target);assert.deepEqual(restored.collections,source.collections);
  const result={checkedAtUtc:new Date().toISOString(),environment:'isolated local Firestore emulator',source:'actual encrypted disk copy from Backblaze',allCollectionsMatch:true,documents:count,revision:source.revision,productionRecordsModified:false};
  await writeFile(root+'/artifacts/mobile-release/invora-3.0.1/recovery-drill.json',JSON.stringify(result,null,2));
  console.log(JSON.stringify(result));
} finally {await deleteApp(app);}
