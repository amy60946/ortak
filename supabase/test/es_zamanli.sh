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
  "select count(*) from public.clinic_sessions where status = 'planned' and starts_at = $slot" 1
yaris 'Güneş Taşı bir kez harcanır' 02 "select public.give_reward(tst.u(12), tst.u(30))" 02 "select public.give_reward(tst.u(12), tst.u(30))" \
  "select public.stone_balance(tst.u(12))" 3
yaris 'teklifin ikinci yanıtı birincisini ezmez' 02 "select public.family_offer_respond(tst.u(40), true)" 02 "select public.family_offer_respond(tst.u(40), false)" \
  "select status from public.clinic_sessions where id = tst.u(40)" planned
yaris 'iki ebeveyn aynı anda ayrılınca çocuklar silinmez' 04 "select public.join_family('AAAAA6')" 05 "select public.join_family('AAAAA7')" \
  "select count(*) from public.children where id = tst.u(14)" 1
yaris 'iki ebeveyn aynı anda hesabını silince aile kaydı kalmaz' 08 "reset role; select public.account_delete_of(tst.u(8))" 09 "reset role; select public.account_delete_of(tst.u(9))" \
  "select count(*) from public.children where id = tst.u(18)" 0
yaris '"olmadı" işaretinden sonra gelen kayıt işareti kaldırır' 02 "select public.family_behavior_none(tst.u(22), tst.u(60))" 02 "select public.family_incident_report(tst.u(22), tst.u(60), p_count => 1)" \
  "select (select count(*) from public.behavior_none_days where behavior_id = tst.u(60)) || '/' || (select count(*) from public.behavior_incidents where behavior_id = tst.u(60))" 0/1
yaris 'kayıt varken "olmadı" denemez' 02 "select public.family_incident_report(tst.u(22), tst.u(61), p_count => 1)" 02 "select public.family_behavior_none(tst.u(22), tst.u(61))" \
  "select (select count(*) from public.behavior_none_days where behavior_id = tst.u(61)) || '/' || (select count(*) from public.behavior_incidents where behavior_id = tst.u(61))" 0/1
yaris 'uzmanın yanıtı geri çekmeyle ezilmez' 01 "select public.clinic_session_request_answer(tst.u(42), 'keep')" 03 "select public.family_session_change_withdraw(tst.u(42))" \
  "select status from public.clinic_session_requests where id = tst.u(42)" kept
yaris 'paylaşım biterken randevu alınmaz' 03 "select public.revoke_clinic_link(tst.u(23))" 03 "select public.family_book_slot(tst.u(23), (select v::timestamptz from tst.kv where k = 'slot2'))" \
  "select count(*) from public.clinic_sessions where link_id = tst.u(23) and starts_at = (select v::timestamptz from tst.kv where k = 'slot2')" 0
q -c "insert into public.code_attempts (user_id) select tst.u(2) from generate_series(1, 9)" >/dev/null
yaris 'hatalı kod sınırı aynı anda gelen isteklerle aşılmaz' 02 "select public.join_family('ZZZZZ1')" 02 "select public.join_family('ZZZZZ2')" \
  "select count(*) from public.code_attempts where user_id = tst.u(2)" 10
echo "TAMAM: eş zamanlı istek denemeleri geçti"
