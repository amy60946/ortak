#!/usr/bin/env python3
"""supabase/paket/<ad>.txt içindeki SQL dosyalarını sırayla, tek işlemde çalışan tek dosyada birleştirir: supabase/paket/<ad>.sql

Bir satır hata verirse hiçbir şey kalmaz (begin ... commit). Dosyalar olduğu gibi alınır; içinde kendi işlemini açan
ya da işlem içinde çalışamayan komut varsa üretim durur. Kullanım: python3 tools/birlesik_sql.py analiz
"""
import re
import sys
from pathlib import Path

KOK = Path(__file__).resolve().parent.parent / 'supabase'
YASAK = re.compile(r'^\s*(begin|commit|rollback|start\s+transaction|vacuum)\b[^;\n]*;|\bconcurrently\b|^\\', re.I | re.M)


def govdesiz(sql):
    """$$ ... $$ gövdelerini ve satır yorumlarını atar; yasak komut yalnız dışarıda aranır."""
    sql = re.sub(r'(\$[a-z_]*\$).*?\1', "''", sql, flags=re.S | re.I)
    return re.sub(r'--[^\n]*', '', sql)


def uret(ad):
    adlar = [s.strip() for s in (KOK / 'paket' / f'{ad}.txt').read_text().splitlines() if s.strip() and not s.startswith('#')]
    parca = [f'-- {ad}: {len(adlar)} dosya, tek işlem. ÜRETİLEN DOSYA, elle değiştirilmez (tools/birlesik_sql.py).\n'
             '-- Bir yerde hata çıkarsa hiçbiri uygulanmaz. Tekrar çalıştırılabilir.\n'
             "begin;\nset local lock_timeout = '15s';   -- meşgul tabloda uzun beklemez, hata verip geri alır\n"]
    for n, a in enumerate(adlar, 1):
        yol = next((KOK / d / a for d in ('proposed', 'migrations') if (KOK / d / a).exists()), None)
        if yol is None:
            sys.exit(f'bulunamadı: {a}')
        sql = yol.read_text()
        bul = YASAK.search(govdesiz(sql))
        if bul:
            sys.exit(f'{a}: tek işlemde çalışamaz: {bul[0].strip()[:60]}')
        parca.append(f'\n-- ==== {n}/{len(adlar)} {a} ====\n{sql.rstrip()}\n')
    parca.append(f"\ncommit;\nselect 'Tamam: {len(adlar)} dosyanın hepsi uygulandı' as sonuc;\n")
    return ''.join(parca)


if __name__ == '__main__':
    for ad in sys.argv[1:]:
        metin = uret(ad)
        (KOK / 'paket' / f'{ad}.sql').write_text(metin)
        print(ad, len(metin.encode()), 'bayt')
