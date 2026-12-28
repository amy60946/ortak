-- Ürün adı Leikki oldu (Oguz, 28 Aralık 2026): bildirim, hatırlatma, hazır yanıt ve panel metinlerinde görünen ad ve adres.
-- Moyo → Leikki · Moyo Mercek → Leikki Uzman · Moyo Oyun → Leikki Oyun · moyoapp.com.tr → leikki.com.tr; ekler ünlü uyumuna göre
-- (Moyo'da → Leikki'de, Mercek'te → Uzman'da).
-- İç adlar değişmez: site anahtarları 'moyo' ve 'mercek', moyo.* oturum ayarları, x-moyo-* başlıkları, tablo, işlev ve bayrak adları.
-- Geçmiş kayıtlara (gönderilmiş bildirim, destek yazışması, günlük) dokunulmaz. legal_documents yasal metin paketinde değişir.
-- En son çalıştırılır. Tekrar çalıştırılabilir: sonradan eski adla gelen bir işlev olursa yeniden çalıştırmak yeter.

create or replace function pg_temp.yeni_ad(s text) returns text language plpgsql immutable as $$
declare
  e text[];
begin
  if s is null or s !~ 'Moyo|Mercek|moyoapp\.com\.tr' then return s; end if;
  s := regexp_replace(s, '\m(Moyo |Leikki )?Mercek\M', 'Leikki Mercek', 'g');   -- yalın "Mercek" de tam adıyla
  foreach e slice 1 in array array[
    ['te','da'], ['ten','dan'], ['in','ın'], ['i','ı'], ['e','a'], ['teki','daki'], ['tekiler','dakiler'], ['le','la'], ['ti','dı']] loop
    s := regexp_replace(s, '\mMercek(''''|''|’)' || e[1] || '\M', 'Uzman\1' || e[2], 'g');
  end loop;
  s := regexp_replace(s, '\mMercek\M', 'Uzman', 'g');
  foreach e slice 1 in array array[
    ['ya','ye'], ['da','de'], ['dan','den'], ['nun','nin'], ['yu','yi'], ['daki','deki'], ['dakiler','dekiler'], ['yla','yle'], ['ydu','ydi']] loop
    s := regexp_replace(s, '\mMoyo(''''|''|’)' || e[1] || '\M', 'Leikki\1' || e[2], 'g');
  end loop;
  s := regexp_replace(s, '\mMoyo Ebeveyn\M', 'Leikki', 'g');
  s := regexp_replace(s, '\mMoyo\M', 'Leikki', 'g');
  return replace(s, 'moyoapp.com.tr', 'leikki.com.tr');
end $$;

do $$
declare
  f record;
  n integer := 0;
begin
  for f in
    select p.oid, pg_get_functiondef(p.oid) as def
    from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.prosrc ~ 'Moyo|Mercek|moyoapp\.com\.tr'
      and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
    order by p.proname
  loop
    execute pg_temp.yeni_ad(f.def);
    n := n + 1;
  end loop;
  raise notice 'Adı değişen işlev: %', n;
end $$;

-- Bizim alan adlarımız (yeni ve eski, alt alan adlarıyla): otomatik yanıt ve ekip uyarısı buraya gitmez (döngü)
create or replace function public.support_own_domain(p_email text)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(rtrim(lower(btrim(p_email)), '.') ~ '@([a-z0-9-]+\.)*(leikki|moyoapp)\.com\.tr$', false)
$$;

update public.nudge_rules set title = pg_temp.yeni_ad(title), body = pg_temp.yeni_ad(body)
  where title ~ 'Moyo|Mercek|moyoapp' or body ~ 'Moyo|Mercek|moyoapp';
update public.support_canned_replies set title = pg_temp.yeni_ad(title), body = pg_temp.yeni_ad(body)
  where title ~ 'Moyo|Mercek|moyoapp' or body ~ 'Moyo|Mercek|moyoapp';
update public.insight_rules set note = pg_temp.yeni_ad(note) where note ~ 'Moyo|Mercek|moyoapp';
update public.feature_flags set description = left(pg_temp.yeni_ad(description), 200) where description ~ 'Moyo|Mercek|moyoapp';

notify pgrst, 'reload schema';
