import fs from 'node:fs/promises';
import assert from 'node:assert/strict';
import {createHash,randomUUID} from 'node:crypto';
import {initializeApp,deleteApp} from 'firebase-admin/app';
import {deriveBackupKey,unseal,snapshot} from '../lib/sync.js';
import {restoreToEmulator} from '../lib/recovery.js';
assert(/^127\.0\.0\.1:\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST??''),'Use the isolated emulator only.');
const root=new URL('../../',import.meta.url).pathname, privateRoot=root+'.private-backups/';
const names=(await fs.readdir(privateRoot)).filter(n=>n.startsWith('register-replacement-')).sort();
const manifest=JSON.parse(await fs.readFile(privateRoot+names.at(-1)+'/operation.json','utf8'));
assert.equal(manifest.phase,'completed');
const bytes=await fs.readFile(manifest.archive);
assert.equal(createHash('sha256').update(bytes).digest('hex'),manifest.sha256);
const master=(await fs.readFile(privateRoot+'cloud-runtime/backup-master.key','utf8')).trim();
const source=unseal(bytes,deriveBackupKey(master,manifest.shopId));
const app=initializeApp({projectId:'demo-invora'});
try {
 const target='drill-'+randomUUID(), count=await restoreToEmulator(source,target), restored=await snapshot(target);
 assert.deepEqual(restored.collections,source.collections);
 const report={performedAtUtc:new Date().toISOString(),archive:'Verified encrypted pre-reset backup',environment:'isolated local Firestore emulator',documents:count,allCollectionsMatch:true,productionRestored:false};
 await fs.mkdir(root+'artifacts/mobile-release/invora-3.5.0',{recursive:true});
 await fs.writeFile(root+'artifacts/mobile-release/invora-3.5.0/recovery-drill.json',JSON.stringify(report,null,2));
 console.log(JSON.stringify(report));
} finally {await deleteApp(app);}
