-- Kurumsal satış (proposed/20261222100000_kurumsal.sql): aşama kapısı, kod, kota, gizlilik eşiği, kurum paketi, yetki, saklama
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.as_user(u uuid, aal text default 'aal1') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
  perform set_config('request.jwt.claims', json_build_object('aal', aal)::text, false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, needle text, msg text) returns void language plpgsql as $$
begin
  begin execute sql; exception when others then
    if sqlerrm not ilike '%' || needle || '%' then raise exception 'TEST BAŞARISIZ (yanlış hata): % → %', msg, sqlerrm; end if;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(n integer) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create table tst.kv (k text primary key, v text);
grant usage on schema tst to authenticated, anon;
grant all on tst.kv to authenticated;
grant execute on all functions in schema tst to authenticated, anon;

-- 1..14 ebeveyn (her biri ayrı aile), 90 finans, 91 destek, 92 izleyici, 80 uzman
insert into auth.users (id, is_anonymous, email, raw_user_meta_data)
  select tst.u(n), false, 'k' || n || '@example.com', '{"nickname":"K"}' from generate_series(1, 14) n;
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  (tst.u(90), false, 'fin@example.com', '{}'), (tst.u(91), false, 'des@example.com', '{}'), (tst.u(92), false, 'izl@example.com', '{}');
insert into public.admin_users (user_id, role) values (tst.u(90), 'finance'), (tst.u(91), 'support'), (tst.u(92), 'viewer');
do $$ declare n integer; f uuid; begin
  for n in 1..14 loop
    if (select family_id from public.profiles where id = tst.u(n)) is null then
      insert into public.families (name, created_by) values ('Aile ' || n, tst.u(n)) returning id into f;
      insert into public.profiles (id, family_id) values (tst.u(n), f) on conflict (id) do update set family_id = excluded.family_id;
    end if;
  end loop;
end $$;

set role authenticated;
-- yetki
select tst.as_user(tst.u(1));
select tst.fails('select public.admin_orgs()', 'Yetkisiz', 'ebeveyn kurum listesini göremez');
select tst.fails('select * from public.org_families', 'permission denied', 'katılım tablosu kapalı');
select tst.fails('select public.org_prune()', 'permission denied', 'temizlik işlevi kapalı');
select tst.fails('select public.org_sync_clinics(tst.u(1))', 'permission denied', 'üyelik eşitleme kapalı');
select tst.as_user(tst.u(92), 'aal2');
select tst.fails('select public.admin_orgs()', 'rolün yetmiyor', 'izleyici kurumları göremez');
select tst.as_user(tst.u(91), 'aal2');
select tst.fails($$select public.admin_org_save(null, '{"name":"X Okulu","kind":"okul"}', 'deneme')$$, 'rolün yetmiyor', 'destek kurum açamaz');

-- aşama kapısı
select tst.as_user(tst.u(90), 'aal2');
select tst.fails($$select public.admin_org_save(null, '{"name":"X Okulu","kind":"yok"}', 'deneme')$$, 'türünü', 'geçersiz tür');
insert into tst.kv values ('o', public.admin_org_save(null, '{"name":"Örnek Okul","kind":"okul","contact_email":"Yetkili@Ornek.com","family_quota":13,"clinician_quota":25}', 'ilk görüşme')::text);
select tst.fails($$select public.admin_org_stage((select v::uuid from tst.kv where k='o'), 'aktif', 'başla')$$, 'tarih', 'tarihsiz başlamaz');
select public.admin_org_save((select v::uuid from tst.kv where k='o'), jsonb_build_object('starts_on', current_date - 60, 'ends_on', current_date + 300), 'tarihler');
select public.admin_org_check((select v::uuid from tst.kv where k='o'), 'sozlesme', true, 'imzalandı');
select public.admin_org_check((select v::uuid from tst.kv where k='o'), 'veri', true, 'imzalandı');
select tst.fails($$select public.admin_org_stage((select v::uuid from tst.kv where k='o'), 'aktif', 'başla')$$, 'Zorunlu maddeler', 'okulda izin teyidi olmadan başlamaz');
select tst.fails($$select public.admin_org_codes_add((select v::uuid from tst.kv where k='o'), 1, false, '', 'kod')$$, 'yalnız pilot', 'başlamadan kod yok');
select public.admin_org_check((select v::uuid from tst.kv where k='o'), 'izin', true, 'yazı alındı');
select public.admin_org_stage((select v::uuid from tst.kv where k='o'), 'aktif', 'sözleşme tamam');
select tst.fails($$select public.admin_org_check((select v::uuid from tst.kv where k='o'), 'veri', false, 'geri al')$$, 'geri alınamaz', 'sürerken zorunlu madde geri alınmaz');
select tst.fails($$select public.admin_org_stage((select v::uuid from tst.kv where k='o'), 'aday', 'geri')$$, 'geri alınamaz', 'süren program adaya dönmez');

