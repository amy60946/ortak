#!/bin/bash
# Bütün SQL testleri Mac'te, PostgreSQL kurmadan. Kullanım: bash tools/yerel-sql/calistir.sh [test_adi.sql ...]
cd "$(dirname "$0")" || exit 1
[ -d node_modules ] || npm install --silent --no-audit --no-fund || exit 1
node kur.mjs || exit 1
rm -rf kapsam
if [ $# -gt 0 ]; then for t in "$@"; do echo "../../supabase/test/$t"; done; else ls ../../supabase/test/test_*.sql; fi | xargs -P 4 -n 1 node psql.mjs | tee sonuc.txt | grep -v ^gecti
echo "geçti: $(grep -c ^gecti sonuc.txt) · kaldı: $(grep -c ^KALDI sonuc.txt)"
! grep -q ^KALDI sonuc.txt
