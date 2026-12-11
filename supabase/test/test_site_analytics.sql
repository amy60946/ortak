-- Tanıtım siteleri ölçümü (proposed/20261211100000_site_analytics.sql)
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
create or replace function tst.fails(sql text, msg text) returns void language plpgsql as $$
begin
  begin execute sql; exception when others then raise notice 'ok (beklenen hata): % → %', msg, sqlerrm; return; end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
grant usage on schema tst to authenticated, anon;
grant execute on all functions in schema tst to authenticated, anon;

insert into auth.users (id, is_anonymous, email) values
  ('00000000-0000-0000-0000-0000000000f1', false, 'owner@example.com'),
  ('00000000-0000-0000-0000-0000000000a1', false, 'aile@example.com');
insert into public.admin_users (user_id, role) values ('00000000-0000-0000-0000-0000000000f1', 'viewer');

-- Yazma yalnız service_role
set role service_role;
select public.site_track('moyo', '/', 'view', '', '', '', '', '', 'mobile');
select public.site_track('moyo', '/', 'view', '', '', '', '', '', 'mobile');
select public.site_track('moyo', '/Ebeveyn/', 'view', '', 'instagram.com', 'ig', '', '', 'desktop');
select public.site_track('moyo', '/', 'entry', '', 'L.Instagram.com', 'Instagram', 'bio', 'lansman', 'mobile');
select public.site_track('mercek', '/fiyat', 'cta', 'appstore', '', '', '', '', 'desktop');
select public.site_track('mercek', '/<script>', 'view', '', '', '', '', '', 'phone');
select public.site_track('baska', '/', 'view');
select public.site_track('moyo', '/', 'tik');
reset role;

select tst.check((select n from public.site_daily where site = 'moyo' and path = '/' and kind = 'view' and device = 'mobile') = 2,
                 'aynı satır artar');
select tst.check((select ref_host from public.site_daily where path = '/ebeveyn/' and kind = 'view') = '',
                 'görüntülemede kaynak tutulmaz, yol küçük harfe iner');
select tst.check((select utm_source || '|' || utm_campaign || '|' || ref_host from public.site_daily where kind = 'entry') = 'instagram|lansman|l.instagram.com',
                 'girişte kaynak ve kampanya küçük harfle tutulur');
select tst.check((select path || '|' || device from public.site_daily where site = 'mercek' and kind = 'view') = '/(diğer)|',
                 'geçersiz yol ve cihaz düzeltilir');
select tst.check((select count(*) from public.site_daily where site not in ('moyo', 'mercek')) = 0
                 and (select sum(n) from public.site_daily) = 6, 'bilinmeyen site ve tür yazılmaz');

-- Gün sınırı: 20 000 satır dolunca yeni satır açılmaz, var olan artar
insert into public.site_daily (day, site, path, kind, n)
select (now() at time zone 'Europe/Istanbul')::date, 'moyo', '/x' || g, 'view', 1 from generate_series(1, 20000) g;
set role service_role;
select public.site_track('moyo', '/yeni-yol', 'view');
select public.site_track('moyo', '/', 'view', '', '', '', '', '', 'mobile');
reset role;
select tst.check(not exists (select 1 from public.site_daily where path = '/yeni-yol'), 'gün sınırında yeni satır açılmaz');
select tst.check((select n from public.site_daily where site = 'moyo' and path = '/' and kind = 'view' and device = 'mobile') = 3,
                 'gün sınırında var olan satır artar');
delete from public.site_daily where path like '/x%';

-- İstemciler tabloya ve yazma işlevine erişemez
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.fails($$select count(*) from public.site_daily$$, 'oturumlu kullanıcı tabloyu okuyamaz');
select tst.fails($$select public.site_track('moyo', '/', 'view')$$, 'oturumlu kullanıcı yazamaz');
select tst.fails($$select public.admin_site_stats()$$, 'yönetici olmayan istatistiği göremez');
select tst.as_user('00000000-0000-0000-0000-0000000000f1', 'aal2');
select tst.check((public.admin_site_stats(30) -> 'totals' ->> 'views')::int = 5, 'yönetici toplam görüntülemeyi görür');
select tst.check((public.admin_site_stats(30) -> 'totals' ->> 'entries')::int = 1, 'giriş sayısı');
select tst.check((public.admin_site_stats(30, 'mercek') -> 'totals' ->> 'cta')::int = 1, 'site süzgeci ve düğme sayısı');
select tst.check(json_array_length(public.admin_site_stats(7) -> 'days') = 7, 'gün dizisi boşluksuz');
select tst.check((public.admin_site_stats(30) -> 'campaigns' -> 0 ->> 'campaign') = 'lansman', 'kampanya listesi');
select tst.fails($$select public.admin_site_stats(30, 'baska')$$, 'bilinmeyen site reddedilir');
reset role;
set role anon;
select tst.fails($$select public.site_track('moyo', '/', 'view')$$, 'anon yazamaz');
reset role;
