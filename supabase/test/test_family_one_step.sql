-- Öneriyi kabul ve uzmandan ayrılma tek işlemde (20261227260000_family_one_step.sql)
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if; raise notice 'ok: %', msg; end $$;
create or replace function tst.fails(sql text, msg text, h text default null) returns void language plpgsql as $$
declare gh text;
begin
  begin execute sql; exception when others then
    get stacked diagnostics gh = pg_exception_hint;
    if sqlerrm like 'TEST BAŞARISIZ%' or (h is not null and gh is distinct from h) then raise exception 'TEST BAŞARISIZ (gelen % / %): %', sqlerrm, gh, msg; end if;
    raise notice 'ok (beklenen hata): % → %', msg, sqlerrm; return;
  end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
create or replace function tst.u(x text) returns uuid language sql immutable as $$ select ('00000000-0000-0000-0000-' || lpad(x, 12, '0'))::uuid $$;
create or replace function tst.as_user(x text) returns void language sql as $$ select set_config('request.jwt.claim.sub', tst.u(x)::text, false) $$;
-- satır düzeyi güvenlik olmadan okuma
create or replace function tst.st(x text) returns text language sql security definer as $$ select status || ':' || coalesce(right(task_id::text, 3), '-') from public.clinic_task_suggestions where id = tst.u(x) $$;
create or replace function tst.task(x text) returns public.tasks language sql security definer as $$ select t from public.tasks t where id = tst.u(x) $$;
create or replace function tst.links() returns text language sql security definer as $$ select string_agg(right(id::text, 3) || ':' || status, ',' order by id) from public.clinic_links $$;
create or replace function tst.kabul(s text, t text, title text) returns jsonb language sql as $$
  select jsonb_build_object('suggestion_id', tst.u(s), 'id', tst.u(t), 'task', jsonb_build_object('title', title, 'start_date', current_date),
    'children', jsonb_build_array(jsonb_build_object('child_id', tst.u('c01'), 'difficulty', 'easy', 'coins', 5))) $$;
grant usage on schema tst to authenticated, anon;
grant execute on all functions in schema tst to authenticated, anon;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  (tst.u('a01'), false, '{"nickname":"Anne"}'), (tst.u('e01'), false, '{"nickname":"Yabancı"}'),
  (tst.u('d01'), false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}');
insert into public.children (id, family_id, name, avatar)
  select tst.u(c), p.family_id, n, 'kedi' from (values ('c01', 'a01', 'Mira'), ('c02', 'a01', 'Can'), ('c0e', 'e01', 'Efe')) v(c, u, n) join public.profiles p on p.id = tst.u(v.u);
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
  select tst.u('b' || right(c.id::text, 2)), m.clinic_id, m.id, c.family_id, c.id, (select p.id from public.profiles p where p.family_id = c.family_id limit 1)
    from public.clinicians m, public.children c where m.id = tst.u('d01');
insert into public.tasks (id, family_id, created_by, title, start_date, recurring, repeat_kind)
  select tst.u(x), p.family_id, p.id, 'Var olan ' || x, current_date + d, true, 'daily' from public.profiles p, (values ('701', -5), ('702', -5), ('703', 3)) v(x, d) where p.id = tst.u('a01');
insert into public.task_assignments (task_id, child_id, family_id, difficulty, coins)
  select t.id, tst.u('c01'), t.family_id, 'easy', 5 from public.tasks t;
insert into public.clinic_task_suggestions (id, link_id, clinic_id, family_id, child_id, title, status, kind, target_task_id, change_remove, created_by)
  select tst.u(v.id), l.id, l.clinic_id, l.family_id, l.child_id, v.id, v.s, v.k, case when v.t is not null then tst.u(v.t) end, v.r, tst.u('d01')
    from (values ('501', 'pending', 'new', null, false), ('502', 'pending', 'new', null, false), ('503', 'pending', 'new', null, false), ('504', 'pending', 'new', null, false),
                 ('505', 'pending', 'change', '701', false), ('506', 'pending', 'change', '702', true), ('507', 'pending', 'change', '703', true), ('508', 'draft', 'new', null, false)) v(id, s, k, t, r)
    join public.clinic_links l on l.id = tst.u('b01');

