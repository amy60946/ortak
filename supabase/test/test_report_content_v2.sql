-- Aileye giden raporda grafik: içerik biçimi v2 (migrations/20261202100000_report_content_v2.sql; rapor.md §6.3):
--   1 geçerli v2 (series, bars, dumbbell + v1 türleri), sınırdaki değerler, v1 aynen
--   2 ret örnekleri (her kural: anahtar, tür, sayı aralığı, hafta, çizgi, evre, indeks, zorunlu alt, boyut)
--   3 uçtan uca: uzman v2 raporu gönderir, aile içeriği aynen açar; yardımcı işlevler istemciye kapalı
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
-- Hatanın ipucu (hint; yoksa iletisi); hata yoksa 'NO_ERROR'
create or replace function tst.err(sql text) returns text language plpgsql as $$
declare h text; m text;
begin
  begin
    execute sql;
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    return coalesce(nullif(h, ''), m);
  end;
  return 'NO_ERROR';
end $$;
create or replace function tst.expect(sql text, want text, msg text) returns void language plpgsql as $$
declare got text := tst.err(sql);
begin
  if got is distinct from want then raise exception 'TEST BAŞARISIZ: % (beklenen %, gelen %)', msg, want, got; end if;
  raise notice 'ok: % → %', msg, got;
end $$;
create table if not exists tst.kv (k text primary key, v text);
create or replace function tst.v(key text) returns text language sql stable as $$ select v from tst.kv where k = key $$;
create or replace function tst.id(key text) returns uuid language sql stable as $$ select v::uuid from tst.kv where k = key $$;
create or replace function tst.u(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-0000000000' || x)::uuid $$;
-- İçeriği doğrudan denetler (yönetici olarak)
create or replace function tst.chk(c jsonb) returns text language sql stable as $$
  select format('select public.report_content_check(%L::jsonb)', c::text)
$$;
-- Örnek v2 içerik: karar sayfasındaki örneğin kısaltılmışı (8 hafta; bir hedef davranış, bir rutin, strateji, adımlar)
create or replace function tst.v2() returns jsonb language sql immutable as $$
  select '{"v": 2, "child": {"name": "Deniz"}, "period": {"start": "2027-01-04", "end": "2027-02-28"},
           "footer": "Ailenin uygulamada bıraktığı kayıtların özetidir; tanı ya da değerlendirme değildir.",
           "sections": [
             {"type": "list", "title": "Kısaca", "items": ["Son 8 haftada ekran kapatırken ağlama daha seyrek kaydedildi."]},
             {"type": "series", "title": "Ekranı kapatırken ağlama", "unit": "olay", "direction": "down_good",
              "weeks": ["2027-01-04", "2027-01-11", "2027-01-18", "2027-01-25", "2027-02-01", "2027-02-08", "2027-02-15", "2027-02-22"],
              "lines": [{"name": "Sıklık", "kind": "frequency", "style": "solid", "values": [7, 8, null, 6, 4, 3, 3, 2.5], "hollow": [2]}],
              "phases": [{"index": 4, "label": "Geçiş uyarısı ve sayaç"}],
              "medians": true, "sessions": [1, 3, 5], "caption": "Haftalık olay sayısı",
              "alt": "Haftalık olay: 7, 8, kayıt yok, 6, 4, 3, 3, 2,5. Geçiş uyarısı ve sayaç 5. haftada başladı."},
             {"type": "text", "title": "Ekranı kapatırken ağlama", "body": "Bu dönemde daha seyrek kaydedildi."},
             {"type": "series", "title": "Sabah rutini", "unit": "%",
              "weeks": ["2027-01-04", "2027-01-11"],
              "lines": [{"name": "Sabah rutini", "kind": "rate", "style": "dash", "values": [70, 100]},
                        {"name": "Akşam", "kind": "rate", "style": "dot", "values": [null, 0]}],
              "alt": "Sabah rutini onay oranı: %70, %100."},
             {"type": "bars", "title": "Strateji ve tepki", "columns": ["Olumlu tepki payı", "Olay"], "ref": 47, "ref_label": "Bütün olaylar",
              "rows": [{"label": "Geri sayım", "pct": 68, "values": ["%68", "22"], "dim": false},
                       {"label": "Sakin ses", "pct": null, "values": ["—", "3"], "dim": true}],
              "note": "Tepkisi işaretlenmiş olaylar."},
             {"type": "bars", "rows": [{"label": "Yalnız pay", "pct": 0}]},
             {"type": "dumbbell", "title": "Rutin adımları", "columns": ["İlk 4 hafta", "Son 4 hafta"],
              "rows": [{"label": "Diş fırçalama", "from": 70, "to": 89}, {"label": "Yatak toplama", "from": null, "to": 100}],
              "note": "Yatak toplama 3. haftada eklendi."},
             {"type": "dumbbell", "rows": [{"label": "Az veri", "from": null, "to": null}]},
             {"type": "table", "title": "Haftalık", "columns": ["Hafta", "Olay"], "rows": [["4–10 Oca", "7"]]},
             {"type": "kv", "rows": [["Dönem", "8 hafta"]]},
             {"type": "text", "title": "Uzmanın notu", "body": "Sayaç işe yarıyor gibi; birlikte bakalım."}]}'::jsonb
