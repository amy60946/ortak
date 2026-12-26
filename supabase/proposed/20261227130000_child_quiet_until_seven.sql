-- Çocuğun sessiz saati varsayılan olarak 07.00'de biter, önce 08.00'di (Oguz kararı 26 Aralık 2026, kalıcı). Hazır sabah rutini
-- 07.00–07.45 arasında; varsayılan ayarda sabah hatırlatması hiç gitmiyordu.
-- Mevcut çocuklar: saatleri hâlâ eski varsayılanda (20.30–08.00) duranlar 07.00 olur. Başlangıcı ya da bitişi farklı olan satır
-- ebeveynin seçimidir, dokunulmaz. Açık / kapalı, okul saati, hatırlatma sınırı ve son değişikliği yapan aynı kalır.
-- Tekrar çalıştırılabilir: satırlar yalnız ilk çalıştırmada değişir (sütun varsayılanından anlaşılır); sonradan 08.00 seçen ebeveynin
-- saati korunur. Test: supabase/test/test_child_quiet_seven.sql. Önkoşul: 20261102200000_child_push.sql.
do $$
declare d text;
begin
  select c.column_default into d from information_schema.columns c
   where c.table_schema = 'public' and c.table_name = 'child_push_settings' and c.column_name = 'quiet_to';
  if d like '%08:00%' then
    update public.child_push_settings set quiet_to = '07:00' where quiet_from = '20:30' and quiet_to = '08:00';
    alter table public.child_push_settings alter column quiet_to set default '07:00';
  end if;
end $$;

-- Aşağıdaki iki işlevde yalnız varsayılan saat değişti.
create or replace function public.parent_set_child_push(
  p_child uuid, p_enabled boolean, p_quiet_from time default '20:30', p_quiet_to time default '07:00', p_school_quiet boolean default true)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  fam uuid := public.my_family_id();
  r public.child_push_settings;
begin
  if auth.uid() is null or fam is null then raise exception 'Yalnız ebeveyn' using errcode = '42501'; end if;
  if not exists (select 1 from public.children c where c.id = p_child and c.family_id = fam) then
    raise exception 'Çocuk bulunamadı' using errcode = '42501';
  end if;
  if p_quiet_from is null or p_quiet_to is null or p_quiet_from = p_quiet_to then
    raise exception 'Sessiz saat aralığı geçersiz' using errcode = '22023';
  end if;
  insert into public.child_push_settings as s (child_id, family_id, enabled, quiet_from, quiet_to, school_quiet, updated_by, updated_at)
  values (p_child, fam, coalesce(p_enabled, false), p_quiet_from, p_quiet_to, coalesce(p_school_quiet, true), auth.uid(), now())
  on conflict (child_id) do update
    set enabled = excluded.enabled, quiet_from = excluded.quiet_from, quiet_to = excluded.quiet_to,
        school_quiet = excluded.school_quiet, updated_by = excluded.updated_by, updated_at = now()
  returning * into r;
  -- kapatılınca çocuğun cihaz anahtarları silinir (telefon artık bildirim almaz; oyun yeniden açarsa yeniden kaydeder)
  if not r.enabled then
    delete from public.push_tokens t
     where t.app = 'child' and t.user_id = (select c.user_id from public.children c where c.id = p_child);
  end if;
  return jsonb_build_object('child_id', r.child_id, 'enabled', r.enabled, 'quiet_from', to_char(r.quiet_from, 'HH24:MI'),
    'quiet_to', to_char(r.quiet_to, 'HH24:MI'), 'school_quiet', r.school_quiet);
end $$;
revoke execute on function public.parent_set_child_push(uuid, boolean, time, time, boolean) from public, anon;
grant execute on function public.parent_set_child_push(uuid, boolean, time, time, boolean) to authenticated;

create or replace function public.child_push_settings_me()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'enabled', coalesce(s.enabled, false),
    'quiet_from', to_char(coalesce(s.quiet_from, time '20:30'), 'HH24:MI'),
    'quiet_to', to_char(coalesce(s.quiet_to, time '07:00'), 'HH24:MI'),
    'school_quiet', coalesce(s.school_quiet, true))
  from public.children c
  left join public.child_push_settings s on s.child_id = c.id
  where c.user_id = auth.uid()
$$;
revoke execute on function public.child_push_settings_me() from public, anon;
grant execute on function public.child_push_settings_me() to authenticated;