set role authenticated;
select tst.as_user('a01');

-- 1. Ya hepsi ya hiçbiri: ikinci rutin geçersizse ilki de eklenmez, karar da yazılmaz
select tst.fails($$select public.family_suggestions_accept(jsonb_build_array(tst.kabul('501', '801', 'Kitap oku'), tst.kabul('502', '802', '')))$$, 'başlıksız rutin bütün isteği durdurur');
select tst.check(tst.st('501') = 'pending:-' and tst.st('502') = 'pending:-' and tst.task('801') is null, 'yarım kayıt yok');

-- 2. Paket: ikisi kabul, biri şimdilik değil; rutin, çocuk ataması, karar ve bağ birlikte
select tst.check(public.family_suggestions_accept(jsonb_build_array(tst.kabul('501', '801', 'Kitap oku'), tst.kabul('502', '802', 'Diş fırçala')), array[tst.u('503')]) = 3, 'üç karar');
select tst.check(tst.st('501') = 'accepted:801' and tst.st('502') = 'accepted:802' and tst.st('503') = 'declined:-', 'kararlar ve rutin bağı');
select tst.check((select count(*) = 2 from public.task_assignments where task_id in (tst.u('801'), tst.u('802')) and child_id = tst.u('c01')), 'çocuk atandı');

-- 3. Yanıtı kaybolan istek yeniden gelirse ikinci rutin oluşmaz; başka kararla gelirse açık hata
select tst.check(public.family_suggestions_accept(jsonb_build_array(tst.kabul('501', '801', 'Kitap oku'), tst.kabul('502', '802', 'Diş fırçala')), array[tst.u('503')]) = 0, 'tekrar zararsız');
select tst.fails($$select public.family_suggestions_accept(jsonb_build_array(tst.kabul('501', '899', 'Kitap oku')))$$, 'öteki ebeveyn daha önce kabul etmiş', 'already_decided');
select tst.fails($$select public.family_suggestions_accept('[]', array[tst.u('501')])$$, 'kabul edilen öneri sonradan reddedilmez', 'already_decided');
select tst.check(tst.task('899') is null and (select count(*) = 5 from public.tasks), 'rutin bir kez eklendi');

-- 4. Değişiklik önerisi: hedef rutin güncellenir; "artık yapılmasın" bugün bitirir, başlamamışı siler
select tst.fails($$select public.family_suggestions_accept(jsonb_build_array(jsonb_build_object('suggestion_id', tst.u('505'), 'id', tst.u('702'), 'task', '{"reminder": "08:15"}'::jsonb)))$$, 'başka rutine uygulanamaz');
select tst.check(public.family_suggestions_accept(jsonb_build_array(jsonb_build_object('suggestion_id', tst.u('505'), 'task', '{"reminder": "08:15"}'::jsonb),
  jsonb_build_object('suggestion_id', tst.u('506')), jsonb_build_object('suggestion_id', tst.u('507')))) = 3, 'üç değişiklik');
