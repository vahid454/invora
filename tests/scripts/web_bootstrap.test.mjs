import {test} from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import fs from 'node:fs/promises';
const raw=await fs.readFile(new URL('../../invora-app/web/flutter_bootstrap.js',import.meta.url),'utf8');
const code=raw.replace('{{flutter_js}}','').replace('{{flutter_build_config}}','');
test('web update retires only the legacy Flutter worker and starts without clearing auth or commands',async()=>{
 const removed=[], registrations=['https://shop.example/flutter_service_worker.js','https://shop.example/firebase-messaging-sw.js'].map(scriptURL=>({active:{scriptURL},unregister:async()=>removed.push(scriptURL)}));
 let started=false;
 vm.runInNewContext(code,{navigator:{serviceWorker:{getRegistrations:async()=>registrations}},URL,console,_flutter:{loader:{load:()=>{started=true;}}}});
 await new Promise(resolve=>setImmediate(resolve));
 assert.deepEqual(removed,['https://shop.example/flutter_service_worker.js']);assert.equal(started,true);
 assert(!/localStorage|indexedDB|caches\.delete/.test(code));
});
test('web still starts when legacy worker inspection fails or service workers are unavailable',async()=>{
 for(const navigator of [{},{serviceWorker:{getRegistrations:async()=>{throw Error('Unavailable');}}}]) {
  let started=false;vm.runInNewContext(code,{navigator,URL,console:{warn:()=>{}},_flutter:{loader:{load:()=>{started=true;}}}});
  await new Promise(resolve=>setImmediate(resolve));assert.equal(started,true);
 }
});
