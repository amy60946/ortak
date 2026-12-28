// Yedekten dönme provası: yalnız bu bilgisayarda, uydurma veriyle, internetsiz. Kullanım: npm i && node dene.mjs
// Supabase'in önerdiği yolun aynısı: boş şema + veri (COPY), yükleme sırasında tetikleyiciler kapalı, sonra denetim.
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
const D = fileURLToPath(new URL('.', import.meta.url)), R = D + '../../supabase/';
const lib = fs.existsSync(D + 'node_modules/@electric-sql/pglite') ? '' : D + '../yerel-sql/node_modules/';
const { PGlite } = await import(lib ? lib + '@electric-sql/pglite/dist/index.js' : '@electric-sql/pglite');
const { pgcrypto } = await import(lib ? lib + '@electric-sql/pglite/dist/contrib/pgcrypto.js' : '@electric-sql/pglite/contrib/pgcrypto');
const t0 = Date.now(), sn = () => ((Date.now() - t0) / 1000).toFixed(1) + ' sn';
let hata = 0;
const bak = (ok, ad, ek = '') => { console.log(ok ? '✓' : '✗', ad, ek); if (!ok) hata++; };
const oku = (f) => fs.readFileSync(f, 'utf8').replace(/^\\set .*$/gm, '');
const bos = async () => {
  const db = new PGlite({ extensions: { pgcrypto } });
  await db.exec(oku(R + 'test/supabase_stub.sql'));
  for (const k of ['migrations', 'proposed']) for (const f of fs.readdirSync(R + k).filter((x) => x.endsWith('.sql')).sort()) await db.exec(oku(R + k + '/' + f));
  return db;
};
const tablolar = async (db) => (await db.query(`select n.nspname || '.' || quote_ident(c.relname) as t from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where c.relkind = 'r' and n.nspname in ('public', 'auth', 'storage') order by 1`)).rows.map((r) => r.t);
const ozet = async (db, t) => (await db.query(`select count(*)::int as n, coalesce(md5(string_agg(x::text, '|' order by x::text)), '') as m from ${t} x`)).rows[0];
const denetle = async (db) => (await db.exec(oku(D + 'denetle.sql'))).at(-1).rows;

// 1) canlı yerine geçen veritabanı ve yedeği
const canli = await bos();
await canli.exec(oku(D + 'uydurma.sql'));
const yedek = new Map(), once = new Map();
for (const t of await tablolar(canli)) {
  once.set(t, await ozet(canli, t));
  const b = (await canli.query(`copy ${t} to '/dev/blob'`)).blob ?? new Blob([]);   // boş tabloda dosya oluşmaz
  if (once.get(t).n && !b.size) throw new Error(`${t} yedeğe yazılamadı`);
  yedek.set(t, b);
}
const sayac = (await canli.query(`select schemaname || '.' || quote_ident(sequencename) as s, last_value as v from pg_sequences where schemaname = 'public' and last_value is not null`)).rows;
const satir = [...once.values()].reduce((a, x) => a + x.n, 0);
console.log(`yedek alındı: ${yedek.size} tablo, ${satir} satır (${sn()})`);

// 2) yedekten sonra: bir aile hesabını siler, başka aile yeni kayıt girer; sonra "felaket"
await canli.query(`select public.account_delete_of('00000000-0000-0000-0000-0000000000a3')`);
await canli.exec(`insert into public.abc_events (family_id, child_id, antecedent, behavior, consequence) select family_id, id, 'geç', 'geç', 'geç' from public.children where name = 'Çocuk 1'`);
const liste = (await canli.query('select public.deleted_ledger_export() as j')).rows[0].j;
await canli.close();

// 3) boş kopyaya dönüş
const don = async (veri) => {
  const db = await bos();
  await db.exec(`set session_replication_role = replica; truncate ${[...veri.keys()].join(', ')};`);
  for (const [t, b] of veri) if (b.size) await db.query(`copy ${t} from '/dev/blob'`, [], { blob: b });
  for (const { s, v } of sayac) await db.query('select setval($1::regclass, $2)', [s, v]);
  await db.exec('set session_replication_role = origin;');
  return db;
};
const t1 = Date.now(), kopya = await don(yedek);
console.log(`kopya kuruldu: ${((Date.now() - t1) / 1000).toFixed(1)} sn`);
const farkli = [];
for (const [t, o] of once) { const s = await ozet(kopya, t); if (s.n !== o.n || s.m !== o.m) farkli.push(t); }
bak(!farkli.length, 'her tablo yedekle bire bir aynı', farkli.join(', '));
for (const r of await denetle(kopya)) bak(r.tamam, r.kontrol, r.sonuc);

// 4) kurallar kopyada da çalışıyor mu: uzman yalnız bağlı çocukları, aile yalnız kendini görür
const gor = async (kim, sql) => { await kopya.exec(`set role authenticated; select set_config('request.jwt.claim.sub', '${kim}', false);`); const x = (await kopya.query(sql)).rows[0].n; await kopya.exec('reset role;'); return x; };
bak(await gor('00000000-0000-0000-0000-0000000000d1', 'select count(*)::int as n from public.clinic_clients()') === 2, 'uzman yalnız iki danışanını görür');
bak(await gor('00000000-0000-0000-0000-0000000000a1', 'select count(*)::int as n from public.children') === 1, 'aile yalnız kendi çocuğunu görür');

// 5) yedekten sonra silinen hesap geri gelmiş olmalı; liste onu yeniden siler, kalanlara dokunmaz
const var_ = async (s) => (await kopya.query(`select exists (${s}) as v`)).rows[0].v;
bak(await var_(`select 1 from public.children where name = 'Çocuk 3'`), 'silinen aile yedekle birlikte geri geldi (beklenen)');
await kopya.query('select public.deleted_replay($1::jsonb)', [JSON.stringify(liste)]);
bak(!(await var_(`select 1 from public.children where name = 'Çocuk 3'`)) && !(await var_(`select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a3'`)), 'silinenler listesi onu yeniden sildi');
bak(await var_(`select 1 from public.children where name = 'Çocuk 1'`), 'öteki aileler durur');
bak(!(await var_(`select 1 from public.abc_events where behavior = 'geç'`)), 'yedekten sonra girilen kayıt dönmez (beklenen kayıp)');
await kopya.close();

// 6) denetim bozuk yedeği yakalıyor mu: aile tablosu boş ve sayaçlar geride
const eksik = new Map(yedek); eksik.set('public.families', new Blob([]));
sayac.length = 0;
const bozuk = await don(eksik), rapor = Object.fromEntries((await denetle(bozuk)).map((r) => [r.kontrol, r.tamam]));
bak(rapor['kopuk bağ yok'] === false && rapor['her çocuğun ailesi var'] === false, 'eksik tablo yakalanır');
await bozuk.exec('alter table public.children disable row level security; alter table public.tasks disable trigger user;');
const rapor2 = Object.fromEntries((await denetle(bozuk)).map((r) => [r.kontrol, r.tamam]));
bak(rapor2['satır güvenliği her tabloda açık'] === false && rapor2['tetikleyiciler açık'] === false, 'kapalı güvenlik kuralı yakalanır');
console.log(hata ? `KALDI: ${hata} denetim` : 'GEÇTİ', `(${sn()})`);
process.exit(hata ? 1 : 0);