-- kodlar
insert into tst.kv select 'ortak', (public.admin_org_codes_add((select v::uuid from tst.kv where k='o'), 1, false, 'Ortak', 'kod'))[1];
insert into tst.kv select 'tek', (public.admin_org_codes_add((select v::uuid from tst.kv where k='o'), 3, true, 'Tek', 'kod'))[1];
select tst.as_user(tst.u(1));
select tst.check(public.org_preview((select lower(v) from tst.kv where k='tek')) ->> 'name' = 'Örnek Okul', 'küçük harfle yazılan kod kurumu gösterir');
select tst.fails($$select public.org_join((select v from tst.kv where k='tek'), '')$$, 'Bilgilendirme', 'metin sürümü zorunlu');
select tst.check(public.org_join((select v from tst.kv where k='tek'), 'kurum-v1') ->> 'open' = 'true', 'tek kullanımlık kodla katılır');
reset role;
select tst.check(public.family_access_of(public.my_family_id()) ->> 'state' <> 'premium', 'kod ücretli özellik açmaz');
set role authenticated;
select tst.check(public.my_data_export() -> 'kurum_programi' ->> 'kurum' = 'Örnek Okul', 'Verimi indir katılımı içerir');
select tst.as_user(tst.u(2));
select tst.check(public.org_join((select v from tst.kv where k='tek'), 'kurum-v1') ->> 'error' = 'invalid_code', 'kullanılmış kod reddedilir');
select tst.check(public.org_mine() is null, 'katılmayanın programı yok');
do $$ declare n integer; begin
  for n in 2..12 loop perform tst.as_user(tst.u(n)); perform public.org_join((select v from tst.kv where k='ortak'), 'kurum-v1'); end loop;
end $$;
select tst.as_user(tst.u(13));
select public.org_join((select v from tst.kv where k='ortak'), 'kurum-v1');
select tst.as_user(tst.u(14));
select tst.fails($$select public.org_join((select v from tst.kv where k='ortak'), 'kurum-v1')$$, 'kontenjanı doldu', 'aile kotası aşılmaz');
select tst.as_user(tst.u(13));
select public.org_leave();
select tst.check(public.org_mine() is null, 'aile ayrılır, kaydı silinir');

-- özet: eşik ve yuvarlama
reset role;
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', current_date - 1 from generate_series(1, 9) n on conflict do nothing;
update public.org_families set joined_at = now() - interval '50 days';
set role authenticated;
select tst.as_user(tst.u(91), 'aal2');
select tst.fails($$select public.admin_org_report((select v::uuid from tst.kv where k='o'), current_date - 8, current_date - 1)$$, '28 gün', 'kısa dönem özeti yok');
select tst.check((public.admin_org_report((select v::uuid from tst.kv where k='o'), current_date - 40, current_date - 1) ->> 'joined')::int = 10, '12 aile 10 görünür');
select tst.check(public.admin_org_report((select v::uuid from tst.kv where k='o'), current_date - 40, current_date - 1) ->> 'opened' is null, '9 aile gizlenir');
select tst.check(public.admin_org_report((select v::uuid from tst.kv where k='o'), current_date - 40, current_date - 1) ->> 'linked_families' is null, 'sıfır da gizlenir');
reset role;
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', current_date - 1 from generate_series(10, 11) n on conflict do nothing;
set role authenticated;
select tst.check((public.admin_org_report((select v::uuid from tst.kv where k='o'), current_date - 40, current_date - 1) ->> 'opened')::int = 10, '11 aile 10 görünür');
select tst.check(public.admin_org((select v::uuid from tst.kv where k='o'))::text not like '%' || (select id::text from public.my_family_id() id) || '%' or public.my_family_id() is null, 'panel aile listesi dönmez');

-- Moyo Mercek ekibi
reset role;
insert into public.clinics (id, name) values (tst.u(700), 'Rehberlik Servisi'), (tst.u(701), 'Rehberlik 2');
set role authenticated;
select tst.as_user(tst.u(90), 'aal2');
select tst.check((select count(*) from public.billing_plans where id like 'kurum%') = 0, 'kurum paketleri uygulamada listelenmez');
select tst.fails($$select public.admin_org_clinic_attach((select v::uuid from tst.kv where k='o'), tst.u(700), 'clinic_yearly', 'bağla')$$, 'Kurum paketini', 'mağaza paketi bağlanmaz');
select public.admin_org_clinic_attach((select v::uuid from tst.kv where k='o'), tst.u(700), 'kurum_25', 'bağla');
select tst.fails($$select public.admin_org_clinic_attach((select v::uuid from tst.kv where k='o'), tst.u(701), 'kurum_10', 'bağla')$$, 'kontenjanı', 'uzman kotası aşılmaz');
reset role;
select tst.check((select seat_limit = 25 and plan = 'clinic' and period_end::date >= current_date + 330 from public.clinics where id = tst.u(700)), 'ekip 25 kişilik, bitişten 30 gün sonraya kadar açık');
select tst.check(public.clinic_billing_state(tst.u(700)) = 'manual', 'uygulama satın alma istemez');
set role authenticated;
select public.admin_org_stage((select v::uuid from tst.kv where k='o'), 'bitti', 'erken bitiş');
reset role;
select tst.check((select period_end between now() + interval '29 days' and now() + interval '32 days' from public.clinics where id = tst.u(700)), 'erken bitişte 30 gün geçiş');
set role authenticated;
select tst.as_user(tst.u(14));
select tst.check(public.org_preview((select v from tst.kv where k='ortak')) ->> 'error' = 'invalid_code', 'biten kurumun kodu çalışmaz');
select tst.as_user(tst.u(2));
select tst.check(public.org_mine() ->> 'open' = 'false', 'aile programın bittiğini görür');

-- saklama ve denetim kaydı
reset role;
select tst.check(public.org_prune() = 0, '90 gün dolmadan silinmez');
update public.orgs set starts_on = current_date - 300, ends_on = current_date - 95;
select tst.check(public.org_prune() = 12, '90 gün sonra 12 katılım silinir');
select tst.check((select count(*) from public.org_codes) = 0, 'kodlar da silinir');
select tst.check((select count(*) from public.families) >= 14, 'ailelere dokunulmaz');
select tst.check(not exists (select 1 from public.admin_audit where target_type = 'org' and (before::text || after::text) ilike '%ornek.com%'), 'iletişim kişisi denetim kaydında yok');
