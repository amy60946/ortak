-- =====================================================================
-- Uzman kayıtlarına destek erişimi: yalnız aileye gönderilmiş raporun ailenin kayıtlarından üretilen kısmı (öneri, uygulanmadı)
-- Oguz, 26 Aralık 2026 10.20 ve 10.41 (hukuk_notlari "26 Aralık 2026: uzman kayıtlarında dar kapsam"):
--   * Uzmanın notları, seans kayıtları ve rapora yazdığı not ve yorum ("Uzmanınızın …" başlıklı metin bölümleri) destek
--     ekibine hiç açılmaz. 2A (uzmanın 72 saatlik izni) ve destekten düzeltme kalkar; Moyo Mercek'te o izni veren ekran yapılmadı.
--   * 2B yalnız 'report': owner, nedeni seçip (hata giderme `service` eklendi) en az 15 harflik gerekçeyle açar. Günlük sınır ve
--     uzmana bildirim yok. Her açılış silinemez denetim kaydına geçer, uzmanın kendi listesinde (support_grants_mine) görünür;
--     uzman isterse listeyi ayrıca alır. Açılış 24 saat geçerli (teknik oturum; metinlerde süre yazılmaz), sonra yeni gerekçeyle.
--   * Panel dökümü (admin_user_export) uzman raporlarındaki uzman yazısını çıkarır; ebeveynin kendi dökümü (my_data_export) değişmez.
--   * panel_options.clinician_direct sıfırlanır ve "scope": "report" yazılır. "legal" işaretini yalnız yasal yayın paketi
--     (20261225210000_legal_yayin_paketi.sql, PR 485) bu kapsam kuruluysa koyar; panelde açma owner'ın ayrı adımıdır.
-- Uzmanın yazdığı her rapor bölümünün başlığı "Uzmanınızın " ile başlar (sozlesme/rapor.md 6.1); ayıklama buna dayanır.
-- Önce 20261225120000_clinician_grants.sql ve 20261225150000_option_clinician_direct.sql. Tekrar çalıştırılabilir.
-- Test: supabase/test/test_clinician_grants.sql, supabase/test/test_option_clinician_direct.sql
-- =====================================================================
do $$ begin
  if to_regprocedure('public.admin_clinic_direct_open(text, uuid, text, text, text)') is null then
    raise exception 'Önce 20261225150000_option_clinician_direct.sql çalıştırılmalı';
  end if;
end $$;

-- Kapsam değişince eski işaretler geçmez
update public.app_config
   set value = jsonb_set(value, '{clinician_direct}', '{"legal": false, "on": false, "scope": "report"}'::jsonb), updated_at = now()
 where key = 'panel_options' and value #>> '{clinician_direct,scope}' is distinct from 'report';

-- Açma nedenine hata giderme
alter table public.clinic_support_grants drop constraint if exists clinic_support_grants_purpose_check;
alter table public.clinic_support_grants add constraint clinic_support_grants_purpose_check
  check (purpose in ('clinician_request', 'family_request', 'service', 'security', 'legal'));

-- Raporun ailenin kayıtlarından üretilen kısmı: "Uzmanınızın " ile başlayan metin bölümleri (uzmanın notu ve yorumu) çıkar
create or replace function public.clinic_report_system_part(p jsonb)
returns jsonb language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(p -> 'sections') = 'array' then
    jsonb_set(p, '{sections}', coalesce((select jsonb_agg(x.s order by x.o) from jsonb_array_elements(p -> 'sections') with ordinality x(s, o)
      where not (x.s ->> 'type' = 'text' and coalesce(x.s ->> 'title', '') like 'Uzmanınızın %')), '[]'::jsonb))
  else p end
$$;
revoke execute on function public.clinic_report_system_part(jsonb) from public, anon, authenticated;

-- 2A kalktı: uzman not, seans kaydı ya da rapor için izin vermez (eski uygulamaya açık hata)
create or replace function public.support_grant_create(p_ref text, p_kind text, p_record uuid, p_edit boolean default false)
returns uuid language plpgsql security definer set search_path = '' as $$
begin
  raise exception 'Bu izin kaldırıldı: destek ekibi uzman notlarını ve seans kayıtlarını açmaz' using errcode = 'P0001', hint = 'removed';
end $$;
revoke execute on function public.support_grant_create(text, text, uuid, boolean) from public, anon;
grant execute on function public.support_grant_create(text, text, uuid, boolean) to authenticated;

