-- =====================================================================
-- Seçenek 2B: uzman kaydını uzmanın izni olmadan, yalnız gerekçeyle açma (KAPALI gelir; karar Oguz'da)
-- Kurallar (sozlesme/admin.md "Karar bekleyen seçenekler"):
--   * Yalnız yayındaki uzman sözleşmesini ve veri işleme ekini onaylamış uzmanın kaydı (önceden verilmiş genel talimat); açma nedeni dört seçenekten biri.
--   * Yalnız owner; en az 15 karakterlik gerekçe; tek kayıt, 30 dakika; günde en çok 20 kayıt. Toplu okuma ve arama yok: liste içeriksizdir.
--   * Kaydı yazan uzmana anında bildirim gider ve açılış kendi listesinde görünür (içerik ve gerekçe yazılmaz).
--   * Düzeltme yalnız kaydı YAZAN uzmanın yazılı isteğiyle: kayıtlı adresinden doğrulanmış e-posta + "bu talebi siz mi gönderdiniz" sorusuna yanıt.
--     Ailenin isteğiyle uzman kaydı değişmez. Aileye gönderilmiş rapor yalnız okunur.
-- Kayıt okuma ve düzeltme 2A'nın denenmiş işlevlerinden geçer (admin_clinic_record, admin_clinic_record_edit); burada yalnız erişimin nasıl açıldığı değişir.
-- Önce 20261225120000_clinician_grants.sql ve 20261225130000_panel_options.sql. Tekrar çalıştırılabilir. Test: supabase/test/test_option_clinician_direct.sql
-- =====================================================================
update public.app_config set value = '{"clinician_direct": {"legal": false, "on": false}}'::jsonb || value where key = 'panel_options';

-- clinician: izni uzman verdi (2A); direct: owner gerekçeyle açtı (2B)
alter table public.clinic_support_grants add column if not exists basis text not null default 'clinician' check (basis in ('clinician', 'direct'));
alter table public.clinic_support_grants add column if not exists admin_id uuid;
-- açma nedeni: sözleşmenin saydığı dört neden (Veri İşleme Eki 6.1-f)
alter table public.clinic_support_grants add column if not exists purpose text check (purpose in ('clinician_request', 'family_request', 'security', 'legal'));
create index if not exists clinic_support_grants_direct_idx on public.clinic_support_grants (granted_at desc) where basis = 'direct';

create or replace function public.clinic_grant_of(p_grant uuid)
returns public.clinic_support_grants language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); g public.clinic_support_grants%rowtype;
begin
  select * into g from public.clinic_support_grants where id = p_grant;
  if g.basis = 'direct' then perform public.panel_option_gate('clinician_direct'); else perform public.panel_gate('clinician'); end if;
  if g.id is null or g.revoked_at is not null or g.expires_at <= now() or (g.basis = 'direct' and g.admin_id is distinct from me)
     or not exists (select 1 from public.clinic_record_author(g.kind, g.record_id) w where w.author = g.clinician_id and w.clinic = g.clinic_id) then
    raise exception '%', case when g.basis = 'direct' then 'Erişimin süresi doldu; yeniden aç' else 'Uzmanın izni yok ya da süresi doldu' end using errcode = 'P0001', hint = 'grant_expired';
  end if;
  return g;
end $$;
revoke execute on function public.clinic_grant_of(uuid) from public, anon, authenticated;

