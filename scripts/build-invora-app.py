#!/usr/bin/env python3
"""Build the current Firebase Invora client, never the retired Expo app."""
import argparse,os,shutil,subprocess,re,hashlib,json
from pathlib import Path
root=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('target',choices=['android','web','all']);args=p.parse_args()
candidate=os.environ.get('INVORA_FLUTTER') or shutil.which('flutter')
if not candidate:raise SystemExit('Install the Flutter SDK matching invora-app/pubspec.yaml, or set INVORA_FLUTTER to its executable path.')
def flutter(*command):subprocess.run([candidate,*command],cwd=root/'invora-app',check=True)
if args.target in ('web','all'):
    if not (root/'invora-app/tooling/node_modules/tesseract.js/package.json').exists():
        subprocess.run(['npm','ci'],cwd=root/'invora-app/tooling',check=True)
    subprocess.run(['node',str(root/'scripts/bundle-invora-ocr.mjs')],cwd=root,check=True)
flutter('pub','get','--enforce-lockfile')
flutter('analyze','--no-pub');flutter('test','--no-pub')
out=root/'artifacts/mobile-release';out.mkdir(parents=True,exist_ok=True)
if args.target in ('android','all'):
    flutter('build','apk','--release','--no-pub')
    version=re.search(r'^version:\s*(\S+)',(root/'invora-app/pubspec.yaml').read_text(),re.M).group(1)
    target=out/f'Invora-Android-{version.split("+")[0]}.apk';shutil.copy2(root/'invora-app/build/app/outputs/flutter-apk/app-release.apk',target)
    digest=hashlib.sha256(target.read_bytes()).hexdigest();target.with_suffix('.apk.sha256').write_text(f'{digest}  {target.name}\n')
    (out/'release.json').write_text(json.dumps({'version':version,'apk':target.name,'sha256':digest,'backend':'Firebase','source':'invora-app'},indent=2)+'\n')
    print('Signed Invora APK:',target)
if args.target in ('web','all'):
    flutter('build','web','--release','--no-pub','--web-content-hash');print('Invora web build:',root/'invora-app/build/web')