-- Yalnız rapor izni okunur (eski not ve seans izinleri de içerik döndürmez)
create or replace function public.clinic_grant_of(p_grant uuid)
returns public.clinic_support_grants language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); g public.clinic_support_grants%rowtype;
begin
  select * into g from public.clinic_support_grants where id = p_grant;
  if g.basis = 'direct' then perform public.panel_option_gate('clinician_direct'); else perform public.panel_gate('clinician'); end if;
  if g.id is not null and g.kind is distinct from 'report' then
    raise exception 'Uzmanın notları ve seans kayıtları destekten açılmaz' using errcode = 'P0001', hint = 'not_report';
  end if;
  if g.id is null or g.revoked_at is not null or g.expires_at <= now() or (g.basis = 'direct' and g.admin_id is distinct from me)
     or not exists (select 1 from public.clinic_record_author(g.kind, g.record_id) w where w.author = g.clinician_id and w.clinic = g.clinic_id) then
    raise exception '%', case when g.basis = 'direct' then 'Erişimin süresi doldu; yeniden aç' else 'Uzmanın izni yok ya da süresi doldu' end using errcode = 'P0001', hint = 'grant_expired';
  end if;
  return g;
end $$;
revoke execute on function public.clinic_grant_of(uuid) from public, anon, authenticated;

