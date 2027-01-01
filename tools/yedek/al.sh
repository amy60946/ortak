#!/bin/bash
# Canlıdan elle yedek: veritabanı (public + auth + storage kayıtları), zamanlı işler, dosyalar. Yalnız okur.
# Önce Oguz tarayıcıda izin verir: ~/MoyoYedek/arac/cli/node_modules/.bin/supabase login
. "$(dirname "$0")/ortam.sh"
[ -x "$PG/pg_dump" ] && [ -x "$CLI" ] || dur 'araçlar kurulu değil (yerel/elle-yedek.md 1)'
trap kasa_kapat EXIT; kasa_ac
G="$BAG/$(date +%Y%m%d-%H%M)"; mkdir "$G"; mkdir "$G/dosyalar"; mkdir -p "$KOK/is"; cd "$KOK/is"
if [ -n "${YEDEK_PROVA:-}" ]; then   # prova.sh: uydurma verili yerel sunucu; canlıya bağlanılmaz
  export PGHOST="$YEDEK_PROVA" PGUSER=postgres PGDATABASE=postgres; SSL=disable
else
  SSL=require
  # CLI geçici bir veritabanı girişi açar; bilgisi yalnız bu sürecin belleğinde kalır, ekrana ve diske yazılmaz
  eval "$("$CLI" db dump --remote="$REF" --dry-run 2>/dev/null </dev/null | grep -E '^export PG(HOST|PORT|USER|PASSWORD|DATABASE)=')"
  [ -n "${PGPASSWORD:-}" ] || dur 'Supabase girişi yok ya da geçici veritabanı girişi alınamadı'
fi
export PGSSLMODE=$SSL PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=0'
psql -XAtq -v ON_ERROR_STOP=1 -c 'set role postgres' -c 'show server_version' > "$G/surum.txt"
psql -XAtq -v ON_ERROR_STOP=1 -c 'set role postgres' -f - <<<"$SAY" > "$G/sayim-once.txt"
pg_dump --role=postgres -Fc --quote-all-identifiers -n public -n auth -n storage -f "$G/veritabani.dump" 2> "$G/pg_dump.log" || dur "veritabanı yedeği alınamadı ($G/pg_dump.log)"
psql -XAtq -v ON_ERROR_STOP=1 -c 'set role postgres' -f - <<<"$SAY" > "$G/sayim.txt"
psql -XAtq -v ON_ERROR_STOP=1 -c 'set role postgres' -c "select json_agg(j) from (select jobname, schedule, command, active from cron.job) j" > "$G/zamanli-isler.json"
psql -XAtq -v ON_ERROR_STOP=1 -c 'set role postgres' -c "select extname||' '||extversion from pg_extension order by 1" > "$G/eklentiler.txt"
psql -XAtq -v ON_ERROR_STOP=1 -c 'set role postgres' -F $'\t' -c "select bucket_id, count(*), coalesce(sum((metadata->>'size')::bigint),0) from storage.objects group by 1 order by 1" > "$G/dosya-listesi.txt"
psql -XAtq -v ON_ERROR_STOP=1 -c 'set role postgres' -c "select id from storage.buckets order by 1" | while read -r k; do
  grep -q "^$k"$'\t' "$G/dosya-listesi.txt" || continue
  if [ -n "${YEDEK_PROVA:-}" ]; then cp -R "$YEDEK_PROVA_DOSYA/$k" "$G/dosyalar/$k"; continue; fi
  "$CLI" storage cp -r "ss:///$k/" "$G/dosyalar/$k" --remote="$REF" --experimental </dev/null >/dev/null 2> "$G/dosya-$k.log" || dur "dosyalar indirilemedi: $k"
done
unset PGPASSWORD
beklenen=$(awk -F'\t' '{a+=$2;b+=$3} END{printf "%d %d",a,b}' "$G/dosya-listesi.txt")
inen=$(find "$G/dosyalar" -type f -exec stat -f %z {} + | awk '{a++;b+=$1} END{printf "%d %d",a,b}')
[ "$beklenen" = "$inen" ] || dur "dosya sayısı ya da boyutu tutmuyor (canlı: $beklenen, inen: $inen)"
(cd "$G"; find . -type f ! -name ozet.sha256 -exec shasum -a 256 {} + > ozet.sha256)
echo "YEDEK ALINDI: $(basename "$G") · tablo $(wc -l < "$G/sayim.txt" | tr -d ' ') · satır $(awk -F'|' '{a+=$2} END{print a+0}' "$G/sayim.txt") · dosya $inen bayt"
cmp -s "$G/sayim-once.txt" "$G/sayim.txt" || echo 'NOT: yedek sırasında kayıt değişti (bakım kapalı mıydı?)'
