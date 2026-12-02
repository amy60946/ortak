-- =====================================================================
-- Aileye giden raporda grafik: içerik biçimi v2 (ÖNERİ, 2 Aralık 2026; rapor Aşama 1b, sozlesme/rapor.md §6.3; kullanıcı kararı
-- 1 Aralık 2026 "Karar 4": aile sürümünde grafik). Tekrar çalıştırılabilir; yalnız işlev değişir, tablo ve veri değişmez.
--   report_content_check artık v = 1 ve v = 2 kabul eder:
--     v1: bölüm türleri text, kv, table, list (değişmedi).
--     v2: v1 türleri aynen + üç grafik türü:
--       series   haftalık çizgi (hedef davranış ya da rutin): 2–26 ardışık hafta başı (Pazartesi), en çok 4 çizgi, en çok 3
--                evre çizgisi (müdahale / "{adım} eklendi"), seans haftaları, eksik kayıt haftaları; "alt" (metin karşılığı) zorunlu
--       bars     pay çubukları (strateji): en çok 20 satır, pay 0–100 ya da boş, isteğe bağlı başvuru çizgisi
--       dumbbell ilk dönem → son dönem (rutin adımları): en çok 20 satır, 0–100 ya da boş (az veri)
--   Sayı yalnız bu üç türün tanımlı alanlarında kabul edilir (metin olmayan değer v1'de olduğu gibi başka hiçbir yerde yok);
--   her sayı sonlu ve |x| ≤ 100 000 (alana göre daha dar). Bilinmeyen anahtar her düzeyde reddedilir; hata anahtarları aynı
--   (content_invalid + detail, content_too_large). Gizlilik: v2'de başlangıç aralığı bandı ve ısı haritası alanı yok.
--   Uyumluluk: eski Moyo v2 bölümünü göstermez; Moyo Mercek v2'yi yalnız uzaktan ayar bayrağı report_content_v2 açıkken gönderir
--   (yoksa kapalı; v2'yi çizen Moyo mağazada yayına girince açılır).
-- Önkoşul (canlıda): migrations/20261123100000_mercek_updates.sql (report_content_check, report_str_ok, report_keys_ok …).
-- Sözleşme: sozlesme/rapor.md §6.3, veritabani.md 40.2, durumlar.md P23, admin.md (bayrak). Test: test_report_content_v2.sql.
-- =====================================================================

do $$ begin
  if to_regprocedure('public.report_content_check(jsonb)') is null or to_regprocedure('public.report_keys_ok(jsonb, text[])') is null then
    raise exception 'Önce migrations/20261123100000_mercek_updates.sql çalıştırılmalı';
  end if;
end $$;

-- v sayı mı ve lo ≤ v ≤ hi (null_ok: JSON null da geçer; anahtar hiç yoksa v SQL null'dır ve geçmez)
create or replace function public.report_num_ok(v jsonb, lo numeric, hi numeric, null_ok boolean default false)
returns boolean language plpgsql immutable set search_path = '' as $$
begin
  if v is null then return false; end if;
  if jsonb_typeof(v) = 'null' then return null_ok; end if;
  if jsonb_typeof(v) <> 'number' then return false; end if;
  return (v #>> '{}')::numeric between lo and hi;
end $$;
revoke execute on function public.report_num_ok(jsonb, numeric, numeric, boolean) from public, anon, authenticated;

-- v tam sayı mı ve lo ≤ v ≤ hi
create or replace function public.report_int_ok(v jsonb, lo int, hi int)
returns boolean language plpgsql immutable set search_path = '' as $$
declare x numeric;
begin
  if v is null or jsonb_typeof(v) <> 'number' then return false; end if;
  x := (v #>> '{}')::numeric;
  return x = trunc(x) and x between lo and hi;
end $$;
revoke execute on function public.report_int_ok(jsonb, int, int) from public, anon, authenticated;

-- v boş olmayan (kırpınca en az 1 karakter) ve en çok n karakterlik metin mi
create or replace function public.report_label_ok(v jsonb, n int)
returns boolean language plpgsql immutable set search_path = '' as $$
begin
  return public.report_str_ok(v, n) and btrim(v #>> '{}') <> '';
end $$;
revoke execute on function public.report_label_ok(jsonb, int) from public, anon, authenticated;

-- v izinli değerlerden biri olan metin mi
create or replace function public.report_enum_ok(v jsonb, allowed text[])
returns boolean language plpgsql immutable set search_path = '' as $$
begin
  return v is not null and jsonb_typeof(v) = 'string' and (v #>> '{}') = any (allowed);
end $$;
revoke execute on function public.report_enum_ok(jsonb, text[]) from public, anon, authenticated;

-- v en az lo, en çok hi ögeli dizi mi (tür denetimi uzunluktan önce; dizi değilse uzunluğa hiç bakılmaz)
create or replace function public.report_arr_ok(v jsonb, lo int, hi int)
returns boolean language plpgsql immutable set search_path = '' as $$
begin
  if v is null or jsonb_typeof(v) <> 'array' then return false; end if;
  return jsonb_array_length(v) between lo and hi;
end $$;
revoke execute on function public.report_arr_ok(jsonb, int, int) from public, anon, authenticated;

-- v hafta indeksleri dizisi mi: her biri 0 … n−1 tam sayı, kesin artan (tekrar yok)
create or replace function public.report_idx_ok(v jsonb, n int)
returns boolean language plpgsql immutable set search_path = '' as $$
declare e jsonb; prev int := -1;
begin
  if not public.report_arr_ok(v, 0, n) then return false; end if;
  for e in select x from jsonb_array_elements(v) x loop
    if not public.report_int_ok(e, 0, n - 1) then return false; end if;
    if (e #>> '{}')::int <= prev then return false; end if;
    prev := (e #>> '{}')::int;
  end loop;
  return true;
end $$;
revoke execute on function public.report_idx_ok(jsonb, int) from public, anon, authenticated;

-- v2 grafik bölümü (series / bars / dumbbell); geçersizse content_invalid (detail: alan)
create or replace function public.report_chart_check(s jsonb, i int)
returns void language plpgsql immutable set search_path = '' as $$
declare
  t text := s ->> 'type';
  w text := 'sections[' || i || ']';
  e jsonb; r jsonb; d date; prev date; n int; j int; k int; pct boolean; prev_idx int;
begin
  if s ? 'title' and not public.report_str_ok(s -> 'title', 200) then perform public.report_content_fail(w || '.title'); end if;

  if t = 'series' then
    if not public.report_keys_ok(s, array['type', 'title', 'unit', 'direction', 'weeks', 'lines', 'phases', 'medians',
                                          'sessions', 'caption', 'alt']) then
      perform public.report_content_fail(w || ': bilinmeyen anahtar');
    end if;
    if not public.report_enum_ok(s -> 'unit', array['olay', 'dk', '%']) then perform public.report_content_fail(w || '.unit'); end if;
    if s ? 'direction' and not public.report_enum_ok(s -> 'direction', array['down_good', 'up_good']) then
      perform public.report_content_fail(w || '.direction');
    end if;
    -- hafta başları: 2–26, YYYY-MM-DD, Pazartesi, ardışık (her biri öncekinden 7 gün sonra; kayıtsız hafta null değerle durur)
    if not public.report_arr_ok(s -> 'weeks', 2, 26) then
      perform public.report_content_fail(w || '.weeks: 2–26 hafta');
    end if;
    n := jsonb_array_length(s -> 'weeks');
    j := 0;
    for e in select x from jsonb_array_elements(s -> 'weeks') x loop
      if not public.report_str_ok(e, 10) or (e #>> '{}') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
        perform public.report_content_fail(w || '.weeks[' || j || ']: YYYY-MM-DD');
      end if;
      begin
        d := (e #>> '{}')::date;
      exception when others then
        perform public.report_content_fail(w || '.weeks[' || j || ']: tarih');
      end;
      if to_char(d, 'YYYY-MM-DD') <> (e #>> '{}') then perform public.report_content_fail(w || '.weeks[' || j || ']: tarih'); end if;
      if extract(isodow from d) <> 1 then perform public.report_content_fail(w || '.weeks[' || j || ']: Pazartesi olmalı'); end if;
      if prev is not null and d <> prev + 7 then perform public.report_content_fail(w || '.weeks[' || j || ']: ardışık hafta olmalı'); end if;
      prev := d;
      j := j + 1;
    end loop;
    -- çizgiler: 1–4; değer sayısı hafta sayısına eşit; değer 0–100 000 (birim % ise 0–100) ya da null (kayıt yok)
    if not public.report_arr_ok(s -> 'lines', 1, 4) then
      perform public.report_content_fail(w || '.lines: 1–4 çizgi');
    end if;
    pct := (s ->> 'unit') = '%';
    j := 0;
    for r in select x from jsonb_array_elements(s -> 'lines') x loop
      if not public.report_keys_ok(r, array['name', 'kind', 'style', 'values', 'hollow']) then
        perform public.report_content_fail(w || '.lines[' || j || ']: bilinmeyen anahtar');
      end if;
      if not public.report_label_ok(r -> 'name', 60) then perform public.report_content_fail(w || '.lines[' || j || '].name'); end if;
      if not public.report_enum_ok(r -> 'kind', array['frequency', 'abc', 'duration', 'rate']) then
        perform public.report_content_fail(w || '.lines[' || j || '].kind');
      end if;
      if r ? 'style' and not public.report_enum_ok(r -> 'style', array['solid', 'dash', 'dot']) then
        perform public.report_content_fail(w || '.lines[' || j || '].style');
      end if;
      if not public.report_arr_ok(r -> 'values', n, n) then
        perform public.report_content_fail(w || '.lines[' || j || '].values: hafta sayısı kadar');
      end if;
      k := 0;
      for e in select x from jsonb_array_elements(r -> 'values') x loop
        if not public.report_num_ok(e, 0, case when pct then 100 else 100000 end, true) then
          perform public.report_content_fail(w || '.lines[' || j || '].values[' || k || ']');
        end if;
        k := k + 1;
      end loop;
      if r ? 'hollow' and not public.report_idx_ok(r -> 'hollow', n) then
        perform public.report_content_fail(w || '.lines[' || j || '].hollow');
      end if;
      j := j + 1;
    end loop;
    -- evre çizgileri: en çok 3, hafta indeksi kesin artan (aynı haftada iki çizgi yok; Mercek adları birleştirir), ad 1–60
    if s ? 'phases' then
      if not public.report_arr_ok(s -> 'phases', 0, 3) then
        perform public.report_content_fail(w || '.phases: en çok 3');
      end if;
      prev_idx := -1;
      j := 0;
      for r in select x from jsonb_array_elements(s -> 'phases') x loop
        if not public.report_keys_ok(r, array['index', 'label']) then
          perform public.report_content_fail(w || '.phases[' || j || ']: bilinmeyen anahtar');
        end if;
        if not public.report_int_ok(r -> 'index', 0, n - 1) then perform public.report_content_fail(w || '.phases[' || j || '].index'); end if;
        if (r ->> 'index')::int <= prev_idx then perform public.report_content_fail(w || '.phases[' || j || '].index: artan olmalı'); end if;
        prev_idx := (r ->> 'index')::int;
        if not public.report_label_ok(r -> 'label', 60) then perform public.report_content_fail(w || '.phases[' || j || '].label'); end if;
        j := j + 1;
      end loop;
    end if;
    if s ? 'medians' and jsonb_typeof(s -> 'medians') <> 'boolean' then perform public.report_content_fail(w || '.medians'); end if;
    if s ? 'sessions' and not public.report_idx_ok(s -> 'sessions', n) then perform public.report_content_fail(w || '.sessions'); end if;
    if s ? 'caption' and not public.report_str_ok(s -> 'caption', 300) then perform public.report_content_fail(w || '.caption'); end if;
    if not public.report_label_ok(s -> 'alt', 500) then perform public.report_content_fail(w || '.alt: zorunlu, ≤ 500'); end if;

  elsif t = 'bars' then
    if not public.report_keys_ok(s, array['type', 'title', 'columns', 'ref', 'ref_label', 'rows', 'note']) then
      perform public.report_content_fail(w || ': bilinmeyen anahtar');
    end if;
    if s ? 'columns' and not public.report_strs_ok(s -> 'columns', 4, 40) then perform public.report_content_fail(w || '.columns'); end if;
    n := coalesce(jsonb_array_length(s -> 'columns'), 0);
    if s ? 'ref' and not public.report_num_ok(s -> 'ref', 0, 100) then perform public.report_content_fail(w || '.ref'); end if;
    if s ? 'ref_label' and (not (s ? 'ref') or not public.report_label_ok(s -> 'ref_label', 60)) then
      perform public.report_content_fail(w || '.ref_label');
    end if;
    if not public.report_arr_ok(s -> 'rows', 1, 20) then perform public.report_content_fail(w || '.rows: 1–20 satır'); end if;
    j := 0;
    for r in select x from jsonb_array_elements(s -> 'rows') x loop
      if not public.report_keys_ok(r, array['label', 'pct', 'values', 'dim']) then
        perform public.report_content_fail(w || '.rows[' || j || ']: bilinmeyen anahtar');
      end if;
      if not public.report_label_ok(r -> 'label', 80) then perform public.report_content_fail(w || '.rows[' || j || '].label'); end if;
      if not public.report_num_ok(r -> 'pct', 0, 100, true) then perform public.report_content_fail(w || '.rows[' || j || '].pct'); end if;
      -- değer hücreleri sütun başlıklarıyla aynı sayıda (sütun yoksa hücre de yok)
      if n = 0 then
        if r ? 'values' then perform public.report_content_fail(w || '.rows[' || j || '].values: sütun yok'); end if;
      elsif not public.report_arr_ok(r -> 'values', n, n) or not public.report_strs_ok(r -> 'values', n, 40) then
        perform public.report_content_fail(w || '.rows[' || j || '].values: sütun sayısı kadar');
      end if;
      if r ? 'dim' and jsonb_typeof(r -> 'dim') <> 'boolean' then perform public.report_content_fail(w || '.rows[' || j || '].dim'); end if;
      j := j + 1;
    end loop;
    if s ? 'note' and not public.report_str_ok(s -> 'note', 500) then perform public.report_content_fail(w || '.note'); end if;

  elsif t = 'dumbbell' then
    if not public.report_keys_ok(s, array['type', 'title', 'columns', 'rows', 'note']) then
      perform public.report_content_fail(w || ': bilinmeyen anahtar');
    end if;
    if s ? 'columns' and not (public.report_arr_ok(s -> 'columns', 2, 2) and public.report_strs_ok(s -> 'columns', 2, 40)) then
      perform public.report_content_fail(w || '.columns: iki başlık');
    end if;
    if not public.report_arr_ok(s -> 'rows', 1, 20) then perform public.report_content_fail(w || '.rows: 1–20 satır'); end if;
    j := 0;
    for r in select x from jsonb_array_elements(s -> 'rows') x loop
      if not public.report_keys_ok(r, array['label', 'from', 'to']) then
        perform public.report_content_fail(w || '.rows[' || j || ']: bilinmeyen anahtar');
      end if;
      if not public.report_label_ok(r -> 'label', 80) then perform public.report_content_fail(w || '.rows[' || j || '].label'); end if;
      if not public.report_num_ok(r -> 'from', 0, 100, true) then perform public.report_content_fail(w || '.rows[' || j || '].from'); end if;
      if not public.report_num_ok(r -> 'to', 0, 100, true) then perform public.report_content_fail(w || '.rows[' || j || '].to'); end if;
      j := j + 1;
    end loop;
    if s ? 'note' and not public.report_str_ok(s -> 'note', 500) then perform public.report_content_fail(w || '.note'); end if;

  else
    perform public.report_content_fail(w || '.type');
  end if;
end $$;
revoke execute on function public.report_chart_check(jsonb, int) from public, anon, authenticated;

-- İçerik denetimi: v1 ve v2 (v1'in kuralları aynen; v2'de yalnız üç grafik türü eklenir)
create or replace function public.report_content_check(p jsonb)
returns void language plpgsql stable set search_path = '' as $$
declare
  s jsonb; r jsonb; k text; t text; i int := 0; ds date; de date; ver int; types text[];
begin
  if p is null or jsonb_typeof(p) <> 'object' then perform public.report_content_fail('içerik bir nesne olmalı'); end if;
  if octet_length(p::text) > 262144 then
    raise exception 'Rapor çok büyük (en çok 256 KB)' using errcode = '22023', hint = 'content_too_large';
  end if;
  select x into k from jsonb_object_keys(p) x where x not in ('v', 'sections', 'child', 'period', 'footer') limit 1;
  if k is not null then perform public.report_content_fail('bilinmeyen anahtar: ' || k); end if;
  ver := case when p -> 'v' = '1'::jsonb then 1 when p -> 'v' = '2'::jsonb then 2 end;
  if ver is null then perform public.report_content_fail('v = 1 ya da 2 olmalı'); end if;
  types := case ver when 1 then array['text', 'kv', 'table', 'list']
                    else array['text', 'kv', 'table', 'list', 'series', 'bars', 'dumbbell'] end;
  if p ? 'footer' and not public.report_str_ok(p -> 'footer', 500) then perform public.report_content_fail('footer'); end if;
  if p ? 'child' then
    if not public.report_keys_ok(p -> 'child', array['name']) or not public.report_str_ok(p -> 'child' -> 'name', 120) then
      perform public.report_content_fail('child');
    end if;
  end if;
  if p ? 'period' then
    if not public.report_keys_ok(p -> 'period', array['start', 'end'])
       or not public.report_str_ok(p -> 'period' -> 'start', 10) or not public.report_str_ok(p -> 'period' -> 'end', 10) then
      perform public.report_content_fail('period');
    end if;
    if (p -> 'period' ->> 'start') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' or (p -> 'period' ->> 'end') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
      perform public.report_content_fail('period: YYYY-MM-DD');
    end if;
    begin
      ds := (p -> 'period' ->> 'start')::date;
      de := (p -> 'period' ->> 'end')::date;
    exception when others then
      perform public.report_content_fail('period: tarih');
    end;
    if ds > de then perform public.report_content_fail('period: başlangıç bitişten sonra'); end if;
  end if;
  if jsonb_typeof(p -> 'sections') is distinct from 'array' then perform public.report_content_fail('sections: dizi olmalı'); end if;
  if jsonb_array_length(p -> 'sections') not between 1 and 40 then perform public.report_content_fail('sections: 1–40 bölüm'); end if;
  for s in select e from jsonb_array_elements(p -> 'sections') e loop
    i := i + 1;
    if jsonb_typeof(s) <> 'object' then perform public.report_content_fail('sections[' || i || ']'); end if;
    t := case when jsonb_typeof(s -> 'type') = 'string' then s ->> 'type' end;
    if t is null or t <> all (types) then perform public.report_content_fail('sections[' || i || '].type'); end if;
    if t in ('series', 'bars', 'dumbbell') then
      perform public.report_chart_check(s, i);
      continue;
    end if;
    if not public.report_keys_ok(s, array['type', 'title'] || case t when 'text' then array['body'] when 'kv' then array['rows']
                                                                      when 'table' then array['columns', 'rows'] else array['items'] end) then
      perform public.report_content_fail('sections[' || i || ']: bilinmeyen anahtar');
    end if;
    if s ? 'title' and not public.report_str_ok(s -> 'title', 200) then perform public.report_content_fail('sections[' || i || '].title'); end if;
    if t = 'text' then
      if not public.report_str_ok(s -> 'body', 8000) then perform public.report_content_fail('sections[' || i || '].body'); end if;
    elsif t in ('kv', 'table') then
      if jsonb_typeof(s -> 'rows') is distinct from 'array' then perform public.report_content_fail('sections[' || i || '].rows'); end if;
      if jsonb_array_length(s -> 'rows') > (case t when 'kv' then 60 else 200 end) then
        perform public.report_content_fail('sections[' || i || '].rows: en çok ' || case t when 'kv' then 60 else 200 end);
      end if;
      if t = 'table' and not public.report_strs_ok(s -> 'columns', 12, 300) then
        perform public.report_content_fail('sections[' || i || '].columns');
      end if;
      for r in select e from jsonb_array_elements(s -> 'rows') e loop
        if t = 'kv' and not (case when public.report_strs_ok(r, 2, 300) then jsonb_array_length(r) = 2 else false end) then
          perform public.report_content_fail('sections[' || i || '].rows: [etiket, değer]');
        elsif t = 'table' and not public.report_strs_ok(r, 12, 300) then
          perform public.report_content_fail('sections[' || i || '].rows');
        end if;
      end loop;
    else
      if not public.report_strs_ok(s -> 'items', 60, 500) then perform public.report_content_fail('sections[' || i || '].items'); end if;
    end if;
  end loop;
end $$;
revoke execute on function public.report_content_check(jsonb) from public, anon, authenticated;