$$;
-- Bölüm n'e (0'dan) yol p'de değer koyar / anahtar siler
create or replace function tst.set(n int, p text[], val jsonb) returns jsonb language sql immutable as $$
  select jsonb_set(tst.v2(), array['sections', n::text] || p, val)
$$;
create or replace function tst.del(n int, p text[]) returns jsonb language sql immutable as $$
  select tst.v2() #- (array['sections', n::text] || p)
$$;
grant usage on schema tst to anon, authenticated;
grant all on tst.kv to anon, authenticated;
grant execute on all functions in schema tst to anon, authenticated;

-- ---------------------------------------------------------------- 1. geçerli içerik
select tst.expect(tst.chk(tst.v2()), 'NO_ERROR', 'örnek v2 (series, bars, dumbbell, v1 türleri) geçer');
select tst.expect(tst.chk(jsonb_set(tst.v2(), '{v}', '2.0')), 'NO_ERROR', 'v = 2.0 da 2 sayılır');
select tst.expect(tst.chk('{"v": 1, "sections": [{"type": "text", "body": "x"}]}'), 'NO_ERROR', 'v1 aynen geçer');
select tst.expect(tst.chk('{"v": 2, "sections": [{"type": "text", "body": "x"}]}'), 'NO_ERROR', 'v2 yalnız v1 türleriyle geçer');
select tst.expect(tst.chk(c), 'NO_ERROR', 'sınırda geçer: ' || why)
  from (values
    (tst.del(1, '{direction}') #- '{sections,1,phases}' #- '{sections,1,medians}' #- '{sections,1,sessions}' #- '{sections,1,caption}'
       #- '{sections,1,title}' #- '{sections,1,lines,0,style}' #- '{sections,1,lines,0,hollow}', 'series yalnız zorunlu alanlarla'),
    (tst.set(1, '{lines,0,values}', '[null, null, null, null, null, null, null, null]'), 'bütün haftalar kayıtsız'),
    (tst.set(1, '{lines,0,values,0}', '100000'), 'değer 100 000'),
    (tst.set(1, '{lines,0,values,0}', '0'), 'değer 0'),
    (tst.set(1, '{unit}', '"dk"'), 'birim dk'),
    (tst.set(1, '{phases}', '[{"index": 0, "label": "A"}, {"index": 3, "label": "B"}, {"index": 7, "label": "C"}]'), '3 evre, ilk ve son hafta'),
    (tst.set(1, '{phases}', '[]'), 'boş evre listesi'),
    (tst.set(1, '{sessions}', '[0, 1, 2, 3, 4, 5, 6, 7]'), 'her hafta seans'),
    (tst.set(3, '{lines}', (select jsonb_agg(jsonb_build_object('name', 'R' || g, 'kind', 'rate', 'values', '[1, 2]'::jsonb)) from generate_series(1, 4) g)), '4 çizgi'),
    (tst.set(4, '{rows}', (select jsonb_agg(jsonb_build_object('label', 'S' || g, 'pct', g, 'values', '["a", "b"]'::jsonb)) from generate_series(1, 20) g)), '20 pay satırı'),
    (tst.set(4, '{ref}', '0'), 'başvuru 0'),
    (tst.del(4, '{ref_label}'), 'başvuru adsız'),
    (tst.set(6, '{rows,0,from}', '0'), 'dambıl 0'),
    (tst.del(6, '{columns}'), 'dambıl başlıksız')
  ) x(c, why);
-- 26 haftalık seri (çizgi değerleri de 26) ve 4 sütunlu pay tablosu
select tst.expect(tst.chk(jsonb_set(jsonb_set(tst.v2(), '{sections,1,weeks}',
         (select jsonb_agg(to_char(date '2026-12-28' + 7 * g, 'YYYY-MM-DD')) from generate_series(0, 25) g)),
         '{sections,1,lines,0,values}', (select jsonb_agg(g) from generate_series(0, 25) g))), 'NO_ERROR', '26 hafta, yılı aşar');
select tst.expect(tst.chk(jsonb_set(jsonb_set(tst.v2(), '{sections,4,columns}', '["a", "b", "c", "d"]'),
         '{sections,4,rows}', '[{"label": "x", "pct": 5, "values": ["1", "2", "3", "4"]}]')), 'NO_ERROR', 'pay tablosunda 4 sütun');

-- ---------------------------------------------------------------- 2. ret örnekleri
select tst.expect(tst.chk(c), 'content_invalid', 'reddedilir: ' || why)
  from (values
    (jsonb_set(tst.v2(), '{v}', '3'), 'v = 3'),
    (jsonb_set(tst.v2(), '{v}', '"2"'), 'v metin'),
    (tst.v2() - 'v', 'v yok'),
    (jsonb_set(tst.v2(), '{v}', '1'), 'v1''de grafik türü yok'),
    (tst.v2() || '{"charts": []}', 'bilinmeyen üst anahtar'),
    (tst.set(0, '{type}', '"heatmap"'), 'ısı haritası türü yok (gizlilik)'),
    (tst.set(0, '{type}', '"image"'), 'bilinmeyen tür'),
    (tst.set(2, '{body}', '5'), 'metin bölümünde sayı'),
    (tst.set(8, '{rows,0,1}', '7'), 'tabloda sayı (sayı yalnız grafik alanlarında)'),
    -- series
    (tst.set(1, '{band}', '[3, 6]'), 'başlangıç aralığı bandı alanı yok (gizlilik)'),
    (tst.set(1, '{html}', '"x"'), 'seride bilinmeyen anahtar'),
    (tst.del(1, '{unit}'), 'birim yok'),
    (tst.set(1, '{unit}', '"saat"'), 'bilinmeyen birim'),
    (tst.set(1, '{direction}', '"good"'), 'bilinmeyen yön'),
    (tst.set(1, '{title}', to_jsonb(repeat('x', 201))), 'başlık 201'),
    (tst.del(1, '{weeks}'), 'hafta yok'),
    (tst.set(1, '{weeks}', '["2027-01-04"]'), 'tek hafta'),
    (tst.set(1, '{weeks}', (select jsonb_agg(to_char(date '2027-01-04' + 7 * g, 'YYYY-MM-DD')) from generate_series(0, 26) g)), '27 hafta'),
    (tst.set(1, '{weeks}', '"2027-01-04"'), 'hafta dizi değil'),
    (tst.set(1, '{weeks,0}', '"2027-01-05"'), 'Pazartesi değil'),
    (tst.set(1, '{weeks,7}', '"2027-03-01"'), 'ardışık değil (bir hafta atlanmış)'),
    (tst.set(1, '{weeks,1}', '"2027-01-04"'), 'aynı hafta iki kez'),
    (tst.set(1, '{weeks,0}', '"2027-02-30"'), 'geçersiz tarih'),
    (tst.set(1, '{weeks,0}', '"2027/01/04"'), 'tarih biçimi'),
    (tst.set(1, '{weeks,0}', '20270104'), 'hafta sayı'),
    (tst.set(1, '{lines}', '[]'), 'çizgi yok'),
    (tst.set(3, '{lines}', (select jsonb_agg(jsonb_build_object('name', 'R' || g, 'kind', 'rate', 'values', '[1, 2]'::jsonb)) from generate_series(1, 5) g)), '5 çizgi'),
    (tst.set(1, '{lines,0,color}', '"#f00"'), 'çizgide bilinmeyen anahtar'),
    (tst.del(1, '{lines,0,name}'), 'çizgi adsız'),
    (tst.set(1, '{lines,0,name}', '"  "'), 'çizgi adı boş'),
    (tst.set(1, '{lines,0,name}', to_jsonb(repeat('x', 61))), 'çizgi adı 61'),
    (tst.set(1, '{lines,0,kind}', '"score"'), 'bilinmeyen kayıt türü'),
    (tst.del(1, '{lines,0,kind}'), 'kayıt türü yok'),
    (tst.set(1, '{lines,0,style}', '"bold"'), 'bilinmeyen desen'),
    (tst.set(1, '{lines,0,values}', '[1, 2, 3]'), 'değer sayısı hafta sayısından az'),
    (tst.del(1, '{lines,0,values}'), 'değer yok'),
    (tst.set(1, '{lines,0,values,0}', '-1'), 'eksi değer'),
    (tst.set(1, '{lines,0,values,0}', '100001'), 'değer 100 001'),
    (tst.set(1, '{lines,0,values,0}', '"7"'), 'değer metin'),
    (tst.set(1, '{lines,0,values,0}', 'true'), 'değer mantıksal'),
    (tst.set(1, '{lines,0,values,0}', '[7]'), 'değer dizi'),
    (tst.set(3, '{lines,0,values,1}', '101'), 'birim % iken 101'),
    (tst.set(1, '{lines,0,hollow}', '[8]'), 'eksik hafta indeksi aralık dışı'),
    (tst.set(1, '{lines,0,hollow}', '[-1]'), 'eksik hafta indeksi eksi'),
    (tst.set(1, '{lines,0,hollow}', '[1.5]'), 'eksik hafta indeksi kesirli'),
    (tst.set(1, '{lines,0,hollow}', '[3, 2]'), 'eksik hafta indeksleri artan değil'),
    (tst.set(1, '{lines,0,hollow}', '[2, 2]'), 'eksik hafta tekrar'),
    (tst.set(1, '{lines,0,hollow}', '"2"'), 'eksik hafta dizi değil'),
    (tst.set(1, '{phases}', '[{"index": 1, "label": "A"}, {"index": 2, "label": "B"}, {"index": 3, "label": "C"}, {"index": 4, "label": "D"}]'), '4 evre'),
    (tst.set(1, '{phases}', '{"index": 1, "label": "A"}'), 'evre dizi değil'),
    (tst.set(1, '{phases,0,index}', '8'), 'evre indeksi aralık dışı'),
    (tst.set(1, '{phases,0,index}', '"4"'), 'evre indeksi metin'),
    (tst.set(1, '{phases}', '[{"index": 4, "label": "A"}, {"index": 4, "label": "B"}]'), 'aynı haftada iki evre'),
    (tst.set(1, '{phases}', '[{"index": 4, "label": "A"}, {"index": 2, "label": "B"}]'), 'evreler artan değil'),
    (tst.set(1, '{phases,0,label}', '""'), 'evre adı boş'),
    (tst.set(1, '{phases,0,label}', to_jsonb(repeat('x', 61))), 'evre adı 61'),
    (tst.del(1, '{phases,0,label}'), 'evre adsız'),
    (tst.set(1, '{phases,0,by}', '"uzman"'), 'evrede bilinmeyen anahtar'),
    (tst.set(1, '{medians}', '"true"'), 'ortanca metin'),
    (tst.set(1, '{sessions}', '[1, 8]'), 'seans haftası aralık dışı'),
    (tst.set(1, '{sessions}', '3'), 'seans dizi değil'),
    (tst.set(1, '{caption}', to_jsonb(repeat('x', 301))), 'açıklama 301'),
    (tst.del(1, '{alt}'), 'metin karşılığı yok'),
    (tst.set(1, '{alt}', '"   "'), 'metin karşılığı boş'),
    (tst.set(1, '{alt}', to_jsonb(repeat('x', 501))), 'metin karşılığı 501'),
    -- bars
    (tst.set(4, '{rows}', '[]'), 'pay satırı yok'),
    (tst.set(4, '{rows}', (select jsonb_agg(jsonb_build_object('label', 'S' || g, 'pct', g, 'values', '["a", "b"]'::jsonb)) from generate_series(1, 21) g)), '21 pay satırı'),
    (tst.del(4, '{rows}'), 'pay satırları yok'),
    (tst.set(4, '{rows,0,pct}', '101'), 'pay 101'),
    (tst.set(4, '{rows,0,pct}', '-0.5'), 'pay eksi'),
    (tst.set(4, '{rows,0,pct}', '"68"'), 'pay metin'),
    (tst.del(4, '{rows,0,pct}'), 'pay anahtarı yok (boşsa null yazılır)'),
    (tst.set(4, '{rows,0,label}', '""'), 'pay satırı adı boş'),
    (tst.set(4, '{rows,0,label}', to_jsonb(repeat('x', 81))), 'pay satırı adı 81'),
    (tst.set(4, '{rows,0,values}', '["%68"]'), 'hücre sayısı sütundan az'),
    (tst.set(4, '{rows,0,values}', '["%68", 22]'), 'hücre sayı'),
    (tst.set(4, '{rows,0,values}', jsonb_build_array('%68', repeat('x', 41))), 'hücre 41'),
    (tst.del(4, '{rows,0,values}'), 'sütun varken hücre yok'),
    (tst.set(5, '{rows,0,values}', '["a"]'), 'sütun yokken hücre'),
    (tst.set(4, '{columns}', '["a", "b", "c", "d", "e"]'), '5 sütun'),
    (tst.set(4, '{columns,0}', to_jsonb(repeat('x', 41))), 'sütun başlığı 41'),
    (tst.set(4, '{ref}', '101'), 'başvuru 101'),
    (tst.set(4, '{ref}', '"47"'), 'başvuru metin'),
    (tst.del(4, '{ref}'), 'başvuru adı var, değeri yok'),
    (tst.set(4, '{ref_label}', '""'), 'başvuru adı boş'),
    (tst.set(4, '{rows,0,dim}', '"evet"'), 'soluk metin'),
    (tst.set(4, '{rows,0,n}', '22'), 'pay satırında bilinmeyen anahtar'),
    (tst.set(4, '{note}', to_jsonb(repeat('x', 501))), 'not 501'),
    (tst.set(4, '{matrix}', '[]'), 'pay grafiğinde bilinmeyen anahtar'),
    -- dumbbell
    (tst.set(6, '{columns}', '["a"]'), 'dambıl tek başlık'),
    (tst.set(6, '{columns}', '["a", "b", "c"]'), 'dambıl üç başlık'),
    (tst.set(6, '{rows,0,from}', '101'), 'dambıl başı 101'),
    (tst.set(6, '{rows,0,to}', '-1'), 'dambıl sonu eksi'),
    (tst.set(6, '{rows,0,to}', '"89"'), 'dambıl sonu metin'),
    (tst.del(6, '{rows,0,from}'), 'dambıl başı yok'),
    (tst.set(6, '{rows,0,class}', '"ustalaştı"'), 'dambıl satırında bilinmeyen anahtar'),
    (tst.set(6, '{rows}', '[]'), 'dambıl satırı yok'),
    (tst.set(6, '{rows}', (select jsonb_agg(jsonb_build_object('label', 'A' || g, 'from', 1, 'to', 2)) from generate_series(1, 21) g)), '21 dambıl satırı'),
    (tst.set(6, '{note}', '5'), 'dambıl notu sayı')
  ) x(c, why);
-- hata ayrıntısı alanı gösterir
create or replace function tst.detail(sql text) returns text language plpgsql as $$
declare d text;
begin
  begin execute sql; exception when others then get stacked diagnostics d = pg_exception_detail; return d; end;
  return null;
end $$;
select tst.check(tst.detail(tst.chk(tst.set(1, '{lines,0,values,3}', '-2'))) = 'sections[2].lines[0].values[3]', 'ayrıntı: hangi değer');
select tst.check(tst.detail(tst.chk(tst.set(1, '{weeks,7}', '"2027-03-01"'))) like 'sections[2].weeks[7]%', 'ayrıntı: hangi hafta');
-- boyut: 256 KB üstü ayrı anahtarla (grafik + 34 uzun metin bölümü)
select tst.expect(tst.chk(jsonb_set(tst.v2(), '{sections}', (tst.v2() -> 'sections') ||
                    (select jsonb_agg(jsonb_build_object('type', 'text', 'body', repeat('x', 8000))) from generate_series(1, 34)))),
                  'content_too_large', '256 KB üstü v2 içerik');

-- ---------------------------------------------------------------- 3. uçtan uca ve yetki
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.u('a1'), false, '{"nickname":"Anne"}'),
  (tst.u('d1'), false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}');
