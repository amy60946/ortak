-- Yedekten dönen KOPYANIN denetimi. Yalnız okur; ad, e-posta, içerik göstermez (yalnız sayı).
-- Kullanım: kopyada tümünü çalıştır. "tamam" sütununda false kalmamalı. Canlıda da zararsızdır, ama 1. ve 2. satır canlıda false çıkar (beklenen).
create or replace function pg_temp.denetle() returns table (kontrol text, sonuc text, tamam boolean) language plpgsql as $$
declare r record; n bigint; m bigint; bozuk text := ''; k bigint := 0;
begin
  -- dış dünyaya kapalı mı
  n := 0;
  if to_regclass('cron.job') is not null then execute 'select count(*) from cron.job where active' into n; end if;
  return query select 'zamanlı işler kapalı'::text, n || ' açık iş', n = 0;
  return query select 'dış çağrı eklentisi yok (pg_net)'::text, case when to_regproc('net.http_post') is null then 'yok' else 'KURULU' end, to_regproc('net.http_post') is null;

  -- bağlar: yükleme sırasında denetim kapalıdır, burada tek tek sayılır
  for r in select c.conname, c.conrelid::regclass::text as t, c.confrelid::regclass::text as h,
                  (select string_agg(format('a.%I = b.%I', x.attname, y.attname), ' and ' order by u.o)
                     from unnest(c.conkey, c.confkey) with ordinality u(p, q, o)
                     join pg_attribute x on x.attrelid = c.conrelid and x.attnum = u.p join pg_attribute y on y.attrelid = c.confrelid and y.attnum = u.q) as esit,
                  (select string_agg(format('a.%I is not null', x.attname), ' and ') from unnest(c.conkey) u(p)
                     join pg_attribute x on x.attrelid = c.conrelid and x.attnum = u.p) as dolu
             from pg_constraint c where c.contype = 'f' and c.connamespace = 'public'::regnamespace loop
    execute format('select count(*) from %s a where %s and not exists (select 1 from %s b where %s)', r.t, r.dolu, r.h, r.esit) into n;
    k := k + 1;
    if n > 0 then bozuk := bozuk || format('%s: %s; ', r.t, n); end if;
  end loop;
  return query select 'kopuk bağ yok'::text, k || ' bağ denetlendi' || case when bozuk = '' then '' else ', kopuk: ' || left(bozuk, 300) end, bozuk = '';

  -- hesaplar ve uygulama kayıtları birlikte mi döndü
  select count(*) into n from auth.users u where not u.is_anonymous
     and not exists (select 1 from public.profiles p where p.id = u.id) and not exists (select 1 from public.clinicians c where c.id = u.id);
  return query select 'giriş hesabının uygulama kaydı var'::text, n || ' eksik', true;   -- bilgi: yarım kayıtlar canlıda da olabilir, canlıdaki sayıyla karşılaştır
  select count(*) into n from public.clinic_links l join public.children c on c.id = l.child_id where l.family_id <> c.family_id;
  return query select 'uzman bağı doğru aileye'::text, n || ' uyumsuz', n = 0;
  select count(*) into n from public.children c where not exists (select 1 from public.families f where f.id = c.family_id);
  return query select 'her çocuğun ailesi var'::text, n || ' ailesiz', n = 0;

  -- güvenlik kuralları
  select count(*) into n from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity;
  return query select 'satır güvenliği her tabloda açık'::text, n || ' kapalı', n = 0;
  select count(*) into n from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace in ('public'::regnamespace, 'auth'::regnamespace) and not t.tgisinternal and t.tgenabled <> 'O';
  return query select 'tetikleyiciler açık'::text, n || ' kapalı', n = 0;
  select count(*) into n from information_schema.role_table_grants where grantee = 'anon' and table_schema = 'public';
  return query select 'girişsiz erişim yok'::text, n || ' yetki', n = 0;

  -- sayaçlar: geride kalırsa ilk yeni kayıt hata verir
  bozuk := '';
  for r in select s.oid::regclass::text as s, d.refobjid::regclass::text as t, a.attname as c from pg_class s
             join pg_depend d on d.objid = s.oid and d.deptype in ('a', 'i') and d.refobjsubid > 0 join pg_attribute a on a.attrelid = d.refobjid and a.attnum = d.refobjsubid
            where s.relkind = 'S' and s.relnamespace = 'public'::regnamespace loop
    execute format('select coalesce(max(%I), 0) from %s', r.c, r.t) into n;
    execute format('select case when is_called then last_value else last_value - 1 end from %s', r.s) into m;
    if m < n then bozuk := bozuk || r.t || '; '; end if;
  end loop;
  return query select 'sayaçlar ileride'::text, case when bozuk = '' then 'hepsi' else 'geride: ' || bozuk end, bozuk = '';

  -- dosyalar yedekte YOKTUR; kaydı olup dosya satırı olmayanları sayar (dosyanın kendisi ayrıca denenir)
  select count(*) into n from public.messages x where x.media_path is not null and not exists (select 1 from storage.objects o where o.bucket_id = 'mail' and o.name = x.media_path);
  select count(*) into m from public.abc_events x where x.audio_path is not null and not exists (select 1 from storage.objects o where o.bucket_id = 'abc' and o.name = x.audio_path);
  return query select 'fotoğraf ve ses satırı eksik mi'::text, n || ' mesaj, ' || m || ' davranış kaydı', n + m = 0;

  -- içerik sayıları: yedek anındaki sayılarla karşılaştır
  for r in select unnest(array['families', 'profiles', 'children', 'clinicians', 'clinic_links', 'tasks', 'completions', 'abc_events', 'clinic_notes', 'clinic_sessions', 'messages', 'legal_acceptances', 'admin_audit']) as t loop
    if to_regclass('public.' || r.t) is null then return query select 'sayı: ' || r.t, 'TABLO YOK'::text, false; continue; end if;
    execute format('select count(*) from public.%I', r.t) into n;
    return query select 'sayı: ' || r.t, n::text, true;
  end loop;
end $$;
select * from pg_temp.denetle();
