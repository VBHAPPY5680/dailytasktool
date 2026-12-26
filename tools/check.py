#!/usr/bin/env python3
"""Quick integrity check of public/index.html: JS syntax, duplicate ids, div balance."""
import re, subprocess, sys, tempfile, os
p = os.path.join(os.path.dirname(__file__), '..', 'public', 'index.html')
s = open(p, encoding='utf-8').read()
ok = True
scripts = [m.group(2) for m in re.finditer(r'<script((?:(?!src)[^>])*)>(.*?)</script>', s, re.S) if not re.search(r'type="(?!module|text/javascript)', m.group(1))]
for i, js in enumerate(scripts):
    with tempfile.NamedTemporaryFile('w', suffix='.js', delete=False) as f: f.write(js); n = f.name
    r = subprocess.run(['node', '--check', n], capture_output=True, text=True); os.unlink(n)
    if r.returncode: ok = False; print('JS syntax error in script', i, r.stderr[:400])
body = re.sub(r'<script.*?</script>', '', s, flags=re.S)
ids = re.findall(r'\sid="([^"]+)"', body); dup = sorted({x for x in ids if ids.count(x) > 1})
if dup: ok = False; print('duplicate ids:', dup[:20])
o, c = len(re.findall(r'<div\b', body)), len(re.findall(r'</div>', body))
if o != c: ok = False; print('div mismatch', o, c)
m = re.search(r'name="app-build" content="(\d+)"', s); print('build', m.group(1) if m else '?', '| scripts', len(scripts), '| ids', len(ids), '| divs', o)
print('OK' if ok else 'PROBLEMS'); sys.exit(0 if ok else 1)