-- Uzman yalnız kendi verdiği izni geri alır; doğrudan açılışı listesinde görür
create or replace function public.support_grant_revoke(p_grant uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.clinic_support_grants set revoked_at = now() where id = p_grant and clinician_id = auth.uid() and basis = 'clinician' and revoked_at is null;
  if not found then raise exception 'İzin bulunamadı'; end if;
end $$;
revoke execute on function public.support_grant_revoke(uuid) from public, anon;
grant execute on function public.support_grant_revoke(uuid) to authenticated;

create or replace function public.support_grants_mine()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'basis', g.basis, 'kind', g.kind, 'record_id', g.record_id, 'can_edit', g.can_edit, 'ref', g.request_ref,
           'granted_at', g.granted_at, 'expires_at', g.expires_at, 'revoked_at', g.revoked_at, 'viewed_at', g.viewed_at,
           'active', g.revoked_at is null and g.expires_at > now(),
           'edits', coalesce((select jsonb_agg(jsonb_build_object('field', e.field, 'old', e.old_value, 'new', e.new_value, 'at', e.edited_at) order by e.id)
                                from public.clinic_support_edits e where e.grant_id = g.id), '[]'::jsonb)) order by g.granted_at desc, g.revoked_at desc nulls first), '[]'::jsonb)
    from public.clinic_support_grants g where g.clinician_id = auth.uid()
$$;
revoke execute on function public.support_grants_mine() from public, anon;
grant execute on function public.support_grants_mine() to authenticated;

