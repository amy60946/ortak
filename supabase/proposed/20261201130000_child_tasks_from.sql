-- =====================================================================
-- Oyunda maceranın yanında görevi veren ebeveyn (ÖNERİ, 1 Aralık 2026; kullanıcının 30 Kasım "bug fixing" listesi: Moyo Oyun 10).
--   child_tasks yanıtına iki alan eklenir: from_name (ebeveynin Moyo'daki adı, profiles.nickname) ve from_avatar (Okti avatar
--   kimliği, profiles.avatar; durumlar.md §6a). Kaynak: tasks.created_by (adımı Moyo'da ekleyen ebeveyn; uzmanın önerisini
--   kabul eden ebeveyn de "veren" sayılır). Ekleyen ailede değilse (ayrıldı, hesabı silindi) ya da bilinmiyorsa ikisi de null:
--   oyun ad ve yüz göstermez (ya da "Ailen" yazar; Oyun penceresinin kararı). Ekonomi ve görünürlük değişmez.
--   Geriye uyum: yalnız sütun eklenir (eski oyun sürümü fazla alanı yok sayar). Mesaj ve hediyedeki from_avatar ile aynı kural
--   (migrations/20261027220000_parent_avatar_game.sql).
-- Önkoşul: migrations/20261028210000_child_tasks_routine.sql (canlıda). Tekrar çalıştırılabilir.
-- Sözleşme: sozlesme/veritabani.md 47, akislar.md 3 (oyun listesi), durumlar.md §6a. Test: supabase/test/test_child_tasks_from.sql.
-- =====================================================================

-- dönüş tipi değiştiği için düşürülüp yeniden kurulur; gövde 20261028210000_child_tasks_routine ile aynı + from_name, from_avatar
drop function if exists public.child_tasks(date, date);
create function public.child_tasks(p_from date, p_to date)
returns table (task_id uuid, date date, title text, description text, emoji text, coins integer,
               recurring boolean, repeat_kind text, requires_review boolean, status text, parent_note text,
               skill text, difficulty text, reminder text,
               routine_id uuid, routine_title text, routine_icon text, routine_position smallint,
               from_name text, from_avatar text)
language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := public.my_child_id();
begin
  if me is null then
    raise exception 'Bağlantı yok' using errcode = '42501';
  end if;
  if p_to < p_from or p_to - p_from > 31 then
    raise exception 'Tarih aralığı en fazla 31 gün olabilir';
  end if;
  return query
    select t.id, d::date, t.title, t.description, t.emoji, a.coins, t.recurring, t.repeat_kind, t.requires_review,
           coalesce(c.status, 'assigned'), c.parent_note, t.skill, a.difficulty, t.reminder::text,
           t.routine_id, t.routine_title, t.routine_icon, t.routine_position,
           nullif(btrim(p.nickname), ''), p.avatar
    from public.task_assignments a
    join public.tasks t on t.id = a.task_id
    cross join generate_series(p_from, p_to, interval '1 day') as d
    left join public.completions c on c.task_id = t.id and c.child_id = me and c.date = d::date
    left join public.profiles p on p.id = t.created_by and p.family_id = t.family_id
    where a.child_id = me and public.task_occurs_on(t, d::date)
    order by d, t.sort_order;
end $$;
revoke execute on function public.child_tasks(date, date) from public, anon;
grant execute on function public.child_tasks(date, date) to authenticated;
