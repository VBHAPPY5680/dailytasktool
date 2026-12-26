#!/usr/bin/env python3
"""Regenerates docs/MAP.md: build blocks + main functions with line numbers (so nobody has to read the 1.2 MB file)."""
import re, os
root = os.path.join(os.path.dirname(__file__), '..')
L = open(os.path.join(root, 'public', 'index.html'), encoding='utf-8').read().split('\n')
out = ['# MAP of public/index.html (auto-generated: python3 tools/map.py)', '', 'Use: `grep -n "function NAME" public/index.html` then `sed -n START,+40p`. Do NOT read the whole file.', '']
out.append('## Build blocks / sections (JS comments)')
for i, l in enumerate(L, 1):
    if re.match(r'\s*/\* =+ .*(BUILD|TOOL|SECTION)', l) or re.match(r'\s*<!-- =+ ', l): out.append(f'- L{i}: {l.strip()[:110]}')
out.append(''); out.append('## <style id=...> blocks')
for i, l in enumerate(L, 1):
    m = re.match(r'\s*<style id="([^"]+)"', l)
    if m: out.append(f'- L{i}: {m.group(1)}')
out.append(''); out.append('## Tool panels (HTML)')
for i, l in enumerate(L, 1):
    m = re.search(r'<div id="(tool\d+|hub\w+|chooser|settingsPanel|accountPanel|adminPanel)"', l)
    if m: out.append(f'- L{i}: #{m.group(1)}')
out.append(''); out.append('## Functions (first 700, by line)')
fn = [(i, m.group(1)) for i, l in enumerate(L, 1) for m in [re.match(r'\s*(?:async\s+)?function\s+([A-Za-z0-9_$]+)', l)] if m]
out.append(', '.join(f'{n}@{i}' for i, n in fn[:700]))
open(os.path.join(root, 'docs', 'MAP.md'), 'w', encoding='utf-8').write('\n'.join(out) + '\n')
print('map written', len(fn), 'functions')
