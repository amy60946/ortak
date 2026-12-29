#!/usr/bin/env python3
"""Edge Function'ı tek dosyaya birleştirir (Supabase panelindeki editörde ikinci dosya eklenemiyor, 11 Kasım 2026).

Kullanım: python3 tools/tek_dosya.py billing-webhook
Kaynak: supabase/functions/<ad>/index.ts + yanındaki (./state.ts) ya da başka işlevdeki (../billing-webhook/mail.ts) dosyalar → supabase/functions/_tek-dosya/<ad>.ts
Kural: index.ts'teki her `import … from './<dosya>.ts'` ve `'../<işlev>/<dosya>.ts'` satırının yerine o dosyanın içeriği, `export` sözcükleri
çıkarılarak girer. Çıktı elle düzenlenmez.
"""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent.parent / 'supabase' / 'functions'
name = sys.argv[1] if len(sys.argv) > 1 else 'billing-webhook'
src = root / name
index = (src / 'index.ts').read_text().splitlines()
LOCAL = re.compile(r"^import .* from '(?:\./|(?=\.\./))((?:\.\./[\w-]+/)?\w+\.ts)';$")
parts = [m[1] for m in map(LOCAL.match, index) if m]
if not parts:
    sys.exit('index.ts içinde yerel import bekleniyordu')

head = [
    '// ÜRETİLDİ — elle düzenlenmez. Kaynak: supabase/functions/%s/index.ts + %s (tek dosyada birleşik).' % (name, ' + '.join(parts)),
    '// Neden: Supabase panelindeki editörde ikinci dosya eklemek hata verdi (11 Kasım 2026); bu dosya tek başına yapıştırılır.',
    '// Kaynak değişirse yeniden üretilir (python3 tools/tek_dosya.py %s); iki sürümün derlenmiş çıktısı aynı olmalıdır.' % name,
]
body = []
for line in index:
    m = LOCAL.match(line)
    if m:
        body += [f'// ---- {m[1]} (birleşik) ----']
        for l in (src / m[1]).read_text().splitlines():
            n = LOCAL.match(l)   # eklenen dosyanın kendi yerel import'u: o dosya da index.ts'te varsa satır düşer
            if n and n[1] not in parts:
                sys.exit(f'{m[1]} → {n[1]} index.ts içinde de import edilmeli')
            if not n:
                body.append(re.sub(r'^export ', '', l))
        body += ['// ---- index.ts devamı ----']
    else:
        body.append(line)
out = head + body
(root / '_tek-dosya' / f'{name}.ts').write_text('\n'.join(out) + '\n')
print(f'yazıldı: supabase/functions/_tek-dosya/{name}.ts ({len(out)} satır)')
