# SQL testleri Mac'te (PostgreSQL kurmadan)

`bash tools/yerel-sql/calistir.sh` bütün `supabase/test/test_*.sql` dosyalarını yaklaşık iki dakikada çalıştırır; tek test için adını ekle: `… calistir.sh test_sessions.sql`.

- `kur.mjs`: canlıyı taklit eden temel + göçler + öneriler (iki kez) → `sema.tar`. SQL değişince `calistir.sh` kendisi yeniden kurar.
- `psql.mjs`: test dosyasını temiz bir kopyada çalıştırır (psql'in `\set`, `\gset`, `\ir` komutlarını tanır), sonra `after_each_isolation.sql` ile yalıtım denetimini yapar. `V=1` ayrıntılı çıktı verir.
- Motor [PGlite](https://pglite.dev) (PostgreSQL'in tarayıcı derlemesi, tek bağlantı). İki bağlantı isteyen `supabase/test/es_zamanli.sh` burada çalışmaz; o yalnız GitHub'daki denetimde koşar.
- Araç yalnız deneme verisiyle çalışır, canlı veritabanına bağlanmaz.
