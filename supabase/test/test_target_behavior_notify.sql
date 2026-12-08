-- Hedef davranış eklenince aileye bildirim (20261207200000_target_behavior_notify.sql; "Moyo Mercek: G1", 7 Aralık 2026):
-- ilk kez aileye görünür olan hedef için ailenin bütün ebeveynlerine tek target_behavior_added; metinde davranışın adı yok;
-- 10 dakika içinde art arda eklenenler okunmamış bildirimde toplanır; bir hedef için en çok bir kez; işareti yalnız sunucu yazar;
-- ebeveyn kaydı kapalı / arşivli / paylaşımı bitmiş hedef bildirilmez; başka aile ve uzman almaz.
\set ON_ERROR_STOP on

create schema if not exists tst;
create or replace function tst.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(u::text, ''), false); end $$;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
-- bildirim sayısı ve son bildirim (süper kullanıcı gözüyle)
create or replace function tst.n(u text) returns bigint language sql security definer as $$
  select count(*) from public.notifications where user_id = u::uuid and kind = 'target_behavior_added' $$;
create or replace function tst.last(u text) returns public.notifications language sql security definer as $$
  select * from public.notifications where user_id = u::uuid and kind = 'target_behavior_added' order by id desc limit 1 $$;
create or replace function tst.flag(b text) returns timestamptz language sql security definer as $$
  select family_notified_at from public.clinic_target_behaviors where id = b::uuid $$;
grant usage on schema tst to authenticated;
grant execute on all functions in schema tst to authenticated;

insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"nickname":"Anne"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, '{"nickname":"Baba"}'),
  ('00000000-0000-0000-0000-0000000000b1', false, '{"nickname":"Komşu"}'),
  ('00000000-0000-0000-0000-0000000000d1', false, '{"account":"clinician","clinic_name":"Mavi","name":"Dr. Ece"}');
-- ikinci ebeveyn aynı ailede
update public.profiles set family_id = (select family_id from public.profiles where id = '00000000-0000-0000-0000-0000000000a1')
 where id = '00000000-0000-0000-0000-0000000000a2';
insert into public.children (id, family_id, name, avatar)
  select '00000000-0000-0000-0000-00000000c0de', family_id, 'Mira', 'tavşan' from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.children (id, family_id, name, avatar)
  select '00000000-0000-0000-0000-00000000c0d2', family_id, 'Efe', 'kedi' from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.clinic_links (id, clinic_id, clinician_id, family_id, child_id, consent_by)
  select x.l::uuid, m.clinic_id, m.id, c.family_id, c.id, '00000000-0000-0000-0000-0000000000a1'
  from public.clinicians m, public.children c,
    (values ('00000000-0000-0000-0000-0000000011a1', '00000000-0000-0000-0000-00000000c0de'),
            ('00000000-0000-0000-0000-0000000011a2', '00000000-0000-0000-0000-00000000c0d2')) as x(l, ch)
  where m.id = '00000000-0000-0000-0000-0000000000d1' and c.id = x.ch::uuid;

set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');

-- 1. ilk hedef: iki ebeveyne birer bildirim; başlıkta çocuğun adı var, davranışın adı yok
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, log_type) values
  ('00000000-0000-0000-0000-0000000080a1', public.my_clinic_id(), '00000000-0000-0000-0000-0000000011a1', 'Kardeşine vurma', 'frequency');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1') = 1 and tst.n('00000000-0000-0000-0000-0000000000a2') = 1,
  'yeni hedef: ailenin iki ebeveynine birer bildirim');
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a1')).title = 'Uzmanın Mira için bir hedef davranış ekledi',
  'başlık: çocuğun adıyla, tekil');
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a1')).title !~* 'vurma' and (tst.last('00000000-0000-0000-0000-0000000000a1')).body !~* 'vurma',
  'başlıkta ve metinde davranışın adı yok');
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a1')).app = 'parent'
  and (tst.last('00000000-0000-0000-0000-0000000000a1')).child_id = '00000000-0000-0000-0000-00000000c0de'
  and (tst.last('00000000-0000-0000-0000-0000000000a1')).data ->> 'behavior_id' = '00000000-0000-0000-0000-0000000080a1'
  and (tst.last('00000000-0000-0000-0000-0000000000a1')).data ->> 'link_id' = '00000000-0000-0000-0000-0000000011a1'
  and ((tst.last('00000000-0000-0000-0000-0000000000a1')).data ->> 'count')::int = 1,
  'bildirim ebeveyn uygulamasına; çocuk, hedef ve paylaşım kimliği taşır');
