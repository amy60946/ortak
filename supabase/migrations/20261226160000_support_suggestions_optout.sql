-- =====================================================================
-- Destek önerilerini kapatma (Moyo › Aile › Hesap; ebeveyn aydınlatması 15-b taslağı: "Aile › Hesap'tan kapatabilirsiniz").
--   * Ebeveynlerden biri kapatırsa ailenin çocukları listelerde ve gidiş ekranında hiç okunmaz; hemen geçerli.
--   * Yalnız KISITLAR: child_analysis_children() içindeki açık rıza koşulu aynen durur. Dayanağın meşru menfaate geçmesi
--     (o koşulun kalkması) yasal metinlerin yayınıyla birlikte ayrı bir SQL'dir.
--   * Ayar, "children" seçeneğinin metni yayımlanana kadar uygulamada görünmez; kapatılmış ayar her zaman görünür.
-- Tekrar çalıştırılabilir. Test: supabase/test/test_support_optout.sql
-- =====================================================================
create table if not exists public.support_suggestion_optouts (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  platform   text check (platform in ('ios', 'android', 'web')),
  created_at timestamptz not null default now()
);
alter table public.support_suggestion_optouts enable row level security;
revoke all on public.support_suggestion_optouts from anon, authenticated;

create or replace function public.child_analysis_children()
returns table (child_id uuid, family_id uuid) language sql stable security definer set search_path = '' as $$
  select c.id, c.family_id from public.children c
   where public.child_analysis_version() is not null and not public.is_internal('family', c.family_id)
     and not exists (select 1 from public.profiles p join public.support_suggestion_optouts o on o.user_id = p.id where p.family_id = c.family_id)
     and exists (select 1 from public.profiles p where p.family_id = c.family_id)
     and not exists (select 1 from public.profiles p where p.family_id = c.family_id
           and not coalesce((select x.granted and x.text_version = public.child_analysis_version() from public.child_analysis_consents x
                              where x.user_id = p.id and x.child_id = c.id order by x.id desc limit 1), false))
$$;
revoke execute on function public.child_analysis_children() from public, anon, authenticated;

-- on: benim ayarım · other_off: ailedeki öteki ebeveyn kapatmış · available: metin yayında
create or replace function public.support_suggestions()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid(); fam uuid := public.my_family_id();
begin
  if uid is null or fam is null then raise exception 'Yalnız ebeveyn' using errcode = '42501'; end if;
  return jsonb_build_object('available', public.panel_option_legal('children'),
    'on', not exists (select 1 from public.support_suggestion_optouts o where o.user_id = uid),
    'other_off', exists (select 1 from public.profiles p join public.support_suggestion_optouts o on o.user_id = p.id where p.family_id = fam and p.id <> uid));
end $$;
revoke execute on function public.support_suggestions() from public, anon;
grant execute on function public.support_suggestions() to authenticated;

create or replace function public.support_suggestions_set(p_on boolean, p_platform text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null or public.my_family_id() is null then raise exception 'Yalnız ebeveyn' using errcode = '42501'; end if;
  if p_on is null then raise exception 'Geçersiz seçim'; end if;
  if p_on then delete from public.support_suggestion_optouts where user_id = uid;
  else insert into public.support_suggestion_optouts (user_id, platform) values (uid, p_platform) on conflict (user_id) do nothing;
  end if;
  return public.support_suggestions();
end $$;
revoke execute on function public.support_suggestions_set(boolean, text) from public, anon;
grant execute on function public.support_suggestions_set(boolean, text) to authenticated;

-- KVKK veri dökümü: kapatma kaydı (bir kez eklenir)
do $$
declare
  d text := pg_get_functiondef('public.data_export_of(uuid)'::regprocedure);
  anchor text := E'\n  return out;\nend';
  addition text := $a$
  -- destek önerilerini kapatma
  out := out || jsonb_build_object('destek_onerileri_kapali', (select o.created_at from public.support_suggestion_optouts o where o.user_id = p_user));$a$;
begin
  if position('destek_onerileri_kapali' in d) > 0 then return; end if;
  if (length(d) - length(replace(d, anchor, ''))) <> length(anchor) then raise exception 'data_export_of beklenen biçimde değil; elle güncellenmeli'; end if;
  execute replace(d, anchor, addition || anchor);
end $$;

select public.finite_time_guard_attach();
notify pgrst, 'reload schema';
