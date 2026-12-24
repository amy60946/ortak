-- Tanışma özeti: açık rızaya bağlı dokuz yanıt toplamlara girmez (24 Aralık 2026).
-- Bu yanıtlar (çalıştığı uzmanlar + sekiz "geçen hafta ne sıklıkla" sorusu) yalnız öneri sistemini hazırlamak için kullanılabilir;
-- genel istatistik, KPI ya da raporda kullanılmaz (sozlesme/admin.md). Panel bu soruları zaten göstermiyordu, işlev ise
-- sayılarını döndürüyordu. Öteki sorular aynı. Tekrar çalıştırılabilir; başka öneriye bağlı değil.
create or replace function public.admin_intake_summary(p_days integer default 90)
returns json language plpgsql stable security definer set search_path = '' as $$
declare me uuid := public.admin_require();
begin
  return coalesce((
    select json_agg(json_build_object('question', q, 'option', o, 'count', n, 'families', f) order by q, n desc)
      from (select a.question_key q, opt o, count(*) n, count(distinct a.family_id) f
              from public.intake_answers a, jsonb_array_elements_text(a.answer) opt
             where a.updated_at > now() - make_interval(days => greatest(1, least(coalesce(p_days, 90), 3650)))
               and a.question_key not in ('child_diagnosis', 'child_medication',   -- sağlık yanıtı toplamlarda yok (hukuk_notlari I4)
                 'child_therapists', 'child_organizing', 'child_effort_avoid', 'child_waiting', 'child_rules_argue',
                 'child_tantrums', 'child_feelings', 'child_worry', 'child_transitions')
             group by 1, 2) s), '[]'::json);
end $$;
revoke execute on function public.admin_intake_summary(integer) from public, anon;
grant execute on function public.admin_intake_summary(integer) to authenticated;
