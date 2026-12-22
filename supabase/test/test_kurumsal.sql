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
select tst.fails('select public.org_reports_close()', 'permission denied', 'çeyrek kapanışı kapalı');
select tst.fails($$select public.org_report_make(tst.u(1), current_date)$$, 'permission denied', 'özet üretimi yalnız sunucuda');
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
select tst.fails($$select public.admin_org_code_add((select v::uuid from tst.kv where k='o'), '', 'kod')$$, 'yalnız pilot', 'başlamadan kod yok');
select public.admin_org_check((select v::uuid from tst.kv where k='o'), 'izin', true, 'yazı alındı');
select public.admin_org_stage((select v::uuid from tst.kv where k='o'), 'aktif', 'sözleşme tamam');
select tst.fails($$select public.admin_org_check((select v::uuid from tst.kv where k='o'), 'veri', false, 'geri al')$$, 'geri alınamaz', 'sürerken zorunlu madde geri alınmaz');
select tst.fails($$select public.admin_org_check((select v::uuid from tst.kv where k='o'), 'veri', null, 'geri al')$$, 'Geçersiz', 'boş değer zorunlu maddeyi silmez');
select tst.fails($$select public.admin_org_stage((select v::uuid from tst.kv where k='o'), 'aday', 'geri')$$, 'geri alınamaz', 'süren program adaya dönmez');

-- kodlar
insert into tst.kv select 'ortak', public.admin_org_code_add((select v::uuid from tst.kv where k='o'), 'Ortak', 'kod');
select tst.as_user(tst.u(1));
select tst.fails($$select public.org_preview((select v from tst.kv where k='ortak'))$$, 'şu an kapalı', 'bayrak kapalıyken kod gösterilmez');
select tst.fails($$select public.org_join((select v from tst.kv where k='ortak'), 'kurum-v1')$$, 'şu an kapalı', 'bayrak kapalıyken katılım yok');
reset role;
update public.feature_flags set enabled = true where key = 'kurumsal';
set role authenticated;
select tst.as_user(tst.u(1));
select tst.check(public.org_preview((select lower(v) from tst.kv where k='ortak')) ->> 'name' = 'Örnek Okul', 'küçük harfle yazılan kod kurumu gösterir');
select tst.fails($$select public.org_join((select v from tst.kv where k='ortak'), '')$$, 'Bilgilendirme', 'metin sürümü zorunlu');
select tst.check(public.org_join((select v from tst.kv where k='ortak'), 'kurum-v1') ->> 'open' = 'true', 'kodla katılır');
reset role;
select tst.check(public.family_access_of(public.my_family_id()) ->> 'state' <> 'premium', 'kod ücretli özellik açmaz');
set role authenticated;
select tst.check(public.my_data_export() -> 'kurum_programi' ->> 'kurum' = 'Örnek Okul', 'Verimi indir katılımı içerir');
select tst.as_user(tst.u(2));
select tst.check(public.org_preview((select v from tst.kv where k='ortak')) ->> 'name' = 'Örnek Okul', 'kullanılmış kod da aynı yanıtı verir (kimin kullandığı anlaşılmaz)');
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

-- özet: çeyrek, eşik ve yuvarlama
reset role;
insert into tst.kv values ('q', (date_trunc('quarter', public.org_today()::timestamp) - interval '3 months')::date::text), ('q2', (date_trunc('quarter', public.org_today()::timestamp) - interval '6 months')::date::text);
update public.orgs set starts_on = (select v::date from tst.kv where k='q2') + 5;
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', (select v::date + 40 from tst.kv where k='q') from generate_series(1, 9) n on conflict do nothing;
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', (select v::date + 40 from tst.kv where k='q2') from generate_series(1, 11) n on conflict do nothing;
update public.org_families set joined_at = (select v::date + 10 from tst.kv where k='q2');
grant select on tst.kv to authenticated;
set role authenticated;
select tst.as_user(tst.u(91), 'aal2');
select tst.fails($$select public.admin_org_report((select v::uuid from tst.kv where k='o'), (select v::date + 1 from tst.kv where k='q'))$$, 'takvim çeyreği', 'kayan dönem yok');
select tst.fails($$select public.admin_org_report((select v::uuid from tst.kv where k='o'), date_trunc('quarter', current_date)::date)$$, 'tamamlanmış', 'bitmemiş çeyrek yok');
select tst.check((public.admin_org_report((select v::uuid from tst.kv where k='o'), (select v::date from tst.kv where k='q')) ->> 'joined')::int = 10, '12 aile 10 görünür');
select tst.check(public.admin_org_report((select v::uuid from tst.kv where k='o'), (select v::date from tst.kv where k='q')) ->> 'opened' is null, '9 aile gizlenir');
select tst.check(public.admin_org_report((select v::uuid from tst.kv where k='o'), (select v::date from tst.kv where k='q')) ->> 'linked_families' is null, 'sıfır da gizlenir');
select tst.check((public.admin_org_report((select v::uuid from tst.kv where k='o'), (select v::date from tst.kv where k='q2')) ->> 'opened')::int = 10, '11 aile 10 görünür');
reset role;
insert into public.activity_days (user_id, app, day) select tst.u(n), 'parent', (select v::date + 40 from tst.kv where k='q') from generate_series(10, 11) n on conflict do nothing;
set role authenticated;
select tst.check(public.admin_org_report((select v::uuid from tst.kv where k='o'), (select v::date from tst.kv where k='q')) ->> 'opened' is null, 'aynı çeyrek yeniden hesaplanmaz');
reset role;
select tst.as_user(tst.u(90), 'aal2');
select tst.check(not exists (select 1 from public.org_families f where public.admin_org((select v::uuid from tst.kv where k='o'))::text like '%' || f.family_id || '%'), 'panel hiçbir katılan ailenin kimliğini dönmez');
set role authenticated;

