#!/usr/bin/env bash
# Aynı anda gelen iki istek: birinci bağlantı işlemi açık tutarken ikincisi aynı şeyi ister; yalnız biri kazanmalı.
# run.sh'in bıraktığı ${prefix}_test_session_races veritabanını kullanır (gerçek PostgreSQL gerekir; tek bağlantılı yerel koşucuda atlanır).
set -euo pipefail
db="${ORTAK_DB_PREFIX:-ortak}_test_session_races"
q() { psql -qAt -v ON_ERROR_STOP=1 -d "$db" "$@"; }
kim() { echo "select tst.as_user('00000000-0000-0000-0000-0000000000$1'); set role authenticated;"; }
# yaris <ad> <1. kişi> <1. komut> <2. kişi> <2. komut> <sayım sorgusu> <beklenen>
yaris() {
  (echo "$(kim "$2") begin; $3; select pg_sleep(1.5); commit;" | q >/dev/null 2>&1) & local p=$!
  sleep 0.6
  echo "$(kim "$4") $5;" | q >/dev/null 2>&1 || true
  wait "$p" || { echo "HATA: $1: birinci istek de olmadı"; exit 1; }
  local n; n="$(q -c "$6")"
  [ "$n" = "$7" ] || { echo "HATA: $1: beklenen $7, bulunan $n"; exit 1; }
  echo "eş zamanlı: $1"
}
slot="(select v::timestamptz from tst.kv where k = 'slot')"
yaris 'aynı saat iki aileye verilmez' 02 "select public.family_book_slot(tst.u(22), $slot)" 03 "select public.family_book_slot(tst.u(23), $slot)" \
  "select count(*) from public.clinic_sessions where status = 'planned'" 1
yaris 'Güneş Taşı bir kez harcanır' 02 "select public.give_reward(tst.u(12), tst.u(30))" 02 "select public.give_reward(tst.u(12), tst.u(30))" \
  "select public.stone_balance(tst.u(12))" 3
yaris 'teklifin ikinci yanıtı birincisini ezmez' 02 "select public.family_offer_respond(tst.u(40), true)" 02 "select public.family_offer_respond(tst.u(40), false)" \
  "select status from public.clinic_sessions where id = tst.u(40)" planned
echo "TAMAM: eş zamanlı istek denemeleri geçti"
