import fs from 'node:fs/promises';
import {resolve} from 'node:path';
const root=resolve(new URL('..',import.meta.url).pathname),deps=root+'/invora-app/tooling/node_modules',out=root+'/invora-app/web/ocr';
try { await fs.access(deps+'/tesseract.js/package.json'); } catch { throw new Error('Install pinned OCR assets first: npm ci --prefix invora-app/tooling'); }
await fs.mkdir(out,{recursive:true});
for(const file of ['tesseract.min.js','worker.min.js'])await fs.copyFile(`${deps}/tesseract.js/dist/${file}`,`${out}/${file}`);
const files=await fs.readdir(`${deps}/tesseract.js-core`);
for(const file of files.filter(f=>f.startsWith('tesseract-core')&&(f.endsWith('.js')||f.endsWith('.wasm'))))await fs.copyFile(`${deps}/tesseract.js-core/${file}`,`${out}/${file}`);
await fs.copyFile(`${deps}/@tesseract.js-data/eng/4.0.0_best_int/eng.traineddata.gz`,`${out}/eng.traineddata.gz`);
await fs.copyFile(`${deps}/tesseract.js/LICENSE.md`,`${out}/TESSERACT-LICENSE`);
console.log('Bundled pinned OCR runtime and English model; no label images leave the device.');

await fs.copyFile(`${deps}/tesseract.js-core/LICENSE`,`${out}/TESSERACT-CORE-LICENSE`);
await fs.writeFile(`${out}/MODEL-NOTICE.txt`,'English model: @tesseract.js-data/eng 1.0.0, MIT, https://github.com/naptha/tessdata. Runtime: tesseract.js 7.0.0, Apache-2.0; see accompanying licenses.');
