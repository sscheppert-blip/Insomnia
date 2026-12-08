#!/bin/bash
# Erzeugt dist/Insomnia.zip zum Weitergeben.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh
mkdir -p dist
rm -f dist/Insomnia.zip
xattr -cr build/Insomnia.app
ditto -c -k --norsrc --noextattr --noqtn --keepParent build/Insomnia.app dist/Insomnia.zip
echo "Fertig: dist/Insomnia.zip"
