-- =====================================================================
-- Panel: karar bekleyen seçenekler (KAPALI gelir)
-- Oguz, 25 Aralık 2026: iki kararın A ve B hâli de geliştirilsin, seçimi sonra yapacak.
-- A hâlleri panel_access bölümleridir (110000, 120000). B hâlleri burada ayrı ayrı durur:
--   children          1B çocuk bazında kimlikli liste      (20261225140000_option_children.sql)
--   clinician_direct  2B uzman kaydını uzman izni olmadan  (20261225150000_option_clinician_direct.sql)
-- Her seçeneğin KENDİ yasal metni vardır: panel_access.legal_ready tek başına B'yi açmaz; seçeneğin "legal" işareti de gerekir.
-- "legal" yalnız o seçeneğin metnini yayımlayan SQL'de true olur; panelden konamaz.
-- Seçilmeyen seçeneğin dosyası uygulanmaz, dalı kapatılır. Tekrar çalıştırılabilir.
-- =====================================================================
insert into public.app_config (key, value) values ('panel_options', '{}'::jsonb) on conflict (key) do nothing;

create or replace function public.panel_option_legal(p_key text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (a.value -> 'legal_ready') = 'true'::jsonb and (o.value -> p_key -> 'legal') = 'true'::jsonb
                     from public.app_config a, public.app_config o where a.key = 'panel_access' and o.key = 'panel_options'), false)
$$;
revoke execute on function public.panel_option_legal(text) from public, anon, authenticated;

create or replace function public.panel_option_open(p_key text)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.panel_option_legal(p_key) and coalesce((select (o.value -> p_key -> 'on') = 'true'::jsonb from public.app_config o where o.key = 'panel_options'), false)
$$;
revoke execute on function public.panel_option_open(text) from public, anon, authenticated;

create or replace function public.panel_option_gate(p_key text)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.panel_option_open(p_key) then
    raise exception 'Bu seçenek kapalı: kendi yasal metni yayımlanınca açılır' using errcode = 'P0001', hint = 'legal_pending';
  end if;
end $$;
revoke execute on function public.panel_option_gate(text) from public, anon, authenticated;

create or replace function public.admin_panel_options()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_require(array['owner']);
  return coalesce((select jsonb_object_agg(k, jsonb_build_object('legal', public.panel_option_legal(k), 'on', public.panel_option_open(k)))
                     from public.app_config c cross join lateral jsonb_object_keys(c.value) k where c.key = 'panel_options'), '{}'::jsonb);
end $$;
revoke execute on function public.admin_panel_options() from public, anon;
grant execute on function public.admin_panel_options() to authenticated;

create or replace function public.admin_panel_option_set(p_key text, p_on boolean, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.admin_require(array['owner']); v jsonb;
begin
  select value into v from public.app_config where key = 'panel_options' for update;
  if p_key is null or p_on is null or not coalesce(v ? p_key, false) then raise exception 'Geçersiz istek'; end if;
  if p_on and not public.panel_option_legal(p_key) then
    raise exception 'Bu seçeneğin yasal metni yayımlanmadan açılamaz' using errcode = 'P0001', hint = 'legal_pending';
  end if;
  update public.app_config set value = jsonb_set(v, array[p_key, 'on'], to_jsonb(p_on)), updated_at = now() where key = 'panel_options';
  perform public.admin_log(me, 'panel_option.set', 'config', 'panel_options.' || p_key, p_reason, jsonb_build_object('on', v -> p_key -> 'on'), jsonb_build_object('on', p_on));
end $$;
revoke execute on function public.admin_panel_option_set(text, boolean, text) from public, anon;
grant execute on function public.admin_panel_option_set(text, boolean, text) to authenticated;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