-- Doğrudan açılan kayıtta düzeltme, uzmanın onay yanıtı gelmeden yazılamaz (2A'da izin düğmesinin yerine geçer)
create or replace function public.clinic_support_edits_confirmed()
returns trigger language plpgsql security definer set search_path = '' as $$
declare g public.clinic_support_grants%rowtype; mail text;
begin
  select * into g from public.clinic_support_grants where id = new.grant_id;
  if g.basis = 'direct' then
    select u.email::text into mail from auth.users u where u.id = g.clinician_id;
    if public.support_edit_state(g.request_id, mail) ->> 'answered_at' is null then
      raise exception 'Önce "Bu talebi siz mi gönderdiniz?" sorusuna uzmanın kayıtlı adresinden yanıt gelmeli' using errcode = 'P0001', hint = 'needs_confirm';
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.clinic_support_edits_confirmed() from public, anon, authenticated;
drop trigger if exists clinic_support_edits_confirmed on public.clinic_support_edits;
create trigger clinic_support_edits_confirmed before insert on public.clinic_support_edits for each row execute function public.clinic_support_edits_confirmed();

-- Genel talimatı veren uzman: yayındaki sözleşmeyi VE veri işleme ekini onaylamış olmalı. Yeni sürüm yayımlanınca yeniden onay gerekir.
create or replace function public.clinician_direct_allowed(p_clinician uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select count(*) = 2 from public.legal_documents d
   where d.key in ('sozlesme-uzman', 'veri-isleme-eki') and d.status = 'published' and d.version = public.legal_current_version(d.key)
     and exists (select 1 from public.legal_acceptances a where a.user_id = p_clinician and a.doc_key = d.key and a.version = d.version)
$$;
revoke execute on function public.clinician_direct_allowed(uuid) from public, anon, authenticated;

create or replace function public.clinic_record_family(p_kind text, p_record uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select case p_kind
    when 'note' then (select l.family_id from public.clinic_notes n join public.clinic_links l on l.id = n.link_id where n.id = p_record)
    when 'session' then (select l.family_id from public.clinic_sessions z join public.clinic_links l on l.id = z.link_id where z.id = p_record)
    when 'report' then (select r.family_id from public.clinic_shared_reports r where r.id = p_record) end
$$;
revoke execute on function public.clinic_record_family(text, uuid) from public, anon, authenticated;

-- İçeriksiz liste: tür, tarih, yazan uzman, çocuk
create or replace function public.admin_clinic_record_index(p_family uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); res jsonb;
begin
  perform public.panel_option_gate('clinician_direct');
  select coalesce(jsonb_agg(to_jsonb(q) order by q.at desc), '[]'::jsonb) into res from (
    select x.kind, x.id, x.at, x.child_id, ch.name as child, c.name as clinician, k.name as clinic, public.clinician_direct_allowed(c.id) as accepted from (
      select 'note' as kind, n.id, n.created_at as at, l.child_id, n.author_id as author, n.clinic_id from public.clinic_notes n join public.clinic_links l on l.id = n.link_id where l.family_id = p_family
      union all select 'session', s.session_id, s.updated_at, l.child_id, s.author_id, s.clinic_id
        from public.clinic_session_records s join public.clinic_sessions z on z.id = s.session_id join public.clinic_links l on l.id = z.link_id where l.family_id = p_family
      union all select 'report', r.id, r.created_at, r.child_id, r.sent_by, r.clinic_id from public.clinic_shared_reports r where r.family_id = p_family) x
      join public.clinicians c on c.id = x.author and c.clinic_id = x.clinic_id join public.clinics k on k.id = x.clinic_id left join public.children ch on ch.id = x.child_id
     order by x.at desc limit 200) q;
  perform public.admin_log(me, 'clinician_record.index', 'family', p_family::text, 'Uzman kayıtlarının listesi açıldı', null, jsonb_build_object('n', jsonb_array_length(res)));
  return res;
end $$;
revoke execute on function public.admin_clinic_record_index(uuid) from public, anon;
grant execute on function public.admin_clinic_record_index(uuid) to authenticated;

create or replace function public.admin_clinic_direct_open(p_kind text, p_record uuid, p_purpose text, p_ref text, p_reason text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); w record; r public.support_requests%rowtype; gid uuid; own boolean := false;
begin
  perform public.panel_option_gate('clinician_direct');
  if p_purpose is null or p_purpose not in ('clinician_request', 'family_request', 'security', 'legal') then raise exception 'Açma nedenini seç'; end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 15 then raise exception 'Gerekçeyi açık yaz (en az 15 karakter)'; end if;
  select * into w from public.clinic_record_author(p_kind, p_record);
  if not found then raise exception 'Kayıt bulunamadı'; end if;
  if not public.clinician_direct_allowed(w.author) then
    raise exception 'Bu uzman yeni sözleşmeyi henüz onaylamadı; kaydı açılamaz' using errcode = 'P0001', hint = 'not_accepted';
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
  perform pg_advisory_xact_lock(hashtextextended('clinic_direct:' || me::text, 0));
  if (select count(*) from public.clinic_support_grants g where g.basis = 'direct' and g.admin_id = me and g.granted_at > now() - interval '24 hours') >= 20 then
    raise exception 'Bir günde en çok 20 uzman kaydı açılabilir' using errcode = 'P0001', hint = 'daily_limit';
  end if;
  -- düzeltme yalnız uzmanın kendi talebinde; gönderilmiş rapor hiç
  insert into public.clinic_support_grants (clinic_id, clinician_id, kind, record_id, can_edit, request_id, request_ref, expires_at, basis, admin_id, purpose)
  values (w.clinic, w.author, p_kind, p_record, p_purpose = 'clinician_request' and p_kind <> 'report', r.id, coalesce(r.ref, ''), now() + interval '30 minutes', 'direct', me, p_purpose)
  returning id into gid;
  perform public.admin_log(me, 'clinician_record.direct_open', 'clinic', w.clinic::text, p_reason, null,
                           jsonb_build_object('ref', r.ref, 'kind', p_kind, 'record', p_record, 'grant', gid, 'purpose', p_purpose));
  insert into public.notifications (user_id, app, kind, title, body, data)
  values (w.author, 'clinic', 'admin_message', 'Destek ekibi bir kaydını açtı',
          case p_kind when 'note' then 'Bir notun ' when 'session' then 'Bir seans kaydın ' else 'Bir raporun ' end
          || case p_purpose when 'clinician_request' then 'destek talebin için' when 'family_request' then 'ailenin destek talebi için'
                            when 'security' then 'güvenlik incelemesi için' else 'kanuni yükümlülük için' end
          || ' 30 dakikalığına görüntülendi' || case when own then '. Talep no: ' || r.ref else '' end || '. Sorun varsa destek@moyoapp.com.tr adresine yaz.',
          '{"from": "admin"}'::jsonb);
  return gid;
end $$;
revoke execute on function public.admin_clinic_direct_open(text, uuid, text, text, text) from public, anon;
grant execute on function public.admin_clinic_direct_open(text, uuid, text, text, text) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
