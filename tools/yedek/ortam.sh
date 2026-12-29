# Ortak ayarlar. Yedek git'in ve iCloud'un dışında, şifreli disk görüntüsünde durur; şifresi rastgeledir ve Mac'in Anahtar Zinciri'ndedir.
set -euo pipefail; umask 077
ARAC="$HOME/MoyoYedek/arac"; KOK="${YEDEK_KOK:-$HOME/MoyoYedek}"; KASA="$KOK/leikki.sparsebundle"; BAG="$KOK/acik"; REF=uhelhxqgpcjemadhsifx
PG="$ARAC/pgsql/bin"; CLI="$ARAC/cli/node_modules/.bin/supabase"; HIZMET="${YEDEK_HIZMET:-leikki-yedek}"
export PATH="$PG:/usr/local/bin:$PATH" SUPABASE_TELEMETRY_DISABLED=1
dur() { echo "DURDU: $*" >&2; exit 1; }
sifre() { security find-generic-password -s "$HIZMET" -w 2>/dev/null; }
kasa_ac() {
  mkdir -p "$KOK"; fdesetup status | grep -q 'is On' || dur 'FileVault kapalı'
  if [ ! -e "$KASA" ]; then
    # Şifre komut satırında görünmesin diye security -i ile yazılır
    printf 'add-generic-password -a yedek -s %s -w %s\n' "$HIZMET" "$(openssl rand -hex 32)" | security -i >/dev/null
    sifre | tr -d '\n' | hdiutil create -size 20g -type SPARSEBUNDLE -fs APFS -volname LeikkiYedek -encryption AES-256 -stdinpass "$KASA" >/dev/null
  fi
  mount | grep -q " on $BAG " || sifre | tr -d '\n' | hdiutil attach "$KASA" -stdinpass -nobrowse -mountpoint "$BAG" >/dev/null
}
kasa_kapat() { mount | grep -q " on $BAG " && hdiutil detach "$BAG" >/dev/null || true; }
SAY="select format('select %L, count(*) from %I.%I', n.nspname||'.'||c.relname, n.nspname, c.relname) from pg_class c join pg_namespace n on n.oid=c.relnamespace where c.relkind='r' and n.nspname in ('public','auth','storage') order by 1 \\gexec"
