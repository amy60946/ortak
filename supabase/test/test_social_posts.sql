-- Paylaşım kaydı (migrations/20261229200000_social_posts.sql): yalnız sunucu anahtarı; sürüm denetimi
\set ON_ERROR_STOP on
create schema if not exists tst;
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
grant usage on schema tst to anon, authenticated, service_role;
grant execute on all functions in schema tst to anon, authenticated, service_role;

set role anon;
select tst.fails($$ select count(*) from public.social_posts $$, 'oturumsuz okuyamaz');
reset role;
set role authenticated;
select tst.fails($$ select count(*) from public.social_posts $$, 'oturumlu kullanıcı okuyamaz');
select tst.fails($$ insert into public.social_posts (id, post) values (gen_random_uuid(), '{}') $$, 'oturumlu kullanıcı yazamaz');
reset role;

set role service_role;
insert into public.social_posts (id, post) values ('00000000-0000-0000-0000-0000000000d1', '{"title":"ilk"}') on conflict (id) do nothing;
insert into public.social_posts (id, post) values ('00000000-0000-0000-0000-0000000000d1', '{"title":"ikinci"}') on conflict (id) do nothing;
select tst.check((select count(*) = 1 and min(post ->> 'title') = 'ilk' and min(status) = 'draft' from public.social_posts), 'aynı kimlik ikinci kez kayıt açmaz');
update public.social_posts set status = 'planning', rev = 1 where id = '00000000-0000-0000-0000-0000000000d1' and rev = 0;
update public.social_posts set status = 'scheduled', rev = 1 where id = '00000000-0000-0000-0000-0000000000d1' and rev = 0;
select tst.check((select status = 'planning' from public.social_posts), 'eski sürümü okuyan yazamaz');
select tst.fails($$ update public.social_posts set status = 'yayinda' $$, 'bilinmeyen durum yazılamaz');
select tst.fails($$ update public.social_posts set post = '[]' $$, 'içerik nesne olmalı');
delete from public.social_posts;
reset role;

select tst.check((select public and file_size_limit = 50000000 from storage.buckets where id = 'social-media'), 'medya kovası kuruldu');
select tst.check(not exists (select 1 from pg_policies where schemaname = 'storage' and (coalesce(qual, '') || coalesce(with_check, '')) like '%social-media%'),
                 'medya kovasına kullanıcı yükleme ya da silme kuralı yok');
