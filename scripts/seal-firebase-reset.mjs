import fs from 'node:fs';
import crypto from 'node:crypto';
import {gzipSync,gunzipSync} from 'node:zlib';
import {spawnSync} from 'node:child_process';
// Run after sourcing the existing private backup configuration. It deliberately
// prints paths and checksums only, never recovery keys, user records or tokens.
const input=process.argv[2];if(!input)throw Error('Specify the private Firebase recovery.json file.');
if(!input.endsWith('.json'))throw Error('Recovery input must end with .json; refusing to overwrite a key or source file.');
const raw=fs.readFileSync(input),key=crypto.randomBytes(32),iv=crypto.randomBytes(12),cipher=crypto.createCipheriv('aes-256-gcm',key,iv);
const data=Buffer.concat([cipher.update(gzipSync(raw)),cipher.final()]),wrapped=crypto.publicEncrypt({key:fs.readFileSync(process.env.BACKUP_PUBLIC_KEY),oaepHash:'sha256'},key);
const envelope={format:'invora-legacy-recovery-v1',iv:iv.toString('base64'),key:wrapped.toString('base64'),tag:cipher.getAuthTag().toString('base64'),data:data.toString('base64')};
const bytes=Buffer.from(JSON.stringify(envelope)),signature=crypto.sign('sha256',bytes,fs.readFileSync(process.env.BACKUP_SIGNING_KEY));
const output=input.replace(/\.json$/,'.encrypted.json');fs.writeFileSync(output,JSON.stringify({envelope:envelope,signature:signature.toString('base64')}),{mode:0o600});
const privateKey=fs.readFileSync(process.env.BACKUP_RECOVERY_PRIVATE_KEY),decryptedKey=crypto.privateDecrypt({key:privateKey,oaepHash:'sha256'},wrapped),decipher=crypto.createDecipheriv('aes-256-gcm',decryptedKey,iv);decipher.setAuthTag(cipher.getAuthTag());
if(!gunzipSync(Buffer.concat([decipher.update(data),decipher.final()])).equals(raw))throw Error('Recovery verification failed.');
if(!crypto.verify('sha256',bytes,crypto.createPublicKey(fs.readFileSync(process.env.BACKUP_SIGNING_KEY)),signature))throw Error('Recovery signature failed.');
const digest=crypto.createHash('sha256').update(fs.readFileSync(output)).digest('hex');fs.writeFileSync(output+'.sha256',digest+'\n',{mode:0o600});
if(process.env.BACKUP_RCLONE_REMOTE){const remote=process.env.BACKUP_RCLONE_REMOTE.replace(/\/$/,'')+'/firebase-reset/'+output.split('/').at(-1)+'-'+digest.slice(0,12);const copied=spawnSync('rclone',['copyto','--immutable',output,remote],{stdio:'pipe'});if(copied.status!==0)throw Error('Offsite copy failed; private recovery file is retained.');console.log('Encrypted Firebase recovery copy uploaded and retained.');}
console.log(JSON.stringify({file:output,sha256:digest,roundTripVerified:true}));
