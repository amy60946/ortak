-- Yıllık üyelik yenileme bilgisi: kim girer, bir kez gider, belirsiz gönderim aynı kimlikle denenir (migrations/20261225180000_renewal_notice.sql, 20261228192000_internal_safe.sql)
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
  raise notice 'ok: %', msg;
end $$;
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', false, '{"account":"clinician","clinic_name":"Mavi Klinik","name":"Dr. Ece"}');

create function tst.sub(tag text, plan text, days numeric, st text default 'active', renew boolean default true, env text default 'PRODUCTION') returns uuid language sql as $$
  insert into public.billing_subscriptions (clinic_id, source, external_id, plan_id, status, period_end, auto_renew, environment)
  select clinic_id, 'revenuecat', '00000000-0000-0000-0000-0000000000d1:' || tag, plan, st, now() + days * interval '1 day', renew, env
    from public.clinicians where id = '00000000-0000-0000-0000-0000000000d1' returning id
$$;
create function tst.due(sandbox boolean default false) returns text language sql as $$
  select coalesce(string_agg(substr(external_id, 38), ',' order by external_id), '') from public.renewal_notice_due(sandbox)
$$;
select tst.sub('yillik', 'solo_yearly', 29.5), tst.sub('klinik', 'clinic_yearly', 10),
       tst.sub('erken', 'solo_yearly', 31), tst.sub('gec', 'solo_yearly', 1), tst.sub('bitmis', 'solo_yearly', -1),
       tst.sub('aylik', 'solo_monthly', 10), tst.sub('iptal', 'solo_yearly', 10, 'canceled', false), tst.sub('iptal2', 'solo_yearly', 10, 'active', false),
       tst.sub('iade', 'solo_yearly', 10, 'refunded', false), tst.sub('deneme', 'solo_yearly', 0.02, 'active', true, 'SANDBOX');
select tst.check(tst.due() = 'klinik,yillik', 'yalnız süren, yenilenecek, 2–30 günü kalan yıllık abonelik: ' || tst.due());
select tst.check(tst.due(true) = 'deneme,klinik,yillik', 'deneme satın alması yalnız test ayarında');

-- Tutar ve bekleyen plan
select public.billing_price_note('00000000-0000-0000-0000-0000000000d1:yillik', 11999.99, 'TRY');
select public.billing_price_note('00000000-0000-0000-0000-0000000000d1:klinik', null, null, 'com.clinicapp.uzman.clinic.monthly');
select tst.check(tst.due() = 'yillik', 'sonraki dönemi aylığa dönecek üyeliğe gitmez');
select public.billing_price_note('00000000-0000-0000-0000-0000000000d1:klinik', null, null, 'com.clinicapp.uzman.solo.yearly:yillik');
select tst.check((select next_plan_id from public.billing_subscriptions where external_id like '%:klinik') = 'solo_yearly', 'Google Play ekli ürün plana düşer');
select public.billing_price_note('00000000-0000-0000-0000-0000000000d1:klinik', null, null, 'com.clinicapp.uzman.clinic.yearly');
select tst.check((select next_plan_id from public.billing_subscriptions where external_id like '%:klinik') is null, 'aynı plana dönünce bekleyen değişiklik kalkar');
select public.billing_price_note('00000000-0000-0000-0000-0000000000d1:klinik', null, null, 'com.clinicapp.uzman.solo.yearly');

-- Sahiplenme: bir kez
create temp table t1 as select * from public.renewal_notice_take();
select tst.check((select count(*) from t1) = 2 and not (select bool_or(retry) from t1), 'iki abonelik alınır');
select tst.check(exists (select 1 from t1 where product_id = 'yillik' and amount = 11999.99 and currency = 'TRY' and not plan_changed
  and user_id = '00000000-0000-0000-0000-0000000000d1'), 'kişi, ürün ve son ödenen tutar döner');