create or replace function public.admin_clinic_record(p_grant uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare g public.clinic_support_grants%rowtype; res jsonb;
begin
  g := public.clinic_grant_of(p_grant);
  select jsonb_build_object('title', r.title, 'period_start', r.period_start, 'period_end', r.period_end,
                            'content', public.clinic_report_system_part(r.content), 'at', r.created_at)
    into res from public.clinic_shared_reports r where r.id = g.record_id;
  update public.clinic_support_grants set viewed_at = coalesce(viewed_at, now()) where id = g.id;
  perform public.admin_log(auth.uid(), 'clinician_record.view', 'clinic', g.clinic_id::text, p_reason, null,
                           jsonb_build_object('ref', g.request_ref, 'kind', g.kind, 'record', g.record_id, 'grant', g.id));
  return jsonb_build_object('id', g.id, 'kind', g.kind, 'can_edit', false, 'ref', g.request_ref, 'expires_at', g.expires_at, 'written_at', null, 'record', res);
end $$;
revoke execute on function public.admin_clinic_record(uuid, text) from public, anon;
grant execute on function public.admin_clinic_record(uuid, text) to authenticated;

-- Destekten düzeltme kalktı: uzman kendi kaydını kendisi düzeltir
create or replace function public.admin_clinic_record_edit(p_grant uuid, p_field text, p_old text, p_new text, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  raise exception 'Uzman kayıtları destekten düzeltilmez; düzeltmeyi uzman kendisi yapar' using errcode = 'P0001', hint = 'no_edit';
end $$;
revoke execute on function public.admin_clinic_record_edit(uuid, text, text, text, text) from public, anon;
grant execute on function public.admin_clinic_record_edit(uuid, text, text, text, text) to authenticated;

-- İçeriksiz liste: yalnız aileye gönderilmiş raporlar
create or replace function public.admin_clinic_record_index(p_family uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); res jsonb;
begin
  perform public.panel_option_gate('clinician_direct');
  select coalesce(jsonb_agg(to_jsonb(q) order by q.at desc), '[]'::jsonb) into res from (
    select 'report' as kind, r.id, r.created_at as at, r.child_id, ch.name as child, c.name as clinician, k.name as clinic,
           public.clinician_direct_allowed(c.id) as accepted
      from public.clinic_shared_reports r join public.clinicians c on c.id = r.sent_by and c.clinic_id = r.clinic_id
      join public.clinics k on k.id = r.clinic_id left join public.children ch on ch.id = r.child_id
     where r.family_id = p_family order by r.created_at desc limit 200) q;
  perform public.admin_log(me, 'clinician_record.index', 'family', p_family::text, 'Uzman raporlarının listesi açıldı', null, jsonb_build_object('n', jsonb_array_length(res)));
  return res;
end $$;
revoke execute on function public.admin_clinic_record_index(uuid) from public, anon;
grant execute on function public.admin_clinic_record_index(uuid) to authenticated;

create or replace function public.admin_clinic_direct_open(p_kind text, p_record uuid, p_purpose text, p_ref text, p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); w record; r public.support_requests%rowtype; gid uuid; own boolean := false;
begin
  perform public.panel_option_gate('clinician_direct');
  if p_kind is distinct from 'report' then
    raise exception 'Yalnız aileye gönderilmiş rapor açılır; uzmanın notları ve seans kayıtları destekten açılmaz' using errcode = 'P0001', hint = 'not_report';
  end if;
  if p_purpose is null or p_purpose not in ('clinician_request', 'family_request', 'service', 'security', 'legal') then raise exception 'Açma nedenini seç'; end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 15 then raise exception 'Gerekçeyi açık yaz (en az 15 karakter)'; end if;
  select * into w from public.clinic_record_author(p_kind, p_record);
  if not found then raise exception 'Kayıt bulunamadı'; end if;
  if not public.clinician_direct_allowed(w.author) then
    raise exception 'Bu uzman yeni sözleşmeyi henüz onaylamadı; raporu açılamaz' using errcode = 'P0001', hint = 'not_accepted';
  end if;
  if nullif(btrim(coalesce(p_ref, '')), '') is not null then
    select * into r from public.support_requests where ref = upper(btrim(p_ref));
    if not found or r.status = 'spam' then raise exception 'Talep bulunamadı: numarayı "D-" ile yaz'; end if;
    own := coalesce(lower(btrim(r.email)) = (select lower(u.email::text) from auth.users u where u.id = w.author), false);
  end if;
  if p_purpose = 'clinician_request' and not own then
    raise exception 'Kaydı yazan uzmanın kendi destek talebinin numarasını yaz' using errcode = 'P0001', hint = 'needs_ref';
  elsif p_purpose = 'family_request' and not exists (select 1 from public.profiles p join auth.users u on u.id = p.id
          where p.family_id = public.clinic_record_family(p_kind, p_record) and lower(u.email::text) = lower(btrim(r.email))) then
    raise exception 'Bu ailenin destek talebinin numarasını yaz' using errcode = 'P0001', hint = 'needs_ref';
  end if;
  insert into public.clinic_support_grants (clinic_id, clinician_id, kind, record_id, can_edit, request_id, request_ref, expires_at, basis, admin_id, purpose)
  values (w.clinic, w.author, p_kind, p_record, false, r.id, coalesce(r.ref, ''), now() + interval '24 hours', 'direct', me, p_purpose)
  returning id into gid;
  perform public.admin_log(me, 'clinician_record.direct_open', 'clinic', w.clinic::text, p_reason, null,
                           jsonb_build_object('ref', r.ref, 'kind', p_kind, 'record', p_record, 'grant', gid, 'purpose', p_purpose));
  return gid;
end $$;
revoke execute on function public.admin_clinic_direct_open(text, uuid, text, text, text) from public, anon;
grant execute on function public.admin_clinic_direct_open(text, uuid, text, text, text) to authenticated;

-- Panel dökümü: uzman raporlarında uzmanın notu ve yorumu yok (veri sorumlusu uzman; ebeveyn kendi dökümünde görür)
create or replace function public.admin_user_export(p_user uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['support']); out jsonb;
begin
  out := public.data_export_of(p_user);
  if jsonb_typeof(out -> 'uzman_raporlari') = 'array' and jsonb_array_length(out -> 'uzman_raporlari') > 0 then
    out := jsonb_set(out, '{uzman_raporlari}', coalesce((select jsonb_agg(case when jsonb_typeof(x.r -> 'content') = 'object'
               then jsonb_set(x.r, '{content}', public.clinic_report_system_part(x.r -> 'content')) else x.r end order by x.o)
             from jsonb_array_elements(out -> 'uzman_raporlari') with ordinality x(r, o)), '[]'::jsonb))
        || jsonb_build_object('uzman_yazisi', 'Uzmanın rapora yazdığı not ve yorum bu dökümde yok: veri sorumlusu uzmandır; ebeveyn kendi dökümünde görür.');
  end if;
  perform public.admin_log(me, 'user.data_export', 'user', p_user::text, p_reason);
  return out;
end $$;
revoke execute on function public.admin_user_export(uuid, text) from public, anon;
grant execute on function public.admin_user_export(uuid, text) to authenticated;

-- Eski düzeltme kayıtları (2A hiç açılmadıysa boş) yalnız uzmanın kendi listesinde görünür
do $$ declare n bigint; begin
  select count(*) into n from public.clinic_support_edits;
  if n > 0 then raise notice 'clinic_support_edits: % eski düzeltme kaydı duruyor; yalnız uzmanın kendi listesinde görünür', n; end if;
end $$;

notify pgrst, 'reload schema';
