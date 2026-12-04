#!/bin/zsh
cd "${0:A:h}"
python3 scripts/phone-access.py setup
echo ""
read -k 1 '?Press any key to close this window…'
