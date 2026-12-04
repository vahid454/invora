// Design-time renderer only. The app ships the resulting assets and vector source.
import {chromium} from '../invora-web/node_modules/playwright/index.mjs';
import fs from 'node:fs/promises';
import {resolve} from 'node:path';
const root=resolve(new URL('..',import.meta.url).pathname),svg=await fs.readFile(root+'/invora-app/web/invora.svg','utf8');
const browser=await chromium.launch({headless:true});
try{
 const targets=[['invora-app/web/favicon.png',64],...['Icon','Icon-maskable'].flatMap(n=>[192,512].map(s=>[`invora-app/web/icons/${n}-${s}.png`,s])),...Object.entries({'mdpi':48,'hdpi':72,'xhdpi':96,'xxhdpi':144,'xxxhdpi':192}).map(([d,s])=>[`invora-app/android/app/src/main/res/mipmap-${d}/ic_launcher.png`,s])];
 for(const [path,size] of targets){const page=await browser.newPage({viewport:{width:size,height:size},deviceScaleFactor:1});await page.setContent(`<style>html,body{margin:0;background:transparent}svg{width:100vw;height:100vh;display:block}</style>${svg}`);await page.screenshot({path:root+'/'+path,omitBackground:true});await page.close();}
}finally{await browser.close();}
console.log('Invora scan-mark icons rendered for Android and web.');