-- Moyo Mercek ekibi
reset role;
insert into public.clinics (id, name) values (tst.u(700), 'Rehberlik Servisi'), (tst.u(701), 'Rehberlik 2');
set role authenticated;
select tst.as_user(tst.u(90), 'aal2');
select tst.check((select count(*) from public.billing_plans where id like 'kurum%') = 0, 'kurum paketleri uygulamada listelenmez');
select tst.fails($$select public.admin_org_clinic_attach((select v::uuid from tst.kv where k='o'), tst.u(700), 'clinic_yearly', 'bağla')$$, 'Kurum paketini', 'mağaza paketi bağlanmaz');
select public.admin_org_clinic_attach((select v::uuid from tst.kv where k='o'), tst.u(700), 'kurum_25', 'bağla');
select tst.fails($$select public.admin_org_clinic_attach((select v::uuid from tst.kv where k='o'), tst.u(701), 'kurum_10', 'bağla')$$, 'kontenjanı', 'uzman kotası aşılmaz');
select tst.fails($$select public.admin_org_save((select v::uuid from tst.kv where k='o'), '{"clinician_quota":10}', 'azalt')$$, 'Uzman kontenjanı', 'uzman kotası kullanımın altına inmez');
select tst.fails($$select public.admin_org_save((select v::uuid from tst.kv where k='o'), '{"family_quota":5}', 'azalt')$$, 'Aile kontenjanı', 'aile kotası kullanımın altına inmez');
reset role;
insert into auth.users (id, email) select tst.u(n), 'uzman' || n || '@ornek.test' from generate_series(40, 50) n on conflict do nothing;
insert into public.clinicians (id, clinic_id, name) select tst.u(n), tst.u(700), 'Uzman ' || n from generate_series(40, 50) n;
insert into public.clinic_members (clinic_id, clinician_id) select tst.u(700), tst.u(n) from generate_series(40, 50) n on conflict do nothing;
set role authenticated;
select tst.fails($$select public.admin_org_clinic_attach((select v::uuid from tst.kv where k='o'), tst.u(700), 'kurum_10', 'küçült')$$, 'etkin uzman sayısı', 'paket etkin uzman sayısının altına inmez');
select tst.fails($$select public.admin_clinic_grant(tst.u(701), 'kurum_100', now() + interval '90 days', 'elle')$$, 'Kurumlar sayfasından', 'kurum paketi sözleşmesiz verilmez');
select tst.fails($$select public.admin_clinic_revoke(tst.u(700), 'elle kaldır')$$, 'Elle verilmiş', 'elle kaldırma kurum üyeliğine dokunmaz');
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

-- süresi dolan kurum paketinden sonra mağaza aboneliği devreye girer
reset role;
select public.billing_apply('app_store', 'magaza-1', tst.u(700), 'clinic_yearly', 'active', now() + interval '200 days', true);
update public.billing_subscriptions set period_end = now() - interval '1 hour' where external_id like 'org:%';
update public.clinics set period_end = now() - interval '1 hour' where id = tst.u(700);
select tst.check(not public.clinic_active(tst.u(700)), 'kurum paketi doldu');
select tst.check(public.org_refresh_clinics() = 1, 'dolan kurum paketi yeniden hesaplanır');
select tst.check(public.clinic_active(tst.u(700)), 'mağaza aboneliği geri gelir');
select tst.check((select billing_source from public.clinics where id = tst.u(700)) = 'app_store', 'kaynak mağaza');

-- dolmuş ekibi ayırmak yeni süre vermez
set role authenticated;
select tst.as_user(tst.u(90), 'aal2');
select public.admin_org_clinic_detach((select v::uuid from tst.kv where k='o'), tst.u(700), 'ayır');
reset role;
select tst.check((select period_end < now() from public.billing_subscriptions where external_id like 'org:%'), 'ayırma süreyi uzatmaz');

