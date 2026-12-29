#!/bin/bash
# al.sh ve dene.sh'in provası: geçici yerel PostgreSQL + göçler + uydurma veri. Canlıya bağlanmaz; bitince hepsini siler.
B=$(cd "$(dirname "$0")" && pwd); T=$(mktemp -d /private/tmp/lp.XXXX)
export YEDEK_KOK="$T/kok" YEDEK_HIZMET="leikki-yedek-prova-$$" YEDEK_PROVA="$T" YEDEK_PROVA_DOSYA="$T/dosya"
. "$B/ortam.sh"
trap 'pg_ctl -D "$T/v" -m immediate stop >/dev/null 2>&1; kasa_kapat; security delete-generic-password -s "$YEDEK_HIZMET" >/dev/null 2>&1; mount | grep -q " on $BAG " || rm -rf "$T"' EXIT
initdb -D "$T/v" -U postgres -A trust --locale=en_US.UTF-8 -E UTF8 >/dev/null; pg_ctl -D "$T/v" -w -l "$T/g" -o "-c listen_addresses='' -k $T" start >/dev/null
q() { PGHOST="$T" psql -XAtq -U postgres -d postgres -v ON_ERROR_STOP=1 "$@"; }
q -f "$B/../../supabase/test/supabase_stub.sql" >/dev/null 2>"$T/e" || { cat "$T/e"; exit 1; }
for f in "$B"/../../supabase/migrations/*.sql "$B"/../../supabase/proposed/*.sql; do q -f "$f" >/dev/null 2>"$T/e" || { echo "$f"; grep ERROR "$T/e" | head -3; exit 1; }; done
q -f "$B/../yedek-denemesi/uydurma.sql" >/dev/null
q -c "create schema if not exists cron; create table if not exists cron.job (jobid bigint, jobname text, schedule text, command text, active boolean)" >/dev/null 2>&1
q -c "alter table storage.objects add column if not exists metadata jsonb; insert into storage.objects (bucket_id, name) values ('mail','a/b.jpg') on conflict do nothing; update storage.objects set metadata = '{\"size\":6}'" >/dev/null
q -F / -c "select bucket_id, name from storage.objects" | while read -r y; do mkdir -p "$T/dosya/$(dirname "$y")"; printf 'deneme' > "$T/dosya/$y"; done
echo '— yedek'; bash "$B/al.sh"
echo '— geri dönme'; bash "$B/dene.sh"
echo '— bozuk yedek yakalanıyor mu'; kasa_ac; G=$(ls -d "$BAG"/20* | tail -1); sed -i '' '1s/$/9/' "$G/sayim.txt"; kasa_kapat
if bash "$B/dene.sh" >/dev/null 2>&1; then echo 'KALDI: bozuk yedek geçti'; exit 1; else echo '✓ yakalandı'; fi
echo 'PROVA GEÇTİ'
