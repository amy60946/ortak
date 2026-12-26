-- =====================================================================
-- Ailenin kayıtlarına destek erişimi: aileye bildirim ve 60 dakika sınırı kalkar
-- Oguz kararı 26 Aralık 2026 (14.16): "dakika sınırı ve aileye bir bildirim gitmesin". Uzman raporundaki yolla aynı
-- (ortak 521, 20261226180000_support_report_only.sql).
-- Kalan: yalnız owner ve iki adımlı giriş, talep numarası ve gerekçe, silinemez denetim kaydı, talep en çok 90 günlük ve
--   ailenin kayıtlı bir ebeveyninin adresinden; davranış kaydının yazısı yalnız talep onunla ilgiliyse.
-- Yeni şart: talepte o ebeveynin adresinden gelmiş ve kimliği doğrulanmış (SPF/DKIM/DMARC "pass") en az bir e-posta.
--   Formdaki adres doğrulanmaz; bildirim kalkınca "yalnız ailenin talebiyle" sözünü sistem sağlamalı. Talep formdan
--   geldiyse ebeveynin yanıtımıza kayıtlı adresinden bir kez yanıt vermesi yeter.
-- Açılış teknik olarak 24 saat geçerli (açık unutulan ekran için); yeniden açmak serbest, bildirim yok, sayı sınırı yok.
-- Değişmeyen: düzeltme (admin_support_edit) ve isteyen ebeveyne giden "Kaydın düzeltildi" bildirimi (kendi yazılı
--   isteğinin yanıtı, erişim haberi değil).
-- Önce 20261225110000_support_access.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_support_access.sql
-- =====================================================================

do $$ begin
  if to_regprocedure('public.admin_support_access_open(uuid, text, boolean, text)') is null then
    raise exception 'Önce 20261225110000_support_access.sql çalışmalı';
  end if;
end $$;

alter table public.support_access alter column expires_at set default now() + interval '24 hours';

create or replace function public.admin_support_access_open(p_family uuid, p_ref text, p_behavior boolean, p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); r public.support_requests%rowtype; who uuid; mail text; aid uuid;
begin
  perform public.panel_gate('support');
  if not exists (select 1 from public.families where id = p_family) then raise exception 'Aile bulunamadı'; end if;
  select * into r from public.support_requests where ref = upper(btrim(coalesce(p_ref, '')));
  if not found then raise exception 'Talep bulunamadı: numarayı "D-" ile yaz'; end if;
  if r.status = 'spam' then raise exception 'İstenmeyen talep ile açılamaz'; end if;
  if r.last_message_at < now() - interval '90 days' then raise exception 'Talep 90 günden eski'; end if;
  select p.id, u.email::text into who, mail from public.profiles p join auth.users u on u.id = p.id
   where p.family_id = p_family and lower(u.email::text) = lower(btrim(r.email)) limit 1;
  if who is null then raise exception 'Bu talep bu ailenin kayıtlı bir ebeveyn adresinden gelmemiş' using errcode = 'P0001', hint = 'not_parent'; end if;
  if not exists (select 1 from public.support_messages x
                  where x.request_id = r.id and x.direction = 'in' and x.auth = 'pass'
                    and lower(btrim(x.from_email)) = lower(btrim(mail))) then
    raise exception 'Talepte ebeveynin kayıtlı adresinden doğrulanmış bir e-posta yok; formdan geldiyse yanıtımıza o adresten yanıt vermesini iste'
      using errcode = 'P0001', hint = 'needs_email';
  end if;
  update public.support_access set closed_at = now() where family_id = p_family and admin_id = me and closed_at is null and expires_at > now();
  insert into public.support_access (family_id, request_id, request_ref, parent_id, behavior, admin_id, reason, expires_at)
  values (p_family, r.id, r.ref, who, coalesce(p_behavior, false), me, left(btrim(coalesce(p_reason, '')), 500), now() + interval '24 hours')
  returning id into aid;
  perform public.admin_log(me, 'support.access_open', 'family', p_family::text, p_reason, null,
                           jsonb_build_object('ref', r.ref, 'behavior', coalesce(p_behavior, false), 'access', aid));
  -- Aileye bildirim yok (Oguz, 26 Aralık 2026). Ebeveyn isterse açılışların listesi (tarih, talep no) verilir.
  return aid;
end $$;
revoke execute on function public.admin_support_access_open(uuid, text, boolean, text) from public, anon;
grant execute on function public.admin_support_access_open(uuid, text, boolean, text) to authenticated;

notify pgrst, 'reload schema';
