-- Silinenler listesi (migrations/20261228170000_deleted_ledger.sql)
\set ON_ERROR_STOP on

create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false);
end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
create or replace function tst.fails(sql text, msg text) returns void language plpgsql as $$
begin
  begin
    execute sql;
  exception when others then
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.cnt(t text) returns bigint language plpgsql as $$
declare n bigint;
begin
  execute format('select count(*) from %s', t) into n;
  return n;
exception when insufficient_privilege then return 0;
end $$;
create table if not exists tst.kv (k text primary key, v text);
grant usage on schema tst to anon, authenticated;
grant all on tst.kv to authenticated;
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, 'anne@test.local', '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, 'baba@test.local', '{"nickname":"Baba"}');
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c001', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Nazlı', 'kedi'),
  ('00000000-0000-0000-0000-00000000c002', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Efe', 'kedi'),
  ('00000000-0000-0000-0000-00000000c003', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Can', 'kedi');
select tst.check(public.deleted_ledger_export() = '[]'::jsonb, 'silinen yokken liste boş');

-- hesap silinince hesap ve çocuğu, tek çocuk silinince yalnız o çocuk yazılır
insert into tst.kv select 'aile2', family_id::text from public.profiles where id = '00000000-0000-0000-0000-0000000000a2';
select public.account_delete_of('00000000-0000-0000-0000-0000000000a2');
delete from public.children where id = '00000000-0000-0000-0000-00000000c002';
select tst.check((select count(*) from public.deleted_ledger where kind = 'account') = 1 and (select count(*) from public.deleted_ledger where kind = 'child') = 2
  and (select count(*) from public.deleted_ledger where kind = 'family') = 1, 'bir hesap, iki çocuk, bir aile listede');
-- silme 5 gün önce olmuş gibi: dönüşten sonra süreler o günden sayılmalı
update public.deleted_ledger set deleted_at = now() - interval '5 days';
insert into tst.kv select 'liste', public.deleted_ledger_export()::text;
select tst.check((select v from tst.kv where k = 'liste') !~ '(Can|Efe|baba|test\.local)', 'listede ad ve e-posta yok');

-- yedekten dönülmüş gibi: aynı kimlikler geri gelir, liste yeniden siler, kalanlara dokunmaz
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000a2', false, 'baba@test.local', '{"nickname":"Baba"}');
insert into public.families (id) select v::uuid from tst.kv where k = 'aile2';   -- yedekte ailenin kimliği de aynıdır
update public.profiles set family_id = (select v::uuid from tst.kv where k = 'aile2') where id = '00000000-0000-0000-0000-0000000000a2';
insert into public.children (id, family_id, name, avatar) values
  ('00000000-0000-0000-0000-00000000c002', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1'), 'Efe', 'kedi'),
  ('00000000-0000-0000-0000-00000000c003', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'), 'Can', 'kedi');
select tst.check((public.deleted_replay((select v::jsonb from tst.kv where k = 'liste')) ->> 'hesap')::integer = 1, 'dönen hesap yeniden silindi');
select tst.check(not exists (select 1 from public.children where id in ('00000000-0000-0000-0000-00000000c002', '00000000-0000-0000-0000-00000000c003')), 'dönen çocuklar yeniden silindi');
select tst.check(exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a1') and exists (select 1 from public.children where id = '00000000-0000-0000-0000-00000000c001'), 'silinmemiş aile ve çocuk durur');
select tst.check(public.deleted_replay((select v::jsonb from tst.kv where k = 'liste')) = '{"hesap": 0, "cocuk": 0, "kalan": 0, "bakilacak": []}'::jsonb, 'ikinci çalıştırma bir şey silmez');
select tst.fails($$select public.deleted_replay('{}'::jsonb)$$, 'liste olmayan veri reddedilir');

select tst.check((select bool_and(deleted_at between now() - interval '5 days 1 hour' and now() - interval '4 days 23 hours') and count(*) = 4 from public.deleted_ledger where kind <> 'family' or id::text = (select v from tst.kv where k = 'aile2')), 'yeniden silinen satırlar özgün silme saatini korur');
delete from public.children where id = '00000000-0000-0000-0000-00000000c001';
select tst.check((select deleted_at > now() - interval '1 hour' from public.deleted_ledger where id = '00000000-0000-0000-0000-00000000c001'), 'sonraki olağan silme bugünün saatiyle yazılır');

-- uzmanın 30 gün salt okunur kayıtlarıyla birlikte (öneri 20261228190000 kuruluysa): süre dönüş gününden değil ilk silmeden sayılır
do $$
declare fam uuid; r jsonb;
begin
  if to_regclass('public.clinic_kept_records') is null then return; end if;
  insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
    ('00000000-0000-0000-0000-0000000000d1', false, 'ece@test.local', '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}'),
    ('00000000-0000-0000-0000-0000000000a3', false, 'dede@test.local', '{"nickname":"Dede"}');
  select family_id into fam from public.profiles where id = '00000000-0000-0000-0000-0000000000a3';
  insert into public.children (id, family_id, name, avatar) values ('00000000-0000-0000-0000-00000000c004', fam, 'Ada', 'kedi'), ('00000000-0000-0000-0000-00000000c005', fam, 'Ela', 'kedi');
  insert into public.clinic_links (clinic_id, clinician_id, family_id, child_id)
    select m.clinic_id, m.id, fam, c.id from public.clinicians m, public.children c where m.id = '00000000-0000-0000-0000-0000000000d1' and c.family_id = fam;
  insert into public.clinic_notes (link_id, clinic_id, author_id, body) select l.id, l.clinic_id, l.clinician_id, 'Not' from public.clinic_links l where l.family_id = fam;
  r := public.deleted_replay(jsonb_build_array(
    jsonb_build_object('kind', 'child', 'id', '00000000-0000-0000-0000-00000000c004', 'at', now() - interval '31 days'),
    jsonb_build_object('kind', 'child', 'id', '00000000-0000-0000-0000-00000000c005', 'at', now() - interval '10 days'),
    jsonb_build_object('kind', 'account', 'id', '00000000-0000-0000-0000-0000000000a3', 'at', now() - interval '10 days'),
    jsonb_build_object('kind', 'family', 'id', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a3'), 'at', now() - interval '10 days')));
  perform tst.check(r = '{"hesap": 1, "cocuk": 1, "kalan": 0, "bakilacak": []}'::jsonb, 'birlikte: hesap ve çocuklar yeniden silindi');
  perform tst.check((select count(*) = 1 and bool_and(child_label = 'Ela' and jsonb_array_length(notes) = 1
      and keep_until between now() + interval '19 days 23 hours' and now() + interval '20 days 1 hour') from public.clinic_kept_records),
    'birlikte: 10 gün önce silinenin notları 20 gün daha durur, 30 günü geçenin kopyası açılmaz');
end $$;

-- eksik satır: hiçbir şey silinmez
select tst.fails($$select public.deleted_replay('[{"kind":"child","id":"00000000-0000-0000-0000-00000000c001"}]'::jsonb)$$, 'saatsiz satır reddedilir');
select tst.fails($$select public.deleted_replay('[{"kind":"baska","id":"00000000-0000-0000-0000-00000000c001","at":"2026-12-01"}]'::jsonb)$$, 'bilinmeyen tür reddedilir');

-- yedekten sonra ikinci ebeveyn katılmış, ilk ebeveyn hesabını silmişti: aile gerçekte silinmedi, yeniden silme onu götürmez
insert into auth.users (id, is_anonymous, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a7', false, 'yedi@test.local', '{"nickname":"Yedi"}'),
  ('00000000-0000-0000-0000-0000000000d7', false, 'uzman7@test.local', '{"account":"clinician","clinic_name":"Yedi","name":"Dr. Yedi"}');
insert into public.children (id, family_id, name, avatar) values ('00000000-0000-0000-0000-00000000c007', (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a7'), 'Ada', 'kedi');
do $$
declare r jsonb;
begin
  r := public.deleted_replay(jsonb_build_array(
    jsonb_build_object('kind', 'account', 'id', '00000000-0000-0000-0000-0000000000a7', 'at', now() - interval '1 day'),
    jsonb_build_object('kind', 'account', 'id', '00000000-0000-0000-0000-0000000000d7', 'at', now() - interval '1 day')));
  perform tst.check((r ->> 'hesap')::int = 0 and (r ->> 'kalan')::int = 2 and jsonb_array_length(r -> 'bakilacak') = 2, 'silinmemiş aile ve klinik: hesap elle bakılacaklara düşer');
  perform tst.check(exists (select 1 from public.children where id = '00000000-0000-0000-0000-00000000c007'), 'silinmemiş çocuğun kaydı durur');
  r := public.deleted_replay(jsonb_build_array(
    jsonb_build_object('kind', 'account', 'id', '00000000-0000-0000-0000-0000000000d7', 'at', now() - interval '1 day'))
    || coalesce((select jsonb_agg(jsonb_build_object('kind', 'clinic', 'id', m.clinic_id, 'at', now() - interval '1 day'))
                   from public.clinic_members m where m.clinician_id = '00000000-0000-0000-0000-0000000000d7'), '[]'::jsonb));
  perform tst.check((r ->> 'hesap')::int = 1 and (r ->> 'kalan')::int = 0, 'kliniği de silinmiş uzman yeniden silinir');
end $$;
-- belgedeki elle adım (yerel/yedekten-donme.md): yalnız hesap gider, çocuğun kaydı aileyle durur
delete from auth.users where id = '00000000-0000-0000-0000-0000000000a7';
select tst.check(not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000000a7')
  and exists (select 1 from public.children where id = '00000000-0000-0000-0000-00000000c007'), 'elle bakılan hesap silinince çocuğun kaydı durur');

-- istemciye kapalı; 30 gün sonra silinir
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.fails('select * from public.deleted_ledger', 'liste istemciye kapalı');
select tst.fails('select public.deleted_ledger_export()', 'dışa alma istemciye kapalı');
select tst.fails($$select public.deleted_replay('[]'::jsonb)$$, 'yeniden silme istemciye kapalı');
reset role;
update public.deleted_ledger set deleted_at = now() - interval '31 days' where id = '00000000-0000-0000-0000-0000000000a2';
select public.deleted_ledger_prune();
select tst.check(not exists (select 1 from public.deleted_ledger where deleted_at < now() - interval '29 days')
  and exists (select 1 from public.deleted_ledger where kind = 'child' and id = '00000000-0000-0000-0000-00000000c002'), 'süresi dolan silindi, yenisi durur');