select tst.check(((tst.task('701')).reminder)::text like '08:15%' and (tst.task('701')).title = 'Var olan 701' and (tst.task('702')).end_date = public.tr_today() and tst.task('703') is null, 'değişiklikler uygulandı');
select tst.check(tst.st('505') = 'accepted:-' and tst.st('506') = 'accepted:-' and tst.st('507') = 'accepted:-', 'değişiklik kararı yazıldı; silinen rutinin kararı da uzmanda durur');
select tst.check(public.family_suggestions_accept(jsonb_build_array(jsonb_build_object('suggestion_id', tst.u('507')))) = 0, 'silinen rutinin isteği yeniden gelirse zararsız');
select tst.fails($$select public.family_suggestions_accept(jsonb_build_array(tst.kabul('504', '804', 'Atamasız') || '{"children": []}'))$$, 'çocuğa atanmayan rutin kabul sayılmaz');
select tst.fails($$select public.family_suggestions_accept(jsonb_build_array(tst.kabul('504', '804', 'Kardeşe') || jsonb_build_object('children', jsonb_build_array(jsonb_build_object('child_id', tst.u('c02'), 'difficulty', 'easy', 'coins', 5)))))$$, 'yalnız kardeşe atanan rutin kabul sayılmaz');
select tst.check(tst.st('504') = 'pending:-' and tst.task('804') is null, 'atamasız kabul geri alındı');

-- 5. Sınırlar: taslak, yabancı aile, boş, yinelenen, oturumsuz
select tst.fails($$select public.family_suggestions_accept(jsonb_build_array(tst.kabul('508', '808', 'Taslak')))$$, 'taslak öneri aileye görünmez');
select tst.fails($$select public.family_suggestions_accept('[]')$$, 'boş liste');
select tst.fails($$select public.family_suggestions_accept(null)$$, 'liste yok');
select tst.fails($$select public.family_suggestions_accept(jsonb_build_array(tst.kabul('504', '804', 'A')), array[tst.u('504')])$$, 'aynı öneri hem kabul hem ret');
select tst.as_user('e01');
select tst.fails($$select public.family_suggestions_accept(jsonb_build_array(tst.kabul('504', '804', 'Yabancı')))$$, 'başka aile kabul edemez');
select tst.as_user('d01');
select tst.fails($$select public.family_suggestions_accept(jsonb_build_array(tst.kabul('504', '804', 'Uzman')))$$, 'uzman aile yerine kabul edemez');
select tst.check(tst.st('504') = 'pending:-' and tst.task('804') is null, 'öneri bekliyor');

-- 6. Uzmandan ayrılma: listede yabancı paylaşım varsa hiçbiri bitmez; ikisi birlikte biter; tekrar zararsız
select tst.fails($$select public.family_links_revoke(array[tst.u('b01'), tst.u('b02')])$$, 'uzman bu yolu kullanamaz');
select tst.as_user('a01');
select tst.fails($$select public.family_links_revoke(array[tst.u('b01'), tst.u('b0e')])$$, 'yabancı paylaşım listede');
select tst.check(tst.links() = 'b01:active,b02:active,b0e:active', 'hiçbiri değişmedi');
select tst.fails($$select public.family_links_revoke('{}')$$, 'boş liste');
select tst.fails($$select public.family_links_revoke(null)$$, 'liste yok');
select tst.fails($$select public.family_links_revoke(array[tst.u('b01'), null])$$, 'boş kimlik');
select tst.check(public.family_links_revoke(array[tst.u('b01'), tst.u('b02'), tst.u('b01')]) = 2 and tst.links() = 'b01:revoked,b02:revoked,b0e:active', 'iki çocuk birlikte ayrıldı');
select tst.check(public.family_links_revoke(array[tst.u('b01'), tst.u('b02')]) = 0, 'tekrar zararsız');
reset role;
-- bekleyen değişiklik önerisi hedefsiz kalamaz; rutin silinince birlikte gider
select tst.fails($$update public.clinic_task_suggestions set status = 'pending' where id = tst.u('507')$$, 'hedefi olmayan değişiklik önerisi yeniden beklemeye alınamaz');
select tst.check((select count(*) = 2 from public.clinic_links where revoked_by = tst.u('a01') and revoked_at is not null), 'kimin ayırdığı yazıldı');

set role anon;
select tst.fails($$select public.family_suggestions_accept('[]')$$, 'anon kabul edemez');
select tst.fails($$select public.family_links_revoke('{}')$$, 'anon ayıramaz');
reset role;