-- işveren: ekip bağlanmaz, küçük kontenjan yok; biten kurum temiz açılır
set role authenticated;
insert into tst.kv values ('i', public.admin_org_save(null, jsonb_build_object('name', 'Örnek AŞ', 'kind', 'isveren', 'family_quota', 5, 'clinician_quota', 10, 'starts_on', current_date - 10, 'ends_on', current_date + 100), 'aday')::text);
select public.admin_org_check((select v::uuid from tst.kv where k='i'), 'sozlesme', true, 'imza');
select public.admin_org_check((select v::uuid from tst.kv where k='i'), 'veri', true, 'imza');
select tst.fails($$select public.admin_org_stage((select v::uuid from tst.kv where k='i'), 'pilot', 'başla')$$, 'en az 10', 'işverende küçük kontenjan yok');
select public.admin_org_save((select v::uuid from tst.kv where k='i'), '{"family_quota":50}', 'düzelt');
select public.admin_org_stage((select v::uuid from tst.kv where k='i'), 'pilot', 'başla');
select tst.fails($$select public.admin_org_clinic_attach((select v::uuid from tst.kv where k='i'), tst.u(701), 'kurum_10', 'bağla')$$, 'İşverene ekip', 'işverene ekip bağlanmaz');
insert into tst.kv values ('ikod', public.admin_org_code_add((select v::uuid from tst.kv where k='i'), '', 'kod'));
select tst.as_user(tst.u(14));
select public.org_join((select v from tst.kv where k='ikod'), 'kurum-v1');
select tst.as_user(tst.u(90), 'aal2');
select public.admin_org_stage((select v::uuid from tst.kv where k='i'), 'bitti', 'bitir');
select tst.fails($$select public.admin_org_save((select v::uuid from tst.kv where k='i'), '{"kind":"okul"}', 'tür')$$, 'değişmez', 'biten programın türü değişmez');
select tst.fails($$select public.admin_org_save((select v::uuid from tst.kv where k='i'), jsonb_build_object('ends_on', current_date + 200), 'tarih')$$, 'değişmez', 'biten programın tarihi (saklama süresi) uzatılamaz');
select tst.fails($$select public.admin_org_stage((select v::uuid from tst.kv where k='i'), 'aktif', 'aç')$$, 'önce aday', 'biten kurum doğrudan etkin olmaz');
select public.admin_org_stage((select v::uuid from tst.kv where k='i'), 'teklif', 'yeni sözleşme');
reset role;
select tst.check((select checks = '{}' and ends_on is null from public.orgs where id = (select v::uuid from tst.kv where k='i')), 'yeni sözleşmede onaylar sıfırdan');
select tst.check(not exists (select 1 from public.org_codes c where c.org_id = (select v::uuid from tst.kv where k='i')) and not exists (select 1 from public.org_families f where f.org_id = (select v::uuid from tst.kv where k='i')), 'eski kod ve katılım taşınmaz');

-- sözleşme çeyrek ortasında bittiyse sonrası özete girmez
insert into public.orgs (id, name, kind, stage, starts_on, ends_on, family_quota)
  select tst.u(800), 'Yarım AŞ', 'isveren', 'bitti', (select v::date from tst.kv where k='q2') + 1, (select v::date from tst.kv where k='q') + 20, 50;
create temp table sakla as select * from public.org_families;
update public.org_families set org_id = tst.u(800);
set role authenticated;
select tst.as_user(tst.u(90), 'aal2');
select tst.check(public.admin_org_report(tst.u(800), (select v::date from tst.kv where k='q')) ->> 'opened' is null, 'bitişten sonraki 40. gün açılışları sayılmaz');
reset role;
select tst.check(public.org_reports_close() = 0, 'hazır özet gece işinde yeniden yazılmaz');
delete from public.org_reports where org_id = tst.u(800);
select tst.check(public.org_reports_close() = 1, 'gece işi biten çeyreğin eksik özetini kaydeder');
update public.org_families f set org_id = s.org_id from sakla s where s.family_id = f.family_id;
delete from public.orgs where id = tst.u(800);

-- düzenleme silmeyi geciktirmez
update public.orgs set ended_at = now() - interval '91 days', ends_on = current_date + 10, updated_at = now() where id = (select v::uuid from tst.kv where k='o');
do $$ begin
  perform tst.check(public.org_prune() = 12, 'bitişten 90 gün sonra silinir, son düzenleme ve ileri tarih geciktirmez');
  raise exception 'geri al';
exception when others then if sqlerrm <> 'geri al' then raise; end if;
end $$;
update public.orgs set ended_at = null, ends_on = current_date - 1 where id = (select v::uuid from tst.kv where k='o');

-- saklama ve denetim kaydı
select tst.check(public.org_prune() = 0, '90 gün dolmadan silinmez');
update public.orgs set starts_on = current_date - 300, ends_on = current_date - 95;
select tst.check(public.org_prune() = 12, '90 gün sonra 12 katılım silinir');
select tst.check((select count(*) from public.org_codes) = 0, 'kodlar da silinir');
select tst.check((select count(*) from public.families) >= 14, 'ailelere dokunulmaz');
select tst.check(not exists (select 1 from public.admin_audit where target_type = 'org' and (coalesce(before::text, '') || coalesce(after::text, '')) ilike '%ornek.com%'), 'iletişim kişisi denetim kaydında yok');
