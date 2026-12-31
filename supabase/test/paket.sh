#!/usr/bin/env bash
# supabase/paket/<ad>.sql (birden çok öneriyi tek işlemde kuran dosya) gerçek PostgreSQL'de denenir.
# SQL Editor gibi: bütün metin tek mesajla gider (\gexec), dosya dosya değil.
#   1. boş veritabanı: hata verir, geriye hiçbir şey kalmaz     2. bugünkü şema: geçer, adım adım kurulumla aynı şema
#   3. ikinci kez: geçer, şema aynı                              4. ilk üç adım elle yapılmışken: geçer, şema aynı
#   5. ortasında hata: geriye hiçbir şey kalmaz
# Gerekenler: psql, pg_dump, çalışan sunucu (PGHOST/PGUSER). Paketin bütün dosyaları uygulanmışsa atlanır.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; kok="$here/.."; gec="$(mktemp -d)"
vt() { psql -q -v ON_ERROR_STOP=1 -d postgres -c "drop database if exists $1" -c "create database $1 ${2:+template $2}"; }
dosya() { psql -q -t -o /dev/null -v ON_ERROR_STOP=1 -d "$1" -f "$2" 2>&1 | grep -v NOTICE || true; }
tek() { cat > "$gec/tek.psql" <<P
\\set q \`cat $2\`
select :'q' \\gexec
P
  psql -q -t -v ON_ERROR_STOP=1 -d "$1" -f "$gec/tek.psql" > "$gec/cikti" 2>&1; }
hepsi() { pg_dump -d "$1" --no-owner | grep -vE '^(--|\\(un)?restrict|SELECT pg_catalog.setval)' | md5sum; }                       # şema + veri
sema() { { pg_dump -d "$1" --no-owner --schema-only | grep -vE '^(--|\\(un)?restrict)'; psql -At -d "$1" -c "select key, value from public.app_config order by 1"; } > "$gec/$1.txt"; }
ayni() { [ "$1" = "$2" ] || { echo "HATA: $3"; exit 1; }; echo "  geçti: $3"; }

vt paket_bos; dosya paket_bos "$here/supabase_stub.sql"
vt paket_bugun paket_bos; for f in "$kok"/migrations/*.sql; do dosya paket_bugun "$f"; done
shopt -s nullglob   # bekleyen paket yoksa denenecek bir şey de yok
for liste in "$kok"/paket/*.txt; do
  ad="$(basename "$liste" .txt)"; sql="$kok/paket/$ad.sql"; adlar="$(grep -v '^#' "$liste" | grep .)"
  cp "$sql" "$gec/once.sql"; python3 "$kok/../tools/birlesik_sql.py" "$ad" > /dev/null
  cmp -s "$gec/once.sql" "$sql" || { echo "HATA: $ad.sql eski: python3 tools/birlesik_sql.py $ad"; exit 1; }
  kalan=0; for a in $adlar; do [ -f "$kok/proposed/$a" ] && kalan=$((kalan + 1)); done
  [ "$kalan" -gt 0 ] || { echo "$ad: uygulanmış, atlandı"; continue; }
  echo "$ad ($(wc -c < "$sql") bayt, $kalan öneri)"

  o="$(hepsi paket_bos)"; if tek paket_bos "$sql"; then echo "HATA: boş veritabanında geçmemeliydi"; exit 1; fi
  ayni "$o" "$(hepsi paket_bos)" "boş veritabanı: durdu, geriye bir şey kalmadı ($(grep -m1 ERROR "$gec/cikti" | cut -c1-120))"

  vt paket_adim paket_bugun; for a in $adlar; do f="$kok/proposed/$a"; [ -f "$f" ] || f="$kok/migrations/$a"; dosya paket_adim "$f"; done; sema paket_adim
  vt paket_tek paket_bugun; b=$(date +%s%N); tek paket_tek "$sql" || { cat "$gec/cikti"; exit 1; }; s=$(( ($(date +%s%N) - b) / 1000000 ))
  sema paket_tek; ayni "$(md5sum < "$gec/paket_adim.txt")" "$(md5sum < "$gec/paket_tek.txt")" "bugünkü şema: tek seferde $s ms, adım adım kurulumla aynı"
  grep -q "Tamam" "$gec/cikti" || { echo "HATA: sonuç satırı yok"; exit 1; }
  tek paket_tek "$sql" || { cat "$gec/cikti"; exit 1; }; sema paket_tek
  ayni "$(md5sum < "$gec/paket_adim.txt")" "$(md5sum < "$gec/paket_tek.txt")" "ikinci kez: geçti, şema aynı"

  vt paket_yarim paket_bugun; for a in $(echo "$adlar" | head -3); do f="$kok/proposed/$a"; [ -f "$f" ] || f="$kok/migrations/$a"; dosya paket_yarim "$f"; done
  tek paket_yarim "$sql" || { cat "$gec/cikti"; exit 1; }; sema paket_yarim
  ayni "$(md5sum < "$gec/paket_adim.txt")" "$(md5sum < "$gec/paket_yarim.txt")" "ilk üç adım elle yapılmışken: geçti, şema aynı"

  vt paket_hata paket_bugun; o="$(hepsi paket_hata)"; son="$(grep -n '^-- ==== ' "$sql" | tail -1 | cut -d: -f1)"
  { head -n $((son - 1)) "$sql"; echo "select 1 / 0;"; tail -n +"$son" "$sql"; } > "$gec/bozuk.sql"
  if tek paket_hata "$gec/bozuk.sql"; then echo "HATA: bozuk dosya geçmemeliydi"; exit 1; fi; grep -q "division by zero" "$gec/cikti" || { cat "$gec/cikti"; exit 1; }
  ayni "$o" "$(hepsi paket_hata)" "son adımdan önce hata: hepsi geri alındı"

  dosya paket_bugun "$sql"   # sonraki paket bunun üstüne kurulur (liste adı sırası = kurulum sırası)
done
echo "TAMAM: paketler"
