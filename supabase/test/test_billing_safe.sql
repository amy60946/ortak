-- Ödeme kayıtları (20261228151000_billing_safe.sql): eski okuma yeniyi ezmez, elle verilen premium korunur, bitmiş üyelik yeni kliniğe geçer,
-- tutar ve plan değişikliği olay sırasıyla, aynı ödül kodu iki aileye gitmez
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(cond boolean, msg text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'TEST BAŞARISIZ: %', msg; end if;
end $$;
create or replace function tst.fails(q text, msg text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then return; end;
  raise exception 'TEST BAŞARISIZ (hata bekleniyordu): %', msg;
end $$;
insert into auth.users (id, is_anonymous, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', false, '{"account":"parent","name":"Ayşe"}'),
  ('00000000-0000-0000-0000-0000000000a2', false, '{"account":"parent","name":"Can"}'),
  ('00000000-0000-0000-0000-0000000000d1', false, '{"account":"clinician","clinic_name":"Mavi Klinik","name":"Dr. Ece"}'),
  ('00000000-0000-0000-0000-0000000000d2', false, '{"account":"clinician","clinic_name":"Yeşil Klinik","name":"Dr. Ali"}');
create function tst.fam(n text) returns uuid language sql as $$ select family_id from public.profiles where id = ('00000000-0000-0000-0000-0000000000' || n)::uuid $$;
create function tst.cl(n text) returns uuid language sql as $$ select clinic_id from public.clinicians where id = ('00000000-0000-0000-0000-0000000000' || n)::uuid $$;
create function tst.fs(n text) returns text language sql as $$ select plan || ' ' || status || ' ' || source || ' ' || coalesce(extract(day from period_end - now())::int::text, '-') from public.family_subscriptions where family_id = tst.fam(n) $$;

-- 1. Aile: iade (yeni okuma) sonrası geç yazılan etkin okuma geri çevirmez; daha yenisi yazar
select public.set_family_subscription(tst.fam('a1'), 'premium', 'monthly', 'active', now() + interval '20 days 1 hour', true, 'parentapp.premium.monthly', 't1', 'store', now() - interval '10 minutes');
select public.set_family_subscription(tst.fam('a1'), 'free', 'monthly', 'refunded', now() + interval '20 days 1 hour', false, 'parentapp.premium.monthly', 't1', 'store', now() - interval '1 minute');
select public.set_family_subscription(tst.fam('a1'), 'premium', 'monthly', 'active', now() + interval '20 days 1 hour', true, 'parentapp.premium.monthly', 't1', 'store', now() - interval '5 minutes');
select tst.check(tst.fs('a1') = 'free refunded store 20', 'eski okuma iadeyi geri çevirmez');
select public.set_family_subscription(tst.fam('a1'), 'premium', 'monthly', 'active', now() + interval '30 days 1 hour', true, 'parentapp.premium.monthly', 't2', 'store', now());
select tst.check(tst.fs('a1') = 'premium active store 30', 'yeni okuma yazılır');

-- 2. Elle verilen premium: kısa mağaza aboneliği ve onun bitişi ezmez; daha uzunu geçer; süresi dolmuşsa mağaza yazar; elle yeniden verme her zaman yazar
select public.set_family_subscription(tst.fam('a2'), 'premium', null, 'active', now() + interval '300 days 1 hour', false, null, null, 'manual');
select public.set_family_subscription(tst.fam('a2'), 'premium', 'monthly', 'active', now() + interval '30 days 1 hour', true, 'parentapp.premium.monthly', 't3', 'store', now());
select public.set_family_subscription(tst.fam('a2'), 'free', 'monthly', 'refunded', now() + interval '30 days 1 hour', false, 'parentapp.premium.monthly', 't3', 'store', now());
select tst.check(tst.fs('a2') = 'premium active manual 300', 'elle verilen premium korunur');
select public.set_family_subscription(tst.fam('a2'), 'premium', 'yearly', 'active', now() + interval '360 days 1 hour', true, 'parentapp.premium.yearly', 't4', 'store', now());
select tst.check(tst.fs('a2') = 'premium active store 360', 'daha uzun mağaza aboneliği geçer');
select public.set_family_subscription(tst.fam('a2'), 'premium', null, 'active', now() + interval '5 days 1 hour', false, null, null, 'manual');
select tst.check(tst.fs('a2') = 'premium active store 360', 'kısa elle verilen, uzun mağaza aboneliğini kısaltmaz');
-- Uzun mağaza aboneliği iade edilince elle verilen, elle verilen geri alınınca mağaza aboneliği kalır
select public.set_family_subscription(tst.fam('a2'), 'free', 'yearly', 'refunded', now() + interval '360 days 1 hour', false, 'parentapp.premium.yearly', 't4', 'store', now());
select tst.check(tst.fs('a2') = 'premium active manual 5', 'iade sonrası elle verilen hak sürer');
select public.set_family_subscription(tst.fam('a2'), 'premium', null, 'active', now() + interval '300 days 1 hour', false, null, null, 'manual');
select public.set_family_subscription(tst.fam('a2'), 'premium', 'monthly', 'active', now() + interval '30 days 1 hour', true, 'parentapp.premium.monthly', 't4b', 'store', now());
select tst.check(tst.fs('a2') = 'premium active manual 300', 'uzun elle verilen gösterilir');
insert into public.admin_users (user_id, role) values ('00000000-0000-0000-0000-0000000000d1', 'owner') on conflict do nothing;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000d1', false), set_config('request.jwt.claims', '{"aal":"aal2"}', false);
select public.admin_revoke_premium(tst.fam('a2'), 'deneme');
select tst.fails(format('select public.admin_revoke_premium(%L, %L)', tst.fam('a2'), 'ikinci'), 'geri alınmış hak ikinci kez geri alınmaz');
select set_config('request.jwt.claim.sub', '', false), set_config('request.jwt.claims', '', false);
select tst.check(tst.fs('a2') = 'premium active store 30', 'elle verilen geri alınınca ödenen abonelik sürer');
select tst.check(not has_table_privilege('authenticated', 'public.family_entitlements', 'select') and not has_table_privilege('anon', 'public.family_entitlements', 'select'), 'hak tablosu istemciye kapalı');
-- Okuma zamanı göndermeyen eski işlev, zamanlı iadeden hemen sonra yazamaz; 10 dakika sonra yazar
select public.set_family_subscription(tst.fam('a2'), 'free', 'monthly', 'refunded', now() + interval '30 days 1 hour', false, 'parentapp.premium.monthly', 't4b', 'store', now());
select public.set_family_subscription(tst.fam('a2'), 'premium', 'monthly', 'active', now() + interval '30 days 1 hour', true, 'parentapp.premium.monthly', 't4b');
select tst.check(tst.fs('a2') like 'free refunded store%', 'eski işlev taze iadeyi geri çevirmez');
update public.family_entitlements set as_of = now() - interval '11 minutes' where family_id = tst.fam('a2');
select public.set_family_subscription(tst.fam('a2'), 'premium', 'monthly', 'active', now() + interval '30 days 1 hour', true, 'parentapp.premium.monthly', 't4b');
select tst.check(tst.fs('a2') = 'premium active store 30', 'eski işlev (geri dönülürse) çalışmayı sürdürür');
select public.set_family_subscription(tst.fam('a2'), 'premium', null, 'active', now() + interval '5 days 1 hour', false, null, null, 'manual');
update public.family_entitlements set period_end = now() - interval '1 day' where family_id = tst.fam('a2');
select public.set_family_subscription(tst.fam('a2'), 'premium', 'monthly', 'active', now() + interval '30 days 1 hour', true, 'parentapp.premium.monthly', 't5', 'store', now());
select tst.check(tst.fs('a2') = 'premium active store 30', 'süresi dolmuş elle verilenin yerine mağaza geçer');

-- 2b. Davet ödülü: süresi bitmiş abonelikten sonra başlayan ücretsiz deneme eski işlem kimliğiyle ödül doğurmaz; ilk ödeme bir kez doğurur
select public.set_family_subscription(tst.fam('a1'), 'free', 'monthly', 'expired', now() - interval '1 day', false, 'parentapp.premium.monthly', 't2', 'store', now());
update public.app_config set value = value || '{"referral": true}' where key = 'billing';
insert into public.guest_passes (code, family_id, created_by, expires_at, redeemed_family, redeemed_at)
values ('DENEMEAB', tst.fam('a2'), '00000000-0000-0000-0000-0000000000a2', now() + interval '20 days', tst.fam('a1'), now());
create function tst.odul() returns bigint language sql as $$ select count(*) from public.referral_rewards where pass_code = 'DENEMEAB' $$;
select public.set_family_subscription(tst.fam('a1'), 'premium', 'monthly', 'active', now() + interval '14 days', true, 'parentapp.premium.monthly', null, 'store', now());
select tst.check(tst.odul() = 0 and (select store_transaction_id from public.family_subscriptions where family_id = tst.fam('a1')) = 't2', 'deneme ödül doğurmaz, son bilinen kimlik satırda kalır');
-- Davet eden mağazada ödüyor, ayrıca elle verilmiş daha uzun hakkı var: ödülü yine kod olur, süren hakkın içinde erimez
select public.set_family_subscription(tst.fam('a2'), 'premium', 'monthly', 'active', now() + interval '20 days', true, 'parentapp.premium.monthly', 'a2t', 'store', now());
select public.set_family_subscription(tst.fam('a2'), 'premium', null, 'active', now() + interval '300 days 1 hour', false, null, null, 'manual');
select public.set_family_subscription(tst.fam('a1'), 'premium', 'monthly', 'active', now() + interval '44 days', true, 'parentapp.premium.monthly', 't9', 'store', now());
select public.set_family_subscription(tst.fam('a1'), 'premium', 'monthly', 'active', now() + interval '44 days', true, 'parentapp.premium.monthly', 't9', 'store', now());
select tst.check(tst.odul() = 1, 'ilk ödeme ödülü bir kez doğurur');
select tst.check(tst.fs('a2') = 'premium active manual 300' and (select status from public.referral_rewards where pass_code = 'DENEMEAB') = 'code_pending', 'ödeyen davet edene kod ödülü');

-- 3. Klinik: eski okuma yazılmaz; süren üyelik klinik değiştirmez; bitmiş üyelik aynı ürünle yeni kliniğe geçer, iki klinik de yeniden hesaplanır
select public.billing_apply('revenuecat', 'u:solo', tst.cl('d1'), 'solo_monthly', 'active', now() + interval '20 days', true, 'PRODUCTION', '{}', now() - interval '10 minutes');
select public.billing_apply('revenuecat', 'u:solo', null, 'solo_monthly', 'refunded', now() + interval '20 days', false, 'PRODUCTION', '{}', now() - interval '1 minute');
select tst.check((public.billing_apply('revenuecat', 'u:solo', null, 'solo_monthly', 'active', now() + interval '20 days', true, 'PRODUCTION', '{}', now() - interval '5 minutes') ->> 'stale')::boolean
  and (select status from public.billing_subscriptions where external_id = 'u:solo') = 'refunded' and not public.clinic_active(tst.cl('d1')), 'klinik: eski okuma iadeyi geri çevirmez');
select public.billing_apply('revenuecat', 'u:solo', null, 'solo_monthly', 'active', now() + interval '20 days', true, 'PRODUCTION', '{}', now());
select tst.fails(format($$select public.billing_apply('revenuecat', 'u:solo', %L, 'solo_monthly', 'active', now() + interval '20 days', true, 'PRODUCTION', '{}', now())$$, tst.cl('d2')), 'süren üyelik başka kliniğe taşınamaz');
update public.billing_subscriptions set status = 'expired', period_end = now() - interval '3 days' where external_id = 'u:solo';
select public.billing_recompute(tst.cl('d1'));
select tst.fails(format($$select public.billing_apply('revenuecat', 'u:solo', %L, 'solo_monthly', 'expired', now(), false, 'PRODUCTION', '{}', now())$$, tst.cl('d2')), 'bitmiş kayıt etkinleşmeden taşınamaz');
select public.billing_apply('revenuecat', 'u:solo', tst.cl('d2'), 'solo_monthly', 'active', now() + interval '30 days', true, 'PRODUCTION', '{}', now());
select tst.check((select clinic_id from public.billing_subscriptions where external_id = 'u:solo') = tst.cl('d2')
  and (select plan = 'solo' and period_end > now() from public.clinics where id = tst.cl('d2'))
  and not public.clinic_active(tst.cl('d1')), 'yeniden alınan üyelik yeni kliniği açar, eskisi kapalı kalır');

-- 4. Tutar ve bekleyen değişiklik
create function tst.p() returns text language sql as $$ select coalesce(paid_amount::text, '-') || ' ' || coalesce(next_plan_id, '-') from public.billing_subscriptions where external_id = 'u:solo' $$;
select public.billing_price_note('u:solo', 1000, 'TRY', null, now() - interval '300 days');
select public.billing_price_note('u:solo', 1500, 'TRY', null, now() - interval '10 days');
select public.billing_price_note('u:solo', null, null, 'com.clinicapp.uzman.clinic.monthly', now() - interval '5 days');
select tst.check(tst.p() = '1500.00 clinic_monthly', 'tutar ve bekleyen değişiklik');
select public.billing_price_note('u:solo', 1000, 'TRY', null, now() - interval '300 days');
select public.billing_price_note('u:solo', 1500, 'TRY', null, now() - interval '10 days');
select tst.check(tst.p() = '1500.00 clinic_monthly', 'yeniden gelen eski ödemeler ikisini de değiştirmez');
select public.billing_price_note('u:solo', 2000, 'TRY', null, now());
select tst.check(tst.p() = '2000.00 -', 'yenileme bekleyen değişikliği kapatır');
select public.billing_price_note('u:solo', null, null, 'com.clinicapp.uzman.clinic.monthly', now() - interval '5 days');
select tst.check(tst.p() = '2000.00 -', 'yenilemeden önceki değişiklik isteği geri gelmez');

-- 4b. Bu sütunlardan önce yazılmış tutar ve bekleyen değişiklik: dosyadaki doldurma satırları eski olayın silmesini önler
update public.billing_subscriptions set paid_amount = 1500, next_plan_id = 'clinic_monthly', price_at = null, plan_change_at = null where external_id = 'u:solo';
update public.billing_subscriptions set price_at = updated_at where price_at is null and paid_amount is not null;
update public.billing_subscriptions set plan_change_at = updated_at where plan_change_at is null and next_plan_id is not null;
select public.billing_price_note('u:solo', 1000, 'TRY', null, now() - interval '300 days');
select tst.check(tst.p() = '1500.00 clinic_monthly', 'eski ödeme yeniden gelince tutar ve bekleyen değişiklik kalır');

-- 4c. Klinik: eski işlev taze iadeyi geri çevirmez
select public.billing_apply('revenuecat', 'u:solo', null, 'solo_monthly', 'refunded', now() + interval '20 days', false, 'PRODUCTION', '{}', clock_timestamp());
select tst.check((public.billing_apply('revenuecat', 'u:solo', null, 'solo_monthly', 'active', now() + interval '20 days', true, 'PRODUCTION', '{}') ->> 'stale')::boolean
  and (select status from public.billing_subscriptions where external_id = 'u:solo') = 'refunded', 'zaman göndermeyen yazım taze iadenin üstüne yazmaz');

-- 5. Aynı ödül kodu iki ödüle yazılamaz (tekil dizin; aynı anda iki atamayı da durdurur)
select tst.check((select count(*) from pg_indexes where schemaname = 'public' and indexname = 'referral_rewards_offer_code_key' and indexdef like '%UNIQUE%') = 1, 'ödül kodu tekil');
