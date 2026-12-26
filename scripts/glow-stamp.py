#!/usr/bin/env python3
"""بصمة ملفات Glow: يكتب ?v=<بصمة المحتوى> في روابط السكربتات، ليأخذها المتصفح من المحفوظ فورًا.
يُشغَّل بعد أي تعديل على ملفات apps/glow/*.js وقبل النشر. و --check يفشل إن كانت البصمات قديمة."""
import re, sys, hashlib, pathlib
D = pathlib.Path(__file__).resolve().parent.parent / 'apps/glow'
old = []
for n in ('index.html', 'admin.html', 'confirm.html', 'receipt.html', 'consent.html', 'pay.html', 'link.html'):
    p = D / n; s = p.read_bytes().decode()
    def f(m): return f'<script src="{m[1]}?v={hashlib.sha256((D / m[1]).read_bytes()).hexdigest()[:8]}"'
    t = re.sub(r'<script src="([\w-]+\.js)(?:\?v=\w+)?"', f, s)
    if t != s: old.append(n); '--check' in sys.argv or p.write_bytes(t.encode())
print('stamped' if '--check' not in sys.argv else 'stale', old)
sys.exit(bool(old) and '--check' in sys.argv)
