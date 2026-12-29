-- Ürün adı Leikki (20261228900000): işlevlerde ve panelden düzenlenen metinlerde eski ad kalmaz, ekler doğru, iç adlar aynı.
\set ON_ERROR_STOP on
create schema if not exists tst;
create or replace function tst.check(ok boolean, msg text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'HATA: %', msg; end if;
end $$;
select tst.check((select count(*) from pg_proc where pronamespace = 'public'::regnamespace and prosrc ~ 'Moyo|moyoapp\.com\.tr') = 0, 'işlevlerde eski ad yok');
select tst.check((select count(*) from pg_proc where pronamespace = 'public'::regnamespace and prosrc ~ 'Leikki(''''|''|’)(ya|da|dan|nun|yu|daki|yla)\M') = 0, 'yeni ada eski ek takılmamış');
select tst.check((select count(*) from pg_proc where pronamespace = 'public'::regnamespace and prosrc ~ 'Leikki') >= 25, 'yeni ad işlevlerde');
select tst.check(not exists (select 1 from public.nudge_rules where title ~ 'Moyo' or body ~ 'Moyo|moyoapp')
  and not exists (select 1 from public.support_canned_replies where body ~ 'Moyo|moyoapp')
  and not exists (select 1 from public.insight_rules where note ~ 'Moyo')
  and not exists (select 1 from public.feature_flags where description ~ 'Moyo'), 'hatırlatma, hazır yanıt, kural ve bayrak metinlerinde eski ad yok');
select tst.check(exists (select 1 from public.nudge_rules where body ~ 'Leikki''yi'), 'hatırlatma metni yeni ekle');
select tst.check((select count(*) from pg_proc where pronamespace = 'public'::regnamespace and prosrc ~ 'moyo\.support_edits_maintenance') >= 1
  and (select prosrc from pg_proc where proname = 'admin_site_stats' and pronamespace = 'public'::regnamespace) ~ '''moyo''', 'iç adlar değişmedi');
select tst.check(not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prosrc ~ 'Leikki'
  and not coalesce(p.proconfig, '{}') && array['search_path=""']), 'güvenlik ayarları korundu');
select tst.check(public.support_own_domain('destek@leikki.com.tr') and public.support_own_domain('noreply@mail.leikki.com.tr')
  and public.support_own_domain('destek@moyoapp.com.tr') and not public.support_own_domain('a@leikki.com.tr.example.com')
  and not public.support_own_domain('a@xleikki.com.tr'), 'yeni ve eski alan adı bizim sayılır');
select tst.check(not exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and prosrc ~ 'Mercek')
  and not exists (select 1 from public.nudge_rules where title ~ 'Mercek' or body ~ 'Mercek')
  and not exists (select 1 from public.support_canned_replies where title ~ 'Mercek' or body ~ 'Mercek')
  and not exists (select 1 from public.insight_rules where note ~ 'Mercek')
  and not exists (select 1 from public.feature_flags where description ~ 'Mercek'), 'uzman uygulamasının eski adı hiçbir metinde yok');
select tst.check((select prosrc from pg_proc where proname = 'admin_verification_decide' and pronamespace = 'public'::regnamespace) ~ 'Leikki Uzman''''da'
  and not exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and prosrc ~ 'Uzman''''(te|ten|in|i|e|teki)\M|Leikki Leikki|Uzman uzman'), 'ekler ve ad yan yana doğru');
