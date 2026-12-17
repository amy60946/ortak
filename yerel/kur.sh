#!/usr/bin/env bash
# Moyo pencerelerini yerel bilgisayarda kurar ya da günceller (Mac / Linux).
# Kullanım: Moyo klasöründe Terminal açıp
#   curl -fsSL https://raw.githubusercontent.com/amy60946/ortak/main/yerel/kur.sh | bash
# Yeniden çalıştırmak güvenlidir: var olan depolara dokunmaz, yalnız eksikleri indirir.
set -u
KOK="$(pwd)"
command -v git >/dev/null || { echo "HATA: git kurulu değil (yerel/README.md adım 2)"; exit 1; }

# pencere klasörü : depolar (ilk depolar yazılır, kalanlar yalnız okunur; ayrıntı her klasörün CLAUDE.md'sinde)
PENCERELER="
Koordinator:ortak admin-panel parent-app clinic-app game-app
Moyo-Ebeveyn:parent-app ortak
Moyo-Mercek:clinic-app ortak
Moyo-Oyun:game-app ortak
Marketing:ortak marketing
Oyun-Seslendirme:ortak marketing game-app
"
echo "$PENCERELER" | while IFS=: read -r pencere depolar; do
  [ -z "$pencere" ] && continue
  echo "== $pencere"
  mkdir -p "$KOK/$pencere"
  for d in $depolar; do
    if [ -d "$KOK/$pencere/$d/.git" ]; then
      echo "   $d zaten var (dokunulmadı)"
    else
      echo "   $d indiriliyor"
      git clone -q --filter=blob:none "https://github.com/amy60946/$d.git" "$KOK/$pencere/$d" \
        || { echo "   HATA: $d indirilemedi (GitHub girişi: yerel/README.md adım 3)"; }
    fi
  done
  if [ -f "$KOK/$pencere/ortak/yerel/pencere/$pencere.md" ]; then
    cp "$KOK/$pencere/ortak/yerel/pencere/$pencere.md" "$KOK/$pencere/CLAUDE.md"
  fi
done
echo
echo "Bitti. Klasörler: $KOK"
ls -1 "$KOK"
