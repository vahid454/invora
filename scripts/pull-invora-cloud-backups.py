#!/usr/bin/env python3
"""Copy this owner's encrypted cloud backups to disk; never sync/delete data.

Uses the existing owner-only rclone configuration. No cloud master key is needed
to keep ciphertext copies. A sleeping/offline computer catches up on next run.
"""
import argparse, datetime, json, os, subprocess
from pathlib import Path

root=Path(__file__).resolve().parents[1]
def copy_verified(source, destination):
    # Locally created archives can have a different mtime from their cloud copy.
    # Compare content, retain immutable files, then verify downloaded bytes even
    # when a storage backend does not expose a common checksum algorithm.
    for command in [
      ['rclone','copy',source,str(destination),'--immutable','--checksum','--include','*.invora','--retries','2'],
      ['rclone','check',source,str(destination),'--one-way','--download','--include','*.invora'],
    ]:
      result=subprocess.run(command,capture_output=True,timeout=600)
      if result.returncode:raise RuntimeError('Cloud copy/check failed. Existing local files were retained; check the rclone connection.')

def main():
    p=argparse.ArgumentParser();p.add_argument('--config',type=Path,default=root/'.private-backups/cloud-runtime/local-backup.json');args=p.parse_args()
    cfg=json.loads(args.config.read_text());sid=cfg['shopId']
    if not isinstance(sid,str) or len(sid)!=32 or any(c not in '0123456789abcdef' for c in sid):raise ValueError('Invalid shop selection.')
    remote=cfg.get('remote','invora-b2:invora')
    if remote!='invora-b2:invora':raise ValueError('Only the configured Invora bucket is permitted.')
    destination=Path(cfg['destination']).expanduser().resolve()/sid
    destination.mkdir(parents=True,exist_ok=True,mode=0o700);destination.chmod(0o700)
    source=remote+'/invora/'+sid
    copy_verified(source, destination)
    files=list(destination.glob('*.invora'))
    if not files:raise RuntimeError('No cloud snapshot is available yet; existing files were not removed.')
    for file in files:file.chmod(0o600)
    status={'shopId':sid,'checkedAtUtc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'files':len(files),'latestFile':max(f.name for f in files),'verified':True}
    path=destination/'last-verified.json';path.write_text(json.dumps(status,indent=2)+'\n');path.chmod(0o600)
    print('Encrypted cloud copies verified on disk: '+str(destination))
if __name__=='__main__':
    try:main()
    except Exception as e:raise SystemExit('Local cloud backup needs attention: '+str(e))