select tst.check((select plan_changed from t1 where product_id = 'klinik'), 'bekleyen plan değişikliği işaretli');
select tst.check((select count(*) from public.renewal_notice_take()) = 0, 'hemen ardından gelen çağrı boş döner');
select public.renewal_notice_done(notice_id, true) from t1 where product_id = 'yillik';
update public.renewal_notices set claimed_at = now() - interval '2 hours', tried_at = now() - interval '2 hours';
create temp table t2 as select * from public.renewal_notice_take();
select tst.check((select count(*) from t2) = 1 and exists (select 1 from t2 join t1 using (notice_id) where t2.product_id = 'klinik' and t2.retry),
  'giden yeniden alınmaz; sonucu belirsiz olan aynı kimlikle denenir');
update public.renewal_notices set claimed_at = now() - interval '21 hours', tried_at = now() - interval '2 hours';
create temp table t3b as select * from public.renewal_notice_take();
select tst.check((select count(*) from t3b) = 1 and (select product_id = 'klinik' and not retry and notice_id in (select notice_id from t1) from t3b), 'yarıda kalan gönderim 20 saat sonra aynı kimlikle yeniden alınır (ikinci e-posta çıkmaz); giden alınmaz');
select tst.check((select count(*) from public.renewal_notice_take()) = 0, 'hemen ardından bir daha alınmaz');
select public.renewal_notice_done(notice_id, false) from t3b;
select tst.check((select count(*) from public.renewal_notices) = 1, 'kesin gitmeyen bırakılır, gitmiş kayıt silinmez');
select tst.check(tst.due() = 'klinik', 'bırakılan yeniden sıraya girer');

-- Dönem tarihi birkaç gün kaysa da ikinci e-posta yok; ertesi yıl yeniden gider
update public.billing_subscriptions set period_end = now() + interval '20 days' where external_id like '%:yillik';
select tst.check(tst.due() not like '%yillik%', 'tarih kaysa da aynı dönemde ikinci e-posta yok');
update public.renewal_notices set claimed_at = now() - interval '365 days', tried_at = now() - interval '365 days', sent_at = now() - interval '365 days';
create temp table t3 as select * from public.renewal_notice_take();
select tst.check(exists (select 1 from t3 where product_id = 'yillik' and not retry and notice_id not in (select notice_id from t1)), 'ertesi yıl yeni kimlikle yeniden gider');
select tst.check((select sent_at is null from public.renewal_notices n join t3 using (notice_id) where t3.product_id = 'yillik'), 'yeni dönemde gönderim işareti sıfırlanır');

-- Olağan ödeme bekleyen değişikliği kapatır; geçersiz tutar yazılmaz
select public.billing_price_note('00000000-0000-0000-0000-0000000000d1:klinik', 0, 'TRY');
select tst.check((select paid_amount is null and paid_currency is null and next_plan_id is null from public.billing_subscriptions where external_id like '%:klinik'), 'sıfır tutar yazılmaz');

-- Yetki
select tst.check(not has_table_privilege(r, 'public.renewal_notices', 'select') and not has_function_privilege(r, 'public.renewal_notice_take(integer, boolean)', 'execute')
  and not has_function_privilege(r, 'public.renewal_notice_done(uuid, boolean)', 'execute') and not has_function_privilege(r, 'public.billing_price_note(text, numeric, text, text, timestamptz)', 'execute')
  and not has_function_privilege(r, 'public.renewal_notice_kick()', 'execute') and not has_function_privilege(r, 'public.renewal_notice_due(boolean)', 'execute'), r || ' erişemez')
  from unnest(array['anon', 'authenticated']) r;
select tst.check((select relrowsecurity from pg_class where oid = 'public.renewal_notices'::regclass), 'satır düzeyi güvenlik açık');
select tst.check(not public.renewal_notice_kick(), 'pg_net ve anahtar yokken çağrı yapılmaz, hata vermez');
delete from public.billing_subscriptions;
select tst.check((select count(*) from public.renewal_notices) = 0, 'abonelik silinince kayıt da silinir');