insert into tst.kv values
  ('famA', (select family_id::text from public.profiles where id = tst.u('a1'))),
  ('deniz', '00000000-0000-0000-0000-00000000c001'), ('L1', '00000000-0000-0000-0000-0000000011a1');
insert into public.children (id, family_id, name, avatar) values (tst.id('deniz'), tst.id('famA'), 'Deniz', 'kedi');
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
select tst.id('L1'), m.clinic_id, m.id, tst.id('famA'), tst.id('deniz'), tst.u('a1') from public.clinicians m where m.id = tst.u('d1');

set role authenticated;
select tst.as_user(tst.u('d1'));
insert into tst.kv select 'r1', public.clinic_report_share(tst.id('L1'), 'Davranış trendi · 4 Oca – 28 Şub', '2027-01-04', '2027-02-28', tst.v2());
select tst.expect(format('select public.clinic_report_share(%L, %L, null, null, %L::jsonb)', tst.id('L1'), 'R', tst.set(1, '{band}', '[3, 6]')::text),
                  'content_invalid', 'gönderimde de bant reddedilir');
select tst.as_user(tst.u('a1'));
select tst.check(public.family_report(tst.id('r1')) -> 'content' = tst.v2()
             and public.family_report(tst.id('r1')) -> 'content' -> 'sections' -> 1 -> 'lines' -> 0 -> 'values' -> 7 = '2.5',
                 'aile v2 raporu içeriğiyle aynen açar (kesirli sayı korunur)');
select tst.check(jsonb_array_length(public.family_reports()) = 1, 'aile arşivinde v2 rapor');
reset role;

select tst.check(not has_function_privilege(r, f, 'execute'), f || ' ' || r || '''a kapalı')
  from unnest(array['public.report_num_ok(jsonb, numeric, numeric, boolean)', 'public.report_int_ok(jsonb, integer, integer)',
                    'public.report_label_ok(jsonb, integer)', 'public.report_enum_ok(jsonb, text[])', 'public.report_arr_ok(jsonb, integer, integer)',
                    'public.report_idx_ok(jsonb, integer)', 'public.report_chart_check(jsonb, integer)', 'public.report_content_check(jsonb)']) f,
       unnest(array['anon', 'authenticated']) r;
