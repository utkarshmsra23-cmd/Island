#!/bin/bash
set -e
cd "$(dirname "$0")"
bash build.sh
mkdir -p ../dist
rm -f ../dist/Island-macOS.zip
ditto -c -k --sequesterRsrc --keepParent "$HOME/Applications/Island.app" ../dist/Island-macOS.zip
echo "Packaged at: $(cd .. && pwd)/dist/Island-macOS.zip"
