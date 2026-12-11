// Read-only inventory of the two explicitly selected owner accounts.
import {execFileSync} from 'node:child_process';
import {writeFile} from 'node:fs/promises';
import {getAuth} from 'firebase-admin/auth';
import {getFirestore} from 'firebase-admin/firestore';
import {initializeOperator} from './operator-client.mjs';
const root=new URL('../../',import.meta.url).pathname;
execFileSync('firebase',['projects:list','--json'],{stdio:'pipe'});
const token=JSON.parse(execFileSync('firebase',['login:list','--json'],{stdio:'pipe'})).result.find(a=>a.user.email==='vahidmansuri702@gmail.com').tokens.access_token;
initializeOperator('smartplaza-12656',token);
const db=getFirestore();
for(const email of ['vahidmansuri022@gmail.com','vahidmansuri702@gmail.com']){
 const user=await getAuth().getUserByEmail(email),profile=await db.doc('profiles/'+user.uid).get(),sid=profile.get('shopId'),ref=db.doc('shops/'+sid),shop=await ref.get();
 const cols=await ref.listCollections(), all=await Promise.all(cols.map(async c=>[c.id,(await c.get()).docs]));
 const collections=Object.fromEntries(all.map(([id,docs])=>[id,docs.map(d=>({...d.data(),id:d.id}))]));
 const output={email,uid:user.uid,emailVerified:user.emailVerified,shopId:sid,root:{...shop.data()},collections,documentVersions:Object.fromEntries(all.flatMap(([,docs])=>docs.map(d=>[d.ref.path,d.updateTime.toDate().toISOString()])))};
 await writeFile(root+`.private-backups/account-move-inspect-${sid}.json`,JSON.stringify(output),{mode:0o600});
 const cfg=collections.config??[],settings=cfg.find(c=>c.id==='settings')??{},business=cfg.find(c=>c.id==='business')??{},link=(collections.integrations??[]).find(c=>c.id==='sheets')??{};
 console.log(JSON.stringify({email,uid:user.uid,verified:user.emailVerified,shopId:sid,root:shop.data(),counts:Object.fromEntries(all.map(([id,docs])=>[id,docs.length])),shopName:business.tradeName,phone:settings.phone,stateCode:settings.stateCode,branches:collections.branches,members:(collections.members??[]).map(m=>({id:m.id,email:m.email,login:m.login,isOwner:m.isOwner,isActive:m.isActive})),workbook:{id:link.spreadsheetId,linkedOwner:link.linkedOwnerEmail},sync:collections.publicStatus}));
}
