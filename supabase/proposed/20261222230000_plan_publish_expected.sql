-- "Aileye gönder": görülmeyen taslak aileye gitmesin (Moyo Mercek; 22 Aralık 2026).
-- Özet açılırken care_plan_draft_token(link) alınır (taslaklar OKUNMADAN ÖNCE), gönderirken p_expected olarak geri verilir. Arada bir
-- hedef, program ya da taslak öneri eklendi, değişti ya da silindiyse hiçbir şey gönderilmez (ipucu drafts_changed).
-- p_expected verilmezse bugünkü davranış. ÖNERİ; tekrar çalıştırılabilir. 20261222200000 / 210000 / 220000 dosyalarından bağımsız.

create or replace function public.care_plan_draft_token(p_link_id uuid) returns text
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.clinic_link_mine(p_link_id) then raise exception 'Paylaşım bulunamadı'; end if;
  -- xmin satırın sürümüdür, her yazmada değişir: içerik değişip eski hâline dönse de fark edilir, saat dilimine bağlı değildir
  return md5(jsonb_build_array(
    (select jsonb_agg(jsonb_build_array(g.id, g.xmin::text) order by g.id) from public.clinic_goals g where g.link_id = p_link_id),
    (select jsonb_agg(jsonb_build_array(m.id, m.xmin::text) order by m.id) from public.care_modules m where m.link_id = p_link_id),
    (select jsonb_agg(jsonb_build_array(x.module_id, x.goal_id, x.xmin::text) order by x.module_id, x.goal_id)
       from public.care_module_goals x join public.care_modules m on m.id = x.module_id where m.link_id = p_link_id),
    (select jsonb_agg(jsonb_build_array(s.id, s.xmin::text) order by s.id)
       from public.clinic_task_suggestions s where s.link_id = p_link_id and s.status = 'draft')
  )::text);
end $$;
revoke execute on function public.care_plan_draft_token(uuid) from public, anon;
grant execute on function public.care_plan_draft_token(uuid) to authenticated;

-- Önceki tanım: migrations/20261120100000_rutin_server_texts.sql; yalnız p_expected denetimi eklendi
drop function if exists public.care_plan_publish_selected(uuid, uuid[]);
CREATE OR REPLACE FUNCTION public.care_plan_publish_selected(p_link_id uuid, p_hold uuid[] DEFAULT '{}'::uuid[], p_expected text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  l public.clinic_links%rowtype;
  hold uuid[] := coalesce(p_hold, '{}');
  before_pub jsonb;
  after_pub jsonb;
  n integer;
  k integer;
  ch integer;
  nm text;
  plan_changed boolean;
begin
  if not public.clinic_link_mine(p_link_id) then raise exception 'Paylaşım bulunamadı'; end if;
  select * into l from public.clinic_links where id = p_link_id for update;
  if p_expected is not null then
    -- satırlar kilitlenir (link satırı da kilitli olduğu için yeni taslak eklenemez), sonra görülenle karşılaştırılır
    perform 1 from public.clinic_goals where link_id = p_link_id order by id for update;
    perform 1 from public.care_modules where link_id = p_link_id order by id for update;
    perform 1 from public.care_module_goals x join public.care_modules m on m.id = x.module_id where m.link_id = p_link_id
      order by x.module_id, x.goal_id for update of x;
    perform 1 from public.clinic_task_suggestions where link_id = p_link_id and status = 'draft' order by id for update;
    if public.care_plan_draft_token(p_link_id) is distinct from p_expected then
      raise exception 'Taslaklar bu arada değişti; yeniden bakıp gönder' using hint = 'drafts_changed';
    end if;
  end if;
  nm := public.child_name(l.child_id);
  select coalesce(jsonb_agg(jsonb_build_array(x.id, x.pub) order by x.id), '[]'::jsonb) into before_pub
    from (select id, pub from public.clinic_goals where link_id = p_link_id
          union all select id, pub from public.care_modules where link_id = p_link_id) x;
  n := public.care_plan_snapshot_hold(p_link_id, hold);
  select coalesce(jsonb_agg(jsonb_build_array(x.id, x.pub) order by x.id), '[]'::jsonb) into after_pub
    from (select id, pub from public.clinic_goals where link_id = p_link_id
          union all select id, pub from public.care_modules where link_id = p_link_id) x;
  plan_changed := before_pub is distinct from after_pub;
  -- bekletilmeyen taslak öneriler aileye açılır (bildirim burada tek seferde)
  select count(*) filter (where kind = 'new'), count(*) filter (where kind = 'change') into k, ch
    from public.clinic_task_suggestions where link_id = p_link_id and status = 'draft' and not (id = any(hold));
  update public.clinic_task_suggestions set status = 'pending', updated_at = now()
   where link_id = p_link_id and status = 'draft' and not (id = any(hold));
  if n = 0 and k + ch = 0 and not plan_changed then
    raise exception 'Aileye gösterilecek bir şey yok: "Aile görür" açık bir hedef, etkin bir program ya da bir öneri ekle';
  end if;
  if k + ch > 0 then
    perform public.notify_parents(l.family_id, case when plan_changed then 'care_plan_shared' else 'clinic_suggestion' end,
      case when plan_changed then 'Takip planı güncellendi: ' || nm else 'Uzmanın ' || nm || ' için öneri gönderdi' end,
      concat_ws(' · ', case when plan_changed then 'Hedefler ve aile programı' end,
                       case when k > 0 then k || ' adım önerisi' end,
                       case when ch > 0 then ch || ' değişiklik önerisi' end) || ' Uzmanım bölümünde.',
      jsonb_build_object('link_id', l.id), l.child_id);
  elsif plan_changed and n > 0 then
    perform public.notify_parents(l.family_id, 'care_plan_shared', 'Takip planı güncellendi: ' || nm,
      'Uzmanının hedefleri ve aile programı Uzmanım bölümünde.', jsonb_build_object('link_id', l.id), l.child_id);
  end if;
end $function$;
revoke execute on function public.care_plan_publish_selected(uuid, uuid[], text) from public, anon;
grant execute on function public.care_plan_publish_selected(uuid, uuid[], text) to authenticated;
