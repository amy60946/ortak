#!/bin/bash
# Son yedeği internete kapalı, geçici bir yerel PostgreSQL'e döndürür ve sayıları karşılaştırır. Ekrana yalnız sayı çıkar.
BETIK=$(cd "$(dirname "$0")" && pwd); . "$BETIK/ortam.sh"
trap 'pg_ctl -D "$BAG/deneme" -m immediate stop >/dev/null 2>&1; rm -rf "$BAG/deneme"; kasa_kapat' EXIT; kasa_ac
G=$(ls -d "$BAG"/20* | tail -1); D="$BAG/deneme"; rm -rf "$D"
(cd "$G"; shasum -s -a 256 -c ozet.sha256) || dur 'yedek dosyası bozulmuş'
initdb -D "$D" -U postgres -A trust --locale=en_US.UTF-8 -E UTF8 >/dev/null
SOK=$(mktemp -d /tmp/ly.XXXX); pg_ctl -D "$D" -w -l "$D/gunluk" -o "-c listen_addresses='' -k $SOK" start >/dev/null
export PGHOST="$SOK" PGUSER=postgres PGDATABASE=postgres; unset PGPASSWORD PGOPTIONS
# Yedeğin adını andığı bütün roller, şifresiz ve girişsiz
{ printf '%s\n' anon authenticated service_role authenticator supabase_admin supabase_auth_admin supabase_storage_admin dashboard_user
  pg_restore -f - "$G/veritabani.dump" --schema-only | grep -oE '(OWNER TO|FOR ROLE|TO|FROM) "[a-z_]+"' | grep -oE '"[a-z_]+"' | tr -d '"'; } | grep -vE '^(postgres|PUBLIC|public)$' | sort -u |
  while read -r r; do psql -Xq -c "create role \"$r\" nologin" >/dev/null 2>&1 || true; done
psql -Xq -v ON_ERROR_STOP=1 -c 'drop schema public; create schema extensions; create extension pgcrypto schema extensions; create extension "uuid-ossp" schema extensions; alter database postgres set search_path = public, extensions' >/dev/null
# Tetikleyiciler ve yabancı anahtarlar veriden sonra kurulur: kopuk bağ varsa burada hata verir
pg_restore -d postgres "$G/veritabani.dump" 2> "$D/geri.log" || true
psql -XAtq <<<"$SAY" > "$D/sayim.txt"
h=0; diff "$G/sayim.txt" "$D/sayim.txt" >/dev/null && echo "✓ $(wc -l < "$G/sayim.txt" | tr -d ' ') tablonun satır sayısı canlıyla aynı" || { h=1; echo '✗ satır sayısı farklı:'; diff "$G/sayim.txt" "$D/sayim.txt" | head -10; }
n=$(grep -c 'error:' "$D/geri.log" || true); [ "$n" = 0 ] && echo '✓ geri yükleme hatasız' || { h=1; echo "✗ geri yüklemede $n hata:"; grep 'error:' "$D/geri.log" | grep -oE 'ERROR: .{0,110}' | sort | uniq -c | head -12; }
psql -XAtq -v ON_ERROR_STOP=1 -f "$BETIK/../yedek-denemesi/denetle.sql" > "$D/denetim.txt" || h=1
cat "$D/denetim.txt"; ! grep -q '|f$' "$D/denetim.txt" || h=1
[ $h = 0 ] && echo 'GEÇTİ' || { echo 'KALDI'; exit 1; }