select tst.check(tst.flag('00000000-0000-0000-0000-0000000080a1') is not null, 'hedef "bildirildi" işaretlendi');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000b1') = 0 and tst.n('00000000-0000-0000-0000-0000000000d1') = 0,
  'başka aile ve ekleyen uzman bildirim almaz');

-- 2. hemen ardından ikinci hedef: yeni satır yok, okunmamış bildirim güncellenir
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, log_type) values
  ('00000000-0000-0000-0000-0000000080a2', public.my_clinic_id(), '00000000-0000-0000-0000-0000000011a1', 'Ekranı kapatırken ağlama', 'abc');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1') = 1 and tst.n('00000000-0000-0000-0000-0000000000a2') = 1,
  'art arda ikinci hedef: yeni bildirim satırı yok');
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a1')).title = 'Uzmanın Mira için 2 hedef davranış ekledi'
  and ((tst.last('00000000-0000-0000-0000-0000000000a1')).data ->> 'count')::int = 2
  and jsonb_array_length((tst.last('00000000-0000-0000-0000-0000000000a1')).data -> 'behavior_ids') = 2
  and (tst.last('00000000-0000-0000-0000-0000000000a1')).data ->> 'behavior_id' = '00000000-0000-0000-0000-0000000080a1',
  'okunmamış bildirim "2 hedef davranış" oldu; iki kimliği taşır, ilk hedef yerinde');

-- 3. düzeltme (ad, strateji, kayıt türü) yeniden bildirmez
update public.clinic_target_behaviors set title = 'Kardeşine vurma (evde)', strategies = '["Sakin kal"]', description = 'Güncel'
 where id = '00000000-0000-0000-0000-0000000080a1';
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1') = 1
  and (tst.last('00000000-0000-0000-0000-0000000000a1')).title = 'Uzmanın Mira için 2 hedef davranış ekledi', 'düzeltme bildirim üretmez');

-- 4. uzman işareti sıfırlayamaz (aileye yeniden bildirim gönderemez), eklerken dolduramaz (bildirimi bastıramaz)
update public.clinic_target_behaviors set family_notified_at = null, description = 'x' where id = '00000000-0000-0000-0000-0000000080a1';
select tst.check(tst.flag('00000000-0000-0000-0000-0000000080a1') is not null and tst.n('00000000-0000-0000-0000-0000000000a1') = 1,
  'işaret sıfırlanamaz; yeniden bildirim yok');

-- 5. ebeveyn okuduktan sonra eklenen hedef yeni bildirimdir (işaret dolu gönderilse de sunucu kendi yazar)
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.mark_notifications_read(null);
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, log_type, family_notified_at) values
  ('00000000-0000-0000-0000-0000000080a3', public.my_clinic_id(), '00000000-0000-0000-0000-0000000011a1', 'Yatma saati direnci', 'duration', now() - interval '1 day');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1') = 2, 'okuyan ebeveyne yeni hedef için yeni bildirim');
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a1')).title = 'Uzmanın Mira için bir hedef davranış ekledi', 'yeni bildirim yeniden tekil');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a2') = 1
  and (tst.last('00000000-0000-0000-0000-0000000000a2')).title = 'Uzmanın Mira için 3 hedef davranış ekledi',
  'okumayan ebeveynde aynı bildirim 3 oldu');
select tst.check(tst.flag('00000000-0000-0000-0000-0000000080a3') > now() - interval '1 minute', 'işareti sunucu yazdı');

-- 6. ebeveyn kaydı kapalı eklenen hedef bildirilmez; kayıt açılınca bir kez bildirilir; kapatıp açmak yinelemez
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, parent_logging) values
  ('00000000-0000-0000-0000-0000000080b1', public.my_clinic_id(), '00000000-0000-0000-0000-0000000011a2', 'Yemekte masadan kalkma', false);
select tst.check(tst.flag('00000000-0000-0000-0000-0000000080b1') is null
  and not exists (select 1 from tst.last('00000000-0000-0000-0000-0000000000a1') x where x.child_id = '00000000-0000-0000-0000-00000000c0d2'),
  'ebeveyn kaydı kapalı hedef bildirilmez');
update public.clinic_target_behaviors set parent_logging = true where id = '00000000-0000-0000-0000-0000000080b1';
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a1')).title = 'Uzmanın Efe için bir hedef davranış ekledi'
  and (tst.last('00000000-0000-0000-0000-0000000000a1')).child_id = '00000000-0000-0000-0000-00000000c0d2',
  'ebeveyn kaydı açılınca bildirilir (öteki çocuğun bildirimiyle birleşmez)');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1') = 3, 'öteki çocuk için ayrı bildirim');
