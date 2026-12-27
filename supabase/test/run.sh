#!/usr/bin/env bash
# Ortak şemanın tamamını yerel PostgreSQL'de dener. Her test dosyası kendi temiz veritabanında koşar:
# uygulanmış göçler + öneriler (her öneri iki kez: tekrar çalıştırmak zarar vermemeli) + test.
# Şema bir kez kurulur (şablon), her test onun el değmemiş kopyasını alır; testler birbirinin verisini görmez.
# Gerekenler: psql ve çalışan bir sunucu (PGHOST/PGPORT/PGUSER).
set -euo pipefail
shopt -s nullglob   # proposed/ boş olabilir
here="$(cd "$(dirname "$0")" && pwd)"
export ORTAK_TEST_DIR="$here"   # test_items_catalog.sql yandaki game-app/items.json'ı buradan bulur (GAME_ITEMS_JSON ile değiştirilebilir)
prefix="${ORTAK_DB_PREFIX:-ortak}"
sablon="${prefix}_sablon"
run() { psql -q -t -o /dev/null -v ON_ERROR_STOP=1 -d "$1" -f "$2"; }

psql -q -v ON_ERROR_STOP=1 -d postgres -c "drop database if exists $sablon" -c "create database $sablon"
run "$sablon" "$here/supabase_stub.sql"
for f in "$here"/../migrations/*.sql; do run "$sablon" "$f"; done
for f in "$here"/../proposed/*.sql; do run "$sablon" "$f"; run "$sablon" "$f"; done
echo "şema kuruldu: ${SECONDS} sn"

n=0
for t in "$here"/test_*.sql; do
  bas=$SECONDS
  db="${prefix}_$(basename "$t" .sql)"
  psql -q -v ON_ERROR_STOP=1 -d postgres -c "drop database if exists $db" -c "create database $db template $sablon"
  run "$db" "$t"
  run "$db" "$here/after_each_isolation.sql"   # yabancı hesap hiçbir tabloda başkasının satırını görmez
  n=$((n + 1))
  echo "geçti: $(basename "$t") ($((SECONDS - bas)) sn)"
done
bash "$here/es_zamanli.sh"   # iki ayrı bağlantıyla aynı anda gelen istekler
python3 "$here/../../tools/veri_envanteri_kontrol.py"   # her tablo kişisel veri envanterinde (hukuk/46)
echo "TAMAM: $n testin hepsi geçti (${SECONDS} sn)"
