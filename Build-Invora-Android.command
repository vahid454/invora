#!/bin/zsh
set -e
cd "${0:A:h}"
python3 scripts/build-invora-app.py android