update public.clinic_target_behaviors set parent_logging = false where id = '00000000-0000-0000-0000-0000000080b1';
update public.clinic_target_behaviors set parent_logging = true where id = '00000000-0000-0000-0000-0000000080b1';
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1') = 3
  and ((tst.last('00000000-0000-0000-0000-0000000000a1')).data ->> 'count')::int = 1, 'kapatıp açmak yeniden bildirmez');

-- 7. arşivli eklenen bildirilmez; arşivden çıkınca bir kez
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title, archived) values
  ('00000000-0000-0000-0000-0000000080b2', public.my_clinic_id(), '00000000-0000-0000-0000-0000000011a2', 'Ödev başında oyalanma', true);
select tst.check(tst.flag('00000000-0000-0000-0000-0000000080b2') is null, 'arşivli hedef bildirilmez');
update public.clinic_target_behaviors set archived = false where id = '00000000-0000-0000-0000-0000000080b2';
select tst.check((tst.last('00000000-0000-0000-0000-0000000000a1')).title = 'Uzmanın Efe için 2 hedef davranış ekledi'
  and tst.n('00000000-0000-0000-0000-0000000000a1') = 3, 'arşivden çıkınca bildirilir; aynı çocuğun okunmamış bildiriminde toplanır');

-- 8. tek istekte birden çok hedef: tek bildirim
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select public.mark_notifications_read(null);
select tst.as_user('00000000-0000-0000-0000-0000000000a2');
select public.mark_notifications_read(null);
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into public.clinic_target_behaviors (clinic_id, link_id, title) values
  (public.my_clinic_id(), '00000000-0000-0000-0000-0000000011a1', 'Bir'),
  (public.my_clinic_id(), '00000000-0000-0000-0000-0000000011a1', 'İki'),
  (public.my_clinic_id(), '00000000-0000-0000-0000-0000000011a1', 'Üç');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1') = 4
  and (tst.last('00000000-0000-0000-0000-0000000000a1')).title = 'Uzmanın Mira için 3 hedef davranış ekledi', 'tek istekte üç hedef: tek bildirim');

-- 9. 10 dakikadan eski okunmamış bildirimle birleşmez
reset role;
update public.notifications set created_at = now() - interval '11 minutes' where kind = 'target_behavior_added';
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000d1');
insert into public.clinic_target_behaviors (clinic_id, link_id, title) values
  (public.my_clinic_id(), '00000000-0000-0000-0000-0000000011a1', 'Dört');
select tst.check(tst.n('00000000-0000-0000-0000-0000000000a1') = 5
  and (tst.last('00000000-0000-0000-0000-0000000000a1')).title = 'Uzmanın Mira için bir hedef davranış ekledi', '10 dakikadan eski bildirimle birleşmez');

-- 10. paylaşım bittiyse bildirim yok
reset role;
update public.clinic_links set status = 'revoked', revoked_at = now() where id = '00000000-0000-0000-0000-0000000011a2';
insert into public.clinic_target_behaviors (id, clinic_id, link_id, title)
  select '00000000-0000-0000-0000-0000000080b3', clinic_id, id, 'Paylaşım bitti' from public.clinic_links where id = '00000000-0000-0000-0000-0000000011a2';
select tst.check(tst.flag('00000000-0000-0000-0000-0000000080b3') is null and tst.n('00000000-0000-0000-0000-0000000000a1') = 5,
  'paylaşımı bitmiş hedef bildirilmez');

-- 11. aile hedefi eskisi gibi görür; işaret aileye dönmez
set role authenticated;
select tst.as_user('00000000-0000-0000-0000-0000000000a1');
select tst.check(jsonb_array_length(public.family_target_behaviors() -> 0 -> 'behaviors') = 7, 'aile hedefleri görür');
select tst.check(not (public.family_target_behaviors() -> 0 -> 'behaviors' -> 0) ? 'family_notified_at', 'işaret aile işlevinde dönmez');

-- 12. iç işlev dışarıdan çağrılamaz
select tst.check(not has_function_privilege('authenticated', 'public.clinic_target_behaviors_notify_family()', 'execute')
  and not has_function_privilege('anon', 'public.clinic_target_behaviors_notify_family()', 'execute'), 'tetikleyici işlevi dışarıya kapalı');
reset role;
select 'test_target_behavior_notify: tamam' as sonuc;
