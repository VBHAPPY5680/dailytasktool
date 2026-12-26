#!/usr/bin/env bash
# usage: tools/release.sh "commit message"   -> bump build + sw cache, check, commit, push (GitHub Pages deploys itself)
set -e
cd "$(dirname "$0")/.."
B=$(grep -o 'name="app-build" content="[0-9]*"' public/index.html | grep -o '[0-9]*')
N=$((B+1))
sed -i "s/name=\"app-build\" content=\"$B\"/name=\"app-build\" content=\"$N\"/" public/index.html
V=$(grep -o "const VER = 'v[0-9]*'" public/sw.js | grep -o '[0-9]*'); sed -i "s/const VER = 'v$V'/const VER = 'v$((V+1))'/" public/sw.js
python3 tools/check.py
python3 tools/map.py
git add -A
git -c user.name="Claude" -c user.email="noreply@anthropic.com" commit -q -m "Build $N: $1"
git push origin main
echo "pushed build $N"
